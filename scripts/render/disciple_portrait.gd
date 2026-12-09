extends RefCounted
## A close-up of the sprite's actual appearance. The portrait atlas has larger
## facial decals, but clothes, hair, accessories and palette rows come from the sprite.

const DiscipleLook = preload("res://scripts/render/disciple_look.gd")
const SpriteSheet = preload("res://scripts/render/sprite_sheet.gd")
const ART_DIR := "res://assets/generated/portraits"
const EXPRESSIONS := {"calm": "neutral", "happy": "happy", "sad": "sad", "angry": "angry",
	"asleep": "sleepy", "hurt": "sick"}
## The small sprite faces use one skull shape and five eye and brow combinations.
const FEATURES := {"plain": ["almond", "thin"], "bright": ["round", "thin"],
	"narrow": ["narrow", "straight"], "stern": ["almond", "thick"], "soft": ["almond", "arched"]}


static func build(look: Dictionary, layers: Array, expression: String) -> Texture2D:
	var stem := ART_DIR.path_join(str(look["body"])).path_join("oval")
	var meta = JSON.parse_string(FileAccess.get_file_as_string(stem + ".json")) if FileAccess.file_exists(stem + ".json") else null
	if not meta is Dictionary or not meta.get("layers") is Dictionary or not meta.get("cell") is Array or meta["cell"].size() < 2:
		return _sprite_closeup(layers)
	var atlas := _image(SpriteSheet._load_tex(stem + ".png"))
	if atlas == null or not meta["layers"].has("body"):
		return _sprite_closeup(layers)
	var extent := Vector2i(int(meta["cell"][0]), int(meta["cell"][1]))
	var cells: Dictionary = meta["layers"]
	var out := Image.create(extent.x, extent.y, false, Image.FORMAT_RGBA8)
	var bank = DiscipleLook.palettes()
	var mood: String = EXPRESSIONS.get(expression, "neutral")
	var features: Array = FEATURES.get(look["face"], FEATURES["plain"])
	for layer in layers:
		var name: String = layer["part"]["name"]
		var colors: PackedColorArray = bank.rows[bank.row(layer["palette"])]
		if name.begins_with("face_"):
			for cell in ["nose_straight", "mouth_" + mood, "eyes_%s_%s" % [features[0], mood],
					"brows_%s_%s" % [features[1], mood]]:
				_atlas_layer(out, atlas, cells, cell, extent, colors)
		elif _in_closeup(name):
			_atlas_layer(out, atlas, cells, name, extent, colors)
	if out.get_used_rect().has_area():
		return ImageTexture.create_from_image(out)
	return _sprite_closeup(layers)


static func _in_closeup(name: String) -> bool:
	return not name.split("_", true, 1)[0] in ["legwear", "shoes", "gear", "blade", "hilt", "tassel"]


static func _atlas_layer(out: Image, atlas: Image, cells: Dictionary, name: String,
		extent: Vector2i, colors: PackedColorArray) -> void:
	if not cells.has(name):
		return
	var xy: Array = cells[name]
	var area := Rect2i(Vector2i(int(xy[0]), int(xy[1])), extent)
	_paint(out, atlas, area, colors)


static func _image(texture: Texture2D) -> Image:
	if texture == null:
		return null
	var img := texture.get_image()
	if img != null and img.is_compressed() and img.decompress() != OK:
		return null
	return img


static func _paint(out: Image, source: Image, area: Rect2i, colors: PackedColorArray) -> void:
	if not Rect2i(Vector2i.ZERO, source.get_size()).encloses(area):
		return
	for y in area.size.y:
		for x in area.size.x:
			var pixel := source.get_pixel(area.position.x + x, area.position.y + y)
			if pixel.a < 0.5:
				continue
			var color := colors[roundi(pixel.r * 255.0) >> 4]
			color.a = 1.0
			out.set_pixel(x, y, color)


## If the close-up atlas is missing, use the actual sprite facing forward.
static func _sprite_closeup(layers: Array) -> Texture2D:
	var out: Image
	var bank = DiscipleLook.palettes()
	for layer in layers:
		var part: Dictionary = layer["part"]
		if not _in_closeup(part["name"]):
			continue
		var cell := SpriteSheet.cell_for(part, "idle", "down", 0)
		if cell.is_empty():
			continue
		var sheet := _image(part["index"])
		if sheet == null:
			continue
		var rect: Rect2 = cell["rect"]
		var area := Rect2i((rect.position * Vector2(part["size"])).round(), (rect.size * Vector2(part["size"])).round())
		if out == null:
			out = Image.create(area.size.x, area.size.y, false, Image.FORMAT_RGBA8)
		if area.size == out.get_size():
			_paint(out, sheet, area, bank.rows[bank.row(layer["palette"])])
	if out == null or not out.get_used_rect().has_area():
		return null
	var used := out.get_used_rect()
	var side := mini(out.get_width(), out.get_height() - used.position.y)
	var left := floori((out.get_width() - side) * 0.5)
	return ImageTexture.create_from_image(out.get_region(Rect2i(left, used.position.y, side, side)))

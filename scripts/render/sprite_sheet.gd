extends RefCounted
## Sprite parts and sheet layouts for the HD-2D layered sprites.
##
## A *part* is one layer's sheet: a Dictionary
##   {index: Texture2D, normal: Texture2D or null, emission: Texture2D or null,
##    layout: Dictionary, size: Vector2i, name: String}
##
## A *layout* says where each animation and facing lives on the sheet:
##   {cell: Vector2i, pivot: Vector2i,
##    anims: {"idle": {"fps": 3.0, "frames": 4, "rows": {"down": 0, "left": 1, "right": 2, "up": 3}}, ...}}
## A facing that is missing from "rows" falls back to its mirror ("right" <- "left").
##
## Default layout = the art generator's sheets (assets/generated/disciples/<body>/, sheet.json):
## 32x48 cells, pivot (16, 46) at the feet, 6 columns, 8 rows:
## idle down/left/right/up (4 frames), then walk down/left/right/up (6 frames).

const NormalMapGen = preload("res://scripts/render/normal_map_gen.gd")

const FACINGS := ["down", "left", "right", "up"]
const MIRROR := {"left": "right", "right": "left"}


static func default_layout() -> Dictionary:
	return {
		"cell": Vector2i(32, 48),
		"pivot": Vector2i(16, 46),
		"anims": {
			"idle": {"fps": 3.0, "frames": 4, "rows": {"down": 0, "left": 1, "right": 2, "up": 3}},
			"walk": {"fps": 10.0, "frames": 6, "rows": {"down": 4, "left": 5, "right": 6, "up": 7}},
		},
	}


## Reads a sheet.json. Accepts "cell"/"frame" as [w, h] or {"w","h"} or {"x","y"},
## "pivot" the same way, and "rows" as a list of either "idle_down" strings or
## {"anim", "facing" or "dir", "frames", "fps"} dictionaries. Anything it can't read
## falls back to default_layout().
static func layout_from_json(path: String) -> Dictionary:
	var layout := default_layout()
	if not FileAccess.file_exists(path):
		return layout
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Dictionary:
		return layout
	for key in ["cell", "frame", "frame_size", "cell_size"]:
		if data.has(key):
			layout["cell"] = _vec2i(data[key], layout["cell"])
			break
	if data.has("pivot"):
		layout["pivot"] = _vec2i(data["pivot"], layout["pivot"])
	if data.has("rows") and data["rows"] is Array and not data["rows"].is_empty():
		var anims := {}
		var r := 0
		for entry in data["rows"]:
			var anim := ""
			var facing := ""
			var frames := 0
			var fps := 0.0
			if entry is String:
				var bits: PackedStringArray = entry.split("_")
				facing = bits[bits.size() - 1]
				anim = "_".join(bits.slice(0, bits.size() - 1))
			elif entry is Dictionary:
				anim = str(entry.get("anim", entry.get("animation", entry.get("name", ""))))
				facing = str(entry.get("facing", entry.get("dir", entry.get("direction", ""))))
				frames = int(entry.get("frames", 0))
				fps = float(entry.get("fps", 0.0))
				if entry.has("row"):
					r = int(entry["row"])
				if facing == "" and "_" in anim:
					var bits2: PackedStringArray = anim.split("_")
					facing = bits2[bits2.size() - 1]
					anim = "_".join(bits2.slice(0, bits2.size() - 1))
			if anim != "" and facing in FACINGS:
				if not anims.has(anim):
					var d: Dictionary = layout["anims"].get(anim, {"fps": 8.0, "frames": 4})
					anims[anim] = {"fps": d["fps"], "frames": d["frames"], "rows": {}}
				anims[anim]["rows"][facing] = r
				if frames > 0:
					anims[anim]["frames"] = frames
				if fps > 0.0:
					anims[anim]["fps"] = fps
			r += 1
		if not anims.is_empty():
			layout["anims"] = anims
	return layout


static func _vec2i(v, fallback: Vector2i) -> Vector2i:
	if v is Array and v.size() >= 2:
		return Vector2i(int(v[0]), int(v[1]))
	if v is Dictionary:
		if v.has("w"):
			return Vector2i(int(v["w"]), int(v.get("h", fallback.y)))
		if v.has("x"):
			return Vector2i(int(v["x"]), int(v.get("y", fallback.y)))
	return fallback


## Loads <dir>/<name>.png with <name>_n.png and <name>_e.png beside it when they exist.
## With no normal map, one is generated from the index map.
static func load_part(dir: String, part_name: String, layout: Dictionary = {}) -> Dictionary:
	var base := dir.path_join(part_name)
	var index := _load_tex(base + ".png")
	if index == null:
		push_warning("SpriteSheet: missing part %s.png" % base)
		return {}
	var normal := _load_tex(base + "_n.png")
	if normal == null:
		normal = ImageTexture.create_from_image(NormalMapGen.generate(index.get_image()))
	var emission := _load_tex(base + "_e.png")
	if layout.is_empty():
		layout = layout_from_json(dir.path_join("sheet.json"))
	return make_part(part_name, index, normal, emission, layout)


static func make_part(part_name: String, index: Texture2D, normal: Texture2D, emission: Texture2D, layout: Dictionary) -> Dictionary:
	return {
		"name": part_name, "index": index, "normal": normal, "emission": emission,
		"layout": layout, "size": Vector2i(index.get_width(), index.get_height()),
	}


static func _load_tex(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		var t = load(path)
		if t is Texture2D:
			return t
	if FileAccess.file_exists(path):
		var img := Image.load_from_file(path)
		if img:
			return ImageTexture.create_from_image(img)
	return null


## Which sheet cell to show: returns {rect: Rect2 in UV, flip: bool}, or {} if the
## animation doesn't exist. frame wraps around the animation's frame count.
static func cell_for(part: Dictionary, anim: String, facing: String, frame: int) -> Dictionary:
	var layout: Dictionary = part["layout"]
	var anims: Dictionary = layout["anims"]
	if not anims.has(anim):
		if anims.has("idle"):
			anim = "idle"
		else:
			return {}
	var a: Dictionary = anims[anim]
	var rows: Dictionary = a["rows"]
	var flip := false
	var f := facing
	if not rows.has(f):
		if MIRROR.has(f) and rows.has(MIRROR[f]):
			f = MIRROR[f]
			flip = true
		elif rows.has("down"):
			f = "down"
		else:
			return {}
	var cell: Vector2i = layout["cell"]
	var size: Vector2i = part["size"]
	var col := posmod(frame, max(1, int(a["frames"])))
	var row := int(rows[f])
	var r := Rect2(
		float(col * cell.x) / size.x, float(row * cell.y) / size.y,
		float(cell.x) / size.x, float(cell.y) / size.y)
	return {"rect": r, "flip": flip, "frames": int(a["frames"]), "fps": float(a["fps"])}

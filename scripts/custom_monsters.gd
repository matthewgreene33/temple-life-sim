extends RefCounted
## Monsters made in the Monster Builder (tools/monster_builder). "Send to game" writes each one to
## user://monsters/<id>/:
##   monster.json   {"game": {...beast spec, see Beast.generate_custom()}, "builder": {...the builder's own settings}}
##   sheet.png      every frame its art generator rendered: rows are anim x facing, columns frames
##   sheet.json     {cell: [w, h], pivot: [x, y], cols, rows: [{anim, facing, frames, fps}, ...]}
##
## On Windows user:// is %APPDATA%\Godot\app_userdata\Temple Life Sim.

const DIR := "user://monsters"
## Great Beasts that ship with the game, made with the same builder (tools/monster_builder/make_bundled.py).
const BUNDLED := "res://assets/generated/monsters"

static var _sheets := {}     # art dir -> {info, texture}

## The art generators draw each body far bigger than the temple: a Huge lion stood four disciples
## tall. These shrink the pictures so a Huge beast stands about two to two and a half disciples
## tall (a serpent about seven long); Colossal and Giant grow from there (beast_data.gd SIZES).
const ART_SCALE := {"cat": 0.5, "ape": 0.55, "tortoise": 0.6, "mantis": 0.8, "serpent": 0.5}


## How big to draw a beast's rendered frames: its size (Beast.scale_f) and its body's shrink.
static func draw_scale(base_id: String, size_scale: float) -> float:
	return size_scale * float(ART_SCALE.get(base_id, 0.5))


## Every monster the builder has sent to the game: [{game spec}], sorted by name.
static func list() -> Array:
	var out: Array = []
	for root in [DIR, BUNDLED]:
		out.append_array(_list_in(root))
	out.sort_custom(func(a, b): return str(a.get("name", "")) < str(b.get("name", "")))
	return out


## Only the monsters the player made (not the ones that ship with the game).
static func list_mine() -> Array:
	return list().filter(func(m): return not m.get("bundled", false))


## Only the monsters that ship with the game.
static func list_bundled() -> Array:
	return list().filter(func(m): return m.get("bundled", false))


static func _list_in(root: String) -> Array:
	var out: Array = []
	var d := DirAccess.open(root)
	if d == null:
		return out
	for sub in d.get_directories():
		var p := "%s/%s/monster.json" % [root, sub]
		if not FileAccess.file_exists(p):
			continue
		var data = JSON.parse_string(FileAccess.get_file_as_string(p))
		if not (data is Dictionary) or not (data.get("game") is Dictionary):
			continue
		var g: Dictionary = data["game"]
		g["id"] = str(g.get("id", sub))
		g["seed"] = int(g.get("seed", absi(hash(sub)) % 2000000000 + 1))
		if root == BUNDLED:
			g["bundled"] = true
			g["art"] = "%s/%s" % [root, sub] if str(g.get("art", "")) != "" else ""
		out.append(g)
	return out


static func by_seed(seed_in: int) -> Dictionary:
	for m in list():
		if int(m["seed"]) == seed_in:
			return m
	return {}


static func by_id(id: String) -> Dictionary:
	for m in list():
		if str(m["id"]) == id:
			return m
	return {}


## The rendered sheet for an art dir ("monsters/<id>"), or {} if it has none.
static func sheet(art: String) -> Dictionary:
	if art == "":
		return {}
	if _sheets.has(art):
		return _sheets[art]
	var base := art if art.begins_with("res://") or art.begins_with("user://") else "user://" + art
	var out := {}
	if FileAccess.file_exists(base + "/sheet.json"):
		var info = JSON.parse_string(FileAccess.get_file_as_string(base + "/sheet.json"))
		var tex: Texture2D = null
		if base.begins_with("res://") and ResourceLoader.exists(base + "/sheet.png"):
			tex = load(base + "/sheet.png")   # imported (the exported game has no raw PNG)
		elif FileAccess.file_exists(base + "/sheet.png"):
			var img := Image.load_from_file(ProjectSettings.globalize_path(base + "/sheet.png"))
			if img != null and not img.is_empty():
				tex = ImageTexture.create_from_image(img)
		if info is Dictionary and tex != null:
			out = {"info": info, "texture": tex}
	_sheets[art] = out
	return out


static func has_sheet(art: String) -> bool:
	return not sheet(art).is_empty()


## The cell for an animation frame: {rect: Rect2 in pixels, frames, fps}. Missing animations
## fall back to idle, missing facings to their nearest neighbour.
static func cell(sh: Dictionary, anim: String, facing: String, frame: int) -> Dictionary:
	var info: Dictionary = sh["info"]
	var rows: Array = info.get("rows", [])
	var pick := -1
	for want_anim in [anim, "idle"]:
		for want_face in [facing, {"up": "down", "down": "up", "left": "right", "right": "left"}.get(facing, "left"), "left", "down"]:
			for i in rows.size():
				if rows[i]["anim"] == want_anim and rows[i]["facing"] == want_face:
					pick = i
					break
			if pick >= 0:
				break
		if pick >= 0:
			break
	if pick < 0:
		pick = 0
	var r: Dictionary = rows[pick] if not rows.is_empty() else {"frames": 1, "fps": 1}
	var n: int = maxi(1, int(r["frames"]))
	var c: Vector2 = Vector2(info["cell"][0], info["cell"][1])
	return {"rect": Rect2(Vector2(posmod(frame, n), pick) * c, c), "frames": n, "fps": float(r.get("fps", 6.0)),
		"anim": str(r.get("anim", "idle"))}


## World parts and ATB fighters use the same stable anatomical ordinal (leg1,
## leg2, eye1, etc.). Crippling is intentionally not a sever: a disabled but
## still-attached leg remains visible.
static func severed_keys(parts: Array) -> Array:
	var counts := {}
	var keys: Array = []
	for p in parts:
		var kind: String = str(p.get("kind", ""))
		counts[kind] = int(counts.get(kind, 0)) + 1
		if p.get("severed", false):
			keys.append("%s%d" % [kind, counts[kind]])
	keys.sort()
	return keys


## The injury export is optional, and purely additive to the normal approved
## art. Each layer contains real SDF geometry and is already sorted back to
## front per pixel. Skip severed part layers; the geometry behind them is
## revealed. Compose only when the injury set changes, not per frame.
static func injury_texture(art: String, keys: Array) -> Texture2D:
	var original: Dictionary = sheet(art)
	if original.is_empty():
		return null
	if keys.is_empty():
		return original.texture
	var base := art if art.begins_with("res://") or art.begins_with("user://") else "user://" + art
	var path := base.path_join("injuries").path_join("layers.json")
	if not FileAccess.file_exists(path):
		return original.texture
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Dictionary or not data.has("size") or not data.has("layers"):
		return original.texture
	var supported: Array = data.get("parts", [])
	if not keys.any(func(k): return k in supported):
		return original.texture
	var size := Vector2i(int(data["size"][0]), int(data["size"][1]))
	if size != Vector2i(original.texture.get_width(), original.texture.get_height()):
		return original.texture
	var made := _compose(path.get_base_dir(), data, size, keys)
	return original.texture if made.is_empty() else ImageTexture.create_from_image(made.albedo)


## The same for the battle view's depth frames (injuries/battle3d.json, render_injuries.py):
## {albedo, depth} with the severed limbs gone, or {} when there is nothing to change.
static func injury_battle(art: String, keys: Array) -> Dictionary:
	if keys.is_empty():
		return {}
	var id := "%s|%s" % [art, ",".join(PackedStringArray(keys))]
	if _battle_cache.has(id):
		return _battle_cache[id]
	var base := art if art.begins_with("res://") or art.begins_with("user://") else "user://" + art
	var path := base.path_join("injuries").path_join("battle3d.json")
	var out := {}
	if FileAccess.file_exists(path):
		var data = JSON.parse_string(FileAccess.get_file_as_string(path))
		if data is Dictionary and data.has("size") and data.has("layers") and keys.any(func(k): return k in data.get("parts", [])):
			var made := _compose(path.get_base_dir(), data, Vector2i(int(data["size"][0]), int(data["size"][1])), keys)
			if not made.is_empty():
				out = {"albedo": ImageTexture.create_from_image(made.albedo), "depth": ImageTexture.create_from_image(made.depth)}
	_battle_cache[id] = out
	return out


static var _battle_cache := {}


## Draws every layer that isn't part of a severed limb, back to front. {albedo, depth?} images.
static func _compose(dir: String, data: Dictionary, size: Vector2i, keys: Array) -> Dictionary:
	var img := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	var depth: Image = null
	for layer in data.layers:
		if layer.part in keys:
			continue
		var source := _layer_image(dir.path_join(str(layer.file)))
		if source == null:
			return {}
		var dest := Vector2i(int(layer.offset[0]), int(layer.offset[1]))
		img.blit_rect_mask(source, source, Rect2i(Vector2i.ZERO, source.get_size()), dest)
		if layer.has("depth"):
			var d := _layer_image(dir.path_join(str(layer.depth)))
			if d == null:
				return {}
			if depth == null:
				depth = Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
			depth.blit_rect_mask(d, source, Rect2i(Vector2i.ZERO, source.get_size()), dest)
	return {"albedo": img, "depth": depth}


static func _layer_image(file: String) -> Image:
	var source: Image = null
	if file.begins_with("res://") and ResourceLoader.exists(file):
		var tex: Texture2D = load(file)
		source = tex.get_image()
		if source != null and source.is_compressed():
			source.decompress()
	elif FileAccess.file_exists(file):
		source = Image.load_from_file(ProjectSettings.globalize_path(file))
	if source == null or source.is_empty():
		return null
	source.convert(Image.FORMAT_RGBA8)
	return source


## A region belongs to a particular actual SDF surface, not a proportional
## guess over the sprite's bounding box. A missing region means that surface
## is occluded at this pose. Other species can continue to use the legacy aim
## zones until their art exporter supplies anatomical data.
static var _injury_data := {}


## A region belongs to a particular actual SDF surface, not a proportional
## guess over the sprite's bounding box. A missing region means that surface
## is occluded at this pose. Other species can continue to use the legacy aim
## zones until their art exporter supplies anatomical data.
static func anatomical_region(art: String, anim: String, facing: String, frame: int, key: String) -> Dictionary:
	if not _injury_data.has(art):
		var base := art if art.begins_with("res://") or art.begins_with("user://") else "user://" + art
		var path := base.path_join("injuries/layers.json")
		var d = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else {}
		_injury_data[art] = d if d is Dictionary else {}
	var data: Dictionary = _injury_data[art]
	if not key in data.get("parts", []) or not data.has("zones"):
		return {"supported":false}
	var sh: Dictionary = sheet(art)
	if sh.is_empty():
		return {"supported":false}
	var c: Rect2 = cell(sh, anim, facing, frame).rect
	var rc: String = "%d:%d" % [int(c.position.y / c.size.y), int(c.position.x / c.size.x)]
	var box: Array = data.zones.get(rc, {}).get(key, [])
	if box.size() != 4:
		return {"supported":true,"rect":Rect2()}
	return {"supported":true,"rect":Rect2(float(box[0]),float(box[1]),float(box[2])-float(box[0]),float(box[3])-float(box[1]))}

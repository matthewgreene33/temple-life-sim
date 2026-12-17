extends RefCounted
## Monsters made in the Monster Builder (tools/monster_builder). "Send to game" writes each one to
## user://monsters/<id>/:
##   monster.json   {"game": {...beast spec, see Beast.generate_custom()}, "builder": {...the builder's own settings}}
##   sheet.png      every frame its art generator rendered: rows are anim x facing, columns frames
##   sheet.json     {cell: [w, h], pivot: [x, y], cols, rows: [{anim, facing, frames, fps}, ...]}
##
## On Windows user:// is %APPDATA%\Godot\app_userdata\Temple Life Sim.

const DIR := "user://monsters"

static var _sheets := {}     # art dir -> {info, texture}


## Every monster the builder has sent to the game: [{game spec}], sorted by name.
static func list() -> Array:
	var out: Array = []
	var d := DirAccess.open(DIR)
	if d == null:
		return out
	for sub in d.get_directories():
		var p := "%s/%s/monster.json" % [DIR, sub]
		if not FileAccess.file_exists(p):
			continue
		var data = JSON.parse_string(FileAccess.get_file_as_string(p))
		if not (data is Dictionary) or not (data.get("game") is Dictionary):
			continue
		var g: Dictionary = data["game"]
		g["id"] = str(g.get("id", sub))
		g["seed"] = int(g.get("seed", absi(hash(sub)) % 2000000000 + 1))
		out.append(g)
	out.sort_custom(func(a, b): return str(a.get("name", "")) < str(b.get("name", "")))
	return out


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
	var base := "user://" + art
	var out := {}
	if FileAccess.file_exists(base + "/sheet.json") and FileAccess.file_exists(base + "/sheet.png"):
		var info = JSON.parse_string(FileAccess.get_file_as_string(base + "/sheet.json"))
		var img := Image.load_from_file(ProjectSettings.globalize_path(base + "/sheet.png"))
		if info is Dictionary and img != null and not img.is_empty():
			out = {"info": info, "texture": ImageTexture.create_from_image(img)}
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

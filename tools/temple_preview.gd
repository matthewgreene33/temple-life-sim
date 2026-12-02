extends SceneTree
## Renders generated temples to PNG without opening the game:
##   godot --headless --path . -s res://tools/temple_preview.gd -- --out=/some/dir --count=6 --world=1
## Each image is one Season seed's temple (tiles only, 8 px per tile), plus a text profile.

const WorldGen := preload("res://scripts/worldgen/world_gen.gd")
const Pantheon := preload("res://scripts/worldgen/pantheon.gd")
const TempleLayout := preload("res://scripts/worldgen/temple_layout.gd")

const PX := 8


func _init() -> void:
	var out := "user://temple_previews"
	var count := 6
	var world_seed := 1
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--count="):
			count = int(a.substr(8))
		elif a.begins_with("--world="):
			world_seed = int(a.substr(8))
	DirAccess.make_dir_recursive_absolute(out)
	var world := WorldGen.get_world(world_seed)
	for i in count:
		var rng := RandomNumberGenerator.new()
		rng.seed = hash("season-%d" % i)
		var t := WorldGen.generate_temple(world, rng)
		var L: Dictionary = t["layout"]
		if L.is_empty():
			continue
		_render(L, t["focus"]).save_png("%s/temple_%d.png" % [out, i])
		var txt: String = "\n".join(WorldGen.intro_lines(t)) + "\n\nFocus: " + t["focus"]["name"] + "\n"
		txt += "Buildings: " + ", ".join(L["rooms"].values().map(func(r): return r["name"])) + "\n"
		txt += "Areas: " + ", ".join(L["areas"].map(func(a): return a["name"])) + "\n"
		txt += "Feng shui score %.2f, risk by room: %s\n\n" % [L["feng_shui"]["score"], str(L["feng_shui"]["rooms"])]
		txt += Pantheon.describe(t["god"])
		var f := FileAccess.open("%s/temple_%d.txt" % [out, i], FileAccess.WRITE)
		f.store_string(txt)
		f.close()
		var info := {"god": t["god"]["name"], "domains": t["god"]["domains"], "plan": L["plan"], "site": L["site"],
			"wealth": snappedf(float(t["wealth"]), 0.01), "symmetric": L["symmetric"], "blocks": L["pieces"].size(), "w": L["w"], "h": L["h"], "px": PX,
			"rooms": L["rooms"].values().map(func(r): return {"name": r["name"], "x": r["rect"].position.x, "y": r["rect"].position.y, "w": r["rect"].size.x, "h": r["rect"].size.y, "look": r.get("look", {})}),
			"areas": L["areas"].map(func(a): return {"name": a["name"], "x": a["rect"].position.x, "y": a["rect"].position.y, "w": a["rect"].size.x, "h": a["rect"].size.y})}
		var jf := FileAccess.open("%s/temple_%d.json" % [out, i], FileAccess.WRITE)
		jf.store_string(JSON.stringify(info))
		jf.close()
		print("temple_%d: %s (%s), %s, plan %s" % [i, t["god"]["name"], ", ".join(t["god"]["domains"]), t["focus"]["name"], L["plan"]])
	quit()


func _render(L: Dictionary, focus: Dictionary) -> Image:
	var w: int = L["w"]
	var h: int = L["h"]
	var img := Image.create(w * PX, h * PX, false, Image.FORMAT_RGBA8)
	var pal: Dictionary = L["palette"]
	for y in h:
		for x in w:
			var i := y * TempleLayout.GRID_W + x
			var k: int = L["kind"][i]
			var rid: String = L["room_ids"][i]
			var c: Color = pal["ground"]
			match k:
				TempleLayout.WALL:
					c = pal["wall"]
				TempleLayout.WATER:
					c = Color(0.22, 0.40, 0.50)
				TempleLayout.FLOOR:
					c = L["rooms"][rid]["floor"] if L["rooms"].has(rid) else Color(0.4, 0.3, 0.2)
				TempleLayout.SOLID:
					c = Color(0.25, 0.2, 0.15)
				TempleLayout.ROCK:
					c = pal["rock"]
			if k == TempleLayout.GROUND and L["paths"].has(Vector2i(x, y)):
				c = c.darkened(0.16)
			if k == TempleLayout.GROUND and L["steps"].has(Vector2i(x, y)):
				c = c.lightened(0.25)
			if (x + y) % 2 == 0 and k == TempleLayout.GROUND:
				c = c.darkened(0.04)
			img.fill_rect(Rect2i(x * PX, y * PX, PX, PX), c)
	for t in L["objects"].keys():
		var o: String = L["objects"][t]
		var oc := Color(0.6, 0.6, 0.6)
		match o:
			"bed":
				oc = Color(0.85, 0.82, 0.70)
			"cushion":
				oc = Color(0.85, 0.52, 0.18)
			"seat":
				oc = Color(0.36, 0.22, 0.12)
			"statue":
				oc = Color(0.95, 0.80, 0.30)
			"tree":
				oc = Color(0.24, 0.45, 0.22)
			"bridge":
				oc = Color(0.60, 0.42, 0.24)
			"spirit_wall":
				oc = pal["accent"].lightened(0.2)
			"herb", "cabbage":
				oc = Color(0.35, 0.60, 0.30)
			"grave":
				oc = Color(0.75, 0.75, 0.75)
		img.fill_rect(Rect2i(t.x * PX + 1, t.y * PX + 1, PX - 2, PX - 2), oc)
	# Faint seams where one block of land meets the next (the Tetris pieces the grounds grew from).
	var owner := {}
	for pi in L.get("pieces", []).size():
		for rc in L["pieces"][pi]["rects"]:
			for yy in range(rc.position.y, rc.end.y):
				for xx in range(rc.position.x, rc.end.x):
					owner[Vector2i(xx, yy)] = pi
	for t in owner.keys():
		for off in [Vector2i(1, 0), Vector2i(0, 1)]:
			var nb: Vector2i = t + off
			if owner.has(nb) and owner[nb] != owner[t]:
				var seam := Rect2i(nb.x * PX - 1, t.y * PX, 2, PX) if off.x == 1 else Rect2i(t.x * PX, nb.y * PX - 1, PX, 2)
				var sc := img.get_pixel(seam.position.x, seam.position.y)
				img.fill_rect(seam, sc.lightened(0.18))
	for g in L["gates"]:
		for gt in g["tiles"]:
			img.fill_rect(Rect2i(gt.x * PX, gt.y * PX, PX, PX), Color(0.9, 0.2, 0.15))
	for path in L["feng_shui"]["paths"]:
		for p in path:
			img.fill_rect(Rect2i(p.x * PX + 3, p.y * PX + 3, 2, 2), Color(0.7, 0.9, 1.0))
	return img

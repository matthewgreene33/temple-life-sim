extends SceneTree
## Every blade body and every tip (scripts/items/blade_shapes.gd), drawn by the game's sword art:
##   bodies.png  100 bodies (10 silhouettes down, 10 spines across), each with a plain spear point
##   tips.png    100 tips (10 points down, 10 tip extras across), each on a plain straight body
##   mixed.png   random bodies and tips together, as the forge rolls them
##   xvfb-run godot --rendering-driver opengl3 --path . --resolution 1800x1000 -s res://tools/shape_sheet.gd -- --out=/some/dir

const BladeShapes := preload("res://scripts/items/blade_shapes.gd")
const SwordArt := preload("res://scripts/items/sword_art.gd")
const SwordSmith := preload("res://scripts/items/sword_smith.gd")


class Grid extends Control:
	var rows: Array = []      # row labels
	var cols: Array = []      # column labels
	var specs: Array = []     # row-major
	var names: Array = []
	var zoom := 1.0           # >1: show only the front of each blade, bigger
	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.93, 0.89, 0.8))
		var font := ThemeDB.fallback_font
		var left := 120.0
		var top := 40.0
		var cw: float = (size.x - left) / cols.size()
		var rh: float = (size.y - top) / rows.size()
		for c in cols.size():
			draw_string(font, Vector2(left + c * cw + 6, 24), str(cols[c]), HORIZONTAL_ALIGNMENT_LEFT, cw - 8, 14, Color(0.45, 0.12, 0.05))
		for r in rows.size():
			draw_string(font, Vector2(8, top + r * rh + rh * 0.55), str(rows[r]), HORIZONTAL_ALIGNMENT_LEFT, left - 10, 14, Color(0.45, 0.12, 0.05))
			for c in range(cols.size() - 1, -1, -1):
				var i: int = r * cols.size() + c
				if i >= specs.size():
					continue
				draw_rect(Rect2(Vector2(left + c * cw, top + r * rh), Vector2(cw, rh)), Color(0.93, 0.89, 0.8) if (r + c) % 2 == 0 else Color(0.9, 0.86, 0.76))
				var sp: Dictionary = specs[i]
				var L: float = SwordArt.blade_len(sp)
				var px: float = (cw - 30.0) / (L + 5.0) * zoom
				var gx: float = left + c * cw + 4.6 * px if zoom <= 1.0 else left + (c + 1) * cw - 12.0 - L * px
				SwordArt.draw_sword(self, sp, Vector2(gx, top + r * rh + rh * 0.5), 0.0, px, 0.0)
				if i < names.size():
					draw_string(font, Vector2(left + c * cw + 4, top + r * rh + rh - 4), str(names[i]), HORIZONTAL_ALIGNMENT_LEFT, cw - 6, 10, Color(0.25, 0.15, 0.08))


func _initialize() -> void:
	_run.call_deferred()


func _spec(body: String, tip: String, style := "jian") -> Dictionary:
	return {"style": style, "length": 1.0, "width": 1.25, "metal": "bright_steel", "guard": "bar", "guard_metal": "bronze",
		"grip": "cord", "wrap": "red_cord", "tassel": "", "body": body, "tip": tip}


func _run() -> void:
	var out := "user://shape_sheet"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	var g := Grid.new()
	g.rows = BladeShapes.SILHOUETTES.keys()
	g.cols = BladeShapes.SPINES.keys()
	for r in g.rows:
		for c in g.cols:
			g.specs.append(_spec("%s/%s" % [r, c], "spear/plain"))
	await _shoot(g, "%s/bodies.png" % out)
	g = Grid.new()
	g.rows = BladeShapes.POINTS.keys()
	g.cols = BladeShapes.TIP_EXTRAS.keys()
	for r in g.rows:
		for c in g.cols:
			g.specs.append(_spec("straight/plain", "%s/%s" % [r, c]))
	g.zoom = 2.6
	await _shoot(g, "%s/tips.png" % out)
	g = Grid.new()
	g.rows = BladeShapes.SILHOUETTES.keys()
	g.cols = BladeShapes.SPINES.keys()
	for r in g.rows:
		for c in g.cols:
			g.specs.append(_spec("%s/%s" % [r, c], "spear/plain"))
	g.zoom = 1.5
	await _shoot(g, "%s/bodies_zoom.png" % out)
	g = Grid.new()
	g.rows = ["", "", "", "", "", "", "", ""]
	g.cols = ["", "", "", ""]
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for i in 32:
		var sh := BladeShapes.roll(rng)
		var sp := SwordSmith.forge(rng, {"grade": "masterwork", "body": sh[0], "tip": sh[1], "tassel": ""})
		sp["length"] = 1.0
		g.specs.append(sp)
		g.names.append("%s body, %s" % [BladeShapes.body_name(sh[0]), BladeShapes.tip_name(sh[1])])
	await _shoot(g, "%s/mixed.png" % out)
	quit()


func _shoot(g: Control, path: String) -> void:
	g.size = Vector2(root.size)
	root.add_child(g)
	for _i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)
	g.queue_free()
	await process_frame

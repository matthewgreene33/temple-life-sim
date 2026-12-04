extends SceneTree
## Cards for generated legendary blades: the sword drawn big (bare and in its scabbard), the same
## layered sprite the game uses wearing it on the back (from behind and the front), and its story.
##   xvfb-run godot --path . --resolution 1400x620 -s res://tools/sword_shots.gd -- --out=/some/dir --seed=7 --n=6

const BladeForge := preload("res://scripts/items/blade_forge.gd")
const SwordSmith := preload("res://scripts/items/sword_smith.gd")
const SwordArt := preload("res://scripts/items/sword_art.gd")
const SwordSpirit := preload("res://scripts/items/sword_spirit.gd")
const PreviewPerson := preload("res://scripts/ui/title/preview_person.gd")


class FakeGear extends RefCounted:
	var sc = null
	var hand = null
	func scabbard_of(_d):
		return sc
	func hand_of(_d):
		return hand
	static func draw_item(ci, kind, at, angle, spec := {}):
		load("res://scripts/items/gear.gd").draw_item(ci, kind, at, angle, spec)


class FakeSim extends Node:
	var season_seed := 1
	var gear


class Portrait extends Control:
	var spec := {}
	var t := 0.0
	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.93, 0.89, 0.8))
		var px: float = minf(17.0, (size.x - 120.0) / (SwordArt.blade_len(spec) + 1.0))
		SwordArt.draw_sword(self, spec, Vector2(105, size.y * 0.3), 0.0, px, t)
		var L: float = (SwordArt.blade_len(spec) + 0.8) * px
		SwordArt.draw_sheathed(self, spec, Vector2(105, size.y * 0.75), Vector2(105 + L, size.y * 0.75), t)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out := "user://sword_shots"
	var seed := 7
	var n := 6
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--seed="):
			seed = int(a.substr(7))
		elif a.begins_with("--n="):
			n = int(a.substr(4))
	DirAccess.make_dir_recursive_absolute(out)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var text := ""
	var made := 0
	var tries := 0
	while made < n and tries < 60:
		tries += 1
		var d: Dictionary = BladeForge.combat_dict(rng, 1)
		var b = d["data"]
		if made < n - 1 and b.spirit.is_empty() and rng.randf() < 0.7:
			continue   # show mostly blades with someone in them, and one or two without
		made += 1
		var name := "sword_%d" % made
		var info := _card(d, b)
		text += "## %s\n%s\n\n" % [b.blade_name, info]
		await _shot(d, b, info, "%s/%s.png" % [out, name])
	await _gallery(rng, "%s/gallery.png" % out)
	var f := FileAccess.open("%s/swords.md" % out, FileAccess.WRITE)
	f.store_string(text)
	quit()


class Gallery extends Control:
	var specs: Array = []
	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.93, 0.89, 0.8))
		var font := ThemeDB.fallback_font
		for i in specs.size():
			var c := i % 3
			var r := i / 3
			var o := Vector2(110 + c * 460, 42 + r * 98)
			var sp: Dictionary = specs[i]
			var px: float = minf(16.0, 300.0 / (SwordArt.blade_len(sp) + 1.0))
			SwordArt.draw_sword(self, sp, o + Vector2(0, 18), 0.0, px, 0.0)
			draw_string(font, o + Vector2(-50, -14), str(sp["name"]), HORIZONTAL_ALIGNMENT_LEFT, 440, 14, Color(0.25, 0.15, 0.08))


func _gallery(rng: RandomNumberGenerator, path: String) -> void:
	var g := Gallery.new()
	g.size = Vector2(1400, 620)
	for i in 18:
		g.specs.append(SwordSmith.forge(rng, {"grade": ["fine", "masterwork", "plain"][i % 3]}))
	root.add_child(g)
	for _i in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)
	g.queue_free()
	await process_frame


func _card(d: Dictionary, b) -> String:
	var s := "Looks: %s.\n" % str(d["look"]["desc"])
	s += "What it is: %s\n" % b.describe()
	if not b.spirit.is_empty():
		s += "Spirit: %s\n" % SwordSpirit.spirit_text(b)
	else:
		s += "Spirit: nobody lives in it.\n"
	s += "%s\n" % b.legend_told
	s += "What really happened: %s" % b.legend_true
	return s


func _shot(d: Dictionary, b, info: String, path: String) -> void:
	var ui := Control.new()
	ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(ui)
	var bg := ColorRect.new()
	bg.color = Color(0.08, 0.05, 0.04)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.add_child(bg)
	var stage := ColorRect.new()
	stage.color = Color(0.80, 0.74, 0.62)
	stage.position = Vector2(20, 20)
	stage.size = Vector2(380, 300)
	ui.add_child(stage)
	var p := Portrait.new()
	p.spec = d["look"]
	p.position = Vector2(420, 20)
	p.size = Vector2(440, 300)
	p.clip_contents = true
	ui.add_child(p)
	var title := Label.new()
	title.text = b.blade_name
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", Color(1, 0.82, 0.3))
	title.position = Vector2(880, 20)
	title.size = Vector2(500, 80)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ui.add_child(title)
	var body := Label.new()
	body.text = info
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_theme_font_size_override("font_size", 14)
	body.position = Vector2(20, 335)
	body.size = Vector2(1360, 270)
	ui.add_child(body)
	var side := Label.new()
	side.text = "In game, from behind and from the front"
	side.position = Vector2(30, 24)
	side.add_theme_color_override("font_color", Color(0.25, 0.15, 0.08))
	ui.add_child(side)
	var side2 := Label.new()
	side2.text = "Portrait (bare, and in its scabbard)"
	side2.position = Vector2(430, 24)
	side2.add_theme_color_override("font_color", Color(0.25, 0.15, 0.08))
	ui.add_child(side2)
	var sim := FakeSim.new()
	sim.season_seed = 3
	var g := FakeGear.new()
	g.sc = {"item": {"kind": "scabbard"}, "sword": {"kind": "sword", "spec": d["look"]}}
	sim.gear = g
	ui.add_child(sim)
	for i in 2:
		var pp := PreviewPerson.new()
		pp.sim = sim
		pp.id = 5 + i * 7
		pp.rank_level = 2
		pp.blade = d
		pp.scale = Vector2(5, 5)
		pp.position = Vector2(110 + i * 180, 255)
		ui.add_child(pp)
		pp.build()
		pp.face("up" if i == 0 else "down")
	for _i in 10:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)
	print("saved ", path)
	# The same blade drawn in a fight: the wielder squares up to an opponent.
	for c in ui.get_children():
		if c is PreviewPerson:
			c.queue_free()
	side.text = "Blade drawn, in a fight"
	var sim2 := FakeSim.new()
	sim2.season_seed = 3
	var g2 := FakeGear.new()
	g2.sc = {"item": {"kind": "scabbard"}, "sword": null}
	g2.hand = {"kind": "sword", "spec": d["look"]}
	sim2.gear = g2
	ui.add_child(sim2)
	var sim3 := FakeSim.new()
	sim3.season_seed = 9
	sim3.gear = FakeGear.new()
	ui.add_child(sim3)
	var me := PreviewPerson.new()
	me.sim = sim2
	me.id = 5
	me.rank_level = 2
	me.fight = {}
	me.scale = Vector2(5, 5)
	me.position = Vector2(120, 270)
	ui.add_child(me)
	me.build()
	me.face("right")
	var foe := PreviewPerson.new()
	foe.sim = sim3
	foe.id = 31
	foe.fight = {}
	foe.scale = Vector2(5, 5)
	foe.position = Vector2(300, 270)
	ui.add_child(foe)
	foe.build()
	foe.face("left")
	for _i in 10:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path.replace(".png", "_fight.png"))
	# Mid-swing: the slash, with the same sword.
	side.text = "Mid-swing (slash)"
	if me.art != null:
		me.art.attack = "slash"
		me.art.attack_t = 2.2 / 12.0
		me.art.attack_facing = "right"
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path.replace(".png", "_swing.png"))
	ui.queue_free()
	await process_frame

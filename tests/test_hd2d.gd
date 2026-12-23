# Tests for the HD-2D rendering pipeline's data side (scripts/render/). Nothing here is
# added to the scene tree: Godot 4.3's headless dummy renderer logs errors for any mesh in
# the tree, so the 3D demo itself is checked by eye (scenes/hd2d_demo.tscn).
extends "res://tests/lib/test_case.gd"

const PaletteBank = preload("res://scripts/render/palette_bank.gd")
const SpriteSheet = preload("res://scripts/render/sprite_sheet.gd")
const NormalMapGen = preload("res://scripts/render/normal_map_gen.gd")
const PlaceholderParts = preload("res://scripts/render/placeholder_parts.gd")
const LayeredSprite3D = preload("res://scripts/render/layered_sprite_3d.gd")
const DayNightCycle = preload("res://scripts/render/day_night_cycle.gd")
const DiscipleLook = preload("res://scripts/render/disciple_look.gd")
const TempleFoci = preload("res://scripts/render/temple_foci.gd")
const WorldGen = preload("res://scripts/worldgen/world_gen.gd")
const FocusDesign = preload("res://scripts/worldgen/focus_design.gd")
const TempleLore = preload("res://scripts/worldgen/temple_lore.gd")


func test_palette_bank_defaults_and_glow() -> void:
	var bank = PaletteBank.defaults()
	assert_true(bank.has("skin/warm/dark"), "skin row")
	assert_true(bank.has("cloth/outer_grey"), "rank cloth row")
	assert_true(bank.has("fx/fire"), "fire row")
	assert_eq(bank.texture().get_width(), 16, "16 slots")
	assert_eq(bank.texture().get_height(), bank.count(), "one row per palette")
	# Ordinary colours are opaque (no glow); the fire palette glows.
	assert_eq(bank.colour("cloth/outer_grey", 4).a, 1.0, "cloth does not glow")
	assert_true(bank.colour("fx/fire", 3).a < 0.5, "fire glows")
	# The LUT decodes slot k from grey k*16+8.
	var lut: PackedColorArray = bank.lut("skin/warm/dark")
	for k in 16:
		assert_eq(lut[k * 16 + 8], bank.colour("skin/warm/dark", k), "slot %d" % k)


func test_every_sacred_focus_has_a_diorama_model() -> void:
	var foci = TempleFoci.new()
	for kind in WorldGen.FOCUS_KINDS:
		assert_true(foci.has_method("_build_%s" % kind), "model for %s" % kind)
	foci.free()


func test_centrepieces_differ_between_temples() -> void:
	for kind in WorldGen.FOCUS_KINDS:
		var seen := {}
		for seed_value in 12:
			var own := FocusDesign.shape_for(kind, seed_value, 1)
			assert_eq(own["shape"], FocusDesign.shape_for(kind, seed_value, 1)["shape"], "stable")
			assert_eq(own["words"].size(), FocusDesign.SHAPES[kind].size(), "every trait is described")
			seen[str(own["shape"])] = true
		assert_between(seen.size(), 8, 12, "%s: temples get their own shapes" % kind)
	assert_false(FocusDesign.shape_for("pearl", 1, 0)["shape"].has("dragon"), "no dragon in the pond story")


func test_focus_parts_are_generated_and_stable() -> void:
	for kind in WorldGen.FOCUS_KINDS:
		var seen := {}
		for seed_value in 20:
			var kit := FocusDesign.FocusKit.make(kind, seed_value)
			assert_eq(kit, FocusDesign.FocusKit.make(kind, seed_value), "stable")
			assert_eq(kit["backdrop"] == 0 or not kind in FocusDesign.FocusKit.BACKED, true, "%s brings its own backing" % kind)
			seen[str(kit)] = true
		assert_eq(seen.size(), 20, "%s: no two temples assemble the same" % kind)


func test_focus_design_is_stable_and_follows_the_temple() -> void:
	var world = WorldGen.get_world(7)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var seen := {}
	for i in 6:
		var t := WorldGen.generate_temple(world, rng)
		var a := FocusDesign.make(t, t["focus"])
		var b := FocusDesign.make(t, t["focus"])
		assert_eq(a["seed"], b["seed"], "same temple, same Focus")
		assert_eq(a["marks"], b["marks"], "same temple, same marks")
		assert_between(a["variant"], 0, 2, "one of the origin stories")
		assert_eq(a["number"], t["god"]["sacred"]["number"], "sacred number")
		assert_true(a["founder"] != "", "the founder is found in the history")
		assert_eq(a["disasters"].size(), 1, "the disaster is found in the history")
		var page := TempleLore.focus_page(t, t["focus"], a["marks"])
		assert_true(String(page["body"]).contains("What you can see"), "the page explains it")
		seen[a["seed"]] = true
	assert_eq(seen.size(), 6, "six temples, six Foci")


func test_layout_from_art_sheet_json() -> void:
	var path := "user://hd2d_test_sheet.json"
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify({"cell": [32, 48], "pivot": [16, 46], "cols": 6, "rows": [
		{"anim": "idle", "facing": "down", "frames": 4}, {"anim": "idle", "facing": "left", "frames": 4},
		{"anim": "walk", "facing": "down", "frames": 6}, {"anim": "walk", "facing": "left", "frames": 6}]}))
	f.close()
	var layout := SpriteSheet.layout_from_json(path)
	assert_eq(layout["cell"], Vector2i(32, 48), "cell")
	assert_eq(layout["anims"]["walk"]["rows"]["left"], 3, "walk left row")
	assert_eq(layout["anims"]["walk"]["frames"], 6, "walk frames")
	# "right" is missing, so it mirrors "left".
	var part := {"layout": layout, "size": Vector2i(192, 192)}
	var c := SpriteSheet.cell_for(part, "walk", "right", 7)
	assert_true(c["flip"], "right mirrors left")
	assert_between(c["rect"].position.x, 0.166, 0.167, "frame wraps (7 % 6 = 1)")


func test_normal_map_faces_outward() -> void:
	var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	img.fill_rect(Rect2i(2, 2, 12, 12), Color8(88, 88, 88, 255))
	var n := NormalMapGen.generate(img)
	assert_true(n.get_pixel(2, 8).r < 0.45, "left edge leans left")
	assert_true(n.get_pixel(13, 8).r > 0.55, "right edge leans right")
	assert_true(n.get_pixel(8, 2).g > 0.55, "top edge leans up (OpenGL +Y)")
	assert_true(n.get_pixel(8, 8).b > 0.9, "centre faces the viewer")
	assert_eq(n.get_pixel(0, 0).a, 0.0, "empty stays empty")


func test_placeholder_parts_use_slot_encoding() -> void:
	var p := PlaceholderParts.part("body")
	assert_eq(p["size"], Vector2i(192, 384), "6x8 cells of 32x48")
	var img: Image = p["index"].get_image()
	var seen := {}
	for y in 48:
		for x in 32:
			var c := img.get_pixel(x, y)
			if c.a > 0.5:
				seen[int(round(c.r * 255.0)) % 16] = true
	assert_eq(seen.keys(), [8], "every grey value is k*16+8")


func test_layered_sprite_bakes_to_one_layer() -> void:
	var s = DiscipleLook.make_sprite(DiscipleLook.random_look(42, "inner"))
	assert_gte(s.layers.size(), 6, "layers")
	s.play("walk")
	s.facing = "left"
	s.bake()
	assert_true(s.baked, "baked")
	var visible := 0
	for c in s.get_children():
		if c is MeshInstance3D and c.visible and c.mesh is QuadMesh and (c.mesh as QuadMesh).orientation == PlaneMesh.FACE_Z:
			visible += 1
	assert_eq(visible, 1, "one visible quad after baking")
	s.unbake()
	assert_false(s.baked, "unbaked")
	s.free()


func test_same_seed_same_look() -> void:
	assert_eq(DiscipleLook.random_look(7), DiscipleLook.random_look(7), "deterministic")
	assert_eq(DiscipleLook.random_look(7, "core")["hair"], "shaved", "core disciples are ordained")


func test_day_night_cycle() -> void:
	var c = DayNightCycle.new()
	c.set_time(720.0)
	var noon: Dictionary = c.sample()
	c.set_time(0.0)
	var midnight: Dictionary = c.sample()
	assert_true(noon["e"] > midnight["e"] * 3.0, "noon is brighter than midnight")
	assert_true(c.is_night, "midnight is night")
	c.set_time(720.0)
	assert_false(c.is_night, "noon is day")
	c.set_time(1439.9)
	var late: Dictionary = c.sample()
	assert_between(late["e"], midnight["e"] - 0.05, midnight["e"] + 0.05, "wraps smoothly at midnight")
	c.free()

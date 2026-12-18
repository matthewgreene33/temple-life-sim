## Great Beast sprites built from layers (render/beast_look.gd, the Forgotten Beast method in
## docs/reference/df-procedural-beasts-talk.md): base body, part layers, one material palette,
## organics and stackable decorations.
extends "res://tests/lib/test_case.gd"

const H := preload("res://tests/lib/sim_harness.gd")
const Beast := preload("res://scripts/beast.gd")
const BeastLook := preload("res://scripts/render/beast_look.gd")
const DiscipleLook := preload("res://scripts/render/disciple_look.gd")
const SpriteSheet := preload("res://scripts/render/sprite_sheet.gd")


func _make(sim, seed_in: int, first := false):
	var b = Beast.new()
	b.sim = sim
	b.map = sim.map
	b.rng = sim.rng
	b.generate_from(seed_in, first)
	return b


func _serpents(sim, n: int, seed0: int) -> Array:
	var out: Array = []
	var i := 0
	while out.size() < n and i < 2000:
		var b = _make(sim, seed0 + i)
		if b.base_id == "serpent":
			out.append(b)
		else:
			b.free()
		i += 1
	return out


func test_serpent_has_art_and_dragon_is_separate() -> void:
	assert_true(BeastLook.has_art("serpent"), "the serpent's layered sheet exists")
	assert_false(BeastLook.has_art("dragon"), "the dragon gets its own body later, not the serpent's")


func test_every_serpent_builds_from_known_layers_and_palettes() -> void:
	var sim := H.start(tree, 81)
	if sim == null:
		fail("sim did not start")
		return
	var bank: RefCounted = DiscipleLook.palettes()
	var mats := {}
	var decor := {}
	var shapes := {}
	var heads := {}
	for b in _serpents(sim, 60, 5000):
		var look := BeastLook.look_of(b)
		mats[look["material"]] = true
		heads[look["head"]] = true
		for d in look["decor"]:
			decor[d] = true
			shapes[look["patterns"][d][0]] = true
		var layers := BeastLook.layers_of(look)
		assert_true(layers.size() >= 2, "a body and at least its eyes or mouth")
		assert_eq(layers[0][0], "body", "the body is drawn first")
		for lp in layers:
			assert_true(bank.has(lp[1]), "palette %s exists" % lp[1])
			assert_false(BeastLook.part("serpent", lp[0]).is_empty(), "layer %s has art" % lp[0])
		assert_eq(BeastLook.look_of(b), look, "same beast, same look")
		b.free()
	assert_gte(mats.size(), 6, "materials vary: %s" % [mats.keys()])
	assert_eq(decor.size(), 3, "belly, stripes and spots all appear")
	assert_gte(heads.size(), 3, "head shapes vary: %s" % [heads.keys()])
	assert_gte(shapes.size(), 8, "pattern shapes vary: %s" % [shapes.keys()])
	H.stop(sim)


func test_one_material_wins_and_every_word_shows() -> void:
	var sim := H.start(tree, 82)
	if sim == null:
		fail("sim did not start")
		return
	for b in _serpents(sim, 80, 7000):
		var look := BeastLook.look_of(b)
		if b.has_aspect("golden"):
			assert_eq(look["material"], "golden", "a Golden beast is gold, whatever else it is")
		if b.has_aspect("ghost"):
			assert_true(look["translucent"], "a Ghost beast is see-through")
		if b.has_aspect("jade"):
			assert_false(look["mouth"], "carved jade has no living mouth")
		if b.has_aspect("burning") or b.element_id == "fire":
			assert_true(look["flames"], "a Burning or Fire beast has flames, whatever its hide")
		# every other material word shows: as an overlay, filling the cracks, or as a pattern
		var shown := {look["filler"]: true}
		for kind in look["patterns"]:
			shown[look["patterns"][kind][1]] = true
		for om in look["overlays"]:
			shown[om[1]] = true
		for m in look["marks"]:
			if m != "ghost":
				assert_has(shown, m, "%s shows on %s" % [m, b.beast_name])
		var layer_names: Array = BeastLook.layers_of(look).map(func(lp): return lp[0])
		if look["surface"] != "":
			assert_has(layer_names, "surf_" + look["surface"], "%s's hide has its surface" % b.beast_name)
		if look["flames"]:
			assert_has(layer_names, "flames", "the flames layer is drawn")
		b.free()
	H.stop(sim)


func test_stone_frost_mixes_by_the_one_rule() -> void:
	var look := {
		"body": "serpent", "material": "stone", "marks": ["frost"], "surface": "stone", "filler": "frost",
		"overlays": [["ovl_rocks", "stone"], ["ovl_frost", "frost"], ["ovl_icicles", "frost"]],
		"head": "viper", "patterns": {}, "parts": [], "eyes": "eyes_2", "mouth": true, "flames": false,
		"translucent": false, "scale": 1.0, "missing": [],
	}
	var got := {}
	for lp in BeastLook.layers_of(look):
		got[lp[0]] = lp[1]
	assert_eq(got.get("surf_stone", ""), "beast/stone/body", "rock slabs in stone")
	assert_eq(got.get("surf_stone__viper", ""), "beast/stone/body", "the head is rock too")
	assert_eq(got.get("cracks_stone", ""), "beast/frost/fill", "ice fills the cracks")
	assert_eq(got.get("cracks_stone__viper", ""), "beast/frost/fill", "and the head's cracks")
	assert_eq(got.get("ovl_frost", ""), "beast/frost/body", "a crust of frost on top")
	assert_eq(got.get("ovl_frost__viper", ""), "beast/frost/body", "frost on the head too")
	assert_has(got, "ovl_icicles", "icicles hang off it")
	assert_has(got, "ovl_rocks", "rocks fused to it")
	var names: Array = got.keys()
	assert_true(names.find("surf_stone") < names.find("cracks_stone"), "cracks draw over the slabs")
	for L in got:
		assert_false(BeastLook.part("serpent", L).is_empty(), "layer %s has art" % L)


func test_eye_styles_and_a_hide_of_eyes() -> void:
	var bank: RefCounted = DiscipleLook.palettes()
	var look := {
		"body": "serpent", "material": "thousand_eye", "marks": [], "surface": "", "filler": "thousand_eye",
		"overlays": [["ovl_eyes", "thousand_eye"]], "head": "cobra", "patterns": {}, "parts": [],
		"eyes": "eyes_2", "eye_style": "fire", "mouth": true, "flames": false,
		"translucent": false, "scale": 1.0, "missing": [],
	}
	var got := {}
	for lp in BeastLook.layers_of(look):
		got[lp[0]] = lp[1]
	assert_eq(got.get("eyes_2__cobra", ""), "beast/thousand_eye/eyes_fire", "the head's eyes use its eye style")
	assert_eq(got.get("ovl_eyes", ""), "beast/thousand_eye/eyes_fire", "the hide of eyes uses it too")
	assert_has(got, "ovl_eyes__cobra", "eyes on the head as well")
	for st in BeastLook.NATURAL_EYES + BeastLook.ELEMENT_EYES:
		assert_true(bank.has("beast/stone/eyes_" + st), "stone has %s eyes" % st)
		assert_has(BeastLook.EYE_STYLE_WORDS, st, "%s eyes have words" % st)
	var sim := H.start(tree, 91)
	var seen := {}
	for b in _serpents(sim, 60, 7000):
		var lk := BeastLook.look_of(b)
		seen[lk["eye_style"]] = true
		assert_eq(lk["eye_style"], BeastLook.look_of(b)["eye_style"], "a beast keeps its eye style")
		if b.aspect_ids.has("thousand_eye"):
			var all_ovl: Array = lk["overlays"].map(func(om): return om[0])
			assert_true(all_ovl.has("ovl_eyes") or all_ovl.has("ovl_eyes_few"), "a Thousand-Eye beast shows eyes on its body")
		if lk["eyes"] != "":
			assert_true(b.traits_text().contains("Eyes: "), "the examine panel names its eyes")
		b.free()
	assert_true(seen.size() >= 6, "many eye styles turn up (%d)" % seen.size())
	H.stop(sim)


func test_broken_parts_drop_their_layers() -> void:
	var sim := H.start(tree, 83)
	if sim == null:
		fail("sim did not start")
		return
	var horned = null
	for b in _serpents(sim, 200, 9000):
		if horned == null and b.total("horn") > 0 and not b.has_aspect("ghost"):
			horned = b
		else:
			b.free()
	assert_not_null(horned, "a horned serpent was generated")
	if horned == null:
		H.stop(sim)
		return
	var before := BeastLook.look_of(horned)
	assert_true(before["parts"].any(func(q): return str(q).begins_with("horn")), "its horns are drawn")
	var cutter = sim.cast[0]
	var guard := 0
	while horned.intact("horn") > 0 and guard < 200:
		guard += 1
		horned.take_move_hit({"dmg": "cut", "aim": "horn", "effect": "sever", "signature": true}, 0.3, cutter)
	var after := BeastLook.look_of(horned)
	assert_false(after["parts"].any(func(q): return str(q).begins_with("horn")), "severed horns are gone from the sprite")
	for p in horned.parts:
		if p["kind"] == "eye":
			p["broken"] = true
	assert_eq(BeastLook.look_of(horned)["eyes"], "", "a blinded beast shows no eyes")
	horned.free()
	H.stop(sim)


func test_sprites_build_in_2d_and_3d() -> void:
	var sim := H.start(tree, 84)
	if sim == null:
		fail("sim did not start")
		return
	var b = _serpents(sim, 1, 4000)[0]
	var look := BeastLook.look_of(b)
	var s3 = BeastLook.make_sprite(look)
	assert_eq(s3.layers.size(), BeastLook.layers_of(look).size(), "every layer is on the 3D sprite")
	s3.free()
	sim.add_child(b)
	b._process(0.1)
	assert_not_null(b._art, "the flat map uses the layered sprite for a serpent")
	if b._art != null:
		assert_eq(b._art.layers.size(), BeastLook.layers_of(look).size(), "every layer is on the 2D sprite")
	b.queue_free()
	H.stop(sim)


func test_every_serpent_shares_the_animations() -> void:
	var sheet: Dictionary = BeastLook.sheet("serpent")
	var anims := {}
	for r in sheet["rows"]:
		anims[r["anim"]] = int(r["frames"])
	for a in ["idle", "move", "bite", "crush"]:
		assert_has(anims, a, "the serpent sheet has a %s animation" % a)
	var sim := H.start(tree, 85)
	if sim == null:
		fail("sim did not start")
		return
	var b = _serpents(sim, 1, 4100)[0]
	b.position = sim.map.tile_center(b.tile)
	assert_eq(b.anim_frame(), ["idle", -1], "a resting serpent idles")
	b.play_attack(null, {"needs": "head"})
	assert_eq(b.anim_frame()[0], "bite", "fangs bite")
	assert_eq(b.anim_frame()[1], 0, "a strike starts drawn back")
	b.attack_left = b.ATTACK_TIME * 0.45
	assert_eq(b.anim_frame()[1], 3, "the lunge frame lands at full reach")
	b.play_attack(null, {"needs": "body"})
	assert_eq(b.anim_frame()[0], "crush", "crushing coils throws the body")
	b.attack_left = 0.0
	b.position += Vector2(10, 0)
	assert_eq(b.anim_frame()[0], "move", "a serpent between tiles slithers")
	assert_eq(Beast.dir4(Vector2(0, 5)), "down", "moving toward the viewer faces down")
	assert_eq(Beast.dir4(Vector2(0, -5)), "up", "moving away faces up")
	assert_eq(Beast.dir4(Vector2(-5, 1)), "left", "and left")
	for f in ["down", "up", "left", "right"]:
		for a in ["idle", "move", "bite", "crush"]:
			assert_false(SpriteSheet.cell_for(BeastLook.part("serpent", "body"), a, f, 0).is_empty(), "%s %s exists" % [a, f])
	b.free()
	H.stop(sim)

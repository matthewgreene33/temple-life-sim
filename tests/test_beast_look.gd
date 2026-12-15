## Great Beast sprites built from layers (render/beast_look.gd, the Forgotten Beast method in
## docs/reference/df-procedural-beasts-talk.md): base body, part layers, one material palette,
## organics and stackable decorations.
extends "res://tests/lib/test_case.gd"

const H := preload("res://tests/lib/sim_harness.gd")
const Beast := preload("res://scripts/beast.gd")
const BeastLook := preload("res://scripts/render/beast_look.gd")
const DiscipleLook := preload("res://scripts/render/disciple_look.gd")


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
	for b in _serpents(sim, 60, 5000):
		var look := BeastLook.look_of(b)
		mats[look["material"]] = true
		for d in look["decor"]:
			decor[d] = true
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
	H.stop(sim)


func test_one_material_wins() -> void:
	var sim := H.start(tree, 82)
	if sim == null:
		fail("sim did not start")
		return
	for b in _serpents(sim, 80, 7000):
		var look := BeastLook.look_of(b)
		if b.has_aspect("golden"):
			assert_eq(look["material"], "golden", "a Golden beast is gold, whatever else it is")
		if b.has_aspect("ghost") and not b.has_aspect("golden") and not b.has_aspect("jade"):
			assert_eq(look["material"], "ghost", "a Ghost beast is ghostly")
			assert_true(look["translucent"], "and see-through")
		if b.has_aspect("jade"):
			assert_false(look["mouth"], "carved jade has no living mouth")
		b.free()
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
	assert_true(before["parts"].has("horn") or before["parts"].has("horns"), "its horns are drawn")
	var cutter = sim.cast[0]
	var guard := 0
	while horned.intact("horn") > 0 and guard < 200:
		guard += 1
		horned.take_move_hit({"dmg": "cut", "aim": "horn", "effect": "sever", "signature": true}, 0.3, cutter)
	var after := BeastLook.look_of(horned)
	assert_false(after["parts"].has("horn") or after["parts"].has("horns"), "severed horns are gone from the sprite")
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

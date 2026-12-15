## The Great Cat's layered sprite (assets/tools/cat/beast_cat.py): built the Mantis way (one
## skeleton, planted paws, wind-up and follow-through on every attack) and rolled the serpent
## way (heads, patterns, materials, horns, spines, wings), plus a tail style of its own.
extends "res://tests/lib/test_case.gd"

const H := preload("res://tests/lib/sim_harness.gd")
const Beast := preload("res://scripts/beast.gd")
const Data := preload("res://scripts/beast_data.gd")
const BeastLook := preload("res://scripts/render/beast_look.gd")
const DiscipleLook := preload("res://scripts/render/disciple_look.gd")
const SpriteSheet := preload("res://scripts/render/sprite_sheet.gd")


func _cats(sim, n: int, seed0: int) -> Array:
	var out: Array = []
	var i := 0
	while out.size() < n and i < 4000:
		var b = Beast.new()
		b.sim = sim
		b.map = sim.map
		b.rng = sim.rng
		b.generate_from(seed0 + i, false)
		if b.base_id == "cat":
			out.append(b)
		else:
			b.free()
		i += 1
	return out


func test_every_cat_builds_from_known_layers_and_palettes() -> void:
	assert_true(BeastLook.has_art("cat"), "the cat's layered sheet exists")
	var sim := H.start(tree, 91)
	if sim == null:
		fail("sim did not start")
		return
	var bank: RefCounted = DiscipleLook.palettes()
	var heads := {}
	var tails := {}
	var mats := {}
	var shapes := {}
	for b in _cats(sim, 24, 9000):
		var look := BeastLook.look_of(b)
		heads[look["head"]] = true
		if b.look.get("fox_tails", false):
			assert_eq(look["tail"], "tail_fox", "a Seven-Tailed cat fans seven tails")
		else:
			tails[look["tail"]] = true
		mats[look["material"]] = true
		for d in look["decor"]:
			shapes[look["patterns"][d][0]] = true
		var layers := BeastLook.layers_of(look)
		assert_eq(layers[0][0], "body", "the body is drawn first")
		assert_true(layers.any(func(lp): return lp[0] == "head_" + look["head"]), "its head is drawn")
		assert_true(layers.any(func(lp): return lp[0] == look["tail"]), "its tail is drawn")
		for lp in layers:
			assert_true(bank.has(lp[1]), "palette %s exists" % lp[1])
			assert_false(BeastLook.part("cat", lp[0]).is_empty(), "layer %s has art" % lp[0])
		assert_eq(BeastLook.look_of(b), look, "same cat, same look")
		assert_false(b.traits_text().is_empty())
		b.free()
	assert_gte(heads.size(), 3, "head shapes vary: %s" % [heads.keys()])
	assert_eq(tails.size(), 3, "long, plumed and curled tails all appear: %s" % [tails.keys()])
	assert_false(tails.has("tail_fox"), "the fan of seven is only for a Seven-Tailed cat")
	assert_gte(mats.size(), 4, "materials vary: %s" % [mats.keys()])
	assert_gte(shapes.size(), 6, "pattern shapes vary: %s" % [shapes.keys()])
	H.stop(sim)


func test_tail_mane_and_seven_tails() -> void:
	var sim := H.start(tree, 92)
	if sim == null:
		fail("sim did not start")
		return
	var b = _cats(sim, 1, 9300)[0]
	b.look["belly"] = true
	var look := BeastLook.look_of(b)
	var tail: String = look["tail"]
	var names := BeastLook.layers_of(look).map(func(lp): return lp[0])
	assert_true(names.has(look["patterns"]["belly"][0] + "__" + tail), "the tail carries the hide's pattern")
	# A broken tail takes its layers, patterns and all, with it.
	for p in b.parts:
		if p.kind == "tail":
			p.broken = true
	look = BeastLook.look_of(b)
	assert_eq(look["tail"], "")
	assert_false(BeastLook.layers_of(look).any(func(lp): return str(lp[0]).contains("tail_")), "no tail left")
	for p in b.parts:
		if p.kind == "tail":
			p.broken = false
	b.look["fox_tails"] = true
	assert_eq(BeastLook.look_of(b)["tail"], "tail_fox", "a Seven-Tailed cat fans seven tails")
	b._add_part("mane")
	look = BeastLook.look_of(b)
	assert_has(look["parts"], "mane")
	assert_true(BeastLook.layers_of(look).any(func(lp): return lp[0] == "mane"), "the mane is its own layer")
	b.free()
	H.stop(sim)


func test_cat_attacks_have_their_own_rows() -> void:
	var b = Beast.new()
	b.base_id = "cat"
	for k in Data.BASES.cat.parts:
		b._add_part(k)
	var body := BeastLook.part("cat", "body")
	var seen := {}
	for anim in ["idle", "move", "pounce", "claws", "bite"]:
		for facing in SpriteSheet.FACINGS:
			for f in 6:
				var cell := SpriteSheet.cell_for(body, anim, facing, f)
				assert_false(cell.flip)
				seen[cell.rect] = true
	assert_eq(seen.size(), 120, "every pose has its own sheet cell")
	for move in Data.BASES.cat.moves:
		b.play_attack(null, move)
		for i in 6:
			b.attack_left = b.ATTACK_TIME * (1.0 - [0.0, 0.2, 0.4, 0.55, 0.7, 0.9][i])
			assert_eq(b.anim_frame(), [move.anim, i])
	b.free()

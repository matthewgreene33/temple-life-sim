## Great Beasts (great-beasts.md): generation, part-by-part combat, omens, endings, martial styles.
extends "res://tests/lib/test_case.gd"

const H := preload("res://tests/lib/sim_harness.gd")
const Beast := preload("res://scripts/beast.gd")
const D := preload("res://scripts/beast_data.gd")
const MA := preload("res://scripts/martial_arts.gd")


func _make(sim, seed_in: int, first := false):
	var b = Beast.new()
	b.sim = sim
	b.map = sim.map
	b.rng = sim.rng
	b.generate_from(seed_in, first)
	return b


func test_generation_is_varied_and_valid() -> void:
	var sim := H.start(tree, 77)
	if sim == null:
		fail("sim did not start")
		return
	var bases := {}
	var names := {}
	for i in 200:
		var b = _make(sim, 1000 + i)
		bases[b.base_id] = true
		names[b.beast_name] = true
		assert_true(D.BASES.has(b.base_id), "known base")
		assert_true(D.ELEMENTS.has(b.element_id), "known element")
		assert_between(b.aspect_ids.size(), 1, 3, "1-3 aspects")
		assert_ne(b.beast_name, "", "has a name")
		assert_ne(b.title, "", "has a legend title")
		assert_true(b.weaknesses.size() >= 1, "at least one weakness")
		for w in b.weaknesses:
			assert_true(D.WEAKNESSES.has(w), "weakness %s exists" % w)
		assert_true(b.intact("head") >= 1 and b.intact("body") == 1, "has a head and a body")
		assert_false(b.pick_move(sim.rng).is_empty(), "has a move")
		assert_eq(b.health(), 1.0, "starts unhurt")
		b.free()
	assert_gte(bases.size(), 8, "most of the ten base bodies appear")
	assert_gte(names.size(), 150, "names are varied")
	H.stop(sim)


func test_same_seed_same_beast() -> void:
	var sim := H.start(tree, 78)
	if sim == null:
		fail("sim did not start")
		return
	var a = _make(sim, 555)
	var b = _make(sim, 555)
	assert_eq(a.beast_name, b.beast_name, "same name")
	assert_eq(a.parts.size(), b.parts.size(), "same parts")
	assert_eq(str(a.weaknesses), str(b.weaknesses), "same weaknesses")
	a.free()
	b.free()
	var first = _make(sim, 9, true)
	assert_eq(first.base_id, "serpent", "the first beast of a Season is a serpent")
	first.free()
	H.stop(sim)


func test_sever_horn_removes_charge() -> void:
	var sim := H.start(tree, 79)
	if sim == null:
		fail("sim did not start")
		return
	# Find an ox (charge needs a horn).
	var ox = null
	for i in 400:
		var b = _make(sim, 3000 + i)
		if b.base_id == "ox" and not b.has_aspect("ghost"):
			ox = b
			break
		b.free()
	assert_not_null(ox, "an ox was generated")
	if ox == null:
		H.stop(sim)
		return
	var cutter = sim.cast[0]
	var guard := 0
	while ox.intact("horn") > 0 and guard < 200:
		guard += 1
		ox.take_move_hit({"dmg": "cut", "aim": "horn", "effect": "sever", "signature": true}, 0.3, cutter)
	assert_eq(ox.intact("horn"), 0, "horns severed")
	assert_true(ox.severed.size() >= 2, "severed parts recorded for trophies")
	for i in 50:
		assert_ne(ox.pick_move(sim.rng)["name"], "charge", "no charge without horns")
	assert_true(ox.loss_text({"kind": "horn"}).contains("charge"), "the log says it lost the charge")
	ox.free()
	H.stop(sim)


func test_broken_wings_ground_a_bird() -> void:
	var sim := H.start(tree, 80)
	if sim == null:
		fail("sim did not start")
		return
	var bird = null
	for i in 400:
		var b = _make(sim, 5000 + i)
		if b.base_id == "bird":
			bird = b
			break
		b.free()
	assert_not_null(bird, "a bird was generated")
	if bird == null:
		H.stop(sim)
		return
	assert_true(bird.can_fly(), "birds fly")
	for p in bird.parts:
		if p["kind"] == "wing":
			p["hp"] = 0.01
	for i in 100:
		bird.take_move_hit({"dmg": "bruise", "aim": "wing", "signature": true}, 0.2, null)
		if bird.intact("wing") == 0:
			break
	assert_eq(bird.intact("wing"), 0, "wings broken")
	assert_false(bird.can_fly(), "grounded")
	bird.free()
	H.stop(sim)


func test_five_phases() -> void:
	assert_eq(MA.phase_mult("water", "fire"), 1.5, "water quenches fire")
	assert_eq(MA.phase_mult("fire", "water"), 0.7, "fire loses to water")
	assert_eq(MA.phase_mult("", "fire"), 1.0, "no phase, no change")


func test_styles_and_signatures() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 5
	for i in 100:
		var s: Dictionary = MA.make_style(r, {"pride": r.randf()})
		assert_false(s.get("moves", []).is_empty(), "style has moves")
		var sig: Dictionary = MA.make_signature(r, s)
		assert_ne(sig["name"], "", "signature named")
		assert_true(sig.has("effect") and sig.has("aim"), "signature has effect and aim")
		var m: Dictionary = MA.pick_style_move(r, s)
		assert_true(m.has("dmg") and m.has("verb"), "style move usable")


func test_beast_visit_runs_clean() -> void:
	# A whole beast visit in the real sim: omens, the fight, and some ending, with sane state throughout.
	for seed_in in [11, 12, 13]:
		var sim := H.start(tree, seed_in)
		if sim == null:
			fail("sim did not start")
			return
		H.advance(sim, 3 * 1440, _check_beast)
		assert_gte(sim.beasts_seen, 1, "a beast came")
		assert_gte(sim.combat.encounter.omens_shown, 1, "omens came before the day-2 beast (seed %d)" % seed_in)
		assert_false(sim.combat.encounter.lore.is_empty(), "the temple keeps lore on it")
		H.stop(sim)


func _check_beast(s) -> void:
	if s.combat.beast != null:
		var b = s.combat.beast
		assert_between(b.health(), 0.0, 1.0, "beast health in range")
		assert_true(H.in_bounds(b.tile), "beast on the map")


func test_trophies_are_belongings() -> void:
	var sim := H.start(tree, 81)
	if sim == null:
		fail("sim did not start")
		return
	sim.combat.summon_beast()
	var b = sim.combat.beast
	var d = sim.cast[1]
	var n: int = d.items.size()
	var it: Dictionary = sim.combat.encounter.give_trophy(d, b, "horn")
	assert_eq(d.items.size(), n + 1, "trophy in their chest")
	assert_has(sim.items, it, "trophy is a stealable item")
	assert_gte(int(it["value"]), 1, "trophy has value")
	H.stop(sim)

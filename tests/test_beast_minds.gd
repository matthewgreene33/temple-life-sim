## Great Beast minds (great-beasts.md §2e, beast_mind.gd): every beast comes in for something,
## walks there, does it and leaves; it remembers who hurt it; it is drawn walking smoothly.
extends "res://tests/lib/test_case.gd"

const H := preload("res://tests/lib/sim_harness.gd")
const BeastMind := preload("res://scripts/beast_mind.gd")


func _summon(sim):
	sim.combat.summon_beast()
	return sim.combat.beast


func test_every_beast_arrives_with_a_goal() -> void:
	for seed_in in [301, 302, 303]:
		var sim := H.start(tree, seed_in)
		if sim == null:
			fail("sim did not start")
			return
		var b = _summon(sim)
		var arrival: Dictionary = sim.chronicle.moments.filter(func(m): return m.kind == "beast_arrives").back()
		assert_true(arrival.actors.is_empty(), "no arbitrary witnesses")
		assert_eq(arrival.subs.tile,str(b.tile))
		var place := "gate" if b.tile == sim.map.GATE_INSIDE else ("well" if b.tile == sim.map.WELL_SIDE else "courtyard")
		assert_eq(arrival.place,place)
		assert_not_null(b.brain, "the beast has a mind")
		assert_ne(b.brain.goal, "", "it came for something")
		assert_ne(b.brain.intent_text(), "", "the player can read what it wants")
		assert_true(b.traits_text().contains("Came for:"), "the examine panel says what it came for")
		var feed := "\n".join(PackedStringArray(H.plain_feed(sim)))
		assert_true(feed.contains(b.brain.intent_text()), "the arrival line says what it came for")
		H.stop(sim)


func test_hungry_beast_goes_to_the_food_and_eats_it() -> void:
	var sim := H.start(tree, 311)
	if sim == null:
		fail("sim did not start")
		return
	var b = _summon(sim)
	b.brain.set_goal("feed")
	for d in sim.cast:
		d.activity = "hide"   # nobody fights it: this is about where it walks
	var food_before: float = b.brain._food_left()
	var start_dist: int = absi(b.tile.x - b.brain.goal_tile.x) + absi(b.tile.y - b.brain.goal_tile.y)
	var reached := false
	for i in 240:
		H.advance(sim, 1)
		if sim.combat.beast == null or b.state != "hunting":
			break
		if b.brain._at_goal():
			reached = true
	assert_true(reached or b.state == "fleeing", "it got to the kitchen (start %d tiles away)" % start_dist)
	assert_true(b.brain._food_left() < food_before, "it ate the temple's stores")
	H.stop(sim)


func test_walk_is_drawn_smoothly_through_the_minute() -> void:
	var sim := H.start(tree, 312)
	if sim == null:
		fail("sim did not start")
		return
	var b = _summon(sim)
	b.brain.set_goal("feed")
	var moved := false
	for i in 30:
		H.advance(sim, 1)
		if b._trail.size() >= 2:
			moved = true
			break
	assert_true(moved, "it walked at least a tile in a minute")
	var a: Vector2 = b._trail[0]
	var z: Vector2 = sim.map.tile_center(b.tile)
	sim._min_carry = 0.5
	b._process(0.016)
	var mid: Vector2 = b.position
	assert_true(mid.distance_to(a) > 1.0 and mid.distance_to(z) > 1.0, "half way through the minute it is between tiles, not on one")
	sim._min_carry = 0.0
	b._process(0.016)
	assert_true(b.position.distance_to(a) < 1.0, "at the start of the minute it is where the walk began")
	H.stop(sim)


func test_it_remembers_who_hurt_it_and_comes_for_them() -> void:
	var sim := H.start(tree, 313)
	if sim == null:
		fail("sim did not start")
		return
	var b = _summon(sim)
	var hero = sim.cast[2]
	b.wounders[hero.id] = 0.4
	b.brain.remember_visit()
	var mem: Dictionary = sim.combat.encounter.lore[b.seed_value]["mind"]
	assert_gte(float(mem["grudges"][hero.id]), 0.4, "the grudge is kept in its lore")
	b.temperament = "vengeful"
	var revenge := 0
	for i in 20:
		var m = BeastMind.new(b, mem)
		m.choose_goal()
		if m.goal == "revenge":
			revenge += 1
			assert_eq(m.target_id, hero.id, "it comes for the one who hurt it")
	assert_gte(revenge, 12, "a vengeful beast with a grudge mostly comes for revenge (%d/20)" % revenge)
	H.stop(sim)


func test_it_comes_back_for_its_horn() -> void:
	var sim := H.start(tree, 314)
	if sim == null:
		fail("sim did not start")
		return
	var b = _summon(sim)
	var d = sim.cast[1]
	var it: Dictionary = sim.combat.encounter.give_trophy(d, b, "horn")
	var reclaim := 0
	for i in 20:
		var m = BeastMind.new(b, sim.combat.encounter.lore[b.seed_value]["mind"])
		m.choose_goal()
		if m.goal == "reclaim":
			reclaim += 1
			assert_eq(m.target_id, -1, "a ground trophy is not carried by its assigned owner")
			assert_eq(m.trophy_id,it.id)
	assert_gte(reclaim, 5, "it often comes back for its horn (%d/20)" % reclaim)
	var m2 = BeastMind.new(b, sim.combat.encounter.lore[b.seed_value]["mind"])
	m2.set_goal("reclaim", -1, it)
	var tile: Vector2i=b.tile
	b.tile=d.bed_tile
	m2._take_back_trophy(null)
	assert_true(d.items.has(it),"cannot reclaim from a remote owner/chest")
	b.tile=tile
	m2._take_back_trophy(null)
	assert_false(d.items.has(it), "the horn is taken back from its actual tile")
	assert_false(sim.gear.ground_at(tile).any(func(e):return e.get("valuable",{})==it))
	assert_true(sim.item_world.get_item(it.item_id).destroyed)
	assert_eq(b.state, "fleeing", "and then it leaves")
	H.stop(sim)


func test_new_day_makes_beasts_hungrier() -> void:
	var mem := BeastMind.blank()
	mem["hunger"] = 0.1
	mem["grudges"][5] = 1.0
	BeastMind.new_day(mem)
	assert_between(float(mem["hunger"]), 0.3, 0.4, "hungrier")
	assert_between(float(mem["grudges"][5]), 0.85, 0.95, "grudges fade slowly")

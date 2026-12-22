extends "res://tests/lib/test_case.gd"

const H = preload("res://tests/lib/sim_harness.gd")


func test_deputy_finishes_breakfast_when_cook_is_away() -> void:
	var sim := H.start(tree, 41)
	var kitchen = sim.kitchen
	var event: Dictionary = sim.event_by_id("breakfast")
	sim.total_minutes = float(event["start"]) - 45.0
	var official = kitchen.cook()
	official.gone = true
	kitchen.step(1.0)
	var key := "%d:breakfast" % sim.day()
	var deputy = sim.by_id.get(kitchen.deputies.get(key, -1))
	assert_not_null(deputy, "the missing cook gets a deputy")
	if deputy != null:
		assert_ne(deputy, sim.mode.player, "the controlled disciple is never drafted")
		assert_true(deputy.candidates().any(func(c): return c["key"] == "cook:breakfast"), "the deputy takes the ordinary cooking goal")
	H.advance(sim, 57)
	var result: Dictionary = kitchen.served.get(key, {})
	assert_true(result.has("ready_at"), "the deputy completes cooking before the cutoff")
	assert_ne(result.get("cook", -1), official.id, "the absent cook didn't serve the meal")
	assert_false(kitchen.deputies.has(key), "the assignment ends with the meal")
	H.stop(sim)


func test_late_trays_get_relief_and_use_real_rations() -> void:
	var sim := H.start(tree, 4242)
	var kitchen = sim.kitchen
	var event: Dictionary = sim.event_by_id("breakfast")
	sim.total_minutes = float(event["start"])
	var official = kitchen.cook()
	official.tile = sim.map.COOK_SPOT
	official.activity = "cook"
	official.asleep = false
	var key := "%d:breakfast" % sim.day()
	kitchen._serve(event, key)
	assert_false(kitchen.food_is_out(), "a cooked meal still requires a tray")
	var until_late := float(event["end"]) - 12.0
	sim.total_minutes = until_late
	kitchen._check_meal_service(event, until_late)
	var backup = sim.by_id.get(kitchen.meal.get("backup_server", -1))
	assert_not_null(backup, "a late meal gets a relief server")
	if backup != null:
		assert_true(kitchen.candidates_for(backup, false, false).any(func(c): return c["key"] == "kitchen:serve_meal"),
			"the relief server prioritizes taking a real tray")
	var d = sim.mode.player
	d.hunger = 0.95
	kitchen.stores.clear()
	kitchen.receive("pickles", 2.0, 0.1)
	assert_false(kitchen.ration_available(d), "spoiled food cannot be given as an emergency ration")
	kitchen.receive("tofu", 1.0, 0.9)
	assert_true(kitchen.ration_available(d), "fresh stores enable rations")
	assert_false(kitchen.take_ration(d), "the player must be at the shelf")
	d.tile = kitchen.SHELF_SPOT
	assert_true(kitchen.take_ration(d), "a hungry disciple can eat a ration")
	assert_true(d.hunger < 0.6, "the ration reduces hunger")
	assert_true(kitchen.amount("tofu") < 1.0, "the ration consumes fresh stores")
	assert_eq(kitchen.amount("pickles"), 2.0, "the spoiled stores are left alone")
	d.hunger = 0.95
	assert_false(kitchen.take_ration(d), "one ration per diner per missed meal")
	sim.total_minutes = float(event["end"]) + kitchen.RATION_GRACE + 1.0
	var other = sim.cast[0]
	other.hunger = 0.95
	assert_false(kitchen.ration_available(other), "the emergency service expires")
	H.stop(sim)


func test_cold_sleep_recovers_slowly_and_disciples_can_warm_up() -> void:
	var sim := H.start(tree, 41)
	var d = sim.cast[0]
	d.tile = d.bed_tile
	sim.env.rebuild_rooms()
	var region: Dictionary = sim.env.region_at(d.bed_tile)
	assert_false(region.is_empty(), "the Prior has a sheltered bed")
	if region.is_empty():
		H.stop(sim)
		return
	region["temp"] = -2.0
	d.energy = 0.15
	assert_true(sim.env.seeks_warmth(d), "an exhausted, cold disciple looks for warmth")
	var warming: Array = sim.env.warming_plan(d)
	assert_true(warming.any(func(step): return step.get("act") == "change_robe"), "the disciple can fetch a padded robe")
	d.asleep = true
	sim.env.apply_to_people([d], 60.0)
	assert_between(d.energy, 0.025, 0.035, "bad indoor cold drains less energy than normal sleep restores")
	var comfort_before: float = sim.env.comfort_range(d)[0]
	assert_true(d.change_robe(true), "the disciple can change robes at their own bed")
	assert_eq(d.clothing, "padded_robe", "the disciple is wearing a padded robe")
	assert_true(sim.env.comfort_range(d)[0] < comfort_before, "the robe lets the disciple tolerate colder air")
	var source := {}
	for candidate in sim.env.sources:
		if candidate["type"] == "brazier":
			source = candidate
			break
	assert_false(source.is_empty(), "the temple has a dormitory brazier")
	if not source.is_empty():
		sim.env.set_lit(source, false)
		d.tile = sim.env.stand_tile_for(source["tile"])
		var fuel: float = sim.kitchen.split_wood
		assert_true(sim.env.tend_brazier(d, source), "a disciple can light a cold brazier from a safe tile")
		assert_eq(sim.kitchen.split_wood, fuel - 1.0, "lighting consumes a bundle of wood")
		assert_true(source["lit"], "the brazier is a real heat source")
		assert_false(sim.env.tend_brazier(d, source), "an already-lit brazier cannot consume wood again")
	H.stop(sim)



func test_between_meals_pantry_consumes_only_fresh_portions() -> void:
	var sim = H.start(tree,777)
	var k = sim.kitchen
	var p = sim.mode.player
	sim.total_minutes = 840.0
	p._abort()
	p.hunger = 0.95
	k.stores.clear()
	k.receive("pickles", 1.0, 0.1)
	assert_false(k.pantry_available(p))
	k.receive("tofu", 1.0, 0.95)
	assert_true(k.pantry_available(p))
	p.tile = sim.map.BOARD_FRONT
	assert_false(k.eat_from_pantry(p))
	var done: Dictionary = p.done_events.duplicate()
	p.tile = k.SHELF_SPOT
	sim.mode._arrive({"kind":"call","tile":p.tile,"cmd":["eat_pantry"]})
	assert_true(is_equal_approx(k.amount("tofu"),1.0-k._ration_portion()))
	assert_eq(k.amount("pickles"),1.0)
	assert_true(p.hunger < 0.7)
	assert_eq(p.done_events,done)
	assert_false(k.eat_from_pantry(p))
	var npc = sim.cast.filter(func(d): return d!=p and not d.is_down())[0]
	npc._abort()
	npc.hunger = 0.98
	npc.tile = k.SHELF_SPOT
	assert_true(k.candidates_for(npc,false,false).any(func(c): return c.key=="kitchen:pantry"))
	var plan: Array = k.make_plan(npc,"kitchen:pantry")
	k.stores.clear()
	assert_false(plan.back().done.call(), "somebody else took the last portion")
	assert_eq(npc.hunger,0.98)
	k.receive("tofu", 1.0, 0.95)
	assert_true(plan.back().done.call())
	assert_true(npc.hunger<0.7)
	H.stop(sim)

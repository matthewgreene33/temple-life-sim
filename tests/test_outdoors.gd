# Weather, seasons, the garden, the Medicine Hall and plague (scripts/outdoors/).
extends "res://tests/lib/test_case.gd"

const H := preload("res://tests/lib/sim_harness.gd")


func test_hall_and_garden_are_built_and_reachable() -> void:
	var sim = H.start(tree, 777)
	var o = sim.outdoors
	assert_not_null(o, "outdoors exists")
	assert_true(o.has_hall(), "a Medicine Hall was carved")
	assert_has(sim.map.rooms, "medicine_hall")
	assert_gte(o.cots.size(), 3, "the hall has cots")
	assert_gte(o.plot_tiles.size(), 6, "the garden has beds")
	assert_true(sim.weather == o.weather, "sim.weather is the outdoors weather")
	# Every cot and the hall door can be reached from the notice board.
	for t in o.cots + [o.brew_spot, o.furnace_spot]:
		assert_false(sim.map.find_path(sim.map.BOARD_FRONT, t).is_empty() and t != sim.map.BOARD_FRONT, "path to %s" % t)
	assert_true(o.physician_id >= 0 and o.gardener_id >= 0 and o.physician_id != o.gardener_id, "staff picked")
	H.stop(sim)


func test_weather_stays_sane_for_a_season() -> void:
	var sim = H.start(tree, 31337)
	var w = sim.weather
	var kinds := {}
	H.advance(sim, 6 * 1440, func(s):
		var ww = s.weather
		var t: float = ww.outdoor_temp_c()
		if is_nan(t) or t < -40.0 or t > 50.0:
			fail("temperature out of range: %f" % t)
		if ww.wind() < 0.0 or ww.wind() > 1.0 or ww.wetness < 0.0 or ww.wetness > 1.0 or ww.snow_depth < 0.0 or ww.snow_depth > 1.0:
			fail("weather value out of range")
		kinds[ww.kind] = true)
	assert_gte(kinds.size(), 2, "the weather changed at least once in six days")
	assert_has(Weather_names(), w.season_id())
	H.stop(sim)


func Weather_names() -> Array:
	return ["spring", "summer", "autumn", "winter"]


func test_forced_storm_soaks_people_outside() -> void:
	var sim = H.start(tree, 99)
	H.advance(sim, 600)   # mid-morning
	sim.weather.force("storm")
	H.advance(sim, 60)
	assert_gte(sim.weather.wetness, 0.3, "the ground gets wet")
	assert_true(sim.weather.storm_strength() > 0.4, "storm strength reported")
	sim.weather.force("blizzard")
	H.advance(sim, 120)
	assert_true(sim.weather.is_snowing(), "blizzard snows")
	H.stop(sim)


func test_garden_grows_and_gets_harvested() -> void:
	var sim = H.start(tree, 2024)
	var g = sim.outdoors.garden
	var before: int = g.harvested_total
	H.advance(sim, 4 * 1440)
	assert_true(g.harvested_total > before or "died of frost" in "
".join(H.plain_feed(sim)), "the gardener harvested something, or the winter frost took the crop")
	for p in g.plots:
		assert_between(float(p["water"]), 0.0, 1.0, "water")
		assert_between(float(p["growth"]), 0.0, 1.0, "growth")
	H.stop(sim)


func test_player_can_garden_with_woodshed_tools() -> void:
	var sim = H.start(tree, 777)
	var o = sim.outdoors
	var player = sim.mode.player
	var gear = sim.gear
	var chest: Dictionary = gear.containers.values().filter(func(c): return c["kind"] == "tool_chest")[0]
	var p: Dictionary = o.garden.plots[0]
	var tile: Vector2i = p["tile"]
	player.tile = tile
	player.asleep = false
	p["crop"] = ""
	assert_false(o.start_player_garden_work(player, "plant", tile), "planting requires a tool")
	for kind in ["hoe", "trowel", "pruners"]:
		assert_true(gear.take(player, chest["tile"], kind)["ok"], "the woodshed stocks " + kind)
		assert_eq(gear.count_sleeve(player, kind), 1, "the tool fits in a sleeve")
	assert_eq(gear.sleeve_of(player).size(), 3, "the tools share the three sleeve slots")
	assert_true(gear.take(player, chest["tile"], "rake")["ok"], "the woodshed stocks the rake")
	assert_true(gear.holding(player, "rake"), "the long rake occupies the hand")
	assert_false(gear.is_small(gear.hand_of(player)), "the rake cannot fit in a sleeve")

	sim.speed_index = 1
	o.garden.seeds["moon_orchid"] = 1
	sim.mode.act("work_garden_plot", ["plant", tile.x, tile.y])
	assert_eq(p["crop"], "", "planting is timed")
	player._do_activity(8.0)
	assert_eq(p["crop"], "moon_orchid", "the player plants in the same bed system as the NPC")
	p["weeds"] = 0.8
	sim.mode.act("work_garden_plot", ["weed", tile.x, tile.y])
	player._do_activity(3.0)
	assert_eq(p["weeds"], 0.0, "using the rake clears weeds from the bed")

	gear.put(player, chest["tile"], "hand")
	assert_true(gear.take(player, chest["tile"], "bucket")["ok"], "the player can swap the rake for a bucket")
	player.tile = sim.map.WELL_SIDE
	sim.mode.act("fill_garden_bucket")
	player._do_activity(4.0)
	assert_eq(gear.hand_of(player).get("garden_water"), 3, "water is fetched at the well")
	player.tile = tile
	p["water"] = 0.2
	sim.mode.act("work_garden_plot", ["water", tile.x, tile.y])
	player._do_activity(3.0)
	assert_eq(p["water"], 1.0, "watering changes the bed's moisture")
	assert_eq(gear.hand_of(player).get("garden_water"), 2, "watering spends the bucket's water")
	p["growth"] = 1.0
	sim.mode.act("work_garden_plot", ["harvest", tile.x, tile.y])
	player._do_activity(3.0)
	assert_eq(p["crop"], "", "the harvested bed is empty")
	assert_true(o.garden.has("moon_orchid", 1), "the harvest goes to the shared garden stores")
	H.stop(sim)


func test_physician_treats_the_wounded() -> void:
	var sim = H.start(tree, 555)
	H.advance(sim, 480)   # chores time, day 1
	var o = sim.outdoors
	var patient = null
	for d in sim.cast:
		if d.id != o.physician_id and d.role == "outer":
			patient = d
			break
	# Knocked Down, so the physician always comes running (a walking-wounded patient is left to
	# find the hall alone, and whether one does in four hours is luck).
	patient.take_hit("cut", 1.2)
	assert_true(patient.is_down(), "the patient is Down")
	var hp: float = patient.health()
	H.advance(sim, 240)
	assert_true(o.medicine.last_care.has(patient.id), "the physician saw the patient")
	assert_true(patient.health() > hp, "the patient is healthier")
	H.stop(sim)


func test_plague_spreads_and_quarantine_follows() -> void:
	# Seed 4321 now draws a raid that burns the Great Hall on day 4, and its outbreak peaks late;
	# 2222 is an ordinary outbreak (checked: 1111, 3333 and 5555 fade too).
	var sim = H.start(tree, 2222)
	var med = sim.outdoors.medicine
	H.advance(sim, 200)
	med.start_outbreak()
	assert_eq(med.plague_count(), 1, "patient zero")
	var zero: int = med.illness.keys()[0]
	var seen := {"max": 1}   # a dictionary, because lambdas capture plain locals by value
	H.advance(sim, 4 * 1440, func(s):
		seen["max"] = maxi(seen["max"], s.outdoors.medicine.plague_count())
		for d in s.cast:
			if d.health() < 0.0 or d.health() > 1.0:
				fail("health out of range"))
	var max_cases: int = seen["max"]
	assert_gte(max_cases, 2, "the cough spread to someone else")
	assert_true(med.quarantine or med.plague_count() == 0 or med.plague_count(true) < 2, "quarantine declared once two cases were known")
	H.advance(sim, 6 * 1440)
	# Not "fewer cases than the peak": a second outbreak may start by chance once this one ends.
	# The body always fights the cough off after about three days, so patient zero has beaten it.
	assert_false(med.illness.has(zero) and med.illness[zero]["kind"] == "plague", "patient zero is over the cough")
	assert_true(med.immune.has(zero), "and is immune now")
	H.stop(sim)

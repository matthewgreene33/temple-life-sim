## Fire, smoke and temperature (scripts/env/environment_sim.gd, systems-map.md §4, §4b, §9).
extends "res://tests/lib/test_case.gd"

const H := preload("res://tests/lib/sim_harness.gd")
const EnvSim := preload("res://scripts/env/environment_sim.gd")
const TempleMap := preload("res://scripts/temple_map.gd")


## A bare map + env, no cast or sim: fast and deterministic.
func _bare_env() -> Array:
	var map = TempleMap.new()
	var env = EnvSim.new()
	env.setup(map, null, 99)
	env.climate = {"base": 2.0, "swing": 0.0}
	env.wind_strength = 0.0
	return [map, env]


func _free(pair: Array) -> void:
	pair[1].free()
	pair[0].free()


func _room_avg_smoke(env, room_id: String) -> float:
	var r: Dictionary = env.region_at(env.map.rooms[room_id]["rect"].get_center())
	var sum := 0.0
	for i in r["tiles"]:
		sum += env.smoke[i]
	return sum / float(r["count"])


func test_rooms_detected() -> void:
	var p := _bare_env()
	var env = p[1]
	for id in ["buddha_hall", "west_dorm", "east_dorm", "refectory", "woodshed"]:
		var r: Dictionary = env.region_at(env.map.rooms[id]["rect"].get_center())
		assert_false(r.is_empty(), id + " has a region")
		assert_false(r["outdoor"], id + " is indoors")
		assert_eq(r["room_id"], id, id + " region named")
	assert_true(env.region_at(env.map.BOARD_FRONT)["outdoor"], "courtyard is outdoors")
	assert_false(env.chimneys.is_empty(), "the stove has a chimney")
	_free(p)


func test_sealed_room_fills_with_smoke_vented_room_clears() -> void:
	var p := _bare_env()
	var env = p[1]
	var map = p[0]
	var c: Vector2i = map.rooms["west_dorm"]["rect"].get_center()
	var brazier: Dictionary = env.source_near(c, "brazier", 3)
	assert_false(brazier.is_empty(), "dorm has a brazier")
	env.set_lit(brazier, true)
	brazier["auto"] = ""
	for i in 480:
		env.step(1.0)
	var sealed := _room_avg_smoke(env, "west_dorm")
	print("  dorm smoke after a night: %.3f, temp %.1f (outdoors %.1f)" % [sealed, env.region_at(c)["temp"], env.outdoor_temp()])
	assert_gte(sealed, 0.35, "closed dorm with a brazier fills with smoke")
	var dorm_temp: float = env.region_at(c)["temp"]
	assert_gte(dorm_temp, env.outdoor_temp() + 5.0, "brazier warms the closed dorm")
	# Courtyard should be clear.
	assert_between(env.smoke_at(env.map.BOARD_FRONT), 0.0, 0.05, "courtyard air")
	# Vent it: smoke drops, and so does the temperature.
	env.set_lit(brazier, false)
	env.vent_room(env.region_at(c)["id"], 600.0)
	for i in 120:
		env.step(1.0)
	assert_between(_room_avg_smoke(env, "west_dorm"), 0.0, sealed * 0.5, "venting clears the smoke")
	assert_between(float(env.region_at(c)["temp"]), -50.0, dorm_temp - 2.0, "venting lets the heat out")
	_free(p)


func test_blocked_flue_smokes_the_kitchen() -> void:
	var a := _bare_env()
	var b := _bare_env()
	for pair in [a, b]:
		var env = pair[1]
		var stove: Dictionary = env.source_near(env.map.COOK_SPOT, "stove", 3)
		env.chimneys[stove["flue"]]["soot"] = 0.0
		env.set_lit(stove, true)
	b[1].block_chimney(0, "a bird's nest")
	for i in 120:
		a[1].step(1.0)
		b[1].step(1.0)
	var clean := _room_avg_smoke(a[1], "refectory")
	var blocked := _room_avg_smoke(b[1], "refectory")
	assert_gte(blocked, clean * 3.0 + 0.02, "a blocked flue fills the refectory (%.3f vs %.3f)" % [blocked, clean])
	b[1].sweep_chimney(0)
	assert_eq(b[1].chimneys[0]["blocked"], "", "sweeping clears the blockage")
	_free(a)
	_free(b)


func test_fire_spreads_burns_walls_and_goes_out() -> void:
	var p := _bare_env()
	var env = p[1]
	var map = p[0]
	var events: Array = []
	env.env_event.connect(func(k, _d): events.append(k))
	assert_true(env.ignite(Vector2i(40, 22), "test", false), "woodpile catches")
	var max_fire := 0
	for i in 600:
		env.step(1.0)
		max_fire = maxi(max_fire, env.fire_count())
	assert_gte(max_fire, 4, "fire spreads through the woodshed")
	assert_has(events, "fire_started", "event")
	assert_has(events, "fire_spread", "event")
	var burnt := 0
	for i in env.charred.size():
		burnt += env.charred[i]
	assert_gte(burnt, 4, "tiles are charred")
	# Something in the plank woodshed should have burned through.
	assert_has(events, "wall_broken", "a plank wall burns through")
	# Stone courtyard stops it: nothing outside the woodshed area burned far away.
	assert_false(env.is_burning(Vector2i(5, 5)), "west dorm untouched")
	_free(p)


func test_douse_puts_out_fire() -> void:
	var p := _bare_env()
	var env = p[1]
	var t := Vector2i(3, 20)   # refectory table
	env.ignite(t, "test")
	for i in 5:
		env.step(1.0)
	assert_true(env.is_burning(t), "burning")
	for i in 4:
		env.douse(t, 0.6)
	assert_false(env.is_burning(t), "doused")
	_free(p)


func test_broken_wall_joins_room_to_outdoors() -> void:
	var p := _bare_env()
	var env = p[1]
	var c: Vector2i = env.map.rooms["east_dorm"]["rect"].get_center()
	assert_false(env.region_at(c)["outdoor"], "dorm indoors")
	var wall_tile := Vector2i(32, 8)   # west wall of the east dorm, facing the courtyard
	assert_true(env.damage_wall(wall_tile, 999.0, "test"), "wall breaks")
	env.step(1.0)
	assert_true(env.region_at(c)["outdoor"], "broken wall makes the dorm effectively outdoors")
	assert_true(env.map.walkable(wall_tile), "people can walk through the hole")
	# Rebuild it.
	var done := false
	for i in 10:
		done = env.repair_wall(wall_tile, 0.35) or done
	env.step(1.0)
	assert_true(done, "rebuilt")
	assert_false(env.region_at(c)["outdoor"], "dorm indoors again")
	_free(p)


func test_choking_smoke_downs_a_person() -> void:
	var sim := H.start(tree, 777)
	if sim == null:
		fail("main scene did not start")
		return
	var d = sim.cast[0]
	var env = sim.env
	assert_not_null(env, "sim.env exists")
	var t: Vector2i = d.tile
	var went_down := false
	for i in 120:
		env.smoke[env.map.idx(d.tile)] = 1.2
		env.apply_to_people([d], 1.0)
		if d.is_down():
			went_down = true
			break
	assert_true(went_down, "choking smoke puts someone Down within two hours")
	assert_true(env.status_text(d).find("smoke") >= 0, "status mentions smoke")
	H.stop(sim)


func test_season_with_fire_runs_clean() -> void:
	var sim := H.start(tree, 4242)
	if sim == null:
		fail("main scene did not start")
		return
	H.advance(sim, 600)
	sim.knock_over_lamp()
	assert_gte(sim.env.fire_count(), 1, "lamp fire started")
	var fighters := {}
	var check := func(s):
		for d in s.cast:
			if d.goal_key.begins_with("env:"):
				fighters[d.id] = true
			assert_true(is_finite(d.mood) and is_finite(d.energy), "no NaN")
		for r in s.env.regions:
			if not is_finite(float(r["temp"])):
				fail("NaN temperature")
	H.advance(sim, 600, check)
	assert_gte(fighters.size(), 1, "someone answers the fire, smoke or chimney jobs")
	# The lamp may have fallen in the woodshed, and nothing burns twice: then lightning finds another room.
	assert_true((["woodshed"] + sim.map.rooms.keys()).any(func(r): return sim.start_fire(sim.map.rooms[r]["rect"].get_center(), "lightning")), "start_fire with a cause")
	var lit := false
	for st in sim.map.seats + sim.map.cushions + sim.map.training_spots:
		if sim.start_fire(st, sim.cast[1], "a torch"):
			lit = true
			break
	assert_true(lit, "start_fire with a culprit")
	H.advance(sim, 120)
	var temps_ok := true
	for r in sim.env.regions:
		if float(r["temp"]) < -40.0 or float(r["temp"]) > 400.0:
			temps_ok = false
	assert_true(temps_ok, "temperatures stay in range")
	H.stop(sim)

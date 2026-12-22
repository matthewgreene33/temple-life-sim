# Weather, seasons, the garden, the Medicine Hall and plague (scripts/outdoors/).
extends "res://tests/lib/test_case.gd"

const H := preload("res://tests/lib/sim_harness.gd")


func test_hall_and_garden_are_built_and_reachable() -> void:
	var sim = H.start(tree, 777)
	var o = sim.outdoors
	assert_not_null(o, "outdoors exists")
	assert_true(o.has_hall(), "a Medicine Hall was built")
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

	sim.set_speed(2)
	sim.toggle_pause()
	o.garden.seeds["moon_orchid"] = 1
	sim.mode._begin_garden_chore("plant", tile)
	assert_eq(sim.speed_index, 2, "a garden order resumes the previous speed")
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
	var o = sim.outdoors
	var doc = sim.by_id[o.physician_id]
	var patient = sim.by_id[o.gardener_id]
	# Start with a reachable emergency and an available physician. Ordinary events can
	# otherwise incapacitate the physician before the test sets up the patient's injury.
	sim.total_minutes = 600.0
	doc._abort()
	doc.tile = o.doc_spot
	patient._abort()
	patient.tile = o.cots[0]
	patient.take_hit("cut", 1.0)
	assert_true(patient.is_down(), "the patient is Down")
	var hp: float = patient.health()
	H.advance(sim, 90)
	assert_true(o.medicine.last_care.has(patient.id), "the physician saw the patient")
	assert_true(patient.health() > hp, "the patient is healthier")
	H.stop(sim)


func test_plague_spreads_and_quarantine_follows() -> void:
	var sim = H.start(tree, 2222)
	var med = sim.outdoors.medicine
	H.advance(sim, 200)
	med.start_outbreak()
	assert_eq(med.plague_count(), 1, "patient zero")
	# Stage repeated indoor contact with the real transmission rule. A whole-Season seed
	# cannot guarantee contact before patient zero dies or is separated from the cast.
	var source = sim.by_id[med.illness.keys()[0]]
	var contact = sim.cast.filter(func(d): return d != source and not d.is_down())[0]
	var original_tile: Vector2i = contact.tile
	var original_fortune: float = contact.fortune
	contact.tile = source.tile
	contact.fortune = 0.0
	med.illness[source.id]["age"] = med.PLAGUE_INCUBATE * 0.5 + 1.0
	for i in 300:
		med._spread(5.0)
		if med.illness.get(contact.id, {}).get("kind") == "plague":
			break
	contact.tile = original_tile
	contact.fortune = original_fortune
	assert_eq(med.illness.get(contact.id, {}).get("kind"), "plague", "the cough spreads to a close contact")
	H.advance(sim, 4 * 1440, func(s):
		for d in s.cast:
			if d.health() < 0.0 or d.health() > 1.0:
				fail("health out of range"))
	assert_true(med.quarantine or med.plague_count() == 0 or med.plague_count(true) < 2, "quarantine declared once two cases were known")
	H.advance(sim, 6 * 1440)
	# Other wounds may kill patient zero. Recovery and immunity apply to surviving patients.
	assert_false(med.immune.is_empty(), "patients have recovered and gained immunity")
	for id in med.immune:
		assert_false(med.illness.get(id, {}).get("kind") == "plague", "immune patients are over the cough")
	H.stop(sim)


func test_garden_context_fetches_a_tool_and_works_the_clicked_bed() -> void:
	var sim = H.start(tree, 777)
	var o = sim.outdoors
	var player = sim.mode.player
	o.gardener_id = -1
	player._abort()
	sim.speed_index = 1
	var plot: Dictionary = o.garden.plots[0]
	var tile: Vector2i = plot["tile"]
	plot["crop"] = ""
	o.garden.seeds["moon_orchid"] = 1
	var at: Vector2 = sim.map.tile_center(tile)
	assert_true(sim.mode._left_click_walk(at), "left-clicking the soil walks to the garden bed")
	sim.mode._open_context_menu(at, Vector2(200, 160))
	var menu: PopupMenu = sim.mode._menu
	var fetch: Callable
	for group in menu.get_children():
		if group is PopupMenu:
			for row in group.item_count:
				if group.get_item_text(row).begins_with("Fetch ") and group.get_item_text(row).ends_with(" and plant"):
					fetch = sim.mode._menu_actions[group.get_item_id(row)]
	menu.hide()
	assert_true(fetch.is_valid(), "right-clicking the bed offers to fetch a tool and plant")
	if fetch.is_valid():
		fetch.call()
		for i in 250:
			sim.mode._process(0.4)
			H.advance(sim, 1)
			if plot["crop"] != "":
				break
	assert_eq(plot["crop"], "moon_orchid", "the command walks to the shed, fetches a real tool and plants the selected bed")
	assert_true(o._has_garden_tool(player, "trowel") or o._has_garden_tool(player, "hoe"), "the tool actually occupies inventory")
	player.tile = tile
	player._abort()
	plot["growth"] = 1.0
	var key := InputEventKey.new()
	key.keycode = KEY_ENTER
	key.pressed = true
	assert_true(sim.mode.handle_input(key), "Enter interacts with the bed underfoot")
	assert_eq(player.activity, "garden", "Enter starts a timed harvest")
	player._do_activity(5.0)
	assert_eq(plot["crop"], "", "keyboard harvest uses the same garden stock")
	H.stop(sim)


func test_medicine_hall_uses_same_care_when_physician_is_player_controlled() -> void:
	var sim = H.start(tree, 555)
	var o = sim.outdoors
	var patient = sim.mode.player
	var doc = sim.by_id[o.physician_id]
	var cot: Vector2i = o.cots[0]
	patient._abort()
	patient.tile = cot
	patient.wounds["cut"] = 0.7
	sim.mode.act("rest_for_care", [cot.x, cot.y])
	assert_eq(patient.activity, "nap", "the player can rest on a Medicine Hall cot")
	assert_eq(o.cot_occ.get(cot), patient.id, "the same cot reservation keeps other patients off")
	sim.mode.take_over(doc)
	doc._abort()
	doc.tile = o._beside(cot)
	sim.mode.act("treat_patient", [patient.id])
	assert_eq(doc.activity, "treat", "a controlled physician can start the existing treatment")
	doc._do_activity(12.0)
	assert_true(patient.wounds["cut"] < 0.7, "treatment heals the same wounds as NPC care")
	assert_true(o.medicine.last_care.has(patient.id), "the treatment obeys the shared care interval")
	H.stop(sim)


func test_npc_gardener_fetches_and_spends_real_bucket_water() -> void:
	var sim = H.start(tree, 777)
	var o = sim.outdoors
	var gardener = sim.by_id[o.gardener_id]
	gardener._abort()
	o.weather.kind = "clear"
	for p in o.garden.plots:
		p["crop"] = "greens"
		p["growth"] = 0.1
		p["water"] = 0.8
		p["weeds"] = 0.0
		p["pests"] = false
	var bed: Dictionary = o.garden.plots[0]
	bed["water"] = 0.1
	var plan: Array = o.make_plan(gardener, "w:garden")
	assert_false(plan.is_empty(), "the gardener plans a visit to the tool chest and the well")
	for step in plan:
		if step.has("walk"):
			gardener.tile = step["walk"]
		elif step.has("call"):
			for activity in step["call"].call():
				activity["done"].call()
	assert_true(sim.gear.holding(gardener, "bucket"), "the NPC borrows a bucket from the shared chest")
	assert_eq(bed["water"], 1.0, "the NPC waters the same plots as the player")
	assert_eq(sim.gear.hand_of(gardener).get("garden_water"), 2, "the NPC spends one of the bucket's three uses")
	H.stop(sim)


func test_salve_requires_garden_stock_and_the_physician_at_the_cabinet() -> void:
	var sim = H.start(tree, 777)
	var o = sim.outdoors
	var med = o.medicine
	var doc = sim.by_id[o.physician_id]
	var herb_store: Dictionary = o.garden.store
	var recipe := "burn_salve"
	assert_true(med.stock.is_empty(), "the season starts with no finished remedies")
	for herb in med.REMEDIES[recipe]["needs"]:
		herb_store[herb] = 0
	doc.tile = o.brew_spot
	assert_eq(med.brew(doc, recipe), "", "the physician needs herbs from the garden")
	for herb in med.REMEDIES[recipe]["needs"]:
		herb_store[herb] = 1
	var other = sim.by_id[o.gardener_id]
	other.tile = o.brew_spot
	assert_eq(med.brew(other, recipe), "", "the gardener cannot substitute for the physician")
	doc.tile = o.furnace_spot
	assert_eq(med.brew(doc, recipe), "", "the physician needs to work at the cabinet")
	doc.tile = o.brew_spot
	assert_false(med.brew(doc, recipe).is_empty(), "the physician prepares the salve")
	for herb in med.REMEDIES[recipe]["needs"]:
		assert_eq(herb_store[herb], 0, "the batch uses up the required herb")
	assert_eq(med.stock.get(recipe), 3, "the batch stocks the medicine shelf")
	H.stop(sim)


func test_npc_physician_stocks_the_shelf_during_chores() -> void:
	var sim = H.start(tree, 777)
	var o = sim.outdoors
	var doc = sim.by_id[o.physician_id]
	sim.total_minutes = 600.0
	doc._abort()
	doc.tile = o.brew_spot
	H.advance(sim, 95)
	assert_false(o.medicine.stock.is_empty(), "the physician makes remedies during chores")
	H.stop(sim)


func test_player_carries_a_downed_patient_from_the_context_order() -> void:
	var sim = H.start(tree, 777)
	var o = sim.outdoors
	var player = sim.mode.player
	var patient = sim.by_id[o.gardener_id]
	var doctor = sim.by_id[o.physician_id]
	player.tile = o.hall_door
	patient.tile = o.doc_spot
	patient.take_hit("cut", 1.0)
	var route: Array = sim.map.find_path(player.tile, patient.tile)
	assert_false(route.is_empty(), "the patient is reachable")
	if route.is_empty():
		H.stop(sim)
		return
	player.tile = route[-2] if route.size() > 1 else player.tile
	sim.set_speed(2)
	sim.toggle_pause()
	sim.mode._order({"kind": "call", "who": patient, "cmd": ["rescue_patient", patient.id]})
	sim.mode._auto_direction()
	assert_eq(sim.speed_index, 2, "rescue resumes a paused game at its selected speed")
	assert_eq(patient.rescuer, player, "the player picked up the patient")
	var cot: Vector2i = o.free_cot(patient)
	assert_eq(o.cot_occ.get(cot), patient.id, "a cot is reserved during transport")
	assert_false(o.start_rescue(doctor, patient), "a second person cannot pick up the same patient")
	assert_eq(patient.tile, player.tile, "the patient moves with the carrier")
	H.advance(sim, 20)
	assert_eq(patient.tile, cot, "the patient is delivered to the reserved cot")
	assert_eq(patient.rescuer, null, "the carrier lets go at the cot")
	assert_eq(patient.activity, "nap", "the patient rests on the cot")
	assert_eq(o.cot_occ.get(cot), patient.id, "the cot remains occupied")
	H.stop(sim)


func test_npc_carries_a_downed_player_to_a_cot() -> void:
	var sim = H.start(tree, 777)
	var o = sim.outdoors
	var patient = sim.mode.player
	var rescuer = sim.by_id[o.gardener_id]
	sim.total_minutes = 600.0
	rescuer._abort()
	patient.tile = o.hall_door
	rescuer.tile = o.doc_spot
	patient.take_hit("cut", 1.0)
	rescuer.reconsider()
	assert_eq(rescuer.goal_key, "w:rescue:%d" % patient.id, "the NPC chooses to help a downed player")
	H.advance(sim, 30)
	assert_true(patient.tile in o.cots, "the NPC takes the player to a Medicine Hall cot")
	assert_eq(o.cot_occ.get(patient.tile), patient.id, "the player's cot stays reserved")
	H.stop(sim)


func test_rescue_cancellation_releases_the_cot_at_the_carriers_tile() -> void:
	var sim = H.start(tree, 777)
	var o = sim.outdoors
	var carrier = sim.mode.player
	var patient = sim.by_id[o.gardener_id]
	carrier.tile = o.hall_door
	patient.tile = o.hall_door
	patient.take_hit("cut", 1.0)
	for cot in o.cots:
		o.cot_occ[cot] = o.physician_id
	assert_false(o.start_rescue(carrier, patient), "a full hall prevents pickup")
	o.cot_occ.clear()
	assert_true(o.start_rescue(carrier, patient), "pickup succeeds when there is a cot")
	carrier._walk(1.0)
	sim.mode.act("stop_rescue")
	assert_eq(patient.rescuer, null, "cancelling puts the patient down")
	assert_eq(patient.tile, carrier.tile, "cancelled transport leaves the patient at the carrier")
	assert_true(o.cot_occ.is_empty(), "cancelling frees the cot")
	assert_true(carrier.path.is_empty(), "the carrier stops walking to the cot")
	H.stop(sim)


# Control the next random draw while leaving the usual contest code in use.
func _set_next_drag_roll(rng: RandomNumberGenerator, low: float, high: float) -> void:
	var probe := RandomNumberGenerator.new()
	for seed_value in 1000:
		probe.seed = seed_value
		var value := probe.randf()
		if value >= low and value < high:
			rng.seed = seed_value
			return


func test_drag_walk_and_click_a_medicine_hall_cot() -> void:
	var sim = H.start(tree, 777)
	var o = sim.outdoors
	var player = sim.mode.player
	var patient = sim.by_id[o.gardener_id]
	var doctor = sim.by_id[o.physician_id]
	var cot: Vector2i = o.cots[0]
	player.tile = o.hall_door
	patient.tile = player.tile
	patient.take_hit("cut", 1.0)
	sim.set_speed(2)
	sim.toggle_pause()
	_set_next_drag_roll(player.rng, 0.0, 0.9)
	sim.mode.act("drag_person", [patient.id])
	assert_eq(sim.speed_index, 2, "starting to drag resumes time")
	assert_eq(patient.rescuer, player, "the player is dragging the downed person")
	assert_eq(o.try_break_drag(patient), "unavailable", "downed people cannot resist")
	assert_true(o.cot_occ.is_empty(), "general dragging does not reserve a cot")
	assert_true(sim.mode._left_click_walk(sim.map.tile_center(cot)), "clicking a cot issues a placement order")
	for i in 120:
		player.drive(sim.mode._auto_direction(), 0.05, 6.0)
		if patient.rescuer == null:
			break
	assert_eq(patient.tile, cot, "the patient was placed in the clicked cot")
	assert_eq(patient.rescuer, null, "placement releases the patient")
	assert_eq(o.care_requests.get(patient.id), cot, "Medicine Hall placement calls for treatment")
	assert_true(o.can_treat(doctor, patient), "the physician can take the case")
	doctor.tile = cot
	assert_true(o.start_treatment(doctor, patient), "the physician begins care")
	doctor._do_activity(12.0)
	assert_false(o.care_requests.has(patient.id), "treatment clears the request")
	H.stop(sim)


func test_drag_resistance_and_regular_beds() -> void:
	var sim = H.start(tree, 777)
	var o = sim.outdoors
	var patient = sim.mode.player
	var carrier = sim.by_id[o.gardener_id]
	var bed: Vector2i = patient.bed_tile
	patient.tile = bed
	carrier.tile = bed
	patient.asleep = false
	patient.skills["strength"] = 1.0
	carrier.skills["strength"] = 0.0
	_set_next_drag_roll(carrier.rng, 0.0, 0.15)
	assert_true(o.start_drag(carrier, patient), "an NPC can grab an awake player")
	_set_next_drag_roll(patient.rng, 0.0, 0.85)
	assert_eq(patient.available_action().get("kind"), "break_drag", "the player is offered a resistance action")
	for i in 10:
		sim.mode.act("interact", [patient.facing.x, patient.facing.y])
		if patient.rescuer == null:
			break
		sim.total_minutes += 3.0
	assert_eq(patient.rescuer, null, "an awake player can break free")
	assert_eq(carrier.rescue_patient, null, "a successful escape releases both people")
	_set_next_drag_roll(carrier.rng, 0.0, 0.15)
	assert_true(o.start_drag(carrier, patient), "the same action works for another drag")
	assert_true(o.place_dragged_in_bed(carrier, bed), "dragging works with ordinary beds")
	assert_eq(patient.activity, "nap", "the person rests in the bed")
	assert_true(o.care_requests.is_empty(), "ordinary beds do not create Medicine Hall requests")
	_set_next_drag_roll(patient.rng, 0.0, 0.85)
	assert_true(o.start_drag(patient, carrier), "the player can drag another person beside a bed")
	assert_eq(patient.available_action().get("kind"), "place_dragged", "Enter offers nearby bed placement")
	sim.mode.act("interact", [patient.facing.x, patient.facing.y])
	assert_eq(carrier.activity, "nap", "Enter places the person in the nearby bed")
	H.stop(sim)


func test_drag_contest_checks_strength_and_rerolls_every_two_tiles() -> void:
	var sim = H.start(tree, 777)
	var o = sim.outdoors
	var elder = sim.elders.elders[0]
	var target = sim.mode.player
	elder.tile = sim.map.BOARD_FRONT
	target.tile = elder.tile
	target.asleep = false
	target.skills["strength"] = 1.0
	elder.skills["strength"] = 0.0
	_set_next_drag_roll(elder.rng, 0.35, 0.65)
	assert_false(o.start_drag(elder, target), "the weaker character fails on a middling roll")
	elder.skills["strength"] = 1.0
	target.skills["strength"] = 0.0
	_set_next_drag_roll(elder.rng, 0.35, 0.65)
	assert_true(o.start_drag(elder, target), "the stronger character succeeds on the same roll range")
	var path: Array = sim.map.find_path(elder.tile, sim.map.WELL_SIDE)
	assert_gte(path.size(), 2, "there are enough tiles to test the repeat check")
	if path.size() >= 2:
		target.skills["strength"] = 1.0
		_set_next_drag_roll(target.rng, 0.0, 0.15)
		_set_next_drag_roll(sim.authority.rng, 0.0, 0.1)
		sim.elders.info[elder.id]["strictness"] = 0.9
		var face: float = target.face
		elder.path = path
		elder.move_progress = 1.0
		elder._walk(0.0)
		assert_eq(target.rescuer, elder, "no new check after only one tile")
		elder.move_progress = 1.0
		elder._walk(0.0)
		assert_eq(target.rescuer, null, "the second tile triggers the escape roll")
		assert_true(target.face < face, "a strict Elder can regard the escape as disrespect")
	H.stop(sim)


func test_strict_elder_drags_slacker_but_kind_elder_gives_an_order() -> void:
	var sim = H.start(tree, 777)
	var o = sim.outdoors
	var elder = sim.elders.elders[0]
	var target = sim.by_id[o.gardener_id]
	sim.total_minutes = float(sim.event_by_id("chores")["start"]) + 20.0
	elder.tile = sim.map.BOARD_FRONT
	target.tile = elder.tile
	target.job = "water"
	target.job_count = 0
	target.chores_done = false
	target.goal_key = "slack"
	sim.elders.info[elder.id]["strictness"] = 0.95
	elder.traits["kindness"] = 0.9
	assert_true(sim.authority.enforce_chores(elder, target), "a kind Elder intervenes verbally")
	assert_eq(target.goal_key, "chores", "the order sends an NPC back to work")
	assert_eq(elder.rescue_patient, null, "the order leaves the junior free to walk")
	target._abort()
	target.goal_key = "slack"
	elder.traits["kindness"] = 0.1
	elder.skills["strength"] = 1.0
	target.skills["strength"] = 0.0
	_set_next_drag_roll(sim.authority.rng, 0.0, 0.1)
	_set_next_drag_roll(elder.rng, 0.0, 0.1)
	assert_true(sim.authority.enforce_chores(elder, target), "the particularly strict Elder goes to fetch the junior")
	elder._next_step()
	assert_eq(target.rescuer, elder, "the Elder uses the shared drag mechanic")
	assert_eq(elder.path.back() if not elder.path.is_empty() else elder.tile, sim.map.WELL_SIDE,
		"the drag follows the junior's assigned water chore")
	H.stop(sim)


func _run_evacuation_plan(rescuer) -> void:
	for i in 35:
		if not rescuer.path.is_empty():
			rescuer._walk(1.0)
		elif not rescuer.plan.is_empty():
			rescuer._next_step()
		else:
			break


func test_emergency_fire_rescue_does_not_require_a_cot() -> void:
	var sim = H.start(tree, 777)
	var o = sim.outdoors
	var rescuer = sim.by_id[o.gardener_id]
	var patient = sim.mode.player
	var fire_tile: Vector2i = sim.map.BOARD_FRONT
	var pickup: Vector2i = o._beside(fire_tile)
	patient.tile = fire_tile
	rescuer.tile = pickup
	rescuer.traits["courage"] = 1.0
	patient.take_hit("cut", 1.0)
	assert_true(sim.env.ignite(fire_tile, "test fire", true), "the casualty is on a burning tile")
	sim.env.fire[sim.map.idx(fire_tile)] = 0.8
	for cot in o.cots:
		o.cot_occ[cot] = o.physician_id
	rescuer.reconsider()
	assert_eq(rescuer.goal_key, "w:evacuate:%d" % patient.id, "evacuation outranks fleeing for this rescuer")
	_set_next_drag_roll(rescuer.rng, 0.0, 0.9)
	_run_evacuation_plan(rescuer)
	assert_false(o._evacuation_danger(patient.tile, true), "the patient is set down clear of the fire")
	assert_eq(patient.rescuer, null, "the rescuer lets go once the patient is clear")
	assert_false(patient.tile in o.cots, "a full hall does not prevent evacuation")
	assert_true(o.care_requests.is_empty(), "a ground evacuation does not claim a medicine bed")
	H.stop(sim)


func test_emergency_beast_rescue_pulls_a_patient_out_of_reach() -> void:
	var sim = H.start(tree, 777)
	var o = sim.outdoors
	var rescuer = sim.by_id[o.gardener_id]
	var patient = sim.mode.player
	var starting_tile: Vector2i = sim.map.BOARD_FRONT
	sim.combat.summon_beast()
	sim.combat.beast.tile = starting_tile
	sim.combat.beast.state = "hunting"
	patient.tile = o._beside(starting_tile)
	rescuer.tile = patient.tile
	rescuer.traits["courage"] = 1.0
	patient.take_hit("cut", 1.0)
	rescuer.reconsider()
	assert_eq(rescuer.goal_key, "w:evacuate:%d" % patient.id, "a nearby beast prompts evacuation")
	_set_next_drag_roll(rescuer.rng, 0.0, 0.9)
	_run_evacuation_plan(rescuer)
	assert_gte(o._distance(patient.tile, starting_tile), 6, "the rescuer puts distance between victim and beast")
	assert_eq(patient.rescuer, null, "the rescuer sets the victim down")
	assert_true(o.cot_occ.is_empty(), "immediate evacuation does not reserve a cot")
	H.stop(sim)


func test_hostile_drag_sleep_and_distress_witnesses() -> void:
	var sim = H.start(tree, 777)
	var o = sim.outdoors
	var carrier = sim.by_id[o.gardener_id]
	var patient = sim.mode.player
	var listener = sim.by_id[o.physician_id]
	var place: Vector2i = patient.bed_tile
	carrier.tile = place
	patient.tile = place
	listener.tile = place
	listener.asleep = true
	patient.skills["strength"] = 1.0
	carrier.skills["strength"] = 0.0
	patient.asleep = true
	_set_next_drag_roll(carrier.rng, 0.55, 0.65)
	assert_true(o.start_drag(carrier, patient), "a difficult grab can succeed while the target is asleep")
	assert_true(patient.asleep, "the target remains asleep briefly during the drag")
	assert_false(o.call_during_drag(patient), "a sleeping target cannot shout")
	assert_eq(o.try_break_drag(patient), "unavailable", "the sleeper cannot immediately fight the grip")
	var route: Array = sim.map.find_path(place, sim.map.BOARD_FRONT)
	assert_gte(route.size(), 4, "the carrier has room to move the sleeper")
	if route.size() >= 4:
		carrier.path = route
		for i in 4:
			carrier.move_progress = 1.0
			carrier._walk(0.0)
		assert_false(patient.asleep, "after four tiles the person wakes")
		listener.tile = patient.tile
		var key := InputEventKey.new()
		key.keycode = KEY_H
		key.pressed = true
		assert_true(sim.mode.handle_input(key), "H calls for help during a hostile drag")
		assert_false(listener.asleep, "the cry wakes a nearby listener")
		assert_true(sim.word.incidents.any(func(inc): return inc["offence"] == "hostile_drag" and listener.id in inc["witnesses"]),
			"a listener who sees the drag enters the normal witness system")
	H.stop(sim)


func test_hostile_drag_rag_muffles_calls_and_is_spent() -> void:
	var sim = H.start(tree, 777)
	var o = sim.outdoors
	var carrier = sim.by_id[o.gardener_id]
	var patient = sim.mode.player
	var chest: Dictionary = sim.gear.containers.values().filter(func(c): return c["kind"] == "tool_chest")[0]
	carrier.tile = patient.tile
	patient.asleep = false
	assert_false(o.start_drag(carrier, patient, true, true), "the option requires an actual item")
	assert_true(sim.gear.take(carrier, chest["tile"], "wet_rag")["ok"], "the rag comes from the tool chest")
	_set_next_drag_roll(carrier.rng, 0.0, 0.15)
	assert_true(o.start_drag(carrier, patient, true, true), "the carrier can use the rag on a successful grab")
	assert_true(patient.muffled_drag, "this drag muffles the victim")
	assert_false(o.has_drag_cloth(carrier), "the rag has been used")
	assert_false(o.call_during_drag(patient), "a muffled victim cannot alert anyone by shouting")
	assert_eq(patient.available_action().get("kind"), "break_drag", "a muffled victim can still struggle")
	carrier._abort()
	assert_false(patient.muffled_drag, "muffling ends when the grip is released")
	H.stop(sim)


func test_night_blade_can_use_the_same_hostile_drag() -> void:
	var sim = H.start(tree, 777)
	var carrier = sim.by_id[sim.outdoors.gardener_id]
	var patient = sim.mode.player
	var hearts = sim.season.hearts
	carrier.tile = patient.bed_tile
	patient.tile = carrier.tile
	patient.asleep = true
	var hiding_place: Vector2i = sim.map.HIDE_SPOT
	var fallback := {"act": "strike"}
	var h: Dictionary = hearts._new_heart("night_blade", carrier)
	var knife: Dictionary = sim.gear.make("knife")
	assert_ne(sim.gear.receive(carrier,knife),"","the staged assassin owns a real knife")
	h["data"] = {"target": patient.id, "tries": 0,"knife_uid":knife.uid}
	hearts._goal(h, "strike", "Night Blade assignment")
	_set_next_drag_roll(carrier.rng, 0.0, 0.15)
	var next: Array = hearts._drag_night_target(h, carrier, patient, hiding_place, fallback)
	assert_eq(patient.rescuer, carrier, "the nighttime event starts the same drag")
	assert_true(patient.hostile_drag, "nighttime transport can trigger a distress call")
	assert_eq(next[0].get("walk") if not next.is_empty() else null, hiding_place, "the scripted event uses the existing hide spot")
	if patient.rescuer == carrier:
		carrier.tile = hiding_place
		patient.tile = hiding_place
		_set_next_drag_roll(sim.rng, 0.0, 0.05)
		hearts._finish_night_drag(h, carrier, patient, hiding_place)
		assert_true(patient.dead, "the existing Night Blade attack can resolve after transport")
		assert_eq(patient.killer, carrier, "the ordinary death and witness system gets the culprit")
		assert_true(hearts._is_done(h, "strike"), "the original Night Blade goal completes")
		assert_true(sim.gear.ground.get(carrier.tile,[]).any(func(it):return it.uid==knife.uid),"the actual knife was left at the attack tile")
	H.stop(sim)

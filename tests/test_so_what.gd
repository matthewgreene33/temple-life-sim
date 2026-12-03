# The "So what?" links: things that used to happen with no consequence now lead somewhere.
extends "res://tests/lib/test_case.gd"

const H := preload("res://tests/lib/sim_harness.gd")


func test_one_favour_meter_and_the_god_turning_away_ends_the_season() -> void:
	var sim = H.start(tree, 4242)
	var before: float = sim.season.favour
	sim.rituals.change_favour(-20.0, "test")
	assert_true(sim.season.favour < before - 0.05, "a rite's Favour change moves the Season's meter")
	assert_true(absf(sim.rituals.favour - (sim.season.favour * 200.0 - 100.0)) < 0.001, "both scales show the same meter")
	sim.rituals.god_turned_away = true
	sim.season._check_ruin()
	assert_true(sim.season.ended, "the god turning away ends the Season")
	H.stop(sim)


func test_no_punishment_for_chores_you_could_not_do() -> void:
	var sim = H.start(tree, 77)
	var d = sim.cast.filter(func(x): return x.role == "outer")[0]
	assert_false(sim.elders.excused(d), "a healthy disciple has no excuse")
	d.gone = true
	assert_true(sim.elders.excused(d), "away in the Reflection Cave: excused")
	d.gone = false
	sim.outdoors.medicine.catch(d, "cold", "test")
	assert_true(sim.elders.excused(d), "sick: excused")
	H.stop(sim)


func test_garden_harvest_reaches_the_kitchen() -> void:
	var sim = H.start(tree, 11)
	var g = sim.outdoors.garden
	var greens_before := 0.0
	for b in sim.kitchen.stores:
		if b["key"] == "greens":
			greens_before += float(b["qty"])
	g._to_kitchen("cabbage", 4)
	var greens_after := 0.0
	for b in sim.kitchen.stores:
		if b["key"] == "greens":
			greens_after += float(b["qty"])
	assert_true(greens_after > greens_before, "harvested cabbage goes into the kitchen stores")
	H.stop(sim)


func test_a_broken_incense_pact_brings_the_beast_back() -> void:
	var sim = H.start(tree, 99)
	var enc = sim.combat._get_encounter()
	enc.lore[12345] = {"title": "the Test Beast", "name": "Test Beast", "known": {}, "disproved": {}, "believed": "",
		"tame": 0.0, "visits": 1, "fate": "bargained", "pact": "incense", "base": "", "want": "incense",
		"pact_day": sim.day(), "pact_paid": false}
	sim.incense_lit = false
	enc.check_pacts()
	assert_eq(enc.lore[12345]["fate"], "escaped", "no incense breaks the pact")
	assert_true(enc.pending != null and int(enc.pending["seed"]) == 12345, "the same beast is coming back")
	H.stop(sim)


func test_each_season_is_its_own_world() -> void:
	var a = H.start(tree, 101)
	var gods_a: Array = a.world["pantheon"].map(func(g): return g["name"])
	H.stop(a)
	var b = H.start(tree, 202)
	var gods_b: Array = b.world["pantheon"].map(func(g): return g["name"])
	H.stop(b)
	assert_true(gods_a != gods_b, "a new Season brings a new pantheon")

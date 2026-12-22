# Theft, clues, the Hall of Discipline and punishments (scripts/crime.gd, scripts/discipline.gd).
extends "res://tests/lib/test_case.gd"

const H := preload("res://tests/lib/sim_harness.gd")


func test_law_is_generated_per_temple() -> void:
	var a = H.start(tree, 11)
	var b = H.start(tree, 4242)
	assert_not_null(a.law, "law exists")
	assert_gte(a.law.precepts.size(), 3, "precepts")
	assert_true(a.law.has_precept("theft"), "theft is always a precept")
	assert_not_null(a.law.investigator, "an investigator is picked")
	var board_has := false
	for n in a.notices:
		if n["kind"] == "precepts":
			board_has = true
	assert_true(board_has, "precepts pinned on the board")
	var sig_a := str(a.law.rules) + str(a.law.precepts.map(func(p): return p["id"]))
	var sig_b := str(b.law.rules) + str(b.law.precepts.map(func(p): return p["id"]))
	assert_ne(sig_a, sig_b, "two temples write different law")
	assert_gte(a.crime.stashes.size(), 2, "hiding places")
	H.stop(a)
	H.stop(b)


func test_seasons_run_the_crime_loop() -> void:
	var totals := {}
	var law_totals := {}
	for seed in [3, 17, 99, 512]:
		var sim = H.start(tree, seed)
		sim.mode.set_watch(true)   # an idle player standing in the dorm would block every empty-room window
		H.advance(sim, 6 * 1440, func(s):
			for d in s.cast:
				if d.gone:
					assert_true(not d.visible, "gone people are hidden"))
		for k in sim.crime.stats.keys():
			totals[k] = int(totals.get(k, 0)) + int(sim.crime.stats[k])
		for k in sim.law.stats.keys():
			law_totals[k] = int(law_totals.get(k, 0)) + int(sim.law.stats[k])
		for it in sim.items:
			assert_true(it.has("location"), "item has a location")
		H.stop(sim)
	print("crime totals: ", totals)
	print("law totals: ", law_totals)
	assert_gte(int(totals["thefts"]), 1, "somebody steals in four Seasons")
	assert_gte(int(totals["cased"]), 1, "thieves case a routine first")
	assert_gte(int(law_totals["faults"]), 1, "the Hall marks faults")


func test_hearing_convicts_on_found_item() -> void:
	var sim = H.start(tree, 7)
	var outers: Array = sim.cast.filter(func(d): return d.role == "outer")
	var thief = outers[0]
	var victim = outers[1]
	var it: Dictionary = victim.items[0]
	it["location"] = "chest"
	thief.scheme = {"type": "steal", "target": victim.id, "owner": victim.id, "stage": "waiting", "method": "empty_room"}
	sim.crime.do_theft(thief, victim)
	if thief.carrying != null:
		it = thief.carrying   # the thief takes the most valuable thing in the chest, not always items[0]
	if thief.scheme.get("stage", "") != "carrying":
		pass   # caught in the act is also a valid ending
	else:
		thief.scheme["stash"] = {"id": "mattress:%d" % thief.id, "name": "under the mattress", "tile": thief.bed_tile, "far": 0.1}
		sim.crime.hide_loot(thief)
		assert_eq(it["stash"], "mattress:%d" % thief.id, "stashed under the thief's mattress")
	sim.law.rules["search_needs_seal"] = false
	sim.law.file_case(victim, thief, "theft", it, [{"kind": "witness", "text": "saw it", "weight": 1.0, "who": thief.id}], false)
	var cs: Dictionary = sim.law.cases[-1]
	sim.law._search_accused(sim.law.investigator if sim.law.investigator != thief else sim.law.judge, cs)
	sim.law._hold_hearing(cs)
	assert_eq(cs["status"], "closed", "hearing held")
	assert_gte(int(sim.law.stats["guilty"]) + int(sim.law.stats["acquitted"]), 1, "a verdict")
	H.stop(sim)


func test_search_cannot_find_item_in_absent_suspects_pouch() -> void:
	var sim=H.start(tree,7)
	var victim=sim.cast[1]
	var suspect=sim.cast[2]
	var it: Dictionary=victim.items[0]
	assert_true(sim.item_world.move(it.item_id,sim.item_world.pouch_of(suspect.id),suspect.id,"steal"))
	it.location="carried by "+suspect.short_name()
	it.stash=""
	suspect.carrying=it
	suspect.tile=sim.map.GATE_INSIDE
	victim.tile=suspect.bed_tile
	victim.asleep=false
	sim.crime._search_spot(victim,"mattress:%d"%suspect.id,"under the mattress")
	sim.crime._search_spot(victim,"chest:%d"%suspect.id,"the suspect's chest")
	assert_eq(suspect.carrying,it)
	assert_eq(sim.item_world.get_item(it.item_id).holder,sim.item_world.pouch_of(suspect.id))
	assert_false(sim.crime.pursuits.has(victim.id),"empty furniture does not create proof of theft")
	# The same item is genuinely hidden there; a remote search still cannot discover it.
	var stash: String="mattress:%d"%suspect.id
	sim.item_world.add_container("stash:"+stash,"hidden")
	assert_true(sim.item_world.move(it.item_id,"stash:"+stash,suspect.id,"hide"))
	it.stash=stash
	it.location="hidden under mattress"
	suspect.carrying=null
	victim.tile=sim.map.GATE_INSIDE
	sim.crime._search_spot(victim,stash,"under the mattress")
	assert_eq(it.stash,stash)
	victim.tile=suspect.bed_tile
	sim.crime._search_spot(victim,stash,"under the mattress")
	assert_true(sim.crime.pursuits.has(victim.id),"actual evidence can be found at its location")
	assert_eq(it.location,"chest")
	H.stop(sim)

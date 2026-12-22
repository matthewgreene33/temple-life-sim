extends "res://tests/lib/test_case.gd"
## Places where two systems must agree about the same event (the cross-system audit).

const H := preload("res://tests/lib/sim_harness.gd")


func _outer(sim, skip := []):
	for d in sim.cast:
		if d.role == "outer" and not skip.has(d):
			return d
	return null


func test_array_break_gets_the_seal_ending_and_one_blame() -> void:
	var sim := H.start(tree, 4242)
	sim.structures.array._break_seal(-1)
	assert_eq(sim.season.ending["cause"], "seal", "seal ending")
	assert_eq(sim.season.ending["title"], sim.season.RUINS["seal"]["title"], "seal title")
	var joined := "\n".join(H.plain_feed(sim))
	assert_false("blames The Chronicle" in joined, "blame said once")
	H.stop(sim)


func test_burned_main_hall_gets_the_fire_ending() -> void:
	var sim := H.start(tree, 4242)
	for y in sim.map.H:
		for x in sim.map.W:
			if sim.map.room_at(Vector2i(x, y)) == "buddha_hall":
				sim.env.ignite(Vector2i(x, y), "test", true, null)
	for i in 1440:
		H.advance(sim, 1)
		if not sim.season.ending.is_empty():
			break
	assert_eq(sim.season.ending.get("cause", ""), "fire", "fire ending")
	H.stop(sim)


func _theft(sim) -> Array:
	H.advance(sim, 600)
	var victim = null
	for d in sim.cast:
		if d.role == "outer" and not sim.crime._chest_loot(d).is_empty():
			victim = d
			break
	var thief = _outer(sim, [victim])
	var it: Dictionary = sim.crime._chest_loot(victim)[0]
	thief._abort()
	thief.tile = victim.bed_tile
	thief.scheme = {"type": "steal", "target": victim.id}
	sim.crime.do_theft(thief, victim, int(it["id"]))
	sim.law.file_case(victim, thief, "theft", it, [{"kind": "witness", "text": "saw it", "weight": 3.0}], false)
	return [thief, victim, it, sim.law.cases[-1]]


func test_a_theft_judged_by_an_elder_is_not_heard_again() -> void:
	var sim := H.start(tree, 4242)
	var t := _theft(sim)
	var elder = null
	for d in sim.cast:
		if sim.word.is_authority(d):
			elder = d
			break
	elder.traits["honesty"] = 1.0   # an honest Elder does not bury it
	sim.word.witness(elder, t[0], "theft", "taking the thing", t[1], {"item_id": t[2]["id"]})
	var case_id: int = sim.word.cases[-1]["id"]
	sim.word._judge(elder, case_id, true)   # judged at once, not after a walk whose length varies
	var after_elder: int = sim.law.sentences.get(t[0].id, []).size()
	assert_true(bool(t[3]["rec"].get("judged", false)), "the Elder judged the theft")
	var n: int = sim.feed.size()
	t[3]["status"] = "ready"
	sim.law._hold_hearing(t[3])
	assert_eq(sim.law.sentences.get(t[0].id, []).size(), after_elder, "no second sentence from the Hall")
	assert_false("Hall of Discipline sits" in "\n".join(H.plain_feed(sim).slice(n)), "no second hearing")
	H.stop(sim)


func test_a_returned_item_still_gets_its_hearing() -> void:
	var sim := H.start(tree, 4242)
	var t := _theft(sim)
	sim.crime.record_for(t[2])["resolved"] = true   # someone found the stash and gave it back; nobody was judged
	var n: int = sim.feed.size()
	t[3]["status"] = "ready"
	sim.law._hold_hearing(t[3])
	var joined := "\n".join(H.plain_feed(sim).slice(n))
	assert_true("Hall of Discipline sits" in joined, "the hearing is held")
	assert_false("did not do it" in joined, "the real thief is not called innocent")
	assert_false("walks free." in joined and not "(They did it.)" in joined, "an acquittal still knows the truth")
	H.stop(sim)


func test_hall_merit_penalty_reaches_exam_merit() -> void:
	var sim := H.start(tree, 4242)
	var d = _outer(sim)
	d.merit = 6.0
	sim.law._sentence(d, "grave", "test")
	assert_eq(d.merit, 1.0, "grave fault costs 5 real merit")
	H.stop(sim)


func test_meals_and_chats_spread_mind_rumours() -> void:
	var sim := H.start(tree, 4242)
	var a = _outer(sim)
	var b = _outer(sim, [a])
	var c = _outer(sim, [a, b])
	var key := "test:rumour"
	a.mind.beliefs[key] = {"key": key, "kind": "rumour", "about": c.id, "partner": -1, "action": "", "level": 0, "truth": true,
		"secret": false, "juicy": 1.0, "valence": 0.2, "source": "saw it", "day": 1, "text": "{who} sings in the bath"}
	a.traits["sociability"] = 1.0
	b.rel_to(a.id)["affection"] = 1.0   # b believes a
	for i in 40:
		sim.share_gossip(a, b)
	assert_true(b.mind.beliefs.keys().any(func(k): return str(k).begins_with(key)), "the rumour reached the listener")
	H.stop(sim)

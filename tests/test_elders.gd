# Elders: a variable number per temple, inspection rounds, summons and strictness-scaled discipline.
extends "res://tests/lib/test_case.gd"

const H := preload("res://tests/lib/sim_harness.gd")


func test_elder_count_varies_and_is_shown() -> void:
	var counts := {}
	for seed in [11, 22, 33, 44, 55, 66, 77, 88]:
		var sim = H.start(tree, seed)
		var n: int = sim.elders.elders.size()
		counts[n] = true
		assert_between(float(n), 1.0, 4.0, "seed %d: 1 to 4 Elders" % seed)
		assert_eq(sim.cast.size(), 13, "seed %d: cast size unchanged" % seed)
		var inspectors := 0
		for e in sim.elders.elders:
			assert_eq(e.rank_level, 3, "Elders have Elder rank")
			assert_between(sim.elders.strictness(e), 0.0, 1.0, "strictness in range")
			if bool(sim.elders.info[e.id]["inspects"]):
				inspectors += 1
		assert_gte(inspectors, 1, "someone walks inspection rounds")
		assert_true("The Elders" in sim.elders.roster_text(), "temple overview lists them")
		H.stop(sim)
	assert_gte(counts.size(), 2, "the number of Elders differs between temples")


func test_skipped_chore_is_summoned_and_disciplined() -> void:
	var sim = H.start(tree, 33)
	var culprit = null
	for d in sim.cast:
		if d.role == "outer" and d.rank_level == 0 and d.job != "" and not sim.elders.is_elder(d) and d.get("controlled") != true:
			culprit = d
			break
	assert_true(culprit != null, "found someone with a chore")
	H.advance(sim, 1000 - int(sim.minute_of_day()))
	var text := "\n".join(PackedStringArray(H.plain_feed(sim)))
	# Whether a round happens on day 1 depends on the seed's Elders; allow a few days.
	var extra_days := 0
	while not ("inspection round" in text) and extra_days < 3:
		H.advance(sim, 1440)
		extra_days += 1
		text = "\n".join(PackedStringArray(H.plain_feed(sim)))
	assert_true("inspection round" in text, "an Elder walked a round")
	# Force a clear offence and run the judgement directly, for every strictness.
	var elder = sim.elders.elders[0]
	culprit.chores_done = false
	sim.elders.summons.erase(culprit.id)
	sim.elders._issue_summons(elder, culprit, "did not dust", 0)
	var c: Dictionary = sim.elders.summons[culprit.id]
	sim.elders._sentence(elder, culprit, c, true)
	assert_true(bool(c["judged"]), "case judged")
	assert_gte(int(sim.elders.records[culprit.id]["offences"]), 1, "offence recorded")
	assert_true("sentences" in "\n".join(PackedStringArray(H.plain_feed(sim))), "sentence reported in the feed")
	H.stop(sim)


func test_stricter_elders_punish_harder() -> void:
	var sim = H.start(tree, 33)
	var e = sim.elders.elders[0]
	var victim = null
	for d in sim.cast:
		if d.role == "outer" and not sim.elders.is_elder(d) and d.get("controlled") != true:
			victim = d
			break
	var results := []
	for s in [0.05, 0.95]:
		sim.elders.info[e.id]["strictness"] = s
		var before := 0.0
		for k in victim.wounds.keys():
			before += float(victim.wounds[k])
		victim.merit = 10.0
		sim.elders.summons.erase(victim.id)
		sim.elders.records.erase(victim.id)
		sim.elders._issue_summons(e, victim, "left firewood unchopped", 0)
		sim.elders._sentence(e, victim, sim.elders.summons[victim.id], false)
		results.append(10.0 - victim.merit)
	assert_true(results[1] > results[0], "a harsh Elder takes more merit than a lenient one")
	H.stop(sim)

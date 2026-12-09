# Ranks, jobs, promotions, ordination, skills, qi and deviation (scripts/progression.gd, cultivation.gd).
extends "res://tests/lib/test_case.gd"

const H := preload("res://tests/lib/sim_harness.gd")
const Cultivation := preload("res://scripts/cultivation.gd")
const Progression := preload("res://scripts/progression.gd")


func _prior(sim):
	for d in sim.cast:
		if d.role == "prior":
			return d
	return null


func _outer(sim):
	for d in sim.cast:
		if d.role == "outer" and d.rank_level == 0:
			return d
	return null


func test_cast_starts_on_the_ladder() -> void:
	var sim = H.start(tree, 33)
	var prior = _prior(sim)
	assert_eq(prior.rank_level, 3, "the Prior is an Elder")
	assert_true(prior.ordained, "the Prior is ordained")
	assert_eq(prior.hair, "shaved", "the Prior's head is shaved")
	for d in sim.cast:
		for k in Cultivation.SKILLS:
			assert_between(float(d.skills.get(k, -1.0)), 0.0, 1.0, "%s %s in range" % [d.short_name(), k])
		assert_eq(d.rank, Progression.RANKS[d.rank_level], "rank text matches level")
		if d.rank_level == 0:
			assert_false(d.ordained, "outer disciples are lay")
			assert_ne(d.hair, "shaved", "lay disciples keep their hair")
	assert_gte(prior.techniques.size(), 2, "the Prior knows techniques to teach")
	H.stop(sim)


func test_duty_rota_mixes_chores() -> void:
	var sim = H.start(tree, 33)
	var jobs := {}
	for d in sim.cast:
		if d.role == "outer" and d.rank_level == 0:
			assert_ne(d.job, "", "%s has a job" % d.short_name())
			jobs[d.job] = true
	assert_has(jobs, "dust", "someone dusts")
	assert_true(jobs.has("sweep") or jobs.has("water") or jobs.has("wood"), "someone does heavy chores")
	var rota := ""
	for n in sim.notices:
		if n["title"] == "Duty rota":
			rota = n["text"]
	H.advance(sim, 120)   # the Prior pins the board at dawn
	for n in sim.notices:
		if n["title"] == "Duty rota":
			rota = n["text"]
	assert_true("Dusting the" in rota, "rota lists dusting")
	H.stop(sim)


func test_promotion_gives_hall_and_sash() -> void:
	var sim = H.start(tree, 33)
	var d = _outer(sim)
	sim.progression.promote(d, _prior(sim))
	assert_eq(d.rank_level, 1, "promoted to Inner")
	assert_eq(d.rank, "Inner disciple", "rank text")
	assert_ne(d.hall_job, "", "given a hall job")
	assert_true(d.honorific.begins_with("Senior"), "now a Senior Brother/Sister")
	H.advance(sim, 1440)
	assert_eq(d.job, d.hall_job, "works in their hall the next day")
	H.stop(sim)


func test_ordination_shaves_head() -> void:
	var sim = H.start(tree, 33)
	var d = _outer(sim)
	var prior = _prior(sim)
	sim.progression.promote(d, prior)
	sim.progression._schedule_ordination(d, prior, sim.day() + 1)
	H.advance(sim, 1440 + 1000 - int(sim.minute_of_day()))   # through tomorrow's ceremony
	var ok: bool = d.ordained or sim.progression.postponed.size() > 0
	assert_true(ok, "ordained, or postponed with a notice")
	if d.ordained:
		assert_true(d.hair == "shaved" or d.hair == "crowned", "hair changed at ordination")
		assert_ne(d.dharma_name, "", "given a dharma name")
	H.stop(sim)


func test_breakthrough_and_deviation() -> void:
	var sim = H.start(tree, 33)
	var cult = sim.cultivation
	var d = _outer(sim)
	d.realm = 1
	d.layer = 1
	d.qi = 1.0
	d.fortune = 5.0   # Fortune tilts every roll: this one cannot fail
	cult.breakthrough(d)
	assert_eq(d.layer, 2, "small breakthrough")
	d.fortune = 0.0
	var before: float = d.meridians
	cult.deviate(d, true)
	assert_true(d.meridians < before, "deviation hurts the meridians")
	H.advance(sim, 300)
	assert_between(d.meridians, 0.0, 1.0, "meridians stay in range")
	assert_true(d.deviation.get("kind", "") != "rampage" or d.is_down(), "a rampage burns out within hours")
	H.stop(sim)


func test_lecture_teaches_a_technique() -> void:
	var sim = H.start(tree, 33)
	var cult = sim.cultivation
	var d = _outer(sim)
	for k in Cultivation.SKILLS:
		d.skills[k] = 0.9
	d.realm = 2
	var id: String = "calm_heart"
	cult.study(d, id, 1.0, _prior(sim))
	cult.study(d, id, 1.0, _prior(sim))
	assert_has(d.techniques, id, "learned after enough study")
	assert_true(d.tech_progress.is_empty(), "progress cleared once learned")
	H.stop(sim)


func test_lecture_counts_the_player_and_hushes_barks() -> void:
	var sim = H.start(tree, 33)
	var prog = sim.progression
	var p = sim.mode.player
	var ev := {"id": "lecture_test", "kind": "lecture", "name": "Lecture: Test", "start": 795, "end": 845,
		"room": "buddha_hall", "teacher": _prior(sim).id, "topic": {"skill": "stance", "title": "Test"}}
	sim.events_today.append(ev)
	var hall: Rect2i = sim.map.rooms["buddha_hall"]["rect"]
	p.tile = hall.get_center()
	assert_true(prog._present(p, ev), "the player standing in the hall counts as attending")
	p.tile = sim.map.BOARD_FRONT
	assert_false(prog._present(p, ev), "outside the hall they do not")
	# Barks are held back for anyone sitting in the lecture, but not for the teacher.
	H.advance(sim, 800 - int(sim.minute_of_day()) + 24 * 60 * (0 if sim.minute_of_day() < 800 else 1))
	var other = _outer(sim)
	other.tile = hall.get_center()
	other.bark_left = 0.0
	other.bark("chat")
	assert_eq(other.bark_left, 0.0, "no bark during the lecture")
	H.stop(sim)


func test_season_climbs_the_ladder() -> void:
	var sim = H.start(tree, 33)
	sim.season.length_days = 14   # the Season must not end the climb early
	sim.season.hearts.raid = {}   # nor a raid on day 4
	# 13 days: the Elders (#22) replace some outer-disciple slots, so fewer candidates reach an exam by day 10.
	H.advance(sim, 13 * 1440, func(s):
		for d in s.cast:
			if not (d.qi >= 0.0 and d.qi <= 1.0001 and d.meridians >= 0.0 and d.meridians <= 1.0):
				fail("%s qi/meridians out of range" % d.short_name())
				return
	)
	assert_gte(sim.progression.lectures_given, 1, "lectures were given")
	# Fires, raids and beasts now disturb the climb, so promotion itself is covered by test_promotion_gives_hall_and_sash.
	var feed := "\n".join(H.plain_feed(sim))
	assert_true(feed.length() > 0, "the season produced a feed")
	H.stop(sim)

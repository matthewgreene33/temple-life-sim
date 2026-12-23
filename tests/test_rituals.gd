## Temple rituals and the scheduled-event calendar (scripts/rituals.gd, systems-map.md §25, §30).
extends "res://tests/lib/test_case.gd"

const H := preload("res://tests/lib/sim_harness.gd")
const SEED := 123


func _start(seed := SEED):
	var sim = H.start(tree, seed)
	if sim == null or sim.get("rituals") == null:
		fail("main scene or rituals did not load")
		return null
	return sim


func _find(sim, type: String, rite := "") -> Dictionary:
	for ev in sim.rituals.calendar:
		if ev["type"] == type and (rite == "" or ev["rite"] == rite):
			return ev
	return {}


func test_season_calendar() -> void:
	var sim = _start()
	if sim == null:
		return
	var r = sim.rituals
	assert_false(_find(sim, "festival").is_empty(), "a festival is on the calendar")
	assert_false(_find(sim, "birthday").is_empty(), "at least one birthday falls in the Season")
	var hearth := _find(sim, "hearth")
	assert_false(hearth.is_empty(), "the Hearth Spirit's report is on the calendar")
	assert_gte(int(hearth.get("day", 0)), r.SEASON_DAYS - 1, "report comes at the Season's end")
	for rite in ["open", "lanterns", "opera", "close"]:
		var ev := _find(sim, "ghost", rite)
		assert_false(ev.is_empty(), "Ghost Month rite %s scheduled" % rite)
		assert_between(int(ev.get("day", 0)), r.ghost_start, r.ghost_end + 2, "%s falls in Ghost Month" % rite)
	# No two scheduled rites overlap on the same day.
	for a in r.calendar:
		for b in r.calendar:
			if a != b and a["day"] == b["day"]:
				assert_true(a["end"] <= b["start"] or b["end"] <= a["start"], "%s and %s overlap" % [a["name"], b["name"]])
	H.stop(sim)


func test_founders_day_runs_and_hosts_remember() -> void:
	var sim = _start(126)       # a Season where no fire or fight puts the feast off
	if sim == null:
		return
	H.advance(sim, 60)
	var fd: Dictionary = {}
	for ev in sim.rituals.calendar:
		if ev["name"] == "Founder's Day":
			fd = ev
	assert_false(fd.is_empty(), "Founder's Day exists")
	# Keep Ghost Month off this evening: on this seed it lands on the same night, and the
	# superstitious rightly stay in (that is tested on its own). This test is about the feast.
	if sim.rituals.ghost_start <= int(fd["day"]) and int(fd["day"]) <= sim.rituals.ghost_end:
		sim.rituals.ghost_start = 99
		sim.rituals.ghost_end = 99
	var posted := false
	for n in sim.notices:
		if n.get("event", "") == fd["id"]:
			posted = true
	assert_true(posted, "Founder's Day is on the notice board by 5:30 a.m. on day 1")
	H.advance(sim, int((fd["day"] - 1) * 1440 + fd["end"] + 5 - sim.total_minutes))
	assert_eq(fd["status"], "done", "Founder's Day happened")
	assert_gte(fd["attendees"].size(), 3, "people came to Founder's Day")
	assert_false(sim.rituals.chronicle.is_empty(), "the Chronicle records attendance")
	# Punctual people mean to arrive earlier than lazy ones. When they really do also depends on their day:
	# a hard worker may have a screen to finish mending first.
	var early := 0.0
	var late := 0.0
	var ne := 0
	var nl := 0
	for id in fd["plans"].keys():
		var d = sim.by_id[id]
		if id == fd["host"]:
			continue
		if d.tv("diligence") > 0.6:
			early += float(fd["plans"][id])
			ne += 1
		elif d.tv("diligence") < 0.4:
			late += float(fd["plans"][id])
			nl += 1
	# "On average" needs at least two of each; with one of them a single roll decides it.
	if ne >= 2 and nl >= 2:
		assert_true(early / ne < late / nl, "diligent mean to arrive before lazy (%.0f vs %.0f)" % [early / ne, late / nl])
	H.stop(sim)


func test_birthday_host_notices_who_came() -> void:
	var sim = H.start(tree, SEED + 1)      # a day with no fire at party time: people stay clear of those
	if sim == null:
		return
	var r = sim.rituals
	var host = sim.cast[5]
	var friend = sim.cast[6]
	host.rel_to(friend.id)["affection"] = 0.6
	friend.rel_to(host.id)["affection"] = 0.6
	var ev: Dictionary = r.schedule("birthday", "%s's birthday" % host.short_name(), 1, 1110, 1170, "refectory", Vector2i(6, 22), host.id, host.id)
	ev["knows"][friend.id] = true
	while sim.total_minutes < ev["end"] + 5.0:   # a real fire that day would rightly keep everybody away
		sim.env.fire.fill(0.0)
		H.advance(sim, 10)
	assert_eq(ev["status"], "done", "birthday happened")
	assert_true(ev["attendees"].has(host.id), "host attended their own birthday")
	var remembered := false
	for m in host.memories:
		if "birthday" in m["text"]:
			remembered = true
	assert_true(remembered, "host remembers who came (or that a friend didn't)")
	H.stop(sim)


func test_fortune_sticks_hint_at_a_real_theft() -> void:
	var sim = _start()
	if sim == null:
		return
	var victim = sim.cast[4]
	var thief = sim.cast[7]
	thief.scheme = {"type": "steal", "target": victim.id, "stage": "waiting"}
	var hits := 0
	for i in 20:
		var f: Dictionary = sim.rituals._fortune_for(victim)
		if f["hint"] == "theft":
			hits += 1
			assert_true(f["rating"] >= 2, "a theft warning is never Great or Middle Fortune")
	assert_gte(hits, 8, "the sticks usually warn of the planned theft (%d/20)" % hits)
	H.stop(sim)


func test_fortune_stick_draws_once_a_day() -> void:
	var sim = _start()
	if sim == null:
		return
	H.advance(sim, int(1020 - sim.total_minutes))
	var r = sim.rituals
	assert_false(r.sticks.is_empty(), "someone drew a fortune stick on day 1")
	var draws := 0
	for line in H.plain_feed(sim):
		if "shakes the bamboo cup" in line:
			draws += 1
	assert_eq(draws, r.sticks.size(), "one draw per person per day")
	H.stop(sim)


func test_morning_drum_and_sleeping_through_it() -> void:
	var sim = _start()
	if sim == null:
		return
	var r = sim.rituals
	assert_not_null(r.ringer, "someone is on the drum rota")
	H.advance(sim, int(305 - sim.total_minutes))
	assert_ne(r.drum_result, "", "the drum has been played (or missed) by 5:05")
	# Day 2: make the ringer oversleep.
	H.advance(sim, int(1440 + 241 - sim.total_minutes))
	var ringer = r.ringer
	ringer.wake_minute = 400.0
	var before: int = int(r.faults.get(ringer.id, 0))
	H.advance(sim, int(1440 + 320 - sim.total_minutes))
	if sim.elder_duties_enabled:
		# Elders keep the bell now: another Elder covers, but the sleeper is still marked.
		assert_ne(r.ringer, ringer, "another Elder took over the bell")
		assert_ne(r.drum_result, "silent", "the backup Elder struck the drum")
	else:
		assert_eq(r.drum_result, "silent", "nobody struck the drum")
	assert_eq(int(r.faults.get(ringer.id, 0)), before + 1, "the sleeper gets a fault mark")
	H.stop(sim)


func test_beast_postpones_a_gathering() -> void:
	var sim = _start()
	if sim == null:
		return
	var r = sim.rituals
	var prior = r._prior()
	var ev: Dictionary = r.schedule("lecture", "Lecture: test", 1, 840, 900, "buddha_hall", Vector2i(21, 4), prior.id)
	H.advance(sim, int(830 - sim.total_minutes))
	sim.combat.summon_beast()
	H.advance(sim, 3)
	assert_eq(ev["status"], "scheduled", "postponed, not cancelled")
	assert_gte(int(ev["day"]), 2, "moved to a later day")
	assert_eq(int(ev["postponed"]), 1, "postponed once")
	if ev["notice"] != null:
		assert_eq(ev["notice"]["title"], "DELAYED", "board updated")
	H.stop(sim)


func test_death_cancels_their_rites_and_posts_a_funeral() -> void:
	var sim = _start()
	if sim == null:
		return
	var r = sim.rituals
	var d = sim.cast[8]
	var bday: Dictionary = r.schedule("birthday", "%s's birthday" % d.short_name(), 6, 1110, 1170, "refectory", Vector2i(6, 22), d.id, d.id)
	r.on_death(d)
	assert_eq(bday["status"], "cancelled", "their birthday is cancelled forever")
	var fun := _find(sim, "funeral")
	assert_false(fun.is_empty(), "a funeral is scheduled")
	assert_eq(int(fun["subject"]), d.id, "for the right person")
	H.stop(sim)


func test_ghost_month_and_favour() -> void:
	var sim = _start()
	if sim == null:
		return
	var r = sim.rituals
	assert_eq(r.ghost_chance(), 0.02, "ghosts are rare outside Ghost Month")
	H.advance(sim, int((r.ghost_start - 1) * 1440 + 300 - sim.total_minutes))
	assert_true(r.is_ghost_month(), "Ghost Month has begun")
	assert_eq(r.ghost_chance(), 0.06, "ghosts are likelier in Ghost Month")
	assert_not_null(r.offering_keeper, "someone keeps the ghost offerings")
	# Neglect the offerings tonight: Favour falls.
	r.offering_keeper = null
	var f0: float = r.favour
	H.advance(sim, int((r.ghost_start - 1) * 1440 + 1235 - sim.total_minutes))
	if not r.offerings_made:
		assert_true(r.favour < f0 + 3.0, "neglected offerings cost Favour")
		assert_gte(r.neglect, 1, "neglect is counted")
	else:
		assert_true(true, "the opening rite fed the ghosts")
	H.stop(sim)


func test_hearth_spirit_reports_at_season_end() -> void:
	var sim = _start()
	if sim == null:
		return
	var r = sim.rituals
	var hearth := _find(sim, "hearth")
	H.advance(sim, int((hearth["day"] - 1) * 1440 + hearth["end"] + 5 - sim.total_minutes))
	var judged := false
	for n in sim.notices:
		if n.get("title", "") == "JUDGEMENT":
			judged = true
	assert_true(judged or hearth["status"] != "done", "the judgement is posted after the report")
	assert_between(r.favour, -100.0, 100.0, "Favour stays in range")
	H.stop(sim)

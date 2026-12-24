# tests/test_why.gd: the Why Scroll keeps real reasons and changes nothing by doing so.
extends "res://tests/lib/test_case.gd"

const H := preload("res://tests/lib/sim_harness.gd")
const Why := preload("res://scripts/why/why.gd")
const GameSetup := preload("res://scripts/game_setup.gd")

const PLAIN := ["chat", "train", "spar", "board", "well", "wander", "chores", "slack"]


func _sum(parts: Array) -> float:
	var s := 0.0
	for p in parts:
		s += float(p[0])
	return s


## The reasons shown must be the sum the game really compared, or the scroll is telling stories.
func test_reasons_add_up_to_the_score() -> void:
	var sim = H.start(tree, 4242)
	var checked := 0
	var minds := 0
	for hour in 36:
		H.advance(sim, 60)
		for d in sim.cast:
			if d.down or d.fight != null or sim.is_night_for(d):
				continue
			var cands: Array = d.candidates()
			var chores: bool = sim.events_today.any(func(ev): return ev.kind == "chores" and sim.minute_of_day() >= ev.start and sim.minute_of_day() < ev.end)
			for c in cands:
				if c.key in PLAIN:
					var want: float = _sum(Why.reasons(d, c.key))
					if chores and not c.key in ["chores", "slack"]:
						want *= 0.6
					if c.key == "chat" and c.score > 0.85 and want < 0.85:
						continue   # somebody they want to speak to
					assert_true(absf(want - c.score) < 0.001, "%s %s: parts %.3f, score %.3f" % [d.short_name(), c.key, want, c.score])
					checked += 1
				elif c.key.begins_with("mind:") and not c.key.begins_with("mind:join:"):
					var total: float = _sum(Why.reasons(d, c.key))
					# The mind caps scores by day, so parts may only run over the top.
					assert_true(total >= c.score - 0.001, "%s %s: parts %.3f, score %.3f" % [d.short_name(), c.key, total, c.score])
					if c.score < 0.85:
						assert_true(absf(total - c.score) < 0.001, "%s %s: parts %.3f, score %.3f" % [d.short_name(), c.key, total, c.score])
					minds += 1
	assert_true(checked > 50, "checked %d plain goals" % checked)
	assert_true(minds > 50, "checked %d mind goals" % minds)
	H.stop(sim)


func test_feelings_and_choices_are_recorded_and_readable() -> void:
	var sim = H.start(tree, 4242)
	H.advance(sim, 2 * 1440)
	var bonds := 0
	var chosen := 0
	var said := 0
	for d in sim.cast:
		for other in d.history.keys():
			if not sim.by_id.has(other):
				continue
			var page: Dictionary = Why.page(sim, "why:bond:%d:%d" % [d.id, other])
			assert_true(page.text.contains("What built this"), page.title)
			bonds += 1
			for e in d.history[other]:
				if not e.then.is_empty():
					said += 1
					assert_true(not Why.page(sim, "why:then:%d:%d:%d" % [d.id, other, e.n]).is_empty(), "the other side's reasons")
		if not d.choice.is_empty():
			chosen += 1
			assert_true(Why.page(sim, "why:doing:%d" % d.id).text != "", "a page for what they do")
		assert_true(Why.page(sim, "why:trait:%d:pride" % d.id).text.contains("is"), "a trait page")
	assert_true(bonds > 10, "%d pairs with a record" % bonds)
	assert_true(chosen > 5, "%d with a recorded choice" % chosen)
	assert_true(said > 0, "some entries lead on to the other's reasons")
	H.stop(sim)


func test_the_panel_opens_and_closes_the_scroll() -> void:
	var sim = H.start(tree, 4242)
	sim.mode.set_watch(true)
	sim.set_all_seeing(true)
	H.advance(sim, 600)
	var d = sim.cast[0]
	sim.select(d)
	var panel = sim.ui.inspect
	assert_true(panel.body.text.contains("why:doing:%d" % d.id), "the sheet offers why")
	panel.open_why("why:doing:%d" % d.id)
	assert_true(panel.body.text.contains("why:back"), "a page with a way back")
	panel.open_why("why:back")
	assert_true(panel.body.text.contains("Right now"), "back on the sheet")
	sim.set_all_seeing(false)
	assert_true(not panel.body.text.contains("why:"), "no why without All-seeing")
	H.stop(sim)


func _with_history(years: int) -> Node:
	GameSetup.reset()
	GameSetup.active = true
	GameSetup.history_years = years
	return H.start(tree, 4242)


func test_history_is_a_chain_of_causes() -> void:
	var sim = _with_history(30)
	var by_id := {}
	for e in sim.annals:
		assert_true(not by_id.has(e.id), "each event has its own number")
		by_id[e.id] = e
	var caused := 0
	var longest := 0
	var depth := {}
	var order: Array = sim.annals.duplicate()
	order.sort_custom(func(a, b): return a.ago > b.ago if a.ago != b.ago else a.id < b.id)
	for e in order:
		var deep := 0
		for c in e.causes:
			assert_true(by_id.has(c), "a cause that happened")
			assert_true(by_id[c].ago >= e.ago, "causes come first: %s / %s" % [by_id[c].text, e.text])
			deep = maxi(deep, int(depth.get(c, 0)) + 1)
		depth[e.id] = deep
		longest = maxi(longest, deep)
		if not e.causes.is_empty():
			caused += 1
	assert_true(caused > 15, "%d events came from earlier ones" % caused)
	assert_true(longest >= 3, "the longest chain is %d steps" % longest)
	var linked := 0
	for d in sim.cast:
		assert_true(Why.page(sim, "why:life:%d" % d.id).text != "", "their years")
		for o in d.history:
			for entry in d.history[o]:
				if entry.event >= 0:
					linked += 1
					assert_true(by_id[entry.event].who.has(d.id), "%s was in it: %s" % [d.short_name(), by_id[entry.event].text])
	assert_true(linked > 10, "%d feelings lead back to an event" % linked)
	for e in sim.annals:
		assert_true(not Why.page(sim, "why:event:%d" % e.id).is_empty(), e.text)
	H.stop(sim)


func test_the_annals_open_in_the_scroll() -> void:
	var sim = _with_history(20)
	sim.mode.set_watch(true)
	sim.set_all_seeing(true)
	sim.show_temple_info()
	var panel = sim.ui.inspect
	assert_true(panel.body.text.contains("why:event:"), "the annals are links")
	panel.open_why("why:event:%d" % sim.annals[-1].id)
	assert_true(panel.body.text.contains("why:back"), "an event page")
	panel.open_why("why:back")
	assert_true(panel.body.text.contains("The annals"), "back to the temple page")
	H.stop(sim)


## One cause that pushed a feeling both ways is one line, and old things are dated and in order.
func test_past_changes_are_netted_and_dated() -> void:
	var sim = _with_history(20)
	var e: Dictionary = sim.annals.filter(func(x): return x.ago > 1)[0]
	var list := [
		{"n": 1, "day": 0, "key": "affection", "delta": 0.1, "why": "between our families: a debt", "times": 1, "event": -1, "then": {}},
		{"n": 2, "day": 0, "key": "affection", "delta": 0.2, "why": "saved my life, %d years ago" % e.ago, "times": 1, "event": e.id, "then": {}},
		{"n": 3, "day": 1, "key": "affection", "delta": 0.2, "why": "said a thing", "times": 1, "event": -1, "then": {}},
		{"n": 4, "day": 1, "key": "affection", "delta": -0.3, "why": "said a thing", "times": 1, "event": -1, "then": {}},
		{"n": 5, "day": 1, "key": "respect", "delta": 0.1, "why": "said a thing", "times": 1, "event": -1, "then": {}},
	]
	var rows: Array = Why.dated(sim, list)
	assert_eq(rows.size(), 3, "one row for each cause")
	assert_eq(rows.map(func(r): return r.date), ["Day 1", "%d years ago" % e.ago, "Family story"])
	assert_eq(rows[1].why, "saved my life")
	assert_true(is_equal_approx(rows[0].net.affection, -0.1), "netted")
	assert_true(rows[0].up.has("affection") and rows[0].down.has("affection"), "and both pushes are known")
	H.stop(sim)


func test_injuries_feed_memories_and_damage_say_why() -> void:
	var sim = H.start(tree, 4242)
	H.advance(sim, 120)
	var d = sim.cast[1]
	d.hurt_limb("arm_l", 0.5, "struck by a test")
	d.add_memory("A test happened.", 0.9)
	assert_true("Struck by a test" in Why.page(sim, "why:hurt:%d:arm_l" % d.id).text)
	assert_true("A test happened." in Why.page(sim, "why:memory:%d:%d" % [d.id, d.memories[-1].n]).text)
	var lines: Array = sim.feed.filter(func(x): return not x.get("then", {}).is_empty())
	assert_true(not lines.is_empty(), "feed lines keep what people were doing")
	assert_true(not Why.page(sim, "why:feed:%d" % lines[-1].n).is_empty())
	var t: Vector2i = sim.structures.parts.keys()[0]
	sim.structures.damage_tile(t, 100000.0, "blow", d)
	assert_true("broken" in Why.page(sim, "why:broke:%d:%d" % [t.x, t.y]).text)
	H.stop(sim)


## A duel between two of the cast is a real fight, and what it left on them is what history says.
func test_history_duels_are_really_fought() -> void:
	var fought := 0
	var told := 0
	for seed in [4242, 423701]:
		GameSetup.reset()
		GameSetup.active = true
		GameSetup.history_years = 20
		var sim = H.start(tree, seed)
		for e in sim.annals:
			if e.kind == "duel" and e.played:
				fought += 1
				assert_true(not e.blows.is_empty(), "the blows are kept: %s" % e.text)
			elif not e.played:
				told += 1
			if e.kind == "injury" and e.played:
				var d = sim.by_id[e.who[0]]
				assert_true(not d.lost.is_empty() or d.limbs.values().any(func(v): return v > 0.0), e.text)
		for d in sim.cast:
			assert_true(not d.dead and not d.is_down(), "everybody is on their feet when the Season starts")
		assert_true(not sim.feed.any(func(x): return "gives way" in x.text), "old fights are not today's news")
		print("  %d: %s" % [seed, sim.annals.filter(func(e): return e.played).map(func(e): return [e.text, e.blows])])
		H.stop(sim)
	assert_true(fought > 0, "%d real duels, %d told" % [fought, told])


func test_a_rumour_says_who_it_came_through() -> void:
	var sim = H.start(tree, 4242)
	var d = sim.cast[1]
	var teller = sim.cast[2]
	d.mind.beliefs["t:1"] = {"kind": "rumour", "about": sim.cast[3].id, "truth": false, "text": "salted the tea", "source": "heard from %s" % teller.short_name()}
	var page: Dictionary = Why.page(sim, "why:rumour:%d:%s" % [d.id, "t:1".uri_encode()])
	assert_true(teller.short_name() + " passed it on" in page.text, page.text)
	assert_true("It is not true." in page.text, "All-seeing knows")
	H.stop(sim)


## Fires and fevers before the Season are decided by the live rules, and the temple is left whole.
func test_history_disasters_use_the_live_rules() -> void:
	var played := {}
	for seed in [4242, 423701, 7, 99]:
		GameSetup.reset()
		GameSetup.active = true
		GameSetup.history_years = 30
		var sim = H.start(tree, seed)
		for e in sim.annals:
			if e.played:
				played[e.kind] = int(played.get(e.kind, 0)) + 1
		assert_true(not sim.before_season, "history is over")
		assert_true(sim.outdoors.medicine.illness.is_empty(), "nobody starts the Season sick")
		assert_true(sim.outdoors.cot_occ.is_empty(), "no cot left taken")
		for d in sim.cast:
			if d.death_cause == "old age":
				continue   # the Season's own first morning can take the very old
			assert_true(not d.dead and not d.is_down() and d.health() > 0.6, "%s is fit: %.2f" % [d.short_name(), d.health()])
		for t in sim.structures.parts:
			assert_true(not sim.structures.parts[t].broken, "nothing broken by old fires")
		H.stop(sim)
	print("  played out: %s" % [played])
	assert_true(played.has("disaster"), "a fire or a fever was played")


## Somebody left lying after an old fire is carried to a cot by the Season's own carrying rules.
func test_history_carries_the_fallen() -> void:
	var sim = H.start(tree, 4242)
	var live = preload("res://scripts/history_live.gd").new(sim, 1)
	var patient = live.body(1, "Lu", "Tao", 20)
	patient.tile = sim.cast[0].tile
	patient.take_hit("burn", 1.2)
	assert_true(patient.is_down() and not patient.dead, "down, not dead")
	assert_true(live._carry(sim.cast[1], patient), "carried to the Medicine Hall")
	live.done()
	assert_true(sim.outdoors.cot_occ.is_empty(), "the cot is free again")
	H.stop(sim)


## A theft and a lesson before the Season are the live ones: the technique is really known, and
## the Hall starts the Season with no cases or sentences left over.
func test_history_theft_and_teaching_use_the_live_rules() -> void:
	var lessons := 0
	for seed in [4242, 423701, 7, 99, 1, 2]:
		GameSetup.reset()
		GameSetup.active = true
		GameSetup.history_years = 30
		var sim = H.start(tree, seed)
		assert_true(sim.law.cases.is_empty(), "no case waiting")
		assert_true(sim.law.sentences.is_empty(), "no sentence waiting")
		var you = sim.mode.player
		assert_true(not you.beliefs.keys().any(func(k): return str(k).begins_with("theft:")), "you saw nothing before you came")
		assert_true(not you.memories.any(func(m): return str(m.text).begins_with("Saw ")), "nor remember it")
		for d in sim.cast:
			assert_true(d.carrying == null, "nobody starts with loot in hand")
		for e in sim.annals:
			if e.kind == "student" and e.played:
				if e.who.size() == 2:   # both still here
					var pupil = sim.by_id[e.who[1]]
					lessons += 1
					assert_true(pupil.kungfu_learned.any(func(t): return str(t.name) in e.text), e.text)
		H.stop(sim)
	assert_true(lessons > 0, "lessons were given")

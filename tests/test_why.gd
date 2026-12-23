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

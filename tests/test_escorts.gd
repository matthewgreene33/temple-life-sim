extends "res://tests/lib/test_case.gd"

const H := preload("res://tests/lib/sim_harness.gd")
const SeasonSave := preload("res://scripts/save/season_save.gd")


func _chair(sim, as_player := false):
	var elder = sim.elders.elders[0]
	if as_player:
		sim.mode.act("take_over", [elder.id])
		elder = sim.mode.player
	elder._abort()
	elder.tile = sim.elders.meeting_plan(elder)[0]["walk"]
	sim.total_minutes = sim.elders.MEETING_START + 1.0
	return elder


func _commission(sim, approach := 1) -> Array:
	var chair = _chair(sim)
	var escorts = sim.elders.escorts
	var party: Array = escorts.candidates().slice(0, 2)
	assert_true(escorts.decide(chair, escorts.agenda_id(), party[0].id, party[1].id, approach), "the court commissions the party")
	return party


func _at_gate(sim, party: Array) -> void:
	var escorts = sim.elders.escorts
	sim.total_minutes = float(escorts.journey["depart_day"] - 1) * 1440.0 + escorts.DEPARTURE
	for member in party:
		member._abort()
		member.tile = sim.map.GATE_INSIDE
	escorts.step()


func _at_review(sim, chair) -> void:
	var today: int = sim.day()
	sim.total_minutes = (today - 1) * 1440.0 + sim.elders.MEETING_START + 1.0
	chair._abort()
	chair.tile = sim.elders.meeting_plan(chair)[0]["walk"]


func test_escort_player_uses_meeting_agenda_and_journal() -> void:
	var sim = H.start(tree, 33)
	var player = _chair(sim, true)
	var escorts = sim.elders.escorts
	var party: Array = escorts.candidates().slice(0, 2)
	assert_true(escorts.can_discuss(player), "a playable Elder in session can act")
	sim.mode._open_escort_agenda()
	var form: VBoxContainer = sim.mode._elder_dialog.get_child(0)
	var instructions: OptionButton = form.get_child(2)
	assert_eq(instructions.item_count, 4, "decline or choose one of three approaches")
	instructions.select(2)
	instructions.item_selected.emit(2)
	sim.mode._elder_dialog.confirmed.emit()
	sim.mode._elder_dialog.hide()
	assert_eq(sim.mode.inputs.back()["c"], "escort_decision", "the meeting decision is journaled")
	assert_eq(escorts.journey["ids"], [party[0].id, party[1].id], "the chosen pair is scheduled")
	var snapshot := SeasonSave.snapshot(sim)
	assert_true(snapshot["escort_meetings_enabled"], "the rules flag persists")
	H.stop(sim)


func test_escort_npcs_start_the_party_through_the_gate() -> void:
	var sim = H.start(tree, 33)
	sim.mode.act("watch", [true])
	H.advance(sim, int(sim.elders.MEETING_END - sim.minute_of_day()))
	var escorts = sim.elders.escorts
	assert_eq(escorts.journey.get("stage"), "muster", "NPC Elders decide at the scheduled meeting")
	if escorts.journey.is_empty():
		H.stop(sim)
		return
	var ids: Array = escorts.journey["ids"].duplicate()
	H.advance(sim, int(1440.0 - sim.minute_of_day() + escorts.GATE_DEADLINE - 1.0))
	assert_eq(escorts.journey.get("stage"), "road", "both NPCs walk to the gate and depart")
	for id in ids:
		assert_true(sim.by_id[id].gone, "the travelers are away")
		assert_true(not sim.cast.has(sim.by_id[id]), "the travelers do not take temple turns")
	H.stop(sim)


func test_escort_success_supplies_story_and_examination() -> void:
	var sim = H.start(tree, 33)
	var party := _commission(sim)
	var escorts = sim.elders.escorts
	var lead = party[0]
	_at_gate(sim, party)
	escorts.journey["route"]["reward"] = "rice"
	var stock: float = sim.kitchen.amount("rice")
	escorts.journey["state"] = "success"
	escorts.journey["reward"] = 8.0
	escorts.journey["bonds"] = 0.18
	escorts._shift(lead.id, "courage", 0.08)
	escorts._note("They brought the travelers safely through.")
	var courage: float = lead.tv("courage")
	escorts._finish()
	assert_true(sim.cast.has(lead) and not lead.gone, "the disciple returns to the sim")
	assert_eq(sim.kitchen.amount("rice"), stock + 8.0, "the reward enters kitchen stock")
	assert_true(lead.tv("courage") > courage, "field experience changes a real AI trait")
	assert_true(lead.mind.memories.any(func(m): return "safely through" in m["text"]), "the survivor has a story to share")
	var chair = sim.elders.elders[0]
	_at_review(sim, chair)
	var report_id: int = escorts.agenda_id()
	lead.role = "outer"
	lead.rank_level = 0
	lead.rank_since = sim.day() - 2
	lead.merit = 5.0
	for skill in sim.progression.exam_skills(0):
		lead.skills[skill] = 0.50
	assert_true(escorts.review(chair, report_id, 1), "the court can commend a survivor")
	assert_true(not escorts.review(chair, report_id, 1), "a report cannot pay twice")
	assert_true(escorts.is_recommended(lead.id), "service gets an eligible disciple considered")
	sim.progression._evening_review()
	assert_true(sim.progression.upcoming.any(func(u): return u["ev"].get("candidates", []).has(lead.id)), "the normal rank exam is scheduled")
	H.stop(sim)


func test_escort_fatality_runs_death_and_survivor_grief() -> void:
	var sim = H.start(tree, 33)
	var party := _commission(sim)
	var escorts = sim.elders.escorts
	_at_gate(sim, party)
	var victim = party[0]
	var survivor = party[1]
	escorts.journey["loss"] = victim.id
	escorts.journey["state"] = "failed"
	escorts._shift(survivor.id, "courage", -0.12)
	escorts._note("One of them died getting the others clear.")
	var courage: float = survivor.tv("courage")
	escorts._finish()
	assert_true(victim.dead, "the fatality uses the existing death lifecycle")
	assert_true(sim.rituals.calendar.any(func(e): return e["type"] == "funeral" and e["subject"] == victim.id), "the temple schedules a funeral")
	assert_true(survivor.tv("courage") < courage, "the survivor's outlook changes")
	assert_true(float(survivor.mind.emo["grief"]) > 0.0, "the survivor grieves")
	assert_eq(escorts.report["loss"], victim.id, "the death is in the follow-up report")
	H.stop(sim)


func test_escort_failure_leaves_wounds_and_dispute_to_review() -> void:
	var sim = H.start(tree, 33)
	var party := _commission(sim)
	var escorts = sim.elders.escorts
	_at_gate(sim, party)
	var lead = party[0]
	var partner = party[1]
	escorts.journey["state"] = "failed"
	escorts.journey["bonds"] = -0.24
	escorts._wound(lead.id, "cut", 0.30)
	escorts._note("Both blamed the other's decision.")
	escorts._finish()
	assert_true(lead.health() < 1.0, "the wounded return with a real injury")
	var r: Dictionary = lead.rel_to(partner.id)
	assert_true(float(r["grudge"]) >= 0.24, "the disagreement follows them home")
	_at_review(sim, sim.elders.elders[0])
	assert_true(escorts.review(sim.elders.elders[0], escorts.agenda_id(), 2), "the council hears both accounts")
	assert_true(float(r["grudge"]) < 0.24, "the follow-up can cool the grudge")
	H.stop(sim)


func test_escort_watch_journey_replays_from_the_same_seed() -> void:
	var original = H.start(tree, 33)
	original.mode.act("watch", [true])
	H.advance(original, 1750)
	var saved := SeasonSave.snapshot(original)
	assert_eq(original.elders.escorts.journey.get("stage"), "road", "save while the characters are away")
	H.stop(original)
	var restored = H.start(tree, 33)
	restored.mode.begin_replay(saved["inputs"])
	H.advance(restored, int(saved["steps"]))
	assert_eq(SeasonSave.fingerprint(restored), saved["check"], "the party and its unfinished story replay exactly")
	restored.mode.end_replay()
	H.stop(restored)


func test_escort_route_choices_produce_distinct_outcomes() -> void:
	var sim = H.start(tree, 33)
	var party := _commission(sim)
	var escorts = sim.elders.escorts
	_at_gate(sim, party)
	var template: Dictionary = escorts.journey.duplicate(true)
	var lead = party[0]
	var partner = party[1]
	for d in party:
		d.fighting = 0.05
		d.traits["courage"] = 0.05
		d.traits["diligence"] = 0.05
	var outcomes := {}
	var any_loss := false
	for seed_value in range(40):
		escorts.journey = template.duplicate(true)
		escorts.rng.seed = seed_value
		escorts._resolve_trouble(lead, partner, 1)
		outcomes[escorts.journey["state"]] = true
		any_loss = any_loss or int(escorts.journey["loss"]) >= 0
	assert_true(outcomes.has("success") and outcomes.has("costly") and outcomes.has("withdrawn") and outcomes.has("failed"),
		"the road resolver reaches success, costly success, retreat and failure")
	assert_true(any_loss, "the road resolver can produce a fatality")
	H.stop(sim)


func test_escort_missing_muster_cancels_without_removing_anyone() -> void:
	var sim = H.start(tree, 33)
	var party := _commission(sim)
	var escorts = sim.elders.escorts
	sim.total_minutes = float(escorts.journey["depart_day"] - 1) * 1440.0 + escorts.GATE_DEADLINE
	escorts.step()
	assert_true(escorts.journey.is_empty(), "the party cannot leave after the departure window")
	assert_true(party.all(func(d): return sim.cast.has(d) and not d.gone), "the roster survives a cancelled departure")
	H.stop(sim)

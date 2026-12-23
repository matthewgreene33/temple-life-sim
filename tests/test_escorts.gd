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


func test_conversation_threads_escort_returnee_follows_up_with_the_person_who_asked() -> void:
	var sim = H.start(tree, 33)
	var party := _commission(sim)
	var escorts = sim.elders.escorts
	var lead = party[0]
	var p = sim.mode.player
	p._abort()
	lead._abort()
	p.tile = sim.map.GATE_INSIDE
	lead.tile = p.tile
	sim.conversations.cooldowns.clear()
	sim.mode.act("talk_to", [lead.id])
	sim.mode.say_line({"ideas": [{"i": "ask", "topic": {"on": "person", "who": lead.id, "ask": "health"}}], "tone": 0, "volume": 1, "all": false})
	assert_true(sim.conversations.threads.recall.get(p.id, {}).get(lead.id, {}).has("escort"), "asking before the road is remembered")
	sim.mode.act("conversation_leave")

	_at_gate(sim, party)
	escorts.journey["state"] = "success"
	escorts._note("They brought the travelers safely through.")
	escorts._finish()
	party[1].tile = p.tile
	assert_eq(sim.conversations.threads.wanted_person(lead, sim.conversations), p,
		"the survivor seeks out the person they spoke to before departure")
	sim.conversations.cooldowns.clear()
	sim.conversations.next_invitation_at = 0.0
	assert_true(sim.conversations.begin(lead, p), "the survivor starts the follow-up in Talk to")
	assert_true(sim.conversations.active["log"].any(func(r): return "safely through" in r["text"]),
		"with another person listening they share the public outcome: " + sim.conversations.active["log"][0]["text"])
	sim.mode.act("conversation_leave")
	escorts.report = {}
	for person in sim.cast:
		if person != p and person != lead:
			person.tile = p.tile + Vector2i(10, 0)
	sim.conversations.cooldowns.clear()
	sim.conversations.next_invitation_at = 0.0
	assert_true(sim.conversations.begin(lead, p))
	assert_true(sim.conversations.active["log"].any(func(r): return "proud" in r["text"]),
		"alone with you they say more, even after the meeting report is cleared: " + sim.conversations.active["log"][0]["text"])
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


func test_escort_can_bring_the_weeping_cough_home() -> void:
	var sim = H.start(tree, 33)
	var party := _commission(sim)
	var escorts = sim.elders.escorts
	_at_gate(sim, party)
	var patient = party[0]
	escorts._encounter("illness")
	escorts.journey["illness"] = {"id": patient.id, "kind": "plague", "exposed": sim.total_minutes}
	sim.total_minutes += 1440.0
	var med = sim.outdoors.medicine
	assert_true(med.ill(patient).is_empty(), "someone still traveling does not get counted as an active case in the temple")
	escorts._finish()
	assert_eq(med.ill(patient).get("kind"), "plague", "the traveler brings a case into the real illness system")
	assert_false(bool(med.ill(patient)["known"]), "the traveler can walk through the gate before showing symptoms")
	med._progress(patient, 1.0)
	assert_true(float(med.ill(patient)["age"]) >= med.PLAGUE_INCUBATE, "the contracted illness progresses after the return")
	H.stop(sim)


func test_escort_village_romance_can_end_in_a_permanent_departure() -> void:
	var sim = H.start(tree, 33)
	var party := _commission(sim)
	var escorts = sim.elders.escorts
	var d = party[0]
	var friend = sim.mode.player
	friend.rel_to(d.id)["affection"] = 0.60
	_at_gate(sim, party)
	d.traits["romance"] = 0.98
	d.traits["loyalty"] = 0.02
	d.traits["piety"] = 0.02
	for attempt in 32:
		escorts.rng.seed = attempt
		escorts._village_attachment(d, escorts.journey["route"]["road"])
		if escorts.journey.has("settlement"):
			break
	assert_true(escorts.journey.has("settlement"), "a smitten disciple can decide to stay")
	escorts._finish()
	assert_true(d.gone and not d.dead and not sim.cast.has(d), "they remain alive in the village")
	assert_true(sim.kin.gone.has(d.id), "the kin system records the permanent absence")
	assert_true(friend.memories.any(func(m): return "staying in the village" in m["text"]), "friends remember the letter")
	var lives: Array = sim.season.chronicle_data()["lives"]
	assert_true(lives.any(func(life): return life["id"] == d.id and "Stayed in the village" in life["fate"]), "the chronicle says where they went")
	H.stop(sim)


func test_escort_beast_pursues_the_same_disciple_with_its_road_wound() -> void:
	var sim = H.start(tree, 33)
	var party := _commission(sim)
	var escorts = sim.elders.escorts
	_at_gate(sim, party)
	var rival = party[0]
	escorts._road_beast(rival)
	var pursuit: Dictionary = escorts.journey["beast"]
	var seed_value: int = pursuit["seed"]
	var encounter = sim.combat._get_encounter()
	var name: String = encounter.lore[seed_value]["name"]
	assert_eq(encounter.lore[seed_value]["fate"], "on the road", "the beast is not yet part of the ordinary returning-beast pool")
	pursuit["follow"] = true
	pursuit["delay"] = 0.0
	escorts._finish()
	assert_true(rival.health() < 1.0, "the injured disciple brings the wound back")
	sim.beasts_seen = 1
	escorts._process_pursuits()
	assert_eq(encounter.pending["seed"], seed_value, "the road beast is scheduled through the regular omen system")
	sim.combat.summon_beast()
	var beast = sim.combat.beast
	assert_eq(beast.beast_name, name, "the same generated beast appears")
	assert_true(float(beast.wounds["cut"]) > 0.0, "the beast still bears the road wound")
	assert_eq(sim.combat._pick_target([party[1], rival]), rival, "the beast prioritizes the person who hurt it")
	H.stop(sim)


func test_escort_shortcut_and_roadside_lesson_have_later_uses() -> void:
	var sim = H.start(tree, 33)
	var party := _commission(sim)
	var escorts = sim.elders.escorts
	_at_gate(sim, party)
	escorts._encounter("shortcut")
	assert_true(escorts.route_knowledge.has(escorts.journey["route"]["road"]), "the temple remembers a discovered shortcut")
	escorts._encounter("mentor")
	var lesson: Dictionary = escorts.journey["learned"]
	var student = sim.by_id[lesson["id"]]
	var skill: String = lesson["skill"]
	student.skills[skill] = 0.10
	escorts._finish()
	assert_true(float(student.skills[skill]) > 0.10, "the disciple brings home actual cultivation progress")
	H.stop(sim)


func _assign_played_disciple(sim) -> Array:
	var chair = _chair(sim)
	var escorts = sim.elders.escorts
	var player = sim.mode.player
	var pool: Array = escorts.candidates().filter(func(d): return d != player)
	assert_true(escorts.candidates().has(player), "an available controlled disciple can be assigned")
	assert_true(escorts.decide(chair, escorts.agenda_id(), player.id, pool[0].id, 0), "an NPC Elder can commission the played disciple")
	return [player, pool[0]]


func test_player_escort_shows_muster_and_returns_control_at_the_gate() -> void:
	var sim = H.start(tree, 33)
	var party := _assign_played_disciple(sim)
	var escorts = sim.elders.escorts
	var player = sim.mode.player
	assert_true(sim.mode._my_events().any(func(e): return e[1]["kind"] == "escort_muster"), "the player can order a walk to the muster")
	assert_true("Mountain Gate" in escorts.assignment_text(), "the summons names the meeting place")
	_at_gate(sim, party)
	assert_true(player.gone and sim.mode.watch and not player.controlled, "the played disciple leaves the map on the same trip as the NPC")
	assert_true("Fast-forward escort" in sim.ui.mode_button.text, "the HUD shows the travel control")
	sim.mode.set_watch(false)
	assert_true(sim.mode.skipping, "pressing P or the mode button can fast-forward travel")
	sim.toggle_pause()
	assert_false(sim.mode.skipping, "the normal pause control stops escort fast-forward")
	sim.mode.set_watch(false)
	sim.mode.take_over(sim.elders.elders[0])
	assert_eq(sim.mode.player, player, "temporary watch mode leaves the player's part in the escort intact")
	escorts._note("The escort returned safely.")
	escorts._finish()
	assert_true(not sim.mode.watch and player.controlled and not player.gone, "control returns to the same disciple")
	assert_eq(player.tile, sim.map.GATE_INSIDE, "the player returns at the gate")
	assert_false(sim.mode.skipping, "fast-forward stops at the return")
	assert_eq(sim.speed_index, 0, "the player has time to read the report")
	H.stop(sim)


func test_player_escort_loss_allows_a_new_character() -> void:
	var sim = H.start(tree, 33)
	var party := _assign_played_disciple(sim)
	var escorts = sim.elders.escorts
	var original = sim.mode.player
	_at_gate(sim, party)
	escorts.journey["loss"] = original.id
	escorts.journey["state"] = "failed"
	escorts._note("The convoy was lost.")
	escorts._finish()
	assert_true(original.dead and sim.mode.escort_needs_replacement and sim.mode.watch, "a fatal trip leaves the player in watch mode")
	sim.mode.set_watch(false)
	assert_true(sim.mode.watch, "play does not resume in the dead character")
	sim.mode.take_over(party[1])
	assert_eq(sim.mode.player, party[1], "the player can pick another disciple")
	assert_false(sim.mode.watch, "taking over a survivor resumes play")
	H.stop(sim)


func test_player_escort_departure_and_return_replay_the_same_outcomes() -> void:
	var first = H.start(tree, 33)
	var party := _assign_played_disciple(first)
	_at_gate(first, party)
	var during: String = SeasonSave.fingerprint(first)
	first.elders.escorts._road_event()
	first.total_minutes = first.elders.escorts.journey["due"]
	first.elders.escorts.step()
	var after: String = SeasonSave.fingerprint(first)
	H.stop(first)

	var restored = H.start(tree, 33)
	restored.mode.begin_replay([])
	party = _assign_played_disciple(restored)
	_at_gate(restored, party)
	assert_eq(SeasonSave.fingerprint(restored), during, "the absence and temporary watch mode reproduce on replay")
	restored.elders.escorts._road_event()
	restored.total_minutes = restored.elders.escorts.journey["due"]
	restored.elders.escorts.step()
	assert_eq(SeasonSave.fingerprint(restored), after, "the return report and controls reproduce on replay")
	restored.mode.end_replay()
	H.stop(restored)


func test_player_remains_ineligible_in_seasons_created_before_playable_escorts() -> void:
	var sim = H.start(tree, 33)
	sim.player_escorts_enabled = false
	assert_false(sim.elders.escorts.candidates().has(sim.mode.player), "old saved Seasons retain their escort rules")
	H.stop(sim)

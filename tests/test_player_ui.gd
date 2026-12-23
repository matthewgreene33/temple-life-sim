## The player character, play/watch mode, the director, knowledge limits and the UI panels.
extends "res://tests/lib/test_case.gd"

const H := preload("res://tests/lib/sim_harness.gd")
const TempleMap := preload("res://scripts/temple_map.gd")
const Director := preload("res://scripts/watch/director.gd")
const UnitSheet := preload("res://scripts/ui/unit_sheet.gd")
const SEED := 777


func _start():
	var sim = H.start(tree, SEED)
	if sim == null:
		fail("main scene did not start")
		return null
	if sim.mode.watch:
		sim.mode.set_watch(false)
	return sim


func _to_minute(sim, m: float) -> void:
	H.advance(sim, int(m - sim.minute_of_day()))


func _place(sim, t: Vector2i) -> void:
	var p = sim.mode.player
	p._abort()
	p.tile = t
	p.pos = sim.map.tile_center(t)
	p.facing = Vector2i(0, 1)


func test_needs_tab_displays_satisfaction_and_prioritizes_high_deficits() -> void:
	var sim = _start()
	if sim == null:
		return
	var player = sim.mode.player
	player.mind.needs["spirit"] = 0.1
	player.mind.needs["social"] = 0.9
	var tabs := UnitSheet.tabs(sim, player, true)
	var needs_bbcode: String = tabs[UnitSheet.TAB_NAMES.find("Needs")][1]
	var cells := needs_bbcode.split("[cell]")
	var spirit := cells.find("  Spirit   [/cell]")
	var social := cells.find("  Social   [/cell]")
	assert_true(social >= 0 and social < spirit, "the higher deficit appears first")
	if social >= 0 and spirit >= 0:
		assert_eq(cells[social + 2], "  [color=#ff8080]badly in need[/color][/cell]", "high social deficit displays as badly in need")
		assert_true(cells[spirit + 2].begins_with("  content[/cell]"), "low spirit deficit displays as content")
	H.stop(sim)


func test_paused_play_actions_resume_at_the_selected_speed() -> void:
	var sim = _start()
	if sim == null:
		return
	var player = sim.mode.player
	sim.set_speed(3)
	sim.toggle_pause()
	sim.select(player)
	sim.ui.toggle_inventory()
	assert_eq(sim.speed_index, 0, "inspection and opening inventory leave the clock paused")
	sim.ui.toggle_inventory()
	var destination: Vector2i = sim.map.BOARD_FRONT
	sim.mode._order({"kind": "walk", "tile": destination})
	assert_eq(sim.speed_index, 3, "a walk order resumes the previous speed")
	assert_eq(sim.mode._pending.get("tile"), destination, "the order is queued")
	sim.toggle_pause()
	_place(sim, player.bed_tile)
	for other in sim.cast:
		if other != player:
			other.tile = sim.map.GATE_INSIDE
	var enter := InputEventKey.new()
	enter.keycode = KEY_ENTER
	enter.pressed = true
	sim.mode.handle_input(enter)
	assert_eq(sim.speed_index, 3, "Enter resumes at the same speed")
	assert_eq(player.activity, "sleep", "Enter starts the selected action")
	sim.toggle_pause()
	sim.mode.set_watch(true)
	assert_eq(sim.speed_index, 0, "switching to Watch leaves the clock paused")
	H.stop(sim)


func test_stolen_valuable_can_move_between_sleeve_ground_and_chest() -> void:
	var sim = _start()
	if sim == null:
		return
	var player = sim.mode.player
	var owner = sim.cast.filter(func(d): return d != player and not d.items.is_empty())[0]
	var item: Dictionary = owner.items[0]
	item["location"] = "carried by " + player.short_name()
	player.carrying = item
	assert_true(sim.item_world.move(item.item_id, sim.item_world.pouch_of(player.id), player.id, "carry"))
	sim.speed_index = 1
	var drop_tile: Vector2i = sim.map.BOARD_FRONT
	_place(sim, drop_tile)
	sim.mode.act("valuables_drop", [item["id"]])
	assert_eq(player.carrying, null, "a ground drop frees the sleeve")
	var ground: Array = sim.gear.ground_at(drop_tile)
	assert_eq(ground.size(), 1, "the dropped item is visible through the gear system")
	if ground.is_empty():
		H.stop(sim)
		return
	var pickup := [drop_tile.x, drop_tile.y, ground[0]["uid"]]
	_place(sim, player.bed_tile)
	sim.mode.act("pick_up", pickup)
	assert_eq(player.carrying, null, "pickup requires standing at the item")
	_place(sim, drop_tile)
	sim.mode.act("pick_up", pickup)
	assert_eq(player.carrying, item, "pickup restores the original item")
	assert_true(sim.gear.ground_at(drop_tile).is_empty(), "pickup removes the ground copy")
	_place(sim, player.bed_tile)
	sim.mode.act("open_own_chest")
	var buttons: Array = sim.ui.inventory.find_children("*", "Button", true, false)
	assert_true(buttons.any(func(button): return button.text == "Put in chest"), "the chest offers an inventory action")
	sim.set_speed(2)
	sim.toggle_pause()
	sim.ui.inventory._move_item("chest_put", [item["id"]])
	assert_eq(sim.speed_index, 2, "the inventory transfer resumes the previous speed")
	assert_eq(player.carrying, null, "stowing frees the sleeve")
	assert_eq(item["owner"], owner.id, "stowing does not change ownership")
	assert_true(sim.mode.chest_contents(player).has(item), "the item appears in the player's chest")
	assert_false(sim.mode.chest_contents(owner).has(item), "the item is absent from its owner's chest")
	sim.mode.act("chest_take", [player.id, item["id"]])
	assert_eq(player.carrying, item, "the same item can be retrieved")
	assert_false(sim.mode.chest_contents(player).has(item), "retrieval removes the chest copy")
	H.stop(sim)


func test_ground_valuable_reactions_depend_on_finder_and_witnesses() -> void:
	var sim = _start()
	if sim == null:
		return
	var player = sim.mode.player
	var others: Array = sim.cast.filter(func(d): return d != player)
	var owner = others[0]
	var opportunist = others[1]
	var helper = others[2]
	var item: Dictionary = owner.items[0]
	item["mark"] = "their name brushed underneath"
	item["location"] = "carried by " + player.short_name()
	player.carrying = item
	assert_true(sim.item_world.move(item.item_id, sim.item_world.pouch_of(player.id), player.id, "carry"))
	var drop_tile: Vector2i = sim.map.BOARD_FRONT
	_place(sim, drop_tile)
	sim.gear.drop_valuable(player, int(item["id"]))
	for d in others:
		d.asleep = true
	owner.tile = sim.map.GATE_INSIDE
	opportunist.tile = drop_tile
	opportunist.asleep = false
	opportunist.traits.merge({"greed": 1.0, "honesty": 0.0, "kindness": 0.0, "courage": 0.0}, true)
	sim.crime.notice_ground_valuable(opportunist, drop_tile)
	assert_eq(opportunist.carrying, null, "a cautious opportunist leaves the pendant when watched")
	assert_eq(sim.gear.ground_at(drop_tile).size(), 1, "leaving it makes no transfer")
	_place(sim, sim.map.GATE_INSIDE)
	sim.crime.notice_ground_valuable(opportunist, drop_tile)
	assert_eq(opportunist.carrying, item, "the same opportunist pockets it with no one watching")
	assert_eq(opportunist.scheme.get("stage"), "carrying", "the finder plans to hide the loot")
	assert_eq(sim.crime.record_for(item).get("thief"), opportunist.id, "keeping it opens a theft trail")
	sim.gear.drop_valuable(opportunist, int(item["id"]))
	helper.tile = drop_tile
	helper.asleep = false
	helper.traits.merge({"greed": 0.0, "honesty": 1.0, "kindness": 1.0}, true)
	sim.crime.notice_ground_valuable(helper, drop_tile)
	assert_eq(helper.carrying, item, "the honest finder carries the same pendant to its owner")
	assert_eq(sim.crime.ground_returns.get(helper.id), item["id"], "the finder intends to return it")
	var plan: Array = sim.crime.make_plan(helper, "crime_return_valuable")
	assert_true(not plan.is_empty() and plan[0].has("walk"), "the handoff requires travel")
	sim.crime._deliver_ground_valuable(helper, owner, int(item["id"]))
	assert_eq(helper.carrying, item, "the pendant cannot be returned remotely")
	helper.tile = owner.bed_tile
	sim.crime._deliver_ground_valuable(helper, owner, int(item["id"]))
	assert_eq(helper.carrying, null, "the handoff frees the finder's sleeve")
	assert_eq(item["location"], "chest", "the pendant is back with the owner")
	assert_true(sim.crime.record_for(item).is_empty(), "the active theft trail is closed")
	H.stop(sim)


func test_player_joins_the_cast() -> void:
	var sim = _start()
	if sim == null:
		return
	var p = sim.mode.player
	assert_not_null(p, "player exists")
	assert_true(sim.cast.has(p), "player is in the cast")
	assert_eq(sim.by_id[p.id], p, "player is findable by id")
	assert_true(p.controlled, "play mode: the player is in control")
	var beds := {}
	for d in sim.cast:
		assert_false(beds.has(d.bed_tile), "%s has their own bed" % d.short_name())
		beds[d.bed_tile] = true
	assert_eq(p.items.size(), 1, "player owns one thing")
	assert_ne(p.job, "", "the rota gives the player a chore")
	if p.job == "dust":
		assert_ne(p.duty_room, "", "a dusting chore names its room")
	H.stop(sim)


func test_free_walking() -> void:
	var sim = _start()
	if sim == null:
		return
	_to_minute(sim, 330.0)
	var p = sim.mode.player
	_place(sim, sim.map.BOARD_FRONT + Vector2i(0, 1))
	var start: Vector2i = p.tile
	var start_px: Vector2 = p.pos
	p.drive(Vector2(1, 0), 0.0, 4.0)
	assert_eq(p.pos, start_px, "no time, no walking")
	p.drive(Vector2(1, 0), 0.125, 4.0)   # half a tile
	assert_between(p.pos.x, start_px.x + 15.99, start_px.x + 16.01, "walks in pixels, not whole tiles")
	p.drive(Vector2(1, 0), 0.125, 4.0)
	assert_eq(p.tile, start + Vector2i(1, 0), "walked one tile east")
	assert_eq(p.facing, Vector2i(1, 0), "faces east")
	# Diagonals: two keys at once.
	var before: Vector2 = p.pos
	p.drive(Vector2(1, 1).normalized(), 0.05, 4.0)
	assert_true(p.pos.x > before.x and p.pos.y > before.y, "walks diagonally")
	# Walls stop you.
	_place(sim, Vector2i(1, 15))
	p.drive(Vector2(-1, 0), 0.5, 4.0)
	assert_eq(p.tile, Vector2i(1, 15), "can't walk into the outer wall")
	H.stop(sim)


func test_player_cannot_walk_through_people() -> void:
	var sim = _start()
	if sim == null:
		return
	_to_minute(sim, 330.0)
	var p = sim.mode.player
	var at: Vector2i = sim.map.BOARD_FRONT + Vector2i(0, 1)
	_place(sim, at)
	var who = null
	for c in sim.cast:
		if c != p and not c.is_down() and not c.dead and not c.gone and sim.map.walkable(at + Vector2i(1, 0)):
			who = c
			break
	if who == null:
		fail("no one to bump into")
		return
	who._abort()
	who.tile = at + Vector2i(1, 0)
	who.pos = sim.map.tile_center(who.tile)
	p.drive(Vector2(1, 0), 0.5, 4.0)
	assert_true(p.pos.distance_to(who.pos) >= who.BODY_GAP - 0.01, "stopped at their shoulder (%.1f px apart)" % p.pos.distance_to(who.pos))
	H.stop(sim)


func test_diorama_keeps_walk_heading_until_interaction() -> void:
	var sim = _start()
	var p = sim.mode.player
	_place(sim, sim.map.WELL_SIDE)
	p.position = p.pos
	p.show()
	var view = preload("res://scripts/render/diorama_view.gd").new()
	view.sim = {"cast":[p], "season_seed":SEED}
	view.vp = SubViewport.new()
	view.add_child(view.vp)
	view._sync_people(0.0)
	var sprite = view.people[p.id].sprite
	p.position += Vector2(3, 4)
	view._sync_people(0.0)
	var walking: Vector3 = sprite.world_dir
	assert_true(walking.is_equal_approx(Vector3(0.6, 0, 0.8)))
	view._sync_people(0.0)
	assert_eq(sprite.world_dir, walking, "idle preserves diagonal travel")
	sim.mode._arrive({"kind":"call", "tile":sim.map.WELL, "near":true})
	view._sync_people(0.0)
	var toward: Vector2i = sim.map.WELL - p.tile
	assert_eq(sprite.world_dir, Vector3(toward.x, 0, toward.y), "turn to the well on arrival")
	var pose: Dictionary = sim.mode.inputs.back()
	assert_eq(pose.c, "mv")
	p.interaction_heading = Vector2i.ZERO
	sim.mode._exec(pose.c, pose.a)
	assert_eq(p.interaction_heading, toward, "replay remembers the interaction turn")
	view.free()
	H.stop(sim)


func test_arrival_faces_interaction_targets() -> void:
	var sim = _start()
	var m = sim.mode
	var p = m.player
	var stations: Array = sim.map.training_stations.filter(func(st): return st.kind == "dummy")
	assert_false(stations.is_empty(), "a dummy to practise on")
	if not stations.is_empty():
		var spot: Vector2i = stations[0].spots[0]
		var dummy: Vector2i = stations[0].face[spot]
		_place(sim, spot)
		p.facing = spot - dummy
		m._order({"kind":"call", "tile":spot, "cmd":["station", "dummy"]})
		m._auto_direction()
		assert_eq(p.activity, "train")
		assert_eq(p.facing, dummy - spot)
		assert_eq(p.standing_face_point(), sim.map.tile_center(dummy))
	_place(sim, sim.kitchen.SHELF_SPOT)
	m._arrive({"kind":"call", "tile":p.tile, "cmd":["pack_snack"]})
	assert_true(p.tile + p.facing in sim.kitchen.SHELF)
	_place(sim, sim.map.WELL_SIDE)
	p.facing = p.tile - sim.map.WELL
	m._arrive({"kind":"walk", "tile":p.tile})
	assert_eq(p.facing, p.tile - sim.map.WELL, "plain walking keeps the heading")
	m._arrive({"kind":"call", "tile":sim.map.WELL, "near":true})
	assert_eq(p.facing, sim.map.WELL - p.tile)
	var npc = sim.cast.filter(func(d): return d != p)[0]
	npc._abort()
	npc.tile = sim.map.seats[0]
	npc.plan = [{"act":"eat", "mins":2.0}]
	npc._next_step()
	assert_eq(npc.standing_face_point(), sim.map.tile_center(sim.kitchen._table_tile(npc.tile)))
	H.stop(sim)


func test_context_orders_walk_and_pray() -> void:
	var sim = _start()
	if sim == null:
		return
	_to_minute(sim, 400.0)
	sim.set_speed(1)
	var m = sim.mode
	var p = m.player
	_place(sim, sim.map.BOARD_FRONT + Vector2i(0, 1))
	var goal: Vector2i = sim.map.BOARD_FRONT + Vector2i(3, 1)
	m._order({"kind": "walk", "tile": goal})
	var guard := 0
	while (not m._pending.is_empty() or p.tile != goal) and guard < 40:
		var dir: Vector2 = m._auto_direction()
		p.drive(dir, 1.0, 4.0)
		guard += 1
	assert_eq(p.tile, goal, "click-to-walk arrives")
	m._order({"kind": "pray_focus"})
	guard = 0
	while not m._pending.is_empty() and guard < 200:
		p.drive(m._auto_direction(), 1.0, 4.0)
		guard += 1
	assert_eq(sim.map.objects.get(p.tile, ""), "cushion", "pray-at-focus walks to a cushion")
	assert_eq(p.activity, "pray", "and kneels")
	H.stop(sim)


func test_talk_follows_a_moving_target() -> void:
	var sim = _start()
	if sim == null:
		return
	_to_minute(sim, 400.0)
	sim.set_speed(1)
	var m = sim.mode
	var p = m.player
	var who = null
	for c in sim.cast:
		if c != p and not c.asleep and not c.is_down():
			who = c
			break
	if who == null:
		fail("no one to talk to")
		return
	var start: Vector2i = sim.map.BOARD_FRONT + Vector2i(0, 1)
	_place(sim, start)
	who._abort()
	who.tile = start + Vector2i(4, 0)
	m._order({"kind": "talk", "who": who})
	var moved := false
	var guard := 0
	while not m._pending.is_empty() and guard < 200:
		p.drive(m._auto_direction(), 1.0, 4.0)
		if not moved and p.tile != start:
			moved = true
			who.tile = start + Vector2i(4, 3)   # they wander off mid-walk
			m._auto_direction()
			assert_false(m._walk_path.is_empty(), "still en route")
			if not m._walk_path.is_empty():
				assert_eq(sim.crime.dist(m._walk_path.back(),who.tile),1,"reroute immediately, before reaching the old tile")
		guard += 1
	assert_eq(sim.conversations.partner(), who, "the player catches up to the selected person")
	assert_eq(p.facing, who.tile - p.tile, "face the current conversation partner")
	assert_eq(p.standing_face_point(), who.position)
	assert_eq(who.standing_face_point(), p.position)
	assert_not_null(m._conversation_panel, "the conversation UI opens")
	assert_eq(p.activity, "", "there is no timed player chat")
	assert_eq(sim.speed_index, 0, "the world pauses during the exchange")
	if sim.conversations.partner() != who:
		H.stop(sim)
		return
	who.mood = -0.5
	var social := float(p.mind.needs["social"])
	for caption in ["Ask a question","How they’re feeling","Polite","Normal","Say it"]:
		var panel = m._conversation_panel
		assert_true(sim.conversations.active.lines.is_empty())
		if caption == "Say it":
			assert_true("How are you holding up?" in panel._transcript.get_parsed_text())
			var button = panel._choices.get_child(panel._choices.get_child_count()-1).get_child(0)
			assert_eq(button.text, caption)
			button.pressed.emit()
			continue
		var fields: Array = sim.conversations.Composer.form_fields(sim.conversations)
		var select: OptionButton = panel._choices.get_child(fields.size()-1).get_child(1)
		var rows: Array = fields.back().rows
		var matching := rows.filter(func(row): return row[1] == caption)
		assert_eq(matching.size(),1,caption)
		if matching.is_empty():
			H.stop(sim)
			return
		assert_eq(select.get_item_text(rows.find(matching[0])+1),caption)
		panel._edit_field(fields.size()-1,matching[0][0])
	assert_true("hard day" in sim.conversations.active["lines"][1]["text"], "the reply reflects the person's mood")
	m.act("conversation_choice", ["warm"])
	m.act("conversation_choice", ["training"])
	assert_eq(sim.conversations.active["lines"].size(), 6, "the same transcript contains a reply and another topic")
	assert_true(float(p.mind.needs["social"]) < social, "talking satisfies the player's social need")
	m.act("conversation_leave")
	assert_true(sim.conversations.active.is_empty(), "leaving closes the exchange")
	assert_eq(sim.speed_index, 1, "leaving restores the previous clock speed")
	H.stop(sim)


func test_npc_talk_to_player_opens_a_conversation_you_can_answer_or_leave() -> void:
	var sim = _start()
	var m = sim.mode
	var p = m.player
	var npc = sim.cast[0]
	p._abort()
	npc._abort()
	p.tile = sim.map.BOARD_FRONT
	npc.tile = p.tile + Vector2i(0, 1)
	var prediction: String = sim.conversations._preferred_topic(npc, p)
	var before := float(p.rel_to(npc.id)["affection"])
	npc.plan = [{"call": sim.conversations.approach.bind(npc, p)}]
	npc._next_step()
	assert_eq(sim.conversations.active.get("opener"), npc.id, "the NPC speaks first")
	assert_eq(sim.conversations.active.get("pending"), prediction, "the opening has a context-driven topic")
	assert_not_null(m._conversation_panel, "receiving Talk to opens the UI")
	assert_eq(float(p.rel_to(npc.id)["affection"]), before, "being approached does not force a relationship gain")
	m.act("conversation_choice", ["warm"])
	assert_true(m.knowledge.knows_name(npc), "answering introduces the NPC")
	assert_eq(sim.conversations.active["lines"].size(), 3, "the NPC answers your reply")
	m.act("conversation_choice", ["duty" if prediction != "duty" else "training"])
	assert_eq(sim.conversations.active["lines"].size(), 5, "you can ask a question in return")
	m.act("conversation_leave")
	assert_true(sim.conversations.active.is_empty(), "you can leave an incoming conversation")
	H.stop(sim)


func test_npc_to_npc_talk_to_uses_shared_conversation_effects() -> void:
	var sim = _start()
	var a = sim.cast[0]
	var b = sim.cast[1]
	a._abort()
	b._abort()
	a.tile = sim.map.BOARD_FRONT
	b.tile = a.tile + Vector2i(0, 1)
	a.mind.needs["social"] = 0.9
	b.mind.needs["social"] = 0.9
	var before := float(b.rel_to(a.id)["affection"])
	a.plan = [{"call": sim.conversations.approach.bind(a, b)}]
	a._next_step()
	assert_true(float(b.mind.needs["social"]) < 0.9, "the same turn effects satisfy an NPC's social need")
	assert_true(float(b.rel_to(a.id)["affection"]) > before, "the exchange changes their relationship")
	assert_true(sim.conversations.active.is_empty(), "NPCs finish their exchange without opening the player UI")
	H.stop(sim)


func test_witness_conversation_reuses_reports_and_keeps_hearsay_separate() -> void:
	var sim = _start()
	var mode = sim.mode
	var player = mode.player
	var listener = sim.cast.filter(func(d): return d != player and d.role == "outer").front()
	var actor = sim.cast.filter(func(d): return d != listener and d != player and d.role == "outer").front()
	for person in [player, listener, actor]:
		person._abort()
		person.tile = sim.map.BOARD_FRONT
	sim.word.witness(player, actor, "property_damage", "breaking a screen")
	var incident: Dictionary = sim.word.incidents.back()
	var key: String = "witness_show:incident:%d" % incident["id"]
	sim.log_event("%s sets a tray of tea on the table." % sim.link(actor), true)
	assert_true(sim.word.recent_observations(listener).any(func(r): return "tray of tea" in r["line"]),
		"an NPC can remember an ordinary deed they personally saw")

	mode.act("talk_to", [listener.id])
	assert_true(sim.conversations.choices().size() >= 12, "the conversation has a broad set of topics")
	mode.act("conversation_choice", ["witness_menu"])
	assert_true(sim.conversations.choices().any(func(row): return row[0] == key and "screen" in row[1]),
		"Talk to offers the same incident the player can report")
	mode.act("conversation_choice", [key])
	assert_eq(sim.conversations.choices().size(), 3, "the account has three generated replies")
	mode.act("conversation_choice", ["witness_reply:details"])
	assert_true(sim.conversations.active["lines"].any(func(line): return "I saw it" in line["text"]),
		"asking about details uses the evidence timestamp and location")
	assert_true(listener.mind.memories.any(func(memory): return "Heard" in memory["text"] and "screen" in memory["text"]),
		"the listener remembers the source of the account")
	assert_false(incident["witnesses"].has(listener.id), "hearing about the deed does not make the listener a witness")
	assert_false(incident["reported"], "talk does not submit a formal report")
	assert_true(sim.word.player_seen_of(actor).any(func(r): return r["inc"] == incident["id"]),
		"it remains available to report")
	mode.act("conversation_choice", ["ask_witness"])
	assert_true(sim.conversations.active["lines"].any(
		func(line): return line["speaker"] == listener.id and "tray of tea" in line["text"]),
		"asking for firsthand news draws on the NPC's own observation")
	mode.act("conversation_choice", ["witness_reply:reserve"])
	mode.act("conversation_choice", ["home"])
	assert_true(sim.conversations.active["lines"].any(
		func(line): return line["speaker"] == listener.id and listener.home in line["text"]),
		"the new topics draw on the actual character")
	mode.act("conversation_leave")
	H.stop(sim)


func test_learned_interests_appear_in_inspect_and_shared_interests_help_both_people() -> void:
	var sim = _start()
	var mode = sim.mode
	var player = mode.player
	var other = sim.cast.filter(func(d): return d != player and d.role == "outer").front()
	for person in [player, other]:
		person._abort()
		person.tile = sim.map.BOARD_FRONT
		person.mind.needs["social"] = 0.9
	player.mind.affinity = {"cats": {"kind": "love", "w": 0.8}}
	other.mind.affinity = {"cats": {"kind": "love", "w": 0.9}, "music": {"kind": "love", "w": 0.7},
		"books": {"kind": "love", "w": 0.5}, "fire": {"kind": "fear", "w": 0.8}}
	mode.knowledge.on_chat(other)
	sim.select(other)
	var inspect = sim.ui.inspect
	inspect.tabs.current_tab = UnitSheet.TAB_NAMES.find("Nature")
	assert_false("Likes:" in inspect.body.text, "unknown interests aren't visible in the inspect panel")

	mode.act("talk_to", [other.id])
	mode.act("conversation_choice", ["interests"])
	inspect.refresh()
	assert_true("[b]Likes:[/b] cats, music" in inspect.body.text, "the Nature tab lists the likes they actually disclosed")
	assert_eq(player.mind.interests_known_about(other.id), ["cats", "music"], "unspoken likes and fears stay private")
	assert_true(sim.conversations.choices().any(func(choice): return choice == ["interest:cats", "Talk about cats together"]),
		"the learned shared interest becomes a selectable follow-up")
	var before_affection := float(other.rel_to(player.id)["affection"])
	var before_social := float(player.mind.needs["social"])
	var other_social := float(other.mind.needs["social"])
	mode.act("conversation_choice", ["interest:cats"])
	assert_true(float(other.rel_to(player.id)["affection"]) > before_affection + 0.03, "bonding over a shared like builds affection")
	assert_true(float(player.mind.needs["social"]) < before_social - 0.08, "shared interest satisfies extra Social need")
	assert_true(float(other.mind.needs["social"]) < other_social - 0.08, "the listener gets the same Social benefit")
	assert_eq(other.mind.interests_known_about(player.id), ["cats"], "the NPC learns what the player volunteered")
	mode.act("conversation_leave")
	H.stop(sim)


func test_npc_interests_are_learned_and_shared_in_autonomous_conversation() -> void:
	var sim = _start()
	var a = sim.cast[0]
	var b = sim.cast[1]
	for person in [a, b]:
		person._abort()
		person.tile = sim.map.BOARD_FRONT
		person.mood = 0.0
		person.hunger = 0.15
		person.energy = 0.7
		person.traits["sociability"] = 1.0
		person.mind.needs["social"] = 0.5
		person.mind.affinity = {"cats": {"kind": "love", "w": 0.8}}
	assert_true(sim.conversations.begin(a, b), "NPCs are able to talk when they meet")
	assert_eq(a.mind.interests_known_about(b.id), ["cats"], "an NPC learns the interest from the other NPC")
	assert_eq(b.mind.interests_known_about(a.id), ["cats"], "the shared interest is reciprocated")
	assert_true(float(a.mind.needs["social"]) < 0.35, "NPCs get the shared-interest boost too")
	H.stop(sim)


func test_conversation_threads_follow_up_on_an_everyday_answer() -> void:
	var sim = _start()
	var mode = sim.mode
	var p = mode.player
	var other = sim.cast.filter(func(d): return d.role == "outer" and d != p).front()
	for d in [p, other]:
		d._abort()
		d.tile = sim.map.BOARD_FRONT
	other.mood = -0.55
	mode.act("talk_to", [other.id])
	mode.act("conversation_choice", ["check_in"])
	mode.act("conversation_leave")
	sim.total_minutes += 100.0
	other.mood = 0.65
	assert_eq(sim.conversations.threads.wanted_topic(p, other), "thread:check:check_in", "the prior answer becomes a callback")
	mode.act("talk_to", [other.id])
	mode.act("conversation_choice", ["thread:check:check_in"])
	assert_true(sim.conversations.active["lines"].any(func(line): return "Today has been kind" in line["text"]),
		"the follow-up responds to the NPC's current mood")
	H.stop(sim)


func test_conversation_threads_shared_plans_can_be_kept_or_missed() -> void:
	var sim = _start()
	var mode = sim.mode
	var p = mode.player
	var other = sim.cast.filter(func(d): return d.role == "outer" and d != p).front()
	var threads = sim.conversations.threads
	for d in [p, other]:
		d._abort()
		d.tile = sim.map.WELL_SIDE
		d.mind.affinity["poetry"] = {"kind": "love", "w": 0.8}
	p.mind.learn_interest(other.id, "poetry")
	mode.act("talk_to", [other.id])
	mode.act("conversation_choice", ["thread:plan:poetry"])
	mode.act("conversation_choice", ["thread:accept_plan"])
	mode.act("conversation_leave")
	assert_eq(threads.plans.size(), 1, "agreeing to meet creates an appointment")
	if threads.plans.is_empty():
		H.stop(sim)
		return
	var plan: Dictionary = threads.plans.values().front()
	assert_true(mode.journal.has("social:%d" % plan["id"]), "the agreed time and place appear in the player's journal")
	var before := float(other.rel_to(p.id)["affection"])
	sim.total_minutes = float(plan["at"])
	threads.step()
	assert_eq(plan["status"], "kept", "both people arriving keeps the plan")
	assert_true(float(other.rel_to(p.id)["affection"]) > before, "keeping the plan builds the relationship")

	mode.act("talk_to", [other.id])
	mode.act("conversation_choice", ["thread:plan:poetry"])
	mode.act("conversation_choice", ["thread:accept_plan"])
	mode.act("conversation_leave")
	var missed: Dictionary = threads.plans.values().back()
	assert_ne(missed["id"], plan["id"], "the pair can make new plans after keeping one")
	p.tile = sim.map.BOARD_FRONT
	sim.total_minutes = float(missed["at"])
	threads.step()
	sim.total_minutes += 41.0
	threads.step()
	assert_eq(missed["status"], "missed", "waiting alone ends in a missed plan")
	var grudge := float(other.rel_to(p.id)["grudge"])
	p.tile = other.tile
	mode.act("talk_to", [other.id])
	mode.act("conversation_choice", ["thread:missed"])
	assert_true(missed["repaired"], "the pair can talk about the missed plan")
	assert_true(float(other.rel_to(p.id)["grudge"]) < grudge, "the apology reduces the grudge")
	H.stop(sim)


func test_conversation_threads_dispute_repairs_trust_without_changing_the_record() -> void:
	var sim = _start()
	var mode = sim.mode
	var p = mode.player
	var people: Array = sim.cast.filter(func(d): return d.role == "outer" and d != p)
	var actor = people[0]
	var friend = people[1]
	for d in [p, actor, friend]:
		d._abort()
		d.tile = sim.map.BOARD_FRONT
	sim.word.witness(p, actor, "property_damage", "breaking a screen")
	var incident: Dictionary = sim.word.incidents.back()
	var id: String = "witness_show:incident:%d" % incident["id"]
	mode.act("talk_to", [friend.id])
	mode.act("conversation_choice", ["witness_menu"])
	mode.act("conversation_choice", [id])
	mode.act("conversation_leave")
	actor.rel_to(p.id)["grudge"] = 0.3
	mode.act("talk_to", [actor.id])
	mode.act("conversation_choice", ["thread:account"])
	mode.act("conversation_choice", ["thread:side"])
	assert_true(sim.conversations.active.get("heard_side", false), "the person named in the story gets to give their side")
	mode.act("conversation_choice", ["thread:apologize"])
	assert_true(float(actor.rel_to(p.id)["grudge"]) < 0.3, "apologizing repairs some trust")
	assert_true(sim.conversations.threads.account_about(p, actor)["settled"], "the same apology can't be farmed")
	var repaired := float(actor.rel_to(p.id)["grudge"])
	sim.conversations.threads.settle_account(p, actor, sim.conversations.threads.account_about(p, actor), "apologize")
	assert_eq(float(actor.rel_to(p.id)["grudge"]), repaired, "repeating the apology applies no extra repair")
	assert_false(incident["reported"], "a conversation does not create an Elder report")
	assert_true(incident["witnesses"].has(p.id), "an apology does not erase what you saw")
	H.stop(sim)


func test_context_theft_actions() -> void:
	var sim = _start()
	if sim == null:
		return
	_to_minute(sim, 400.0)
	var m = sim.mode
	var p = m.player
	var victim = null
	for d in sim.cast:
		if d != p and not d.items.is_empty() and d.items[0]["location"] == "chest":
			victim = d
			break
	_place(sim, victim.bed_tile)
	m._do_search_chest(victim)
	m._do_steal(victim)
	H.advance(sim, 5)
	assert_not_null(p.carrying, "stole an item")
	var log_stash: Dictionary = sim.crime.stashes.filter(func(st): return st.id == "log").front()
	_place(sim, log_stash.tile)
	m._do_hide()
	assert_true(p.carrying == null, "hid it in the log")
	m._do_search_log()
	assert_not_null(p.carrying, "found it in the log again")
	_place(sim, victim.bed_tile)
	m._do_return(victim)
	assert_eq(victim.items[0]["location"], "chest", "returned to the chest")
	m._do_own_chest()
	H.stop(sim)


func test_lore_pages_and_season_hud() -> void:
	var sim = _start()
	if sim == null:
		return
	sim.show_focus_info()
	assert_true(sim.info.has("body") and String(sim.info["body"]).length() > 200, "focus page has a story")
	sim.ui.refresh()
	assert_true(sim.ui.inspect.visible, "info shows in the inspect panel")
	sim.show_temple_info()
	assert_true(String(sim.info["body"]).contains("Precepts"), "temple page lists precepts")
	sim.select(null)
	assert_true(sim.info.is_empty(), "select clears the page")
	# Every focus kind has a story.
	var TL = preload("res://scripts/worldgen/temple_lore.gd")
	for kind in TL.ORIGINS.keys():
		var f := {"id": kind, "name": "the thing", "hall": "Hall", "blessing_text": "luck", "god_name": "Mo"}
		assert_true(String(TL.focus_page({}, f)["body"]).length() > 100, "story for %s" % kind)
	sim.season._hud_panel.visible = false
	sim.season.new_day()
	assert_true(sim.season._hud_panel.visible, "season panel returns on a new day")
	H.stop(sim)


func test_pickpocket_and_inventory() -> void:
	var sim = _start()
	if sim == null:
		return
	_to_minute(sim, 400.0)
	var p = sim.mode.player
	var v = null
	for d in sim.cast:
		if d != p:
			v = d
			break
	var before: int = p.coins
	var victim_before: int = v.coins
	_place(sim,sim.map.BOARD_FRONT)
	v.tile = v.bed_tile
	sim.mode._do_pickpocket(v)
	assert_eq(p.coins,before,"remote pickpocket cannot take coins")
	assert_eq(v.coins,victim_before)
	_place(sim,v.tile)
	for i in 12:
		sim.mode._do_pickpocket(v)
	assert_true(p.coins != before or v.coins != 3, "pickpocketing moved some coins or got caught")
	sim.ui.toggle_inventory()
	assert_true(sim.ui.inventory.visible, "E opens the inventory")
	sim.ui.toggle_inventory()
	H.stop(sim)


func test_context_menu_groups_subjects_into_submenus() -> void:
	var sim = _start()
	if sim == null:
		return
	_to_minute(sim, 400.0)
	var m = sim.mode
	var other = null
	for d in sim.cast:
		if d != m.player:
			other = d
			break
	var c: Vector2i = sim.map.cushions[0]
	other.tile = c
	other.position = sim.map.tile_center(c)
	m._open_context_menu(sim.map.tile_center(c), Vector2(300, 300))
	var menu: PopupMenu = m._menu
	assert_not_null(menu, "a menu opened")
	assert_gte(menu.item_count, 2, "a person and the cushion are listed as separate entries")
	var has_sub := false
	for i in menu.item_count:
		if menu.get_item_submenu_node(i) != null:
			has_sub = true
	assert_true(has_sub, "entries open submenus")
	m._open_context_menu(sim.map.tile_center(sim.map.BOARD_FRONT + Vector2i(0, 3)), Vector2(300, 300))
	assert_gte(menu.item_count, 1, "a lone subject lists its actions directly")
	H.stop(sim)


func test_morning_prayer_grants_fortune() -> void:
	var sim = _start()
	if sim == null:
		return
	_to_minute(sim, 316.0)
	var p = sim.mode.player
	var cushion := Vector2i(-1, -1)
	for c in sim.map.cushions:
		if not sim.cushion_occ.has(c):
			cushion = c
			break
	_place(sim, cushion)
	var a: Dictionary = p.available_action()
	assert_eq(a.get("kind", ""), "pray", "a cushion offers prayer")
	assert_eq(p.interact(), "pray", "interact prays")
	assert_eq(p.activity, "pray", "praying")
	_to_minute(sim, 362.0)
	assert_true(p.fortune > 0.0, "prayer granted Fortune (%.2f)" % p.fortune)
	assert_eq(p.activity, "", "prayer ended with the event")
	H.stop(sim)


func test_sitting_at_breakfast() -> void:
	var sim = _start()
	if sim == null:
		return
	_to_minute(sim, 380.0)
	var p = sim.mode.player
	p.hunger = 0.8
	var seat := Vector2i(-1, -1)
	for s in sim.map.seats:
		if not sim.seat_occ.has(s):
			seat = s
			break
	_place(sim, seat)
	assert_eq(p.available_action().get("kind", ""), "eat", "an empty seat at breakfast offers a meal")
	p.interact()
	assert_eq(sim.seat_occ.get(seat, -1), p.id, "the seat is taken by the player")
	var table: Vector2i = sim.kitchen._table_tile(seat)
	assert_eq(p.facing, table - seat)
	assert_eq(p.standing_face_point(), sim.map.tile_center(table))
	var breakfast: Dictionary = sim.current_event()
	while not sim.kitchen.food_for(p) and sim.minute_of_day() < float(breakfast["end"]):
		H.advance(sim, 1)
	assert_true(sim.kitchen.food_for(p), "the server reaches the player's table during breakfast")
	assert_ne(sim.kitchen.dish_for(sim.current_event()), "", "a real dish is on the table")
	H.advance(sim, 6)
	assert_true(p.hunger < 0.7, "hunger falls while you eat, not only at the end")
	H.advance(sim, 19)
	assert_eq(p.hunger < 0.1, true, "ate breakfast")
	assert_false(sim.seat_occ.get(seat, -1) == p.id, "left the seat after eating")
	H.stop(sim)


func test_dusting_chores() -> void:
	var sim = _start()
	if sim == null:
		return
	_to_minute(sim, 440.0)
	var p = sim.mode.player
	p.job = "dust"   # the rota is shuffled per Season: give the player a dusting day
	p.duty_room = "west_dorm"
	p.chores_done = false
	assert_false(p.has_tool("broom"), "no broom at first")
	var cab = null
	for c in sim.gear.containers.values():
		if sim.gear.count_in(c, "broom") > 0:
			cab = c
	assert_not_null(cab, "a broom cabinet still has a broom")
	assert_true(sim.gear.take(p, cab["tile"], "broom")["ok"], "took a broom from the cabinet")
	assert_true(p.has_tool("broom"), "broom in hand")
	var t := Vector2i(5, 13)
	var r: Rect2i = sim.map.rooms[p.duty_room]["rect"]
	t = r.get_center()
	for y in range(r.position.y + 1, r.end.y - 1):
		for x in range(r.position.x + 1, r.end.x - 1):
			var c := Vector2i(x, y)
			if sim.map.walkable(c) and sim.map.objects.get(c, "") == "":
				t = c
	sim.map.dust[sim.map.idx(t)] = 0.8
	_place(sim, t)
	assert_eq(p.available_action().get("kind", ""), "dust", "a dusty floor offers dusting")
	p.interact()
	H.advance(sim, 8)
	assert_true(sim.map.dust[sim.map.idx(t)] < 0.5, "dust went down")
	assert_true(float(sim.dust_credit.get(p.id, 0.0)) > 0.0, "the Prior's tally saw it")
	H.stop(sim)


func test_watch_mode_and_speed_cap() -> void:
	var sim = _start()
	if sim == null:
		return
	var mode = sim.mode
	sim.set_all_seeing(true)
	assert_false(sim.all_seeing, "no All-seeing while playing")
	sim.set_speed(6)
	assert_eq(sim.speed_index, mode.PLAY_MAX_SPEED, "play mode caps the speed")
	mode.set_watch(true)
	assert_false(mode.player.controlled, "watch mode: autopilot")
	sim.set_all_seeing(true)
	assert_true(sim.all_seeing, "All-seeing allowed while watching")
	sim.set_speed(6)
	assert_eq(sim.speed_index, 6, "full speed while watching")
	# The autopilot player lives a normal day.
	H.advance(sim, 200)
	assert_ne(mode.player.goal_text, "", "autopilot is doing something")
	mode.set_watch(false)
	assert_false(sim.all_seeing, "back to play turns All-seeing off")
	assert_true(mode.player.controlled, "back in control")
	mode.set_watch(false)
	H.stop(sim)


func test_skip_to_next_event() -> void:
	var sim = _start()
	if sim == null:
		return
	var mode = sim.mode
	mode.set_watch(true)
	sim.set_speed(1)
	mode.skip_to_next_event()
	assert_true(mode.skipping, "skipping")
	assert_eq(sim.speed(), mode.SKIP_SPEED, "runs fast while skipping")
	var guard := 0
	while mode.skipping and guard < 2000:
		H.advance(sim, 1)
		mode._process(0.0)
		guard += 1
	assert_false(mode.skipping, "the skip ends")
	assert_true(sim.minute_of_day() >= 290.0 and sim.minute_of_day() <= 310.0, "stopped near the morning bell (%.0f)" % sim.minute_of_day())
	mode.set_watch(false)
	H.stop(sim)


func test_knowledge_limits_the_feed() -> void:
	var sim = _start()
	if sim == null:
		return
	var mode = sim.mode
	var p = mode.player
	_place(sim, Vector2i(5, 5) if p.dorm == "west_dorm" else Vector2i(38, 5))
	sim.log_event("A secret thing (%s)." % sim.link(sim.cast[0]), false)
	var secret: Dictionary = sim.feed[sim.feed.size() - 1]
	assert_false(mode.entry_visible(secret), "secrets stay hidden in play mode")
	# Someone far away, in another building.
	var far = null
	for d in sim.cast:
		if d != p and sim.map.room_at(d.tile) != sim.map.room_at(p.tile):
			far = d
			break
	if far == null:
		far = sim.cast[0]
		far.tile = Vector2i(8, 22)
	sim.log_event("%s does something far away." % sim.link(far), true)
	var e: Dictionary = sim.feed[sim.feed.size() - 1]
	assert_false(mode.entry_visible(e), "unwitnessed news isn't known yet")
	assert_eq(mode.knowledge.hearsay.size() > 0, true, "it's on its way as hearsay")
	H.advance(sim, 200)
	mode.knowledge.update(1.0)
	assert_true(mode.entry_visible(e), "it arrives later as hearsay")
	assert_true(e.get("heard", false), "marked as heard")
	sim.log_event("The bell rings.", true)
	assert_true(mode.entry_visible(sim.feed[sim.feed.size() - 1]), "temple-wide events are known at once")
	H.stop(sim)


func test_knowledge_grows_with_time() -> void:
	var sim = _start()
	if sim == null:
		return
	var k = sim.mode.knowledge
	var o = sim.cast[3]
	o.tile = sim.mode.player.tile + Vector2i(1, 0)
	assert_eq(k.revealed_traits(o).size(), 0, "a stranger at first")
	k.update(200.0)
	assert_true(k.knows_name(o), "learned their name")
	assert_true(k.revealed_traits(o).size() >= 3, "noticed a few traits")
	H.stop(sim)


func test_posting_notices_and_tea() -> void:
	var sim = _start()
	if sim == null:
		return
	var mode = sim.mode
	_to_minute(sim, 700.0)
	var before: int = sim.notices.size()
	mode.post_free("Broom", "Who is borrow my good broom, please to return.")
	assert_eq(sim.notices.size(), before + 1, "free notice pinned")
	mode.post_lost(mode.player.items[0], 10)
	assert_eq(sim.notices[sim.notices.size() - 1]["kind"], "lost", "LOST notice pinned")
	assert_true(mode.post_tea(840.0, 0), "tea invitation pinned")
	var ev: Dictionary = sim.event_by_id("tea1")
	assert_false(ev.is_empty(), "tea is on today's schedule")
	for d in sim.cast:
		d.notices_read = sim.notices_version
		if d != mode.player:
			d.add_affection(mode.player, 0.6)
	mode.toggle_reminder({"key": "1:tea1", "name": ev["name"], "day": sim.day(), "start": 840.0, "where": ""})
	assert_true(mode.has_reminder("1:tea1"), "reminder set")
	_to_minute(sim, 785.0)
	mode._process(0.0)
	assert_true(mode.reminders[0]["fired"], "reminder chimed an hour before")
	var coming := 0
	for d in sim.cast:
		if d.attending.get("tea1", false) and d != mode.player:
			coming += 1
	assert_true(coming > 0, "somebody decided to come to tea (%d)" % coming)
	_place(sim, ev["spot"])
	_to_minute(sim, 890.0)
	mode._process(0.0)
	assert_true(mode.gatherings[0]["done"], "tea finished")
	H.stop(sim)


func test_director_scores_and_cuts() -> void:
	var sim = _start()
	if sim == null:
		return
	var mode = sim.mode
	assert_true(float(Director.score("[b]The duel begins![/b]")[0]) >= 0.9, "a duel is a highlight")
	assert_true(float(Director.score("The bell rings.")[0]) < 0.3, "a bell is not")
	mode.set_watch(true)
	mode.toggle_director()
	assert_true(mode.director.auto, "auto-director on")
	var a = sim.cast[4]
	sim.log_event("[b]The duel begins![/b] %s faces someone." % sim.link(a), true)
	assert_eq(mode.director.camera_target(), a, "the camera cuts to the duel")
	mode.director.shot_age = 99.0
	mode.director.quiet = 99.0
	mode.director.update(0.1)
	assert_not_null(mode.director.camera_target(), "a 'meanwhile' shot between highlights")
	mode.set_watch(false)
	assert_false(mode.director.auto, "the director is a watch-mode thing")
	H.stop(sim)


func test_ui_panels_render() -> void:
	var sim = _start()
	if sim == null:
		return
	var ui = sim.ui
	H.advance(sim, 120)
	for d in sim.cast:
		sim.select(d)
		ui.refresh()
		assert_true(ui.inspect.visible, "inspect opens for %s" % d.short_name())
		assert_true(ui.inspect.body.text.length() > 10, "inspect has text for %s" % d.short_name())
	sim.mode.set_watch(true)
	sim.set_all_seeing(true)
	sim.select(sim.cast[1])
	ui.refresh()
	ui.inspect.open_tab("Nature")
	assert_true(ui.inspect.body.text.contains("Traits"), "all-seeing inspect shows traits on the Nature tab")
	ui.inspect.open_tab("People")
	assert_true(ui.inspect.body.text.contains("Between them"), "People tab lists relationships")
	ui.inspect.open_tab("Overview")
	sim.mode.set_watch(false)
	sim.select(null)
	for tab in ["board", "post", "journal"]:
		ui.board.open(tab)
		ui.refresh()
		assert_true(ui.board.visible, "%s tab opens" % tab)
	assert_true(sim.mode.journal.size() > 0, "reading the board fills the journal")
	ui.close_popups()
	assert_false(ui.board.visible, "Escape closes the board")
	ui.clock.refresh()
	assert_true(ui.clock.big.text.contains("Hour of the"), "clock shows the double-hour")
	ui.rebuild_feed()
	ui.toast("hello")
	assert_true(ui.toast_box.get_child_count() > 0, "toasts show")
	H.stop(sim)


## Real frames (not just sim steps): the UI, camera, director, shroud and pause filter all tick.
func test_live_frames_in_both_modes() -> void:
	var sim = _start()
	if sim == null:
		return
	sim.set_speed(3)
	for i in 90:
		await tree.process_frame
	sim.toggle_pause()
	for i in 10:
		await tree.process_frame
	assert_true(sim.ui.held_breath.visible, "the held-breath filter shows while paused")
	sim.mode.set_watch(true)
	sim.set_speed(6)
	sim.mode.toggle_director()
	sim.set_all_seeing(true)
	for i in 120:
		await tree.process_frame
	sim.mode.skip_to_next_event()
	for i in 60:
		await tree.process_frame
	assert_true(sim.total_minutes > 300.0, "time moved (%.0f)" % sim.total_minutes)
	sim.mode.set_watch(false)
	sim.speed_index = 0
	H.stop(sim)


func _walk_out(m, p) -> void:
	var guard := 0
	while not m._pending.is_empty() and guard < 400:
		p.drive(m._auto_direction(), 1.0, 4.0)
		guard += 1


func test_player_meditates_and_breathes_from_the_menu() -> void:
	var sim = _start()
	if sim == null:
		return
	_to_minute(sim, 800.0)
	sim.set_speed(1)
	var m = sim.mode
	var p = m.player
	_place(sim, sim.map.BOARD_FRONT + Vector2i(0, 1))
	var c: Vector2i = Vector2i(-1, -1)
	for cu in sim.map.cushions:
		if not sim.cushion_occ.has(cu) and not sim.map.find_path(p.tile, cu).is_empty():
			c = cu
			break
	assert_ne(c, Vector2i(-1, -1), "a free cushion to sit on")
	m._order({"kind": "call", "tile": c, "fn": func(): m._do_meditate(c)})
	_walk_out(m, p)
	assert_eq(p.tile, c, "walked to the cushion")
	assert_eq(p.activity, "meditate", "and meditates")
	assert_eq(sim.cushion_occ.get(c, -1), p.id, "holding the cushion")
	# An outer disciple whose breath is steady enough feels qi from meditation alone.
	p.realm = 0
	p.skills["breathing"] = 0.9
	var b0: float = p.skills["breathing"]
	var guard := 0
	while p.realm == 0 and guard < 30:
		if p.activity != "meditate":
			p._abort()
			m._do_meditate(c)
		H.advance(sim, 20)
		guard += 1
	assert_gte(p.realm, 1, "meditation lets the player feel qi")
	assert_gte(float(p.skills["breathing"]), b0, "breathing does not fall")
	# Breathing exercises at the well.
	m._order({"kind": "call", "tile": sim.map.WELL_SIDE, "fn": func(): m._do_breathe()})
	_walk_out(m, p)
	assert_eq(p.activity, "breathe", "breathing exercises at the well")
	assert_false(sim.cushion_occ.get(c, -1) == p.id, "left the cushion behind")
	var b1: float = p.skills["breathing"]
	H.advance(sim, 10)
	assert_true(float(p.skills["breathing"]) > b1 or b1 >= 1.0, "breathing exercises train Breathing")
	H.stop(sim)


func test_player_attends_a_lecture_from_the_self_menu() -> void:
	var sim = _start()
	if sim == null:
		return
	var prog = sim.progression
	var teacher = null
	for d in sim.cast:
		if d != sim.mode.player and (d.rank_level >= 2 or d.role == "prior") and not d.is_down():
			teacher = d
			break
	assert_not_null(teacher, "someone can lecture")
	_to_minute(sim, 760.0)
	sim.set_speed(1)
	var ev := {"id": "lecture_test", "kind": "lecture", "name": "Lecture: test", "start": prog.LECTURE["start"],
		"end": prog.LECTURE["end"], "room": "buddha_hall", "teacher": teacher.id, "topic": {"skill": "breathing", "title": "Test"}}
	sim.events_today.append(ev)
	for d in sim.cast:
		d.attending[ev["id"]] = d == teacher
	var m = sim.mode
	var p = m.player
	_place(sim, sim.map.BOARD_FRONT + Vector2i(0, 1))
	var found := false
	for e in m._my_events():
		if e[1] == ev:
			found = true
	assert_true(found, "the lecture is offered in the self menu")
	m._go_to_event(ev)
	_walk_out(m, p)
	assert_eq(p.goal_key, "attend:lecture_test", "the player counts as attending")
	assert_eq(p.activity, "listen", "and listens")
	p.energy = 1.0
	H.advance(sim, int(float(ev["end"]) - 5.0 - sim.minute_of_day()))
	assert_true(prog._present(p, ev), "the lecture counts the player as present when it resolves")
	H.advance(sim, 10)
	assert_true(p.done_events.has(ev["id"]), "the lecture is done for the player")
	H.stop(sim)


func test_duel_offered_in_the_self_menu() -> void:
	var sim = _start()
	if sim == null:
		return
	_to_minute(sim, 600.0)
	var p = sim.mode.player
	var foe = sim.cast[0] if sim.cast[0] != p else sim.cast[1]
	var ev := {"id": "duel_test", "kind": "duel", "name": "Duel", "start": 960.0, "end": 1020.0, "room": "courtyard", "a": p.id, "b": foe.id, "day": sim.day()}
	sim.events_today.append(ev)
	var labels: Array = sim.mode._my_events().map(func(e): return e[0])
	assert_true(labels.any(func(l): return "Go to your duel with" in l), "your duel is offered")
	H.stop(sim)


func test_player_can_do_assigned_hall_work() -> void:
	var sim = _start()
	if sim == null:
		return
	var player = sim.mode.player
	player._abort()
	player.job = "copy"
	player.chores_done = false
	player.job_count = 0
	sim.speed_index = 1
	assert_true("copying sutras" in sim.mode.chore_label(), "assigned hall work appears in the player menu")
	sim.mode.act("chore", [""])
	for i in 180:
		sim.mode._process(0.4)
		H.advance(sim, 1)
		if player.job_count > 0:
			break
	assert_gte(player.job_count, 1, "copying sutras credits the same duty counter as NPC work")
	H.stop(sim)


func test_action_beats_loop_and_pop_up_what_each_loop_earned() -> void:
	var sim = _start()
	if sim == null:
		return
	var p = sim.mode.player
	p._abort()
	p.activity = "breathe"
	p.activity_left = 120.0
	var b = p.beats
	b.update(p, 0.016, true, false)   # starts counting
	assert_eq(b.act, "breathe", "the counter follows the current action")
	var popped := 0
	var dings := 0
	var last_flash: Array = b.flash.duplicate()
	for i in 12:
		H.advance(sim, 1)
		p.activity_left = 120.0   # keep the session going
		b.update(p, 0.016, true, false)
		for k in 3:
			if b.flash[k] < last_flash[k]:
				dings += 1
		last_flash = b.flash.duplicate()
		for q in b.popups:
			if float(q["age"]) == 0.0:
				popped += 1
	assert_true(dings >= 6, "the numerals light one after another, every sim minute or so (%d)" % dings)
	assert_true(popped >= 1, "a finished loop pops up what it earned")
	var texts: Array = b.popups.map(func(q): return q["text"])
	var any_breathing := false
	for t in texts:
		any_breathing = any_breathing or ("Breathing" in t or "Qi" in t)
	for t in texts:
		assert_false("." in t, "pop-ups show whole numbers: %s" % t)
	assert_true(any_breathing, "breathing practice reports breathing or qi gains: %s" % [texts])
	b.update(p, 0.016, false, false)
	assert_eq(b.act, "", "stopping clears the counter")
	H.stop(sim)


func test_private_chest_search_requires_presence_and_actual_container() -> void:
	var sim = _start()
	var p = sim.mode.player
	var owner = sim.cast.filter(func(d):return d != p and not d.items.is_empty()).front()
	var other = sim.cast.filter(func(d):return d != p and d != owner and not d.items.is_empty()).front()
	var absent: Dictionary = owner.items[0]
	var foreign: Dictionary = other.items[0]
	# Intentionally stale labels cannot override real holdings.
	assert_true(sim.item_world.move(absent.item_id,sim.item_world.pouch_of(other.id),other.id,"test absent"))
	assert_true(sim.item_world.move(foreign.item_id,sim.item_world.chest_of(owner.id),owner.id,"test foreign item"))
	absent.location = "chest"  # deliberately stale legacy mirror
	foreign.location = "carried"  # likewise not the physical chest
	assert_eq(absent.location,"chest")
	assert_false(sim.mode.chest_contents(owner).has(absent))
	assert_true(sim.mode.chest_contents(owner).has(foreign))
	_place(sim,sim.map.BOARD_FRONT)
	p._abort()
	sim.ui.inventory.visible = false
	sim.mode._do_search_chest(owner)
	assert_eq(p.activity,"","cannot begin remotely")
	sim.mode._search_done(owner)
	assert_false(sim.ui.inventory.visible,"cannot open a distant chest")
	_place(sim,owner.bed_tile)
	sim.mode._do_search_chest(owner)
	assert_eq(p.activity,"look")
	_place(sim,sim.map.BOARD_FRONT)
	sim.mode._search_done(owner)
	assert_false(sim.ui.inventory.visible,"moving away before completion prevents discovery")
	_place(sim,owner.bed_tile)
	p._abort()
	sim.mode._search_done(owner)
	assert_true(sim.ui.inventory.visible,"physical inspection opens real contents")
	assert_eq(sim.item_world.get_item(foreign.item_id).owner_id,other.id)
	H.stop(sim)


func test_inspect_floor_preserves_walk_and_reads_the_clicked_tile() -> void:
	var sim = _start()
	var m = sim.mode
	var floor_tile: Vector2i = sim.map.seats[0]
	sim.map.dust[sim.map.idx(floor_tile)] = 0.375
	m._order({"kind":"walk", "tile":sim.map.BOARD_FRONT})
	var before: Array = m._walk_path.duplicate()
	var at: Vector2i = m.player.tile
	m._open_context_menu(sim.map.tile_center(floor_tile), Vector2(280,240))
	var index := -1
	for i in m._menu.item_count:
		if m._menu.get_item_text(i) == "Inspect floor":
			index = i
	assert_true(index >= 0, "floor available beneath a seat")
	if index >= 0:
		m._menu.id_pressed.emit(m._menu.get_item_id(index))
		assert_eq(sim.selected_tile, floor_tile)
		var detail: String = sim.describe_tile(sim.selected_tile)
		assert_true("Dust: 37%" in detail)
		assert_true("Air " in detail and "°C" in detail)
		assert_eq(m.player.tile, at)
		assert_eq(m._walk_path, before)
		assert_eq(m._pending.get("kind"), "walk")
	H.stop(sim)


func test_crowded_click_detours_or_waits_then_completes_once() -> void:
	var sim = _start()
	var m = sim.mode
	var p = m.player
	var grid = sim.map
	var start := Vector2i(4, 5)
	var block := start + Vector2i.RIGHT
	var dest := block + Vector2i.RIGHT
	# Isolate a three-tile passage and an optional parallel lane.
	for x in range(3, 8):
		for y in range(3, 7):
			var t := Vector2i(x,y)
			var wall := x in [3,7] or y in [3,6]
			grid.kind[grid.idx(t)] = grid.WALL if wall else grid.GROUND
			grid.astar.set_point_solid(t,wall)
	for d in sim.cast:
		d._abort()
		d.tile = grid.BOARD_FRONT
		d.pos = grid.tile_center(d.tile)
	var other = sim.cast.filter(func(d): return d != p)[0]
	other.tile = block
	other.pos = grid.tile_center(block)
	_place(sim,start)
	var hits := []
	var order := {"kind":"call","tile":dest,"fn":func(): hits.append(p.tile)}
	m._order(order)
	assert_false(block in m._walk_path, "walk around the blocker")
	assert_false(grid.astar.is_point_solid(block), "routing leaves the terrain unchanged")
	for i in 80:
		p.drive(m._auto_direction(),0.05,4.0)
	assert_eq(hits,[dest])
	_place(sim,start)
	hits.clear()
	grid.kind[grid.idx(block + Vector2i.UP)] = grid.WALL
	grid.astar.set_point_solid(block + Vector2i.UP,true)
	m._order(order)
	for i in 70:
		p.drive(m._auto_direction(),0.05,4.0)
	assert_true(p.pos.x <= other.pos.x - p.BODY_GAP)
	assert_false(m._pending.is_empty())
	assert_true(hits.is_empty())
	other.tile = grid.BOARD_FRONT
	other.pos = grid.tile_center(other.tile)
	for i in 50:
		p.drive(m._auto_direction(),0.05,4.0)
	assert_eq(hits,[dest], "resume the original action once")
	# A prolonged block must never turn off an NPC's collision with the player.
	_place(sim,block)
	p.journal_pos = p.pos
	other.tile = start
	other.pos = p.pos - Vector2(p.BODY_GAP,0)
	other.path = [block,dest]
	other._blocked_min = 10.0
	assert_false(other._step_toward(Vector2.RIGHT, 4.0))
	H.stop(sim)


func test_explicit_prayer_and_seat_ignore_incidental_talk() -> void:
	var sim = _start()
	var m = sim.mode
	var p = m.player
	var other = sim.cast.filter(func(d): return d != p and not d.is_down())[0]
	for spot in [sim.map.cushions[0], sim.map.seats[0]]:
		_place(sim,spot)
		other.tile = p.tile + p.facing
		var prayer: bool = spot == sim.map.cushions[0]
		var kind := "pray" if prayer else "sit"
		var occupied: Dictionary = sim.cushion_occ if prayer else sim.seat_occ
		occupied.erase(spot)
		assert_eq(p.available_action().kind,"talk")
		m._order({"kind":kind,"tile":spot})
		m._auto_direction()
		assert_eq(p.activity,kind)
		assert_true(sim.conversations.active.is_empty())
		var entry: Dictionary = m.inputs.back()
		assert_eq(entry.c,"interact")
		p._abort()
		occupied[spot] = other.id
		assert_eq(m._exec(entry.c,entry.a),"","recheck occupancy during replay")
		assert_eq(occupied[spot],other.id)
		assert_eq(p.activity,"")
		occupied.erase(spot)
		m._exec(entry.c,entry.a)
		assert_eq(p.activity,kind)
	H.stop(sim)


func test_inspection_separates_my_crush_from_their_attitude() -> void:
	var sim = _start()
	var p = sim.mode.player
	var o = sim.cast.filter(func(d): return d != p)[0]
	sim.mode.knowledge.on_chat(o)
	p.mind.crush_id = o.id
	o.mind.crush_id = -1
	p.mind.sworn.erase(o.id)
	p.rel_to(o.id).affection = 0.35
	o.rel_to(p.id).affection = 0.0
	o.rel_to(p.id).grudge = 0.0
	var description: String = UnitSheet.joined(UnitSheet.known_tabs(sim.ui.inspect,o))
	assert_true("They seem polite toward you" in description)
	assert_true("You have a crush on " + o.short_name() in description)
	assert_true("You consider " + o.short_name() + " a friend" in description)
	p.mind.crush_id = -1
	o.mind.crush_id = p.id
	description = UnitSheet.joined(UnitSheet.known_tabs(sim.ui.inspect,o))
	assert_false("crush" in description.to_lower(), "their private crush stays private")
	H.stop(sim)

extends "res://tests/lib/test_case.gd"
const H = preload("res://tests/lib/sim_harness.gd")
var s
var c
var t
var p
var n

func before_each() -> void:
	s = H.start(tree, 4242)
	s.mode.set_watch(false)
	c = s.conversations
	t = c.threads
	p = s.mode.player
	n = s.cast.filter(func(d): return d != p and d.role == "outer" and s.gear.hand_of(d) == null).front()
	for d in [p,n]:
		d._abort()
		d.tile = s.map.BOARD_FRONT
	n.tile += Vector2i.DOWN
	n.traits.kindness = 1
	n.energy = 1.0
	n.rel_to(p.id).affection = 0.2
	n.rel_to(p.id).grudge = 0
	s.mode.act("talk_to", [n.id])

func after_each() -> void:
	H.stop(s)

func pick(key: String) -> void:
	assert_true(c.choices().any(func(o): return o[0] == "ask:" + key), "available " + key)
	s.mode.act("conversation_choice", ["ask:" + key])

func propose(kind: String) -> void:
	pick("favor" if kind == "practice" else "place")
	pick(kind)
	pick("at:" + str(int(t.open_times(p, n).front())))

func test_social_requests_board() -> void:
	propose("board")
	assert_true(c.preview().contains("notice board"))
	pick("cancel")
	assert_true(t.plans.is_empty() and c.active.lines.is_empty())
	propose("board")
	pick("tone:1")
	var preview = c.preview()
	pick("confirm")
	assert_true(preview.contains(c.active.lines[0].text))
	s.mode.act("conversation_leave")
	var plan = t.plans[1]
	assert_eq(s.mode.journal["social:1"].where, "The notice board")
	s.total_minutes = plan.at
	assert_eq(t.meeting_steps(n)[0].walk, s.map.BOARD_FRONT)
	n.tile = s.map.WELL_SIDE
	t.step()
	assert_eq(plan.status, "scheduled")
	n.tile = s.map.BOARD_FRONT + Vector2i.DOWN
	t.step()
	assert_eq(plan.status, "kept")

func test_social_requests_training() -> void:
	propose("practice")
	pick("confirm")
	s.mode.act("conversation_leave")
	var plan = t.plans[1]
	s.total_minutes = plan.at
	p.tile = t.destination(plan, p)
	n.tile = t.destination(plan, n)
	n.plan = t.meeting_steps(n)
	n._next_step()
	n._next_step()
	n._next_step()
	assert_eq(n.activity, "train")
	t.step()
	s.total_minutes += 6
	t.step()
	assert_eq(plan.status, "scheduled")
	p.practise_stance("horse")
	t.step()
	for i in 5:
		assert_eq(plan.status, "scheduled")
		s.total_minutes += 1
		t.step()
	assert_eq(plan.status, "kept")

func test_social_requests_refusal() -> void:
	n.traits.pride = 1
	propose("well")
	pick("tone:2")
	pick("confirm")
	assert_true(t.plans.is_empty())
	assert_true(c.active.lines.back().text.contains("order"))

func test_social_requests_tool() -> void:
	var h = s.gear.make("bucket")
	s.gear.receive(n, h)
	pick("favor")
	pick("tool")
	assert_true(c.preview().contains("bucket") and s.gear.hand_of(p) == null)
	pick("confirm")
	assert_true(s.gear.hand_of(n) == null)
	assert_eq(s.gear.hand_of(p).uid, h.uid)

func test_social_requests_changed_tool() -> void:
	s.gear.receive(n, s.gear.make("bucket"))
	pick("favor")
	pick("tool")
	s.gear._take_off(n, "hand")
	s.gear.receive(n, s.gear.make("bucket"))
	pick("confirm")
	assert_true(s.gear.hand_of(p) == null)
	assert_true(s.gear.hand_of(n) != null)

func test_social_requests_overhearing() -> void:
	var witness = s.cast.filter(func(d): return d != p and d != n).front()
	witness._abort()
	witness.tile = p.tile + Vector2i.RIGHT
	witness.asleep = false
	n.traits.pride = 1
	for volume in [0,2]:
		propose("well")
		pick("tone:2")
		pick("volume")
		pick("volume:" + str(volume))
		pick("confirm")
		assert_eq(witness.memories.any(func(m): return m.text.contains("Meet me at the well")), volume == 2)
	assert_true(t.plans.is_empty(), "hearing an offer does not mean it was accepted")

func test_social_requests_npc_initiates() -> void:
	s.mode.act("conversation_leave")
	c.cooldowns.clear()
	n.traits.diligence = 1
	n.rel_to(p.id).affection = 0.6
	assert_true(c.begin(n, p))
	assert_true(c.active.has("practice_offer") and t.plans.is_empty())
	assert_true(c.choose("practice:yes"))
	assert_eq(t.plans[1].topic, "practice")

func test_social_requests_npc_pair() -> void:
	s.mode.act("conversation_leave")
	var friend = s.cast.filter(func(d): return d != p and d != n).front()
	friend._abort()
	friend.tile = p.tile
	friend.energy = 1
	n.traits.diligence = 1
	n.rel_to(friend.id).affection = 0.6
	friend.rel_to(n.id).affection = 0.3
	friend.rel_to(n.id).grudge = 0
	assert_true(c.begin(n, friend))
	assert_true(c.active.is_empty())
	assert_eq(t.plans[1].topic, "practice")
	assert_true(s.mode.journal.get("social:1") == null)

func test_social_requests_live_walk_and_practice() -> void:
	pick("favor")
	pick("practice")
	pick("at:945")
	pick("confirm")
	s.mode.act("conversation_leave")
	var plan = t.plans[1]
	s.total_minutes = plan.at - 12
	p.tile = t.destination(plan, p)
	p.practise_stance("horse")
	n.hunger = 0.1
	n.energy = 0.9
	n.think_timer = 0
	H.advance(s, 26)
	assert_eq(plan.status, "kept", "NPC walks from the board and trains with the player, last goal %s, activity %s, minutes %s" % [n.goal_key,n.activity,plan.minutes])

func test_social_requests_no_double_booking() -> void:
	propose("practice")
	pick("confirm")
	var plan = t.plans[1]
	var others = s.cast.filter(func(d): return d != n and d != p)
	assert_false(t.open_times(others[0], n).has(plan.at))
	t.schedule(others[0], others[1], "practice", plan.at, "yard")
	assert_false(t.plans[2].tiles.any(func(tile): return tile in plan.tiles))
	s.total_minutes = plan.at
	p.tile = plan.tiles[0]
	n.tile = plan.tiles[1]
	t.step()
	s.total_minutes += 41
	t.step()
	assert_eq(plan.status, "missed", "standing in the yard alone is insufficient")

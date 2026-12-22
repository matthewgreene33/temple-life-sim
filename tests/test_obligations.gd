extends "res://tests/lib/test_case.gd"
const H = preload("res://tests/lib/sim_harness.gd")
var s
var c
var t
var p
var n
var book
var friend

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
	n.traits.greed = 0.3
	n.traits.honesty = 0.1
	book = c.obligations
	friend = s.cast.filter(func(d): return d != n and d != p and d.role == "outer").front()
	friend._abort()
	friend.tile = n.tile + Vector2i.DOWN
	friend.rel_to(p.id).grudge = 0
	friend.rel_to(p.id).affection = 0.4
	friend.rel_to(n.id).grudge = 0
	s.mode.act("talk_to", [n.id])

func after_each() -> void:
	H.stop(s)

func pick(key: String) -> void:
	assert_true(c.choices().any(func(o): return o[0] == "ask:" + key), "available " + key)
	s.mode.act("conversation_choice", ["ask:" + key])

func task(kind: String, terms := "free") -> void:
	pick("favor")
	pick("job:" + kind)
	if kind in book.TARGETED:
		pick("target:%d" % friend.id)
	if kind == "message":
		pick("message:0")
	if kind == "invite":
		pick("appointment:%d" % int(t.open_times(p,friend).front()))
	if kind not in ["secret","lie","invite"]:
		pick("deadline:90")
	if kind != "secret":
		pick("terms:" + terms)
	assert_false(c.preview().is_empty())
	pick("confirm")

func test_obligations_message_counter() -> void:
	n.traits.greed = 1
	var coins = p.coins
	var before = n.coins
	task("message")
	assert_true(book.jobs.is_empty())
	assert_true(c.choose("deal:yes"))
	assert_eq(p.coins,coins-1)
	assert_eq(n.coins,before)
	n.goal_key = "promise"
	friend.tile = s.map.WELL_SIDE
	book.step(1)
	assert_eq(book.jobs[1].state,"active")
	friend.tile = n.tile + Vector2i.DOWN
	book.step(1)
	book.step(1)
	assert_eq(n.coins,before+1)
	assert_eq(book.jobs[1].state,"kept")
	assert_true(friend.memories.back().text.contains("I’d like to speak"))

func test_obligations_meeting() -> void:
	task("invite","owe")
	assert_true(t.plans.is_empty())
	n.goal_key = "promise"
	book.step(1)
	assert_eq(t.plans[1].ids,[p.id,friend.id])
	assert_eq(book.owed(p,n),1)

func test_obligations_refused_meeting() -> void:
	friend.rel_to(p.id).grudge = 1
	var coins = p.coins
	task("invite","coin")
	n.goal_key = "promise"
	book.step(1)
	assert_eq(book.jobs[1].state,"declined")
	assert_eq(p.coins,coins)
	assert_true(t.plans.is_empty())

func test_obligations_secret_and_lie() -> void:
	t.schedule(p,n,"meet",945.0)
	task("secret")
	task("lie")
	n.goal_key = "promise"
	book.step(1)
	assert_false(friend.mind.beliefs["canceled:1"].truth)
	assert_eq(t.plans[1].status,"scheduled")
	n.traits.loyalty = 0.1
	assert_false(s.minds.gossip(n,friend).is_empty())
	assert_eq(book.jobs[1].state,"betrayed")
	assert_true(p.rel_to(n.id).grudge > 0)

func test_obligations_guard_and_debt() -> void:
	book.credit(n,p)
	task("guard","call")
	assert_eq(book.owed(n,p),0)
	n.goal_key = "promise"
	for i in 9:
		book.step(1)
	assert_eq(book.jobs[1].state,"active")
	n.tile = s.map.WELL_SIDE
	book.step(1)
	assert_eq(book.jobs[1].state,"active")
	s.total_minutes += 91
	book.step(1)
	assert_eq(book.jobs[1].state,"broken")
	assert_eq(book.owed(n,p),1)

func test_obligations_distraction() -> void:
	task("distract")
	n.goal_key = "promise"
	book.step(1)
	assert_eq(friend.activity,"chat")
	for i in 3:
		book.step(1)
	assert_eq(book.jobs[1].state,"kept")

func test_obligations_fetch() -> void:
	var h = s.gear.make("bucket")
	s.gear._to_ground(n.tile,h)
	pick("favor")
	pick("fetch:%d" % h.uid)
	pick("deadline:90")
	pick("terms:owe")
	pick("confirm")
	n.goal_key = "promise"
	book.step(1)
	assert_eq(s.gear.hand_of(n).uid,h.uid)
	book.step(1)
	assert_eq(s.gear.hand_of(p).uid,h.uid)
	assert_eq(book.owed(p,n),1)

func test_obligations_live_guard() -> void:
	s.total_minutes = 933.0
	task("guard","coin")
	s.mode.act("conversation_leave")
	n.think_timer = 0
	n.tile = s.map.WELL_SIDE
	H.advance(s,26)
	assert_eq(book.jobs[1].state,"kept","guard reaches the player and stays nearby")

func test_obligations_unseen_betrayal() -> void:
	t.schedule(p,n,"meet",945.0)
	task("secret")
	s.mode.act("conversation_leave")
	p.tile = s.map.WELL_SIDE
	n.traits.loyalty = 0.1
	var before = p.rel_to(n.id).grudge
	assert_false(s.minds.gossip(n,friend).is_empty())
	assert_eq(p.rel_to(n.id).grudge,before)
	assert_eq(book.jobs[1].state,"betrayed")
	assert_false(book.summary(p).is_empty())

func test_obligations_player_can_betray() -> void:
	s.mode.act("conversation_leave")
	c.cooldowns.clear()
	t.schedule(p,n,"meet",945.0)
	n.traits.sociability = 0.1
	assert_true(c.begin(n,p))
	assert_true(c.choose("private:yes"))
	c.finish()
	p.tile = n.tile + Vector2i.RIGHT
	assert_true(c.begin(p,friend))
	assert_true(c.choose("betray"))
	assert_eq(book.jobs[1].state,"betrayed")

func test_obligations_lost_tool() -> void:
	var h = s.gear.make("bucket")
	s.gear._to_ground(n.tile,h)
	pick("favor")
	pick("fetch:%d" % h.uid)
	pick("deadline:30")
	pick("terms:coin")
	var before = p.coins
	pick("confirm")
	friend.tile = n.tile
	assert_true(s.gear.pick_up(friend,n.tile,h.uid).ok)
	n.goal_key = "promise"
	book.step(1)
	assert_eq(book.jobs[1].state,"unavailable")
	assert_eq(p.coins,before)
	assert_eq(s.gear.hand_of(friend).uid,h.uid)

func test_obligations_npc_dusting() -> void:
	s.mode.act("conversation_leave")
	n.job = "dust"
	n.duty_room = n.dorm
	n.chores_done = false
	n.energy = 0.2
	for i in s.map.dust.size():
		if s.map.dust[i] > 0:
			s.map.dust[i] = 0.9
	book.credit(friend,n)
	assert_true(c.begin(n,friend))
	assert_eq(book.jobs.size(),1)
	if book.jobs.is_empty():
		return
	var j = book.jobs[1]
	friend.tile = j.tile
	friend.activity = "promise"
	friend.goal_key = "promise"
	var before = s.map.dust[s.map.idx(j.tile)]
	for i in 9:
		book.step(1)
	assert_true(s.map.dust[s.map.idx(j.tile)] < before)
	assert_eq(j.state,"kept")
	assert_eq(book.owed(friend,n),0)

func test_obligations_hunt_guard_requires_range_and_atb() -> void:
	task("guard")
	var live = preload("res://scripts/battle/live_battle.gd").new(s.combat,"hunt",42)
	var ally = live.add(n,"ally")
	var target = live.add(p,"ally")
	var battle = live.battle
	var attack = {"kind":"beast","area":false,"def":target}
	ally.atb = 0.0
	attack.guards = battle.guards(attack)
	assert_true(battle.promised_guard(attack) == null)
	ally.atb = battle.T.guardCost
	attack.guards = battle.guards(attack)
	assert_eq(battle.ai_reaction(attack).guard,ally)
	n.tile = s.map.WELL_SIDE
	assert_true(battle.promised_guard(attack) == null)

func test_obligations_declined_counter() -> void:
	n.traits.greed = 1
	var before = p.coins
	task("guard")
	assert_true(c.choose("deal:no"))
	assert_eq(p.coins,before)
	assert_true(book.jobs.is_empty())

func test_obligations_missed_refund() -> void:
	var before = p.coins
	task("message","coin")
	s.total_minutes += 91
	book.step(1)
	book.step(1)
	assert_eq(book.jobs[1].state,"broken")
	assert_eq(p.coins,before)

func test_obligations_player_repayment() -> void:
	book.credit(p,n)
	var f = {"kind":"practice","short":"train","who":n.id,"call_debt":true}
	s.mode.favours._accept(f)
	s.mode.favours._kept(f,n)
	assert_eq(book.owed(n,p),0)
	assert_eq(book.owed(p,n),0)

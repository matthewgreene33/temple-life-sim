extends "res://tests/lib/test_case.gd"
## Contextual kung fu (scripts/kungfu, docs/kungfu.md): pieces, ground, openings, tricks, answers.

const Data = preload("res://scripts/kungfu/kungfu_data.gd")
const Tech = preload("res://scripts/kungfu/technique.gd")
const Learning = preload("res://scripts/kungfu/learning.gd")
const Arena = preload("res://scripts/kungfu/arena.gd")
const Flow = preload("res://scripts/kungfu/flow.gd")
const R = preload("res://scripts/battle/atb_rules.gd")
const H = preload("res://tests/lib/sim_harness.gd")
const Battle = preload("res://scripts/battle/atb_battle.gd")


func _fight(seed_value := 5, n := 1, mode := "duel", spec := {}) -> Object:
	var T := R.default_tuning()
	var fs: Array = []
	for side in ["ally", "enemy"]:
		for i in n:
			var s := {"name": "%s%d" % [side, i], "side": side, "weapon": ["sword", "none"][i % 2], "realm": 1, "affection": 0.8,
				"stats": {"footwork": 0.6, "striking": 0.5, "fighting": 0.5, "stance": 0.5, "body": 0.5, "breathing": 0.5}}
			s.merge(spec, true)
			fs.append(R.make_disciple(s, T))
	return Battle.new({"fighters": fs, "mode": mode, "seed": seed_value, "kungfu": Arena.practice()})


func _blow(b, att, def, t) -> Dictionary:
	var a := {"att": att, "def": def, "part": b.flow.part_in(def, "body"), "kind": "sword" if t != null and t.blade else "kungfu", "move": null, "area": false,
		"team": null, "sever": false, "disarm": false, "execution": false, "uid": -1, "tech": t, "tags": b.flow.tags_of(att, "kungfu", null, t), "guards": []}
	a.options = b.reactions(def, a)
	return a


func test_every_piece_is_something_a_fight_can_act_on() -> void:
	var b = _fight()
	var me = b.fighters[0]
	var foe = b.fighters[1]
	var src := FileAccess.get_file_as_string("res://scripts/kungfu/flow.gd")
	var effects := {}
	for r in Data.rows("tricks", "tricks") + Data.rows("answers", "answers") + Data.rows("feet", "answers") + Data.rows("hands", "answers") + Data.rows("voice", "answers"):
		for table in [r.get("do", {}), r.get("fail", {})]:
			for k in table:
				effects[k] = true
	for k in effects:
		if k not in ["group", "soft", "close", "save_ally"]:
			assert_true('"%s"' % k in src, "effect %s is carried out" % k)
	for s in Data.rows("stances") + Data.rows("steps") + Data.rows("strikes"):
		for l in s.leans:
			assert_false(Data.row("flaws", l).is_empty(), "%s leans on a real flaw: %s" % [s.id, l])
	assert_false(b.flow.facts(me, foe).is_empty())


func test_techniques_come_from_the_season_and_the_school() -> void:
	var style := {"name": "Falling Plum Leg", "family": "leg"}
	var a: Dictionary = Tech.pool(11, style)
	Tech._pools.clear()
	var c: Dictionary = Tech.pool(11, style)
	assert_eq(a, c, "the same Season teaches the same school")
	assert_ne(a.techs[0].name + a.techs[1].name, Tech.pool(12, style).techs[0].name + Tech.pool(12, style).techs[1].name)
	assert_eq(a.techs.size(), Tech.POOL)
	for blade in [false, true]:
		var kind := func(list): return list.filter(func(t): return t.blade == blade).size()
		assert_eq(kind.call(Tech.known_by(11, style, 4, 0, 0.0)), 2, "two to start with, armed or not")
		assert_true(kind.call(Tech.known_by(11, style, 4, 1, 1.0)) >= 4, "a scholar brings more")
	for t in Tech.known_by(11, style, 4, 0, 1.0):
		assert_eq(t.qi, "none", "no qi before Qi Condensation")


func test_the_name_says_what_it_does() -> void:
	var t := Tech.build("drunk", "stumble", "flick", "water", "loose_grip")
	assert_eq(t.name, "Stumbling Drunken Immortal Steals the Moon")
	assert_true(t.blade)
	assert_eq(t.anim, "flick")
	t = Tech.build("crane", "leap", "sweep", "none", "raised_leg")
	assert_true("low" in t.tags and "leap" in t.tags)


func test_an_opening_is_real_whether_or_not_you_know() -> void:
	var b = _fight()
	var me = b.fighters[0]
	var foe = b.fighters[1]
	var t := Tech.build("crane", "lunge", "fly_kick", "none", "raised_leg", 2)
	foe.last_tech = t
	b.flow.leave_flaw(foe, t, true)
	var leg: Dictionary = b.flow.part_in(foe, "leg")
	assert_true(b.flow.aim_bonus(me, foe, leg) > b.flow.aim_bonus(me, foe, b.flow.part_in(foe, "arm")), "sweeping the leg works by guesswork")
	assert_true(b.flow.known_opening(me, foe) == null)
	me.flaws[t.id] = true
	assert_true(b.flow.known_opening(me, foe) != null)
	b.flow.turn_starts(foe)
	assert_true(foe.openings.is_empty(), "it closes when their turn comes")


func test_openings_come_in_degrees() -> void:
	var b = _fight()
	var me = b.fighters[0]
	var foe = b.fighters[1]
	var body: Dictionary = b.flow.part_in(foe, "body")
	var last := 1.0
	for g in [1, 2, 3]:
		foe.openings = [{"grade": g, "group": "body", "text": "x", "seen": true}]
		var x: float = b.flow.dmg_mult(me, foe, body, {"kind": "kungfu"})
		assert_true(x > last, "grade %d hurts more" % g)
		last = x


func test_the_ground_joins_in() -> void:
	var b = _fight()
	var me = b.fighters[0]
	var foe = b.fighters[1]
	me.pos = Vector2(1.0, 2.5)
	foe.pos = Vector2(2.3, 2.5)
	var fx: Dictionary = b.flow.facts(me, foe)
	assert_true(fx.has("foe:water_behind"))
	b.flow.knock(foe, foe.pos - me.pos, 3.0, me)
	assert_true(b.events.any(func(e): return e.kind == "splash"))
	assert_true(foe.status.has("wet"))
	assert_true(b.flow.arena.open(foe.pos), "they climb out")
	foe.pos = Vector2(-2.5, -1.5)
	var hp: float = foe.hp
	b.flow.knock(foe, Vector2.UP, 5.0, me)
	assert_true(foe.hp < hp, "furniture and walls hurt")


func test_answers_fit_the_blow() -> void:
	var b = _fight()
	var me = b.fighters[0]
	var foe = b.fighters[1]
	me.atb = 100.0
	var ids := func(t): return _blow(b, foe, me, t).options.filter(func(o): return o.type == "kf").map(func(o): return o.id)
	var low: Array = ids.call(Tech.build("horse", "rooted", "sweep", "none", "open_neck"))
	assert_true("hop" in low and not "duck" in low)
	var high: Array = ids.call(Tech.build("horse", "rooted", "spin_kick", "none", "turned_back"))
	assert_true("duck" in high and not "hop" in high)


func test_a_built_response_is_judged_by_its_pieces() -> void:
	var b = _fight()
	var me = b.fighters[0]
	me.atb = 100.0
	var a := _blow(b, b.fighters[1], me, Tech.build("horse", "rooted", "sweep", "none", "open_neck"))
	assert_true(b.flow.built(me, a, "up", "cover", "silent").chance > b.flow.built(me, a, "down", "cover", "silent").chance + 20.0)
	b.pending = a
	b.choose_reaction({"type": "build", "feet": "up", "hands": "cover", "voice": "laugh"})
	assert_true(b.events.any(func(e): return e.kind == "answer"))


func test_crowded_fights_finish_and_make_stories() -> void:
	var kinds := {}
	var told := 0
	for i in 24:
		var b = _fight(100 + i, [1, 1, 2, 3][i % 4], ["duel", "spar"][i % 2], {"realm": i % 3})
		var s: Dictionary = b.step(60000)
		assert_eq(s.need, "done", "fight %d ends" % i)
		for e in b.events:
			kinds[e.kind] = int(kinds.get(e.kind, 0)) + 1
		told += b.flow.moments.size()
	for k in ["opening", "exploit", "answer", "trick"]:
		assert_true(kinds.get(k, 0) > 0, "some %s" % k)
	assert_true(told > 24)
	print("        ", kinds, " moments ", told)


func test_a_beast_shows_its_move_first_and_can_be_led_into_a_wall() -> void:
	var sim = H.start(tree, 4261)
	if sim == null:
		fail("main scene did not start")
		return
	sim.combat.summon_beast()
	var T := R.default_tuning()
	var bf = R.make_beast(sim.combat.beast, T)
	bf.moves = [{"name": "charge", "verb": "charges into", "power": 1.0}]
	var me = R.make_disciple({"name": "Me", "stats": {"footwork": 1.0}, "realm": 1}, T)
	var mate = R.make_disciple({"name": "Mate", "stats": {"footwork": 1.0}, "realm": 1, "affection": 0.9}, T)
	var b = Battle.new({"fighters": [me, mate, bf], "mode": "hunt", "seed": 3, "kungfu": Arena.practice()})
	bf.atb = 60.0
	b.flow.tick(bf)
	assert_true(b.events.any(func(e): return e.kind == "tell"), "it shows what is coming")
	me.pos = Vector2(0.5, -3.5)
	bf.pos = Vector2(0.5, 0.0)
	assert_true(b.flow.offers(me).any(func(o): return o.type == "trick" and o.id == "lead_wall"))
	me.atb = 100.0
	b.flow.do_trick(me, {"id": "lead_wall", "target": bf})
	assert_eq(b.ai_choice(bf).target, me, "it goes for the one who waved")
	b.flow.apply({"crash": 1}, me, bf)
	assert_true(bf.openings.any(func(o): return o.grade == 3), "and the wall wins")
	bf.openings.clear()
	b.flow.apply({"go": "ride"}, me, bf)
	assert_true(b.flow.facts(me, bf).has("me:riding"))
	H.stop(sim)


func test_real_fights_leave_stories_and_blades_wear_again() -> void:
	var sim = H.start(tree, 4262)
	if sim == null:
		fail("main scene did not start")
		return
	var a = sim.cast[1]
	var c = sim.cast[2]
	c.tile = a.tile
	sim.combat.start_fight("duel", a, c, {"id": "t", "a": a.id})
	var lb = sim.combat.fights.back()["atb"]
	assert_not_null(lb.battle.flow)
	var fa = lb.fighter_of(a)
	assert_true(fa.techs.size() >= 2 and fa.school != "")
	assert_true(fa.seen == a.kungfu_seen)
	lb.battle.flow.moment(1.0, "Somebody did something splendid.", [fa])
	lb.battle.flow.watchers = [sim.cast[3]]
	lb.conclude()
	assert_true(a.memories.any(func(m): return "splendid" in m.text))
	assert_true(sim.cast[3].mind.beliefs.values().any(func(x): return "splendid" in str(x.get("text", ""))), "onlookers gossip")
	H.stop(sim)


func test_learning_by_watching() -> void:
	var b = _fight()
	var me = b.fighters[0]
	me.wits = 1.0
	var t := Tech.build("crane", "leap", "palm", "none", "raised_leg")
	t.school = "Somebody Else"
	for i in 12:
		b.flow.witness(b.fighters[1], t)
	assert_true(me.flaws.has(t.id))
	assert_eq(int(Tech.copied(t).grade), 2, "a copied technique leans further")


func test_techniques_come_in_four_tiers() -> void:
	var style := {"name": "Falling Plum Leg", "family": "leg"}
	var techs: Array = Tech.pool(11, style).techs
	var count := [0, 0, 0, 0, 0]
	for t in techs:
		count[int(t.tier)] += 1
		assert_eq(t.secrets.size(), [0, 0, 0, 1, 2][int(t.tier)], "%s has its secrets" % t.name)
		assert_eq(t.price != "", int(t.tier) == 4, "only Heaven asks a price")
		if t.tier >= 3:
			assert_true(Tech.secrets_text(t) in Tech.describe(t))
	assert_eq(count, [0, 4, 5, 2, 1])
	for realm in 4:
		for who in 20:
			for t in Tech.known_by(11, style, who, realm, 1.0):
				assert_true(Tech.need_realm(t) <= realm, "nobody uses what their realm cannot carry")
	var heirs := range(200).filter(func(w): return Tech.known_by(11, style, w, 2, 1.0).any(func(t): return t.tier == 4)).size()
	assert_true(heirs > 10 and heirs < 100, "the Heaven technique goes to a few (%d of 200)" % heirs)
	var best: Dictionary = techs.filter(func(t): return t.tier == 4)[0]
	var c := Tech.copied(best)
	assert_eq(c.tier, 3)
	assert_eq(c.secrets.size(), 1)
	assert_true(c.dmg < best.dmg)


func test_a_secret_only_comes_true_at_its_moment() -> void:
	for tw in Data.rows("twists"):
		var b = _fight(3, 2)
		var me = b.fighters[0]
		var foe = b.fighters[2]
		var t := Tech.build("tiger", "lunge", "fist", "none", "open_neck")
		t.merge({"tier": 3, "secrets": [{"when": "foe_wounded", "twist": tw.id}], "price": ""}, true)
		assert_eq(b.flow.awake(t, b.flow.facts(me, foe)).size(), 0, "not yet")
		foe.hp = foe.max_hp * 0.4
		assert_eq(b.flow.awake(t, b.flow.facts(me, foe)).size(), 1, "now")
		var before: int = b.events.size()
		b.flow.landed(_blow(b, me, foe, t), foe, b.flow.part_in(foe, "body"), 5.0, false)
		assert_true(b.events.slice(before).any(func(e): return e.kind == "secret"), "%s shows" % tw.id)
	for m in Data.rows("moments"):
		assert_false(m.when.is_empty())
	for p in Data.rows("prices"):
		var b = _fight()
		b.flow.apply(p["do"], b.fighters[0], b.fighters[1])


func test_nobody_is_called_dead_before_the_season_says_so() -> void:
	var sim = H.start(tree, 4242)
	var LiveBattle := preload("res://scripts/battle/live_battle.gd")
	var d = sim.cast[0]
	var T := R.default_tuning()
	var f = LiveBattle.disciple_fighter(d, "ally", T)
	assert_not_null(f.gear, "a real person")
	var g = R.make_disciple({"name": "Foe", "side": "enemy", "weapon": "none", "realm": 1}, T)
	var b = Battle.new({"fighters": [f, g], "mode": "hunt", "seed": 3})
	b.kill(f, "The head blow is fatal.")
	assert_false(d.dead)
	var last: Dictionary = b.events.filter(func(e): return e.kind in ["fallen", "death"])[-1]
	assert_eq(last.kind, "fallen")
	assert_false("dead" in last.text or "fatal" in last.text, last.text)
	b.kill(g, "")
	assert_true(b.events.any(func(e): return e.kind == "death" and "Foe is dead" in e.text), "practice fighters still die")
	H.stop(sim)


func test_a_senior_lets_a_junior_strike_first() -> void:
	for seed_value in 12:
		var b = _fight(seed_value)
		var junior = b.fighters[0]
		var senior = b.fighters[1]
		junior.realm = 0
		senior.realm = 2
		b.step(200000)
		assert_true(junior.turns >= 1, "the junior struck at least once")
		assert_false(b.result.is_empty())
	var even = _fight(4)
	assert_false(even.flow.gives_way(even.fighters[0]), "equals owe each other nothing")


# ---------------------------------------------------------------- learning and making

func _yard() -> Array:
	var s = H.start(tree, 4242)
	s.mode.set_watch(false)
	var p = s.mode.player
	var n = s.cast.filter(func(d): return d != p and d.age >= 18 and d.role == "outer")[0]
	var i := 0
	for d in [p, n]:
		d._abort()
		d.asleep = false
		d.realm = 1
		d.energy = 1.0
		d.tile = s.map.BOARD_FRONT + Vector2i(0, i)
		d.sync_pos()
		i += 1
	return [s, p, n]


func test_a_lesson_passes_a_technique_and_its_flaw() -> void:
	var y := _yard()
	var s = y[0]
	var p = y[1]
	var n = y[2]
	var list: Array = Learning.teachable(s, n, p)
	assert_true(not list.is_empty(), "they know something you do not")
	var t: Dictionary = list.back()
	var days := 0
	while Learning.find(s, p, t.id).is_empty() and days < 12:
		p.kungfu_half.get(t.id, {}).erase("day")      # another day
		Learning.lesson(s, n, p, t.id)
		days += 1
	assert_true(days >= 2 and days < 12, "it takes more than one lesson (%d)" % days)
	assert_eq(int(Learning.find(s, p, t.id).from), n.id)
	assert_true(p.kungfu_flaws.has(t.id), "they told you its flaw")
	assert_true(p.kungfu_half.is_empty())
	assert_true(Learning.carried(s, p).size() <= 2 * Tech.room(float(p.skills.scripture)))
	H.stop(s)


func test_one_lesson_a_day_and_training_alone_finishes_it() -> void:
	var y := _yard()
	var t: Dictionary = Learning.teachable(y[0], y[2], y[1]).back()
	assert_false(Learning.lesson(y[0], y[2], y[1], t.id))
	var after_one: float = y[1].kungfu_half[t.id].p
	Learning.lesson(y[0], y[2], y[1], t.id)
	assert_eq(float(y[1].kungfu_half[t.id].p), after_one, "their hands need the night")
	Learning.practise(y[0], y[1], 1000.0)
	assert_false(Learning.find(y[0], y[1], t.id).is_empty())
	H.stop(y[0])


func test_asking_for_a_lesson_in_talk_leads_to_one() -> void:
	var y := _yard()
	var s = y[0]
	var p = y[1]
	var n = y[2]
	var act := {"a": "form", "id": ""}
	var kinds: Array = s.conversations.pieces.act_kinds(n, p, p, n, "act", false, [])
	assert_true(kinds.any(func(r): return r[1].a == "form"), "it is there to be asked for")
	assert_eq(s.conversations.pieces.idea_problem({"i": "request", "act": act}, p, n, {}), "")
	assert_true(s.conversations.deeds.commit(n, p, act))
	s.conversations.deeds.step()
	assert_eq(p.goal_key, "kungfu:lesson")
	assert_eq(n.goal_key, "kungfu:lesson")
	H.advance(s, 33)
	assert_eq(p.kungfu_half.size() + p.kungfu_learned.size(), 1, "half an hour later you have some of it")
	H.stop(s)


func test_heaven_goes_to_one_heir() -> void:
	var y := _yard()
	var t: Dictionary = Tech.pool(int(y[0].season_seed), y[2].style).techs.filter(func(x): return x.tier == 4)[0].duplicate(true)
	y[1].realm = 3
	y[2].realm = 3
	assert_true(Learning.can_teach(y[0], y[2], y[1], t))
	y[2].kungfu_heir = y[0].cast.filter(func(d): return not d in [y[1], y[2]])[0].id
	assert_false(Learning.can_teach(y[0], y[2], y[1], t))
	H.stop(y[0])


func test_you_make_one_from_pieces_you_have_and_always_know_its_flaw() -> void:
	var y := _yard()
	var s = y[0]
	var p = y[1]
	var have := Learning.mastered(s, p)
	var made := {}
	for st in have.stance:
		for sp in have.step:
			for sk in have.strike:
				var q := {"stance": st, "step": sp, "strike": sk, "qi": "none"}
				q.flaw = Learning.flaws_for(q)[0]
				if made.is_empty() and Learning.problem(s, p, q) == "":
					made = q
	assert_true(not made.is_empty())
	var wrong := made.duplicate()
	wrong.stance = Data.rows("stances").filter(func(r): return not have.stance.has(r.id))[0].id
	assert_true(Learning.problem(s, p, wrong) != "", "not from a stance you never learned")
	s.mode.act("kungfu_make", [made, "Grandmother [b]Closes the Door"])
	assert_true(p.kungfu_learned.is_empty(), "it takes an hour")
	H.advance(s, 62)
	assert_eq(p.kungfu_learned.size(), 1)
	var t: Dictionary = p.kungfu_learned[0]
	assert_false("[" in t.name)
	assert_true(p.kungfu_flaws.has(t.id))
	assert_true(Learning.problem(s, p, made) != "", "one a day")
	s.mode.act("kungfu_carry", [[t.id]])
	assert_true(Learning.carried(s, p).any(func(x): return x.id == t.id))
	H.stop(s)


func test_disciples_make_real_ones_too() -> void:
	var y := _yard()
	var t := Learning.dream_up(y[0], y[2])
	assert_false(t.is_empty())
	assert_eq(int(t.by), y[2].id)
	assert_true(t.name in y[2].mind.techniques)
	assert_true(Learning.dream_up(y[0], y[2]).is_empty(), "not twice in a day")
	H.stop(y[0])


func test_nobody_gives_up_a_spar_before_their_first_turn() -> void:
	var b = _fight(5, 1, "spar")
	var f = b.fighters[0]
	f.hp = f.max_hp * 0.6
	b.check_fighter(f)
	assert_true(f.alive(), "hurt, but they came here to try something")
	f.turns = 1
	b.check_fighter(f)
	assert_false(f.alive(), "now they have")

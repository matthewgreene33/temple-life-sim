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
	assert_true(b.flow.in_water(foe), "they are really in the pond")
	b.flow.turn_starts(foe)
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
	assert_true(b.flow.built(me, a, {"feet": "up", "hands": "cover"}).chance > b.flow.built(me, a, {"feet": "down", "hands": "cover"}).chance + 20.0)
	b.pending = a
	b.choose_reaction({"type": "build", "feet": "up", "hands": "cover", "voice": "laugh"})
	assert_true(b.events.any(func(e): return e.kind == "answer"))


func test_every_ready_made_answer_can_be_built() -> void:
	var b = _fight()
	var me = b.fighters[0]
	me.atb = 100.0
	var a := _blow(b, b.fighters[1], me, Tech.build("horse", "rooted", "sweep", "none", "open_neck"))
	var made := {}
	for r in Data.rows("answers", "answers"):
		assert_false(made.has(r.pieces), "%s has its own pieces" % r.id)
		made[r.pieces] = r.id
		a.facts = {}
		for w in r.when:
			if not str(w).begins_with("!"):
				for one in str(w).split("|"):
					a.facts[one] = true
		var rows: Dictionary = b.flow.builder(me, a)
		for i in 3:
			assert_true(rows[b.flow.PARTS[i]].any(func(x): return x.id == r.pieces[i]), "%s: %s is offered" % [r.id, r.pieces[i]])
		var x: Dictionary = b.flow.built(me, a, {"feet": r.pieces[0], "hands": r.pieces[1], "scene": r.pieces[2], "voice": "silent"})
		assert_eq(x.named, r.id)


func test_leaning_on_one_answer_wears_it_out() -> void:
	var b = _fight()
	var me = b.fighters[0]
	me.atb = 100.0
	var a := _blow(b, b.fighters[1], me, Tech.build("horse", "rooted", "sweep", "none", "open_neck"))
	var c := {"feet": "up", "hands": "cover"}
	var before: float = b.flow.built(me, a, c).chance
	me.used["feet:up"] = 3
	assert_true(b.flow.built(me, a, c).chance < before - 10.0)


func test_a_feint_beats_a_clever_answer_and_loses_to_a_reader() -> void:
	var won := {"real": 0, "feint": 0}
	var caught := 0
	for read in won:
		for i in 80:
			var b = _fight(500 + i)
			var me = b.fighters[0]
			var foe = b.fighters[1]
			me.atb = 100.0
			var a := _blow(b, foe, me, Tech.build("horse", "rooted", "sweep", "none", "open_neck"))
			b.flow.disguise(a, true)
			if b.flow.answer(me, a, {"type": "build", "feet": "up", "hands": "cover", "read": read}) < 1.0:
				won[read] += 1
				if read == "feint" and foe.openings.any(func(o): return o.grade == 3):
					caught += 1
	assert_true(won.feint > won.real + 20, str(won))
	assert_true(caught > 0)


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


## A real fight beside a real piece of furniture somewhere in this temple.
func _beside_furniture(s, whole: bool) -> Array:
	var a = Arena.of_map(s, Vector2.ZERO, 0.0, 400.0)
	a.real = true
	for t in s.map.objects:
		if Arena.LOOSE.has(a.object_at(t)) and Arena.LOOSE[a.object_at(t)][2] == whole and s.map.kind[s.map.idx(t)] == s.map.SOLID:
			var stand = a.beside(Vector2(t), t)
			if stand != null:
				var T := R.default_tuning()
				var fs := []
				for side in ["ally", "enemy"]:
					fs.append(R.make_disciple({"name": side, "side": side, "weapon": "none", "realm": 1}, T))
				var b = Battle.new({"fighters": fs, "mode": "duel", "seed": 5, "kungfu": a})
				fs[0].pos = stand
				fs[1].pos = a.land(stand + Vector2(2.2, 0))
				return [b, t]
	return []


func test_a_kicked_table_breaks_in_the_temple_too() -> void:
	var s = H.start(tree, 77)
	var row := _beside_furniture(s, false)
	assert_false(row.is_empty(), "this temple has furniture")
	var b = row[0]
	var t: Vector2i = row[1]
	assert_true(b.flow.facts(b.fighters[0], b.fighters[1]).has("me:near_table"))
	b.flow._send(t, b.fighters[0], b.fighters[1])
	var e: Dictionary = b.events.filter(func(x): return x.kind == "smash")[0]
	assert_eq(e.at, t)
	assert_true(e.broke)
	assert_eq(b.flow.arena.object_at(t), "", "it can't be kicked twice")
	assert_false(s.structures.is_broken(t), "nothing changes until the blow is shown")
	b.flow.arena.settle()
	assert_true(s.structures.is_broken(t))
	assert_true(s.structures.debris.has(e.to), "the pieces lie where it landed")
	assert_true(s.map.walkable(t), "there is no table to walk round")
	s.structures.repair_tile(t, 1.0)
	for i in 20:
		if s.structures.is_broken(t): s.structures.repair_tile(t, 1.0)
	assert_false(s.map.walkable(t), "mended and back in its place")
	H.stop(s)


func test_a_solid_thing_lands_and_stays_there() -> void:
	var s = H.start(tree, 77)
	var row := _beside_furniture(s, true)
	if row.is_empty():
		H.stop(s)
		return
	var a = row[0].flow.arena
	var t: Vector2i = row[1]
	var what: String = s.map.objects[t]
	for i in 12:
		var to: Vector2 = Vector2(t) + Vector2.from_angle(i * TAU / 12.0) * 4.0
		if a._room_for(Arena.tile_of(to)) != null:
			var gone: Dictionary = a.send(t, to, false)
			a.settle()
			assert_eq(str(s.map.objects.get(gone.to, "")), what)
			assert_false(s.map.objects.has(t))
			assert_true(s.map.walkable(t) and not s.map.walkable(gone.to))
			break
	H.stop(s)


func test_practice_never_touches_the_temple() -> void:
	var s = H.start(tree, 77)
	var row := _beside_furniture(s, false)
	row[0].flow.arena.real = false
	row[0].flow._smash(row[1], Vector2(row[1]))
	row[0].flow.arena.settle()
	assert_false(s.structures.is_broken(row[1]))
	H.stop(s)


func test_a_lost_leg_ends_the_kicks_and_stays_lost() -> void:
	var b = _fight()
	var f = b.fighters[1]
	var kick := Tech.build("crane", "leap", "fly_kick", "none", "one_leg")
	var palm := Tech.build("horse", "rooted", "palm", "none", "open_neck")
	assert_eq(b.flow.unable(f, kick), "")
	var speed := R.fill_rate(f, b.T)
	for p in f.parts:
		if p.key == "leg_l":
			p.severed = true
			p.crippled = true
	assert_true(b.flow.unable(f, kick) != "")
	assert_eq(b.flow.unable(f, palm), "")
	assert_true(R.fill_rate(f, b.T) < speed)
	var s = H.start(tree, 78)
	var d = s.cast[1]
	R.write_limbs(f, d)
	R.write_limbs(f, d)
	assert_true(d.lost.has("leg_l"))
	H.advance(s, 200)
	assert_eq(d.limb("leg_l"), 1.0, "it does not grow back")
	var next := R.make_disciple({"name": "x", "side": "ally", "weapon": "none"}, b.T)
	R.carry_limbs(next, d)
	assert_true(next.parts.any(func(p): return p.key == "leg_l" and p.severed), "the next fight starts without it")
	H.stop(s)


func test_a_beast_outnumbered_moves_oftener() -> void:
	var T := R.default_tuning()
	var fs := []
	for i in 4:
		fs.append(R.make_disciple({"name": "d%d" % i, "side": "ally", "weapon": "sword"}, T))
	var beast = R.make_disciple({"name": "it", "side": "enemy", "weapon": "none"}, T)
	fs.append(beast)
	var b = Battle.new({"fighters": fs, "mode": "hunt", "seed": 2, "kungfu": Arena.practice()})
	beast.kind = "beast"
	assert_true(b._surrounded(beast) > 1.5)
	assert_eq(b._surrounded(fs[0]), 1.0)


func test_you_choose_exactly_what_you_bring() -> void:
	var y := _yard()
	var s = y[0]
	var p = s.mode.player
	p.realm = 2
	p.skills["scripture"] = 0.3
	p.kungfu_carry = []
	var bare := func(): return Learning.carried(s, p).filter(func(t): return not t.blade).map(func(t): return t.id)
	var spare: Array = Learning.knows(s, p).filter(func(t): return not t.blade and not bare.call().has(t.id))
	var before: Array = bare.call()
	assert_true(not spare.is_empty() and before.size() == Tech.room(0.3))
	s.mode.act("kungfu_unequip", [before[0]])
	assert_eq(bare.call().size(), before.size() - 1, "the place stays empty")
	assert_false(bare.call().has(before[0]))
	s.mode.act("kungfu_equip", [spare[0].id, ""])
	assert_true(bare.call().has(spare[0].id))
	var full: Array = bare.call()
	s.mode.act("kungfu_equip", [before[0], ""])
	assert_eq(bare.call(), full, "a full set never loses one by itself")
	s.mode.act("kungfu_equip", [before[0], before[1]])
	assert_true(bare.call().has(before[0]) and not bare.call().has(before[1]), "it takes the place you say")
	for id in bare.call():
		s.mode.act("kungfu_unequip", [id])
	assert_true(bare.call().is_empty(), "or bring none")
	H.stop(s)


func test_a_technique_and_its_feint_cost_what_they_say() -> void:
	var b = _fight()
	var me = b.fighters[0]
	var foe = b.fighters[1]
	var t: Dictionary = b.flow.usable_techs(me)[0]
	me.atb = 100.0
	me.drained = 40.0      # what others knocked out of you doesn't make lying free
	var bill: float = b.flow.tech_cost(me, t, foe) + b.flow.FEINT_COST
	foe.control = "player"      # so the blow waits, and nothing else touches the bar
	b.flow.do_tech(me, {"tech": t, "target": foe, "part": foe.parts[0], "feint": true})
	assert_true(b.pending.feint)
	assert_eq(me.atb, 100.0 - bill)


func test_you_are_told_why_a_technique_cannot_be_taught() -> void:
	var y := _yard()
	var s = y[0]
	var teacher = y[1]
	var student = y[2]
	teacher.realm = 3
	student.realm = 0
	var hard: Array = Learning.knows(s, teacher).filter(func(t): return Tech.need_realm(t) > 0)
	assert_true(not hard.is_empty())
	assert_true("has not reached" in Learning.why_not(s, teacher, student, hard[0]))
	assert_true(hard[0].name in Learning.not_offered(s, teacher, student))
	H.stop(s)

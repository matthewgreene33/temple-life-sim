extends "res://tests/lib/test_case.gd"
## What techniques do in numbers (scripts/kungfu/tech_stats.gd): types, effects, and what they are best against.

const Data = preload("res://scripts/kungfu/kungfu_data.gd")
const Tech = preload("res://scripts/kungfu/technique.gd")
const Stats = preload("res://scripts/kungfu/tech_stats.gd")
const R = preload("res://scripts/battle/atb_rules.gd")
const Battle = preload("res://scripts/battle/atb_battle.gd")
const Arena = preload("res://scripts/kungfu/arena.gd")


func _two() -> Array:
	var T := R.default_tuning()
	return [R.make_disciple({"name": "Me"}, T), R.make_disciple({"name": "Foe", "side": "enemy"}, T)]


func test_every_piece_has_rules_that_exist() -> void:
	for r in Data.rows("strikes"):
		assert_true(Stats.TYPES.has(r.type), "%s has a type" % r.id)
		assert_true(r.effect == "" or Stats.CONDITIONS.has(r.effect), "%s has a real effect" % r.id)
		assert_true(r.type != "twisting" or r.hands == "blade", "only a blade can be deflected")
	for r in Data.rows("qi"):
		assert_true(not r.has("effect") or Stats.CONDITIONS.has(r.effect), "%s has a real effect" % r.id)
	for r in Data.rows("steps"):
		assert_true(not r.has("best") or Stats.BEST_TEXT.has(r.best), "%s is best against something real" % r.id)
	for slot in {"stance": "stances", "step": "steps", "strike": "strikes", "qi": "qi", "flaw": "flaws"}:
		for r in Data.rows({"stance": "stances", "step": "steps", "strike": "strikes", "qi": "qi", "flaw": "flaws"}[slot]):
			if r.id != "leap" or slot != "step":
				assert_true(Stats.piece_text(slot, r.id) != "", "%s %s says what it does" % [slot, r.id])


func test_each_type_beats_one_reaction() -> void:
	var foe = _two()[1]
	var swift := Tech.build("tiger", "lunge", "claw", "none", "open_neck")
	var heavy := Tech.build("tiger", "lunge", "palm", "none", "open_neck")
	var twist := Tech.build("tiger", "lunge", "flick", "none", "open_neck")
	assert_true(Stats.dodge(foe, swift) < 0.0 and Stats.guard(foe, swift, "block") < 1.0, "swift: block it")
	assert_true(Stats.dodge(foe, heavy) > 0.0 and Stats.guard(foe, heavy, "block") > 1.0, "heavy: dodge it")
	assert_true(Stats.guard(foe, twist, "deflect") > 1.0 and Stats.guard(foe, twist, "block") == 1.0, "twisting: don't deflect it")


func test_one_technique_sets_up_another() -> void:
	var two := _two()
	var sweep := Tech.build("tiger", "lunge", "sweep", "none", "open_neck")
	var follow := Tech.build("tiger", "circle", "fist", "none", "open_neck")
	var plain: float = Stats.damage(two[0], two[1], follow)
	assert_eq(Stats.landed(two[0], two[1], Tech.build("tiger", "lunge", "thrust", "earth", "open_neck"), "deflect"), "", "a deflect stops the effect")
	assert_eq(Stats.damage(two[0], two[1], follow), plain)
	assert_true(Stats.landed(two[0], two[1], sweep, "block") != "", "a block doesn't")
	assert_true(Stats.damage(two[0], two[1], follow) > plain * 1.3)
	for i in 2:
		Stats.turn_starts(two[1])
		assert_true(Stats.has(two[1], "off_balance"), "it lasts through their next two turns")
	Stats.turn_starts(two[1])
	assert_false(Stats.has(two[1], "off_balance"))


func test_conditions_do_what_they_say() -> void:
	var two := _two()
	var foe = two[1]
	assert_eq(Stats.fill(foe), 1.0)
	Stats.landed(two[0], foe, Tech.build("tiger", "lunge", "finger", "none", "open_neck"))
	assert_true(absf(Stats.fill(foe) - 0.7) < 0.001)
	Stats.landed(two[0], foe, Tech.build("tiger", "lunge", "flick", "metal", "open_neck"), "deflect")
	assert_eq(Stats.guard(foe, null, "block"), 1.5, "a twisting blow slips its effect round a deflect")
	Stats.landed(two[0], foe, Tech.build("tiger", "lunge", "claw", "none", "open_neck"))
	var lost := 0.0
	for i in 5:
		lost += Stats.turn_starts(foe).dmg
	assert_true(absf(lost - foe.max_hp * 0.09) < 3.0, "bleeding takes three turns (%s)" % lost)
	assert_true(foe.conditions.is_empty())


func test_the_card_says_what_the_fight_does() -> void:
	var heaven := Tech.build("crane", "spin", "cleave", "thunder", "open_ribs")
	heaven.tier = 4
	var c := Stats.card(heaven)
	assert_eq([c.type, c.effect, c.best], ["Heavy", "Slowed", "a broken guard"])
	assert_true("45% slower" in c.text and "20 qi out of them" in c.text and "+14 to dodge" in c.text, c.text)
	for blade in [false, true]:      # a school never teaches one thing twelve ways
		for s in 20:
			var kinds := {}
			for t in Tech.pool(s, {"name": "Falling Plum Leg", "family": "leg"}).techs:
				if t.blade == blade:
					kinds[[Stats.type_of(t), Stats.effect_of(t)]] = true
			assert_true(kinds.size() >= 3, "season %d has %d kinds" % [s, kinds.size()])


func test_a_set_belongs_together() -> void:
	var paired := 0
	for s in 40:
		var mine: Array = Tech.known_by(s, {"name": "Falling Plum Leg", "family": "leg"}, 7, 1, 0.5).filter(func(t): return not t.blade)
		if mine.any(func(a): return mine.any(func(b): return a.id != b.id and Stats.pairs(a, b))):
			paired += 1
	assert_true(paired >= 24, "most people bring a technique that sets up another (%d of 40)" % paired)


func test_thinking_ahead_likes_the_right_moment() -> void:
	var two := _two()
	var sweep := Tech.build("tiger", "lunge", "sweep", "none", "open_neck")
	var follow := Tech.build("tiger", "circle", "fist", "none", "open_neck")
	two[1].atb = 100.0
	var before: Array = Stats.choose(two[0], two[1], [sweep, follow])
	Stats.landed(two[0], two[1], sweep)
	var after: Array = Stats.choose(two[0], two[1], [sweep, follow])
	assert_true(after[1] > before[1] * 1.4 and after[1] > after[0], "strike while they are off balance")


## A real plain fight applies all of it.
func _battle() -> Object:
	var fs := _two()
	for f in fs:
		f.stats.merge({"footwork": 0.5, "stance": 0.5}, true)
	return Battle.new({"fighters": fs, "mode": "hunt", "seed": 4, "kungfu": Arena.practice(), "plain": true})


func test_a_plain_fight_uses_the_numbers() -> void:
	var b = _battle()
	var me = b.fighters[0]
	var foe = b.fighters[1]
	foe.atb = 100.0
	var claw := Tech.build("tiger", "lunge", "claw", "none", "open_neck")
	var elbow := Tech.build("tiger", "lunge", "elbow", "none", "open_neck")
	var chance := {}
	for t in [claw, elbow]:
		var a := {"att": me, "def": foe, "part": foe.parts[2], "kind": "kungfu", "tech": t, "tags": b.flow.tags_of(me, "kungfu", null, t), "area": false}
		chance[t.strike] = b.reactions(foe, a).filter(func(o): return o.type == "dodge")[0].chance
		chance[t.strike + "_block"] = b.guard_mult(a, foe, "block")
	assert_eq(chance.elbow - chance.claw, 40.0, "a heavy blow is the easy one to dodge")
	assert_true(chance.elbow_block > chance.claw_block * 1.9, "and the bad one to block")
	var aimed: float = b.flow.aim_bonus(me, foe, foe.parts[2], claw)
	b.flow.landed({"att": me, "kind": "kungfu", "tech": Tech.build("tiger", "lunge", "sweep", "none", "open_neck"), "tags": [], "reaction": "block"}, foe, foe.parts[2], 5.0, true)
	assert_true(b.flow.aim_bonus(me, foe, foe.parts[2], claw) >= aimed + 12.0, "off balance is easier to hit")
	b.flow.landed({"att": me, "kind": "kungfu", "tech": claw, "tags": [], "reaction": ""}, foe, foe.parts[2], 5.0, false)
	var hp: float = foe.hp
	b.tick += 1
	b.flow.turn_starts(foe)
	assert_true(foe.hp < hp, "bleeding costs health when their turn starts")


func test_plain_fights_end_and_effects_happen() -> void:
	var said := 0
	for s in 6:
		var b = Battle.new({"fighters": _two(), "mode": "duel", "seed": s, "kungfu": Arena.practice(), "plain": true})
		for f in b.fighters:
			f.techs = Tech.known_by(s, {"name": "Falling Plum Leg", "family": "leg"}, 7, 1, 0.5)
		b.step(200000)
		assert_false(b.result.is_empty(), "the duel ends")
		said += b.events.filter(func(e): return e.kind == "effect").size()
	assert_true(said > 10, "effects show up in ordinary duels (%d)" % said)

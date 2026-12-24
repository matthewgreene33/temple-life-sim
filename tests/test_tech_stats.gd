extends "res://tests/lib/test_case.gd"
## What techniques do in numbers (scripts/kungfu/tech_stats.gd): types, effects, and what they are best against.

const Data = preload("res://scripts/kungfu/kungfu_data.gd")
const Tech = preload("res://scripts/kungfu/technique.gd")
const Stats = preload("res://scripts/kungfu/tech_stats.gd")
const R = preload("res://scripts/battle/atb_rules.gd")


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
	assert_eq(Stats.landed(two[0], two[1], sweep, true), "", "a block stops the effect")
	assert_eq(Stats.damage(two[0], two[1], follow), plain)
	assert_true(Stats.landed(two[0], two[1], sweep, false) != "")
	assert_true(Stats.damage(two[0], two[1], follow) > plain * 1.3)
	Stats.turn_starts(two[1])
	assert_true(Stats.has(two[1], "off_balance"), "it lasts through their next turn")
	Stats.turn_starts(two[1])
	assert_false(Stats.has(two[1], "off_balance"))


func test_conditions_do_what_they_say() -> void:
	var two := _two()
	var foe = two[1]
	assert_eq(Stats.fill(foe), 1.0)
	Stats.landed(two[0], foe, Tech.build("tiger", "lunge", "finger", "none", "open_neck"), false)
	assert_true(absf(Stats.fill(foe) - 0.7) < 0.001)
	Stats.landed(two[0], foe, Tech.build("tiger", "lunge", "elbow", "none", "open_neck"), true)
	assert_eq(Stats.guard(foe, null, "block"), 1.5, "a heavy blow breaks a guard even when it is blocked")
	Stats.landed(two[0], foe, Tech.build("tiger", "lunge", "claw", "none", "open_neck"), false)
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

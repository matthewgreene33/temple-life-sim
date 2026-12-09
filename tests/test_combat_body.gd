## Fights read one blow at a time, and the body matters: limbs weaken, old head wounds cost
## turns, and fighters wrestle (grabs, throws, locks, eye gouges, headbutts, trips).
extends "res://tests/lib/test_case.gd"

const H := preload("res://tests/lib/sim_harness.gd")
const CombatView := preload("res://scripts/combat_view/combat_view.gd")
const Commentary := preload("res://scripts/combat_view/commentary.gd")


func _duel(sim) -> Dictionary:
	var p: Array = []
	for d in sim.cast:
		if d.fight == null and not d.is_down() and (sim.mode == null or d != sim.mode.player):
			p.append(d)
		if p.size() == 2:
			break
	var ev := {"id": "bodyduel", "kind": "duel", "a": p[0].id, "b": p[1].id, "name": "Test duel", "start": 0, "end": 0, "room": "courtyard"}
	sim.combat.start_fight("duel", p[0], p[1], ev)
	return sim.combat.fights[sim.combat.fights.size() - 1]


func test_fighters_take_turns() -> void:
	var sim := H.start(tree, 4242)
	var got: Array = []
	sim.combat.blow.connect(func(info): got.append(info))
	var f := _duel(sim)
	for i in 12:
		if not sim.combat.fights.has(f):
			break
		got.clear()
		var before = f.get("next", null)
		sim.combat._fight_round(f)
		var atts := {}
		for g in got:
			atts[g["att"]] = true
		assert_true(atts.size() <= 1, "only one fighter acts per round")
		if before != null:
			assert_true(f["next"] != before, "the turn passes to the other fighter")
	H.stop(sim)


func test_hurt_limbs_cross_thresholds_and_weaken() -> void:
	var sim := H.start(tree, 4242)
	var d = sim.cast[1]
	var base: float = d.combat_skill()
	assert_eq(d.hurt_limb("arm_r", 0.3), "", "a light knock says nothing")
	assert_true(d.hurt_limb("arm_r", 0.2).contains("weak"), "past 0.45 the arm goes weak")
	assert_true(d.hurt_limb("arm_r", 0.4).contains("breaks"), "past 0.8 it breaks")
	assert_true(d.combat_skill() < base, "a broken arm fights worse")
	var s2: float = d.combat_skill()
	d.hurt_limb("eyes", 0.9)
	assert_true(d.combat_skill() < s2 - 0.2, "half-blind fights much worse")
	H.stop(sim)


func test_head_wound_makes_you_dizzy_later() -> void:
	var sim := H.start(tree, 4242)
	var f := _duel(sim)
	var a = f["a"]
	var b = f["b"]
	a.hurt_limb("head", 0.9)
	var skips: Array = []
	sim.combat.blow.connect(func(info): if info.get("skip", "") == "dizzy" and info["att"] == a: skips.append(1))
	for i in 40:
		a.stunned = 0
		a.held_by = null
		sim.combat.exchange(a, b, "spar")
		for k in b.wounds:
			b.wounds[k] = 0.0
	assert_gte(skips.size(), 8, "a cracked skull loses turns to dizziness (%d of 40)" % skips.size())
	H.stop(sim)


func test_wrestling_moves_happen_and_read() -> void:
	var sim := H.start(tree, 4242)
	var f := _duel(sim)
	var a = f["a"]
	var b = f["b"]
	var seen := {}
	var lines: Array = []
	var r := RandomNumberGenerator.new()
	sim.combat.blow.connect(func(info):
		var e: String = str(info.get("effect", ""))
		if e.begins_with("wrestle:") and info["hit"]:
			seen[e.substr(8)] = true
			lines.append_array(Commentary.lines_for(info, r, ""))
			assert_true(CombatView.words_for(info, sim.combat).size() > 0, "a wrestle shows a word"))
	for w in ["grab", "throw", "lock", "gouge", "headbutt", "trip"]:
		for i in 12:
			if seen.has(w):
				break
			a.stunned = 0
			a.held_by = null
			for k in b.limbs:
				b.limbs[k] = 0.0
			for k in b.wounds:
				b.wounds[k] = 0.0
			sim.combat._wrestle(a, b, "spar", {"wrestle": w, "name": w, "verb": w, "dmg": "bruise", "power": 1.0})
	assert_eq(seen.size(), 6, "every wrestling move can land: %s" % str(seen.keys()))
	assert_true(lines.size() > 0, "wrestling is told in the commentary")
	for l in lines:
		assert_false(l.contains("%s"), "no unfilled placeholders: " + l)
	H.stop(sim)


func test_float_words_stack_instead_of_fusing() -> void:
	var sim := H.start(tree, 4242)
	var view = sim.combat_view
	var d = sim.cast[1]
	view._float_word(d, "bruised", Color.WHITE)
	view._float_word(d, "left arm broken!", Color.RED)
	view._float_word(d, "dazed!", Color.RED)
	var ys: Array = view._words[d.get_instance_id()].map(func(w): return w.position.y)
	assert_eq(ys.size(), 3, "three words over one head")
	assert_true(ys[0] > ys[1] and ys[1] > ys[2], "each sits above the last: %s" % str(ys))
	var skip := {"att": d, "def": sim.cast[2], "hit": false, "skip": "dizzy", "move": {"name": "dizzy"}}
	assert_eq(CombatView.words_for(skip, sim.combat)[0][0], "dizzy...", "a lost turn floats over who lost it")
	var miss := {"att": d, "def": sim.cast[2], "hit": false, "how": "parry", "move": {"name": "x"}}
	assert_eq(CombatView.words_for(miss, sim.combat)[0][0], "parried!", "misses say how")
	assert_gte(CombatView.BEAT_GAP, 1.8, "the view tells blows at half the old pace")
	H.stop(sim)

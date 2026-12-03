extends "res://tests/lib/test_case.gd"
## Kitchen, supplies, spoilage, extra dumplings and poisoning (scripts/kitchen.gd).

const H := preload("res://tests/lib/sim_harness.gd")
const Kitchen := preload("res://scripts/kitchen.gd")


func test_rot_follows_temperature() -> void:
	assert_true(Kitchen.rot_factor(30.0) > Kitchen.rot_factor(10.0), "warm food rots faster")
	assert_true(Kitchen.rot_factor(10.0) > Kitchen.rot_factor(2.0), "cool food keeps longer")
	assert_true(Kitchen.rot_factor(-5.0) < 0.1, "frozen food barely rots")


func test_meals_and_supplies_over_three_days() -> void:
	var sim = H.start(tree, 777)
	assert_not_null(sim.kitchen, "kitchen exists")
	var k = sim.kitchen
	var bad := [""]
	H.advance(sim, 3 * 1440, func(s):
		var kk = s.kitchen
		if kk.water < 0.0 or kk.water > kk.VAT_MAX or kk.firewood < 0.0 or kk.lamp_oil < 0.0:
			bad[0] = "supplies out of range on day %d" % s.day()
		for b in kk.stores:
			if float(b["fresh"]) < 0.0 or float(b["fresh"]) > 1.0 or float(b["qty"]) < 0.0:
				bad[0] = "bad batch %s" % str(b)
	)
	assert_eq(bad[0], "", "supplies stay in range")
	assert_gte(k.served.size(), 9, "three meals a day were served")
	for key in k.served.keys():
		assert_between(float(k.served[key]["quality"]), 0.0, 1.0, "meal quality %s" % key)
	var joined := "\n".join(H.plain_feed(sim))
	assert_true("Today's breakfast" in joined, "menu announced")
	assert_true("vat is full" in joined or "firewood bin" in joined, "someone did a supply chore")
	var kitchen_notice := false
	for n in sim.notices:
		if n["kind"] == "kitchen":
			kitchen_notice = true
	assert_true(kitchen_notice, "kitchen rota pinned on the board")
	H.stop(sim)


func test_spoilage_and_receive() -> void:
	var sim = H.start(tree, 99)
	var k = sim.kitchen
	var before: float = k.amount("tofu")
	k.receive("tofu", 2.0, 0.1)
	assert_eq(k.amount("tofu"), before + 2.0, "receive adds stores")
	assert_gte(k.spoiled_amount(), 2.0, "near-rotten tofu counts as spoiled")
	k.receive("lamp_oil", 1.5)
	assert_gte(k.lamp_oil, 1.5, "lamp oil received")
	H.stop(sim)


func test_poison_plot_points_at_the_cook() -> void:
	var sim = H.start(tree, 31337)
	var k = sim.kitchen
	H.advance(sim, 200)   # morning of day 1
	k.nudge_poison()
	assert_gte(k.schemes.size(), 1, "a poisoner starts a plot")
	var schemer_id: int = k.schemes.keys()[0]
	var target_id: int = k.schemes[schemer_id]["target"]
	var victim = sim.by_id[target_id]
	H.advance(sim, 3 * 1440)
	var joined := "\n".join(H.plain_feed(sim))
	assert_true(k.rat_bane < 3, "rat bane was taken")
	assert_true(victim.memories.any(func(m): return "Poison" in m["text"]) or "collapses" in joined or "doubles over" in joined, "the target was poisoned")
	assert_true("questions" in joined or "Nobody is named" in joined or "names" in joined, "someone investigated")
	H.stop(sim)


## How "real" cooking is: every meal spends what it is made of, empty stores make gruel,
## and a skilled cook turns the same ingredients into better food than a novice.
func _meal_ev(sim, id: String) -> Dictionary:
	for ev in sim.events_today:
		if ev.get("kind", "") == "meal" and ev["id"] == id:
			return ev
	return {}


func _restock(k) -> void:
	k.stores.clear()
	for key in ["rice", "millet", "flour", "greens", "tofu", "pickles", "ginger"]:
		k.receive(key, 5.0, 0.9)
	k.water = k.VAT_MAX
	k.firewood = k.BIN_MAX


func test_cooking_is_real_ingredients_and_skill() -> void:
	var sim = H.start(tree, 4242)
	var k = sim.kitchen
	var c = k.cook()
	assert_not_null(c, "temple has a cook")
	var ev := _meal_ev(sim, "breakfast")
	assert_false(ev.is_empty(), "breakfast is on the schedule")
	c.activity = "cook"

	# 1. A meal spends a staple, a side, water and firewood.
	_restock(k)
	var before := {}
	for key in ["rice", "millet", "flour", "greens", "tofu", "pickles"]:
		before[key] = k.amount(key)
	var w0: float = k.water
	var f0: float = k.firewood
	k._serve(ev, "t:1")
	var spent := 0.0
	for key in before.keys():
		spent += before[key] - k.amount(key)
	assert_between(spent, 1.9, 2.1, "one meal used one staple and one side")
	assert_eq(k.water, w0 - k.WATER_PER_MEAL, "water used")
	assert_eq(k.firewood, f0 - k.WOOD_PER_MEAL, "firewood used")

	# 2. The cook's choice is what gets cooked and spent.
	_restock(k)
	var opts: Array = k.menu_options(ev)
	var pick: Dictionary = {}
	for o in opts:
		if o["staple"] == "millet" and o["side"] == "pickles" and not o["ginger"]:
			pick = o
	assert_false(pick.is_empty(), "millet with pickles is on offer")
	k.choose_dish(c, ev, pick)
	k._serve(ev, "t:2")
	assert_eq(k.amount("millet"), 4.0, "chosen staple spent")
	assert_eq(k.amount("pickles"), 4.0, "chosen side spent")
	assert_eq(k.amount("rice"), 5.0, "rice untouched")
	assert_true(pick["label"] in k.meal["dish"], "the chosen dish was served: %s" % k.meal["dish"])

	# 3. With nothing in the stores, all that comes out is thin gruel.
	k.stores.clear()
	k._serve(ev, "t:3")
	assert_true(k.meal["thin"], "empty stores make thin gruel")
	assert_between(float(k.meal["quality"]), 0.0, 0.15, "gruel is poor")

	# 4. Same ingredients, novice vs master: skill decides most of the difference.
	var avg := func(sk: float) -> float:
		var tot := 0.0
		for i in 40:
			_restock(k)
			k.skill[c.id] = sk
			k._serve(ev, "s:%d" % i)
			tot += float(k.meal["quality"])
		return tot / 40.0
	var novice: float = avg.call(0.1)
	var master: float = avg.call(0.9)
	print("  cooking: novice avg %.2f (%s), master avg %.2f (%s)" % [novice, k.grade_word(novice), master, k.grade_word(master)])
	assert_gte(master - novice, 0.3, "a master cooks clearly better food than a novice")

	# 5. Practice makes a better cook.
	k.skill[c.id] = 0.3
	for i in 30:
		_restock(k)
		k._serve(ev, "p:%d" % i)
	assert_gte(float(k.skill[c.id]), 0.31, "cooking raises skill")

	# 6. Stale ingredients make worse food than fresh ones at the same skill.
	var fresh_q := 0.0
	var stale_q := 0.0
	for i in 30:
		k.skill[c.id] = 0.5
		_restock(k)
		k._serve(ev, "f:%d" % i)
		fresh_q += float(k.meal["quality"])
		k.skill[c.id] = 0.5
		k.stores.clear()
		for key in ["rice", "tofu"]:
			k.receive(key, 5.0, 0.3)
		k.water = k.VAT_MAX
		k.firewood = k.BIN_MAX
		k._serve(ev, "g:%d" % i)
		stale_q += float(k.meal["quality"])
	assert_true(fresh_q > stale_q, "fresh ingredients cook better than stale ones")
	H.stop(sim)

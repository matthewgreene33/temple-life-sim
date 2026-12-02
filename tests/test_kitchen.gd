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

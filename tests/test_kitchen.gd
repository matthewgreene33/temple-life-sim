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
	var sick: bool = victim.memories.any(func(m): return "Poison" in m["text"]) or "collapses" in joined or "doubles over" in joined
	var intercepted: bool = k.plots.values().any(func(plot): return plot["target"] == target_id and plot.get("intercepted", false))
	assert_true(sick or intercepted, "the plot reaches a bowl and is either intercepted or affects its target")
	if sick and not intercepted:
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
	c.tile = sim.map.COOK_SPOT
	c.asleep = false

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


func test_kitchen_is_an_attached_room_with_a_working_door() -> void:
	var sim = H.start(tree, 777)
	var map = sim.map
	var k = sim.kitchen
	assert_eq(map.room_at(map.COOK_SPOT), "kitchen", "the stove is in the side kitchen")
	assert_eq(map.room_at(map.seats[0]), "refectory", "dining seats stay in the refectory")
	var door: Vector2i = map.rooms["kitchen"]["doors"][0]
	for spot in [map.COOK_SPOT, k.PANTRY_SPOT, k.SHELF_SPOT, k.VAT_SPOT, k.BIN_SPOT]:
		assert_eq(map.room_at(spot), "kitchen", "service takes place in the attached room")
		var route: Array = map.find_path(map.REFECTORY_ENTRY, spot)
		assert_true(route.has(door), "the inside doorway connects the refectory and each kitchen station")
	H.stop(sim)


func test_cook_can_intercept_a_bowl_without_inventing_a_suspect() -> void:
	var sim = H.start(tree, 4242)
	var k = sim.kitchen
	var c = k.cook()
	var ev := _meal_ev(sim, "breakfast")
	var target = sim.cast.filter(func(d): return d != c)[0]
	var schemer = sim.cast.filter(func(d): return d != c and d != target)[0]
	var key := "%d:%s" % [sim.day(), ev["id"]]
	c.tile = sim.map.REFECTORY_ENTRY
	c.activity = "cook"
	c.asleep = false
	assert_eq(k._at_the_stove(ev), null, "a distant cooking activity is not hands-on work")
	c.tile = sim.map.COOK_SPOT
	assert_eq(k._at_the_stove(ev), c, "the cook works once at the stove")
	var plot := 300
	k.plots[plot] = {"schemer": schemer.id, "target": target.id, "witnesses": {}}
	k.tainted[target.id] = {"by": schemer.id, "dose": 0.9, "plot": plot}
	_restock(k)
	k._prepare_meal(c, key, k.PREP_MINUTES)
	assert_eq(c.goal_text, "Cooking at the stove", "preparation moves to the cooking stage")
	assert_true(k.request_bowl_inspection(c, ev), "the cook can ask to inspect this service")
	k._prepare_meal(c, key, k.STOVE_MINUTES)
	k._serve(ev, key)
	assert_true(k.meal["intercepted"].has(target.id), "the prepared cook replaces the disturbed bowl")
	assert_false(k.tainted.has(target.id), "the original bowl is no longer on the serving shelf")
	assert_true(k.plots[plot]["witnesses"].is_empty(), "finding the bowl does not create eyewitness testimony")
	c.tile = k.SHELF_SPOT
	assert_true(k.take_meal_tray(c), "the inspected replacement can be carried to the table")
	target.seat = sim.map.seats[0]
	c.tile = target.seat
	assert_true(k.serve_meal_table(c, k._table_tile(target.seat)), "the cook serves the replacement")
	var before: float = target.wounds.get("poison", 0.0)
	k.on_eat(target, ev)
	assert_eq(target.wounds.get("poison", 0.0), before, "the recipient eats without taking poison damage")
	H.stop(sim)


func test_cooked_food_reaches_each_table_only_when_someone_serves_it() -> void:
	var sim = H.start(tree, 777)
	var k = sim.kitchen
	var cook = k.cook()
	var player = sim.mode.player
	cook.tile = sim.map.COOK_SPOT
	cook.activity = "cook"
	cook.asleep = false
	_restock(k)
	k._serve(_meal_ev(sim, "breakfast"), "service:test")
	assert_false(k.food_is_out(), "cooking alone puts nothing on the tables")
	var tables: Array = k.meal["tables"].keys()
	assert_eq(tables.size(), 2, "each long table has its own service")
	if tables.size() != 2:
		H.stop(sim)
		return
	var first = sim.cast.filter(func(d): return d != player and d != cook)[0]
	var second = sim.cast.filter(func(d): return d != player and d != cook and d != first)[0]
	first.seat = k.meal["tables"][tables[0]][0]
	second.seat = k.meal["tables"][tables[1]][0]
	assert_false(k.take_meal_tray(cook), "the cook must walk to the shelf to take a tray")
	var pick_up: Array = k.make_plan(cook, "kitchen:serve_meal")
	assert_eq(pick_up[0]["walk"], k.SHELF_SPOT, "the NPC plan approaches the shelf")
	cook.tile = k.SHELF_SPOT
	assert_true(k.take_meal_tray(cook), "the NPC takes a physical tray")
	var deliver: Array = k.make_plan(cook, "kitchen:serve_meal")
	assert_true(deliver[0].has("walk"), "the NPC must carry the tray into the refectory")
	assert_false(k.serve_meal_table(cook, k._table_tile(first.seat)), "a tray cannot be served from the kitchen")
	cook.tile = first.seat
	assert_true(k.serve_meal_table(cook, k._table_tile(first.seat)), "the first table can eat after the NPC arrives")
	assert_true(k.food_for(first), "the first diner now has a bowl")
	assert_false(k.food_for(second), "the other table is still waiting")
	player.tile = k.SHELF_SPOT
	sim.speed_index = 1
	sim.mode.act("take_meal_tray")
	assert_true(k.has_tray(player), "the player uses the same shelf")
	player.tile = second.seat
	var tile: Vector2i = k._table_tile(second.seat)
	sim.mode.act("serve_meal_tray", [tile.x, tile.y])
	assert_true(k.food_for(second), "the player can serve the second table")
	assert_false(k.has_tray(player), "serving uses the carried tray")
	assert_false(k.tray_available(), "neither table can get a duplicate tray")
	H.stop(sim)


func test_player_must_fetch_and_spend_a_carried_poison_dose() -> void:
	var sim = H.start(tree, 777)
	var k = sim.kitchen
	var player = sim.mode.player
	var target = sim.cast.filter(func(d): return d != player)[0]
	player._abort()
	player.tile = k.SHELF_SPOT
	sim.total_minutes = 450.0
	var initial: int = k.rat_bane
	sim.mode.act("poison", [target.id])
	assert_ne(player.activity, "taint", "a stocked jar elsewhere cannot poison a bowl")
	assert_eq(k.rat_bane, initial, "the attempt leaves the distant stock alone")
	var source: Dictionary = k.bane_source()
	assert_eq(source["tile"], sim.outdoors.cabinet, "the jar is at the Medicine Hall cabinet when present")
	sim.mode.act("take_bane", [])
	assert_false(k.carries_bane(player), "a character at the kitchen cannot take from the medicine cabinet")
	player.tile = source["spot"]
	sim.mode.act("take_bane", [])
	assert_false(k.carries_bane(player), "taking a dose takes time")
	player._do_activity(3.0)
	assert_true(k.carries_bane(player), "the dose is now a physical item")
	assert_eq(k.rat_bane, initial - 1, "acquisition spends one unit of stock")
	player.tile = k.SHELF_SPOT
	sim.mode.act("poison", [target.id])
	var dose: Dictionary = sim.gear.sleeve_of(player).filter(func(it): return it["kind"] == "rat_bane").front()
	assert_true(sim.gear.drop(player, "sleeve:%d" % dose["uid"])["ok"], "the dose can be put down")
	player._do_activity(2.0)
	assert_false(k.tainted.has(target.id), "losing the dose before finishing cancels the application")
	assert_true(sim.gear.pick_up(player, player.tile, dose["uid"])["ok"], "the same dose can be recovered")
	sim.mode.act("poison", [target.id])
	player._do_activity(2.0)
	assert_true(k.tainted.has(target.id), "the carried dose reaches the bowl")
	assert_false(k.carries_bane(player), "the completed action spends the carried dose")
	assert_eq(k.rat_bane, initial - 1, "application leaves the medicine cabinet stock alone")
	H.stop(sim)


func test_rat_bane_has_a_woodshed_source_without_a_medicine_hall() -> void:
	var sim = H.start(tree, 777)
	var k = sim.kitchen
	var player = sim.mode.player
	sim.outdoors.hall_rect = Rect2i()
	assert_eq(k.bane_source()["spot"], k.BANE_SPOT, "the woodshed provides the fallback")
	player._abort()
	player.tile = k.BANE_SPOT
	assert_true(k.take_bane(player), "the fallback dispenses the same item")
	assert_true(k.carries_bane(player), "the player can carry the fallback dose")
	H.stop(sim)


func test_real_snack_requires_stock_capacity_and_presence() -> void:
	var sim = H.start(tree,819)
	var k = sim.kitchen
	var d = sim.cast.filter(func(x):return x.role=="outer")[0]
	var friend = sim.cast.filter(func(x):return x.role=="outer" and x!=d)[0]
	d.asleep = false
	friend.asleep = false
	d.tile = sim.map.GATE_INSIDE
	var initial: float = k.amount("pickles")
	assert_false(k.pack_snack(d),"cannot pack a snack from across the temple")
	d.tile = k.SHELF_SPOT
	assert_true(k.pack_snack(d),"pack a real portion from the shelf")
	assert_true(k.amount("pickles")<initial,"ingredients leave the jar")
	var source: Dictionary = k.snack_slot(d)
	assert_false(source.is_empty(),"snack has its own item identity")
	var uid: int = source.item.uid
	friend.tile = sim.map.GATE_INSIDE
	assert_false(k.share_snack(d,friend,uid),"cannot share from a distance")
	assert_false(k.snack_slot(d,uid).is_empty(),"failed handoff preserves snack")
	friend.tile = d.tile
	d.hunger = 0.7
	friend.hunger = 0.7
	assert_true(k.share_snack(d,friend,uid),"both eat the same physical portion")
	assert_true(d.hunger<0.7 and friend.hunger<0.7,"both hunger values change")
	assert_true(k.snack_slot(d,uid).is_empty(),"the actual snack is gone")
	assert_false(k.share_snack(d,friend,uid),"cannot consume it twice")
	k.stores = []
	assert_false(k.pack_snack(d),"no ingredient means no snack")
	H.stop(sim)

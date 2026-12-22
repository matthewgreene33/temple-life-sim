## Hands, scabbards, sleeves, containers and the ground (scripts/items/gear.gd).
extends "res://tests/lib/test_case.gd"

const H := preload("res://tests/lib/sim_harness.gd")
const ObjectLabels := preload("res://scripts/object_labels.gd")


func _start(seed := 4242):
	var sim = H.start(tree, seed)
	if sim == null:
		fail("main scene did not start")
		return null
	if sim.mode.watch:
		sim.mode.set_watch(false)
	return sim


func _of_kind(sim, kind: String) -> Array:
	var out: Array = []
	for c in sim.gear.containers.values():
		if c["kind"] == kind:
			out.append(c)
	return out


func test_woodshed_has_three_broom_cabinets_and_a_tool_chest() -> void:
	for seed in [7, 99, 222]:
		var sim = _start(seed)
		if sim == null:
			return
		var cabs := _of_kind(sim, "broom_cabinet")
		assert_eq(cabs.size(), 3, "seed %d: three broom cabinets" % seed)
		var brooms := 0
		for c in cabs:
			brooms += sim.gear.count_in(c, "broom")
			assert_eq(sim.map.room_at(c["tile"]), "woodshed", "seed %d: the cabinets are in the woodshed" % seed)
			assert_true(ObjectLabels.has_label("broom_cabinet"), "cabinets are labelled")
			assert_gte(sim.gear.access_tile(c["tile"], c["tile"]).x, 0, "seed %d: a cabinet can be reached" % seed)
		assert_eq(brooms, 12, "seed %d: twelve brooms, four to a cabinet" % seed)
		var chests := _of_kind(sim, "tool_chest")
		assert_eq(chests.size(), 1, "seed %d: one tool chest" % seed)
		assert_gte(sim.gear.count_in(chests[0], "scabbard"), 1, "the tool chest has a scabbard")
		assert_ne(sim.tile_title(chests[0]["tile"]), "", "the chest has a name")
		assert_true("holds" in sim.tile_subtitle(chests[0]["tile"]), "inspecting a chest says what's in it")
		H.stop(sim)


## A new Season can stock the chest to capacity. Leave room for the item being tested.
func _free_chest_slot(sim, chest: Dictionary) -> void:
	var g = sim.gear
	if g.room_in(chest) > 0:
		return
	var helper = sim.cast.filter(func(d): return d != sim.mode.player and g.hand_of(d) == null).front()
	assert_true(g.take(helper, chest["tile"], "bucket")["ok"], "a second disciple takes a bucket to free one slot")


func test_two_handed_broom_occupies_both_hands() -> void:
	var sim = _start()
	if sim == null:
		return
	var g = sim.gear
	var p = sim.mode.player
	var cab: Dictionary = _of_kind(sim, "broom_cabinet")[0]
	var chest: Dictionary = _of_kind(sim, "tool_chest")[0]
	_free_chest_slot(sim, chest)
	var n0: int = g.count_in(cab, "broom")
	assert_true(g.take(p, cab["tile"], "broom")["ok"], "take a broom")
	assert_true(p.has_tool("broom"), "the broom is in your hands")
	assert_eq(g.count_in(cab, "broom"), n0 - 1, "one fewer in the cabinet")
	assert_false(g.take(p, chest["tile"], "bucket")["ok"], "hands full: no bucket")
	# Any container takes anything with room: the broom goes in the tool chest.
	assert_true(g.put(p, chest["tile"], "hand")["ok"], "put the broom in the tool chest")
	assert_false(p.has_tool("broom"), "hands empty")
	assert_eq(g.count_in(chest, "broom"), 1, "a broom is in the tool chest now")
	# Capacity: a full container refuses.
	g.take(p, chest["tile"], "bucket")
	while g.room_in(cab) > 0:
		cab["items"].append(g.make("broom"))
	assert_false(g.put(p, cab["tile"], "hand")["ok"], "a full cabinet refuses")
	assert_true(g.holding(p, "bucket"), "and you keep the bucket")
	# Drop it on a bare floor tile and pick it up again.
	var t: Vector2i = g.access_tile(chest["tile"], chest["tile"])
	p._abort()
	p.tile = t
	assert_true(g.drop(p, "hand")["ok"], "drop the bucket")
	assert_eq(g.ground_at(t).size(), 1, "it lies on the ground")
	assert_true("Bucket" in sim.tile_title(t), "clicking the ground there says bucket")
	assert_true(g.pick_up(p, t, g.ground_at(t)[0]["uid"])["ok"], "pick it up")
	assert_true(g.holding(p, "bucket"), "back in hand")
	H.stop(sim)


func test_scabbard_on_your_back_and_drawing_takes_a_moment() -> void:
	var sim = _start()
	if sim == null:
		return
	var g = sim.gear
	var p = sim.mode.player
	var chest: Dictionary = _of_kind(sim, "tool_chest")[0]
	var cab: Dictionary = _of_kind(sim, "broom_cabinet")[0]
	assert_true(g.take(p, chest["tile"], "scabbard")["ok"], "pick up a scabbard")
	assert_not_null(g.scabbard_of(p), "it goes on your person, not in your hands")
	assert_eq(g.hand_of(p), null, "hands still free")
	assert_true(g.take(p, chest["tile"], "sword")["ok"], "take a sword")
	assert_true(g.sword_sheathed(p), "the sword goes into the scabbard")
	assert_true(g.take(p, cab["tile"], "broom")["ok"], "and a broom in hand too")
	# Drawing is an action that takes time and drops the broom.
	sim.mode._do_draw()
	assert_eq(p.activity, "draw_sword", "drawing takes a moment")
	assert_true(g.holding(p, "broom"), "still holding the broom until the draw finishes")
	H.advance(sim, 2)
	assert_true(g.holds_sword(p), "sword drawn")
	assert_eq(g.ground_at(p.tile).size(), 1, "the broom dropped")
	assert_true(g.sheathe(p)["ok"], "sheathe it again")
	# Drop the scabbard: it lands with its sword.
	assert_true(g.drop(p, "scabbard")["ok"], "drop scabbard")
	assert_eq(g.scabbard_of(p), null, "no scabbard now")
	assert_eq(g.ground_at(p.tile).size(), 3, "broom, scabbard and sword on the ground")
	H.stop(sim)


func test_sleeves_belong_to_the_robe_and_hold_talismans() -> void:
	var sim = _start()
	if sim == null:
		return
	var g = sim.gear
	var r = sim.rituals
	var p = sim.mode.player
	var robe: Dictionary = g.robe_on(p)
	var box0: int = r.talisman_box
	assert_gte(box0, g.SLEEVE_SLOTS, "the box has talismans")
	for i in g.SLEEVE_SLOTS:
		assert_true(r.take_talisman(p), "talisman %d into the sleeve" % i)
	assert_eq(r.talismans_of(p), g.SLEEVE_SLOTS, "sleeves full of talismans")
	assert_true(r.take_talisman(p), "sleeves full: the next one is held in your hand")
	assert_true(g.holding(p, "talisman"), "in hand")
	assert_true(r.take_talisman(p), "the second grip takes the next talisman")
	assert_eq(g.offhand_of(p).kind, "talisman", "second talisman in the other hand")
	assert_false(r.take_talisman(p), "sleeves and hands full: no more")
	assert_eq(r.talisman_box, box0 - g.SLEEVE_SLOTS - 2, "the box lost exactly what you took")
	assert_eq(robe["pockets"].size(), g.SLEEVE_SLOTS, "the pockets are the robe's")
	# A talisman can go into any container with room.
	var chest: Dictionary = _of_kind(sim, "tool_chest")[0]
	_free_chest_slot(sim, chest)
	assert_true(g.put(p, chest["tile"], "sleeve:%d" % robe["pockets"][0]["uid"])["ok"], "talisman into the tool chest")
	assert_eq(g.count_in(chest, "talisman"), 1, "it's in there")
	var elder = null
	for d in sim.cast:
		if d.role == "elder":
			elder = d
	if elder != null:
		assert_eq(r.talismans_of(elder), 1, "Elders carry one in their sleeve")
	H.stop(sim)


func test_npcs_fetch_brooms_for_dusting_and_put_them_back() -> void:
	var sim = _start()
	if sim == null:
		return
	var g = sim.gear
	var duster = null
	for d in sim.cast:
		if d != sim.mode.player and d.job == "dust" and not d.is_down():
			duster = d
			break
	if duster == null:
		assert_true(true, "no duster this seed")
		H.stop(sim)
		return
	var plan: Array = duster._plan_dust()
	if plan.is_empty():
		assert_true(true, "room already clean")
	else:
		assert_true(str(plan[0].get("text", "")).begins_with("Fetching broom"), "first stop is a broom cabinet")
	# Empty every cabinet: they dust by hand, slower.
	for c in g.containers.values():
		c["items"] = c["items"].filter(func(it): return it["kind"] != "broom")
	var hand_plan: Array = duster._plan_dust()
	if not hand_plan.is_empty():
		assert_true("by hand" in str(hand_plan[-1].get("text", "")), "no brooms left: dusting by hand")
	# Holding a broom at bedtime, they put it away first.
	g.hands[duster.id] = g.make("broom")
	var bed: Array = duster.make_plan("sleep")
	assert_true(str(bed[0].get("text", "")).begins_with("Putting the broom away"), "brooms go back before bed")
	H.stop(sim)

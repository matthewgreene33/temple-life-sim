extends "res://tests/lib/test_case.gd"

const H := preload("res://tests/lib/sim_harness.gd")
const MindData := preload("res://scripts/mind/mind_data.gd")


func test_npc_food_story_requires_real_carried_food() -> void:
	var sim = H.start(tree,819)
	var d = sim.cast.filter(func(o): return o.role=="outer")[0]
	var friend = sim.cast.filter(func(o): return o.role=="outer" and o!=d)[0]
	d.tile = sim.kitchen.SHELF_SPOT
	friend.tile = d.tile
	d.asleep = false
	friend.asleep = false
	d.activity = ""
	friend.activity = ""
	d.hunger = 0.7
	friend.hunger = 0.7
	var a := MindData.action("share_food")
	var affection: float = friend.rel_to(d.id).affection
	assert_false(d.mind._req_ok(a),"no snack, no share goal")
	sim.minds.finish_action(d,a,friend)
	assert_eq(friend.rel_to(d.id).affection,affection,"no imaginary gift affects affection")
	assert_eq(friend.hunger,0.7,"no imaginary gift feeds the friend")
	assert_true(sim.kitchen.pack_snack(d),"the snack is now real")
	assert_true(d.mind._req_ok(a),"food goal is available with item present")
	sim.minds.finish_action(d,a,friend)
	assert_true(sim.kitchen.snack_slot(d).is_empty(),"the actual item was consumed")
	assert_true(friend.rel_to(d.id).affection>affection,"the real gift increases affection")
	assert_true(friend.hunger<0.7,"friend ate their share")
	assert_true(H.plain_feed(sim).any(func(line):return "shares a packed pickle snack" in line),"the feed describes the actual event")
	H.stop(sim)


func test_player_packs_and_eats_the_same_item_over_time() -> void:
	var sim = H.start(tree,819)
	sim.mode.set_watch(false)
	var p=sim.mode.player
	p.tile=sim.kitchen.SHELF_SPOT
	p.asleep=false
	p.hunger=0.7
	sim.mode.act("pack_snack")
	assert_true(sim.kitchen.snack_slot(p).is_empty(),"packing takes time")
	H.advance(sim,3)
	var snack: Dictionary=sim.kitchen.snack_slot(p)
	assert_false(snack.is_empty(),"packing created a carried item")
	if snack.is_empty():
		H.stop(sim)
		return
	var uid: int=snack.item.uid
	var before: float=p.hunger
	sim.mode.act("eat_snack",[uid])
	assert_false(sim.kitchen.snack_slot(p,uid).is_empty(),"eating takes time")
	H.advance(sim,3)
	assert_true(sim.kitchen.snack_slot(p,uid).is_empty(),"same snack consumed")
	assert_true(p.hunger<before,"real hunger decreased")
	H.stop(sim)

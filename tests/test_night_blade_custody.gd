extends "res://tests/lib/test_case.gd"

const H := preload("res://tests/lib/sim_harness.gd")


func test_night_blade_cannot_attack_absent_target_or_without_knife() -> void:
	var sim = H.start(tree,819)
	var actor = sim.cast.filter(func(d):return d.role=="outer")[0]
	var target = sim.cast.filter(func(d):return d.role=="outer" and d!=actor)[0]
	var hh = sim.season.hearts
	var h: Dictionary = hh._new_heart("night_blade",actor)
	var knife: Dictionary = sim.gear.make("knife")
	assert_ne(sim.gear.receive(actor,knife),"","knife exists in inventory")
	h.data={"target":target.id,"tries":0,"knife_uid":knife.uid}
	hh._goal(h,"strike","succeed")
	target.tile=actor.tile
	target.gone=true
	var before: float=target.raw_wounds()
	hh._strike(h,actor)
	assert_eq(target.raw_wounds(),before,"off-map person cannot be attacked")
	assert_eq(h.data.tries,0,"no attack rolled")
	target.gone=false
	assert_ne(hh._knife_slot(h,actor),"","the actual knife is present")
	sim.gear.drop(actor,hh._knife_slot(h,actor))
	hh._strike(h,actor)
	assert_eq(target.raw_wounds(),before,"without the knife no strike happens")
	assert_true(sim.gear.ground[actor.tile].any(func(it):return it.uid==knife.uid),"same knife stays on the map")
	H.stop(sim)


func test_real_knife_combat_move_tracks_the_held_item() -> void:
	var sim = H.start(tree,819)
	var p = sim.mode.player
	var knife: Dictionary = sim.gear.make("knife")
	assert_ne(sim.gear.receive(p,knife),"","knife fits inventory")
	assert_true(sim.gear.from_sleeve(p,knife.uid).ok,"prepare the actual knife in hand")
	var live = load("res://scripts/battle/live_battle.gd").new(sim.combat,"duel",123)
	var f = live.add(p,"ally")
	var rules = load("res://scripts/battle/atb_rules.gd")
	var move: Dictionary=rules.tool_move(f)
	assert_eq(move.get("uid"),knife.uid,"the attack identifies the held item")
	assert_eq(move.get("dmg"),"cut","knife is an edged tool attack")
	sim.gear.drop(p,"hand")
	assert_true(rules.tool_move(f).is_empty(),"no weapon move after putting it down")
	H.stop(sim)

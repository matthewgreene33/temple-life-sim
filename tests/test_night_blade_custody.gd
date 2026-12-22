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

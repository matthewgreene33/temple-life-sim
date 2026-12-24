## A fire in the woodshed, where the tool chests stand: there must still be a bucket to reach, the
## temple must be roused, and somebody must get water onto the flames.
extends "res://tests/lib/test_case.gd"

const H := preload("res://tests/lib/sim_harness.gd")


func test_woodshed_fire_is_fought_with_water() -> void:
	var sim := H.start(tree, 11)
	H.advance(sim, 6 * 60)   # to mid morning, everyone up
	var racks: Array = sim.gear.containers.values().filter(func(c): return c["kind"] == "fire_buckets")
	assert_eq(racks.size(), 1, "buckets stand by the well")
	var rect: Rect2i = sim.map.rooms["woodshed"]["rect"]
	var lit := false
	for y in range(rect.position.y + 1, rect.end.y - 1):
		for x in range(rect.position.x + 1, rect.end.x - 1):
			if not lit and sim.map.walkable(Vector2i(x, y)):
				lit = sim.env.ignite(Vector2i(x, y), "a test", true)
	assert_true(lit, "the woodshed catches")
	H.advance(sim, 60)
	assert_true(sim.env.fire_count() > 20, "it is a big fire by now")
	assert_between(sim.env.temp_at(sim.map.GATE_INSIDE) - sim.env.outdoor_temp(), -1.0, 3.0,
		"a fire does not heat the far end of the courtyard")
	H.advance(sim, 3 * 60)
	var feed := "\n".join(PackedStringArray(H.plain_feed(sim)))
	assert_true("alarm gong" in feed, "the gong rouses the temple")
	assert_true("throws water on the fire" in feed, "water reaches the flames")
	H.stop(sim)


func test_dorm_braziers_do_not_fill_the_dormitories_with_smoke() -> void:
	var sim := H.start(tree, 3)
	var worst := [0.0]
	H.advance(sim, 23 * 60, func(s):
		for id in ["west_dorm", "east_dorm"]:
			worst[0] = maxf(worst[0], s.env.smoke_at(s.map.rooms[id]["rect"].get_center())))
	assert_between(worst[0], 0.01, 0.25, "the braziers burn and the smoke holes carry it off")
	H.stop(sim)


func test_a_dirty_padded_robe_does_not_send_the_cold_to_their_chest_forever() -> void:
	var sim := H.start(tree, 3)
	var d = sim.cast[0]
	d.clothing = "robe"
	sim.wardrobe.provision(d)
	assert_true(sim.env._can_warm_up_in_padding(d), "a clean padded robe is worth fetching")
	for it in sim.wardrobe.stored[d.id]:
		if it.style == "padded_robe":
			it.wear = 100000.0
	assert_false(sim.env._can_warm_up_in_padding(d), "a dirty one is not")
	H.stop(sim)

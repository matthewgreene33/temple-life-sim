## People walk in pixels and never stand on each other (disciple.gd "moving in pixels"),
## walk-up-to-someone steps follow the person, and a bucket line spreads round the well.
extends "res://tests/lib/test_case.gd"

const H := preload("res://tests/lib/sim_harness.gd")


func _start(seed := 4242) -> Node:
	var sim = H.start(tree, seed)
	if sim == null:
		fail("main scene failed to load")
	return sim


## Pairs of people (both on their feet) standing closer than `gap` px.
func _overlaps(sim, gap: float) -> Array:
	var out: Array = []
	var c: Array = sim.cast
	for i in range(c.size()):
		if not c[i].blocks_walkers():
			continue
		for j in range(i + 1, c.size()):
			if not c[j].blocks_walkers() or c[i].rescue_patient == c[j] or c[j].rescue_patient == c[i]:
				continue
			var d: float = c[i].block_pos().distance_to(c[j].block_pos())
			if d < gap:
				out.append([c[i], c[j], d])
	return out


func test_walking_is_in_pixels() -> void:
	var sim = _start()
	if sim == null:
		return
	H.advance(sim, 60)
	var off_centre := 0
	var walkers := 0
	for i in 120:
		H.advance(sim, 1)
		for d in sim.cast:
			if d.path.is_empty() or d.down:
				continue
			walkers += 1
			if d.pos.distance_to(sim.map.tile_center(d.tile)) > 0.5:
				off_centre += 1
	assert_true(walkers > 20, "people walked (%d)" % walkers)
	assert_true(off_centre > 0, "walkers stand between tile middles, not only on them (%d)" % off_centre)
	H.stop(sim)


func test_nobody_stands_on_anybody() -> void:
	var sim = _start()
	if sim == null:
		return
	var samples := 0
	var worst: Array = []
	# A day and a half: sleeping, prayer, meals, chores, the courtyard.
	for i in 2160:
		H.advance(sim, 1)
		samples += 1
		for o in _overlaps(sim, 6.0):
			# Squeezing past after being stuck (GHOST_AFTER_MIN) is the one allowed overlap.
			if o[0]._blocked_min < o[0].GHOST_AFTER_MIN and o[1]._blocked_min < o[1].GHOST_AFTER_MIN:
				worst.append("%s & %s %.1f px at %s (%s / %s)" % [o[0].given_name, o[1].given_name, o[2], o[0].tile, o[0].activity, o[1].activity])
	assert_true(worst.size() <= samples / 200, "people stacked %d times in %d minutes: %s" % [worst.size(), samples, str(worst.slice(0, 6))])
	H.stop(sim)


func test_bucket_line_spreads_round_the_well() -> void:
	var sim = _start()
	if sim == null:
		return
	H.advance(sim, 600)   # mid-morning, everyone up
	var hall: Rect2i = sim.map.rooms["refectory"]["rect"]
	var lit := false
	for y in range(hall.position.y, hall.end.y):
		for x in range(hall.position.x, hall.end.x):
			if not lit and sim.map.walkable(Vector2i(x, y)) and sim.env.ignite(Vector2i(x, y), "test"):
				lit = true
	if not lit:
		fail("could not start a fire")
		H.stop(sim)
		return
	var most_at_well := 0
	var stacked := 0
	for i in 90:
		H.advance(sim, 1)
		var at_well: Array = []
		for d in sim.cast:
			if d.activity == "fetch_water" and not d.down:
				at_well.append(d)
		most_at_well = maxi(most_at_well, at_well.size())
		for a in range(at_well.size()):
			for b in range(a + 1, at_well.size()):
				if at_well[a].pos.distance_to(at_well[b].pos) < 10.0:
					stacked += 1
	assert_true(most_at_well >= 2, "a bucket line formed (%d at the well at once)" % most_at_well)
	assert_eq(stacked, 0, "nobody hauls water standing on someone else")
	H.stop(sim)


func test_walking_up_to_someone_follows_them() -> void:
	var sim = _start()
	if sim == null:
		return
	H.advance(sim, 600)
	var a = null
	var b = null
	for d in sim.cast:
		if d.get("controlled") == true:
			continue
		if d.down or d.dead or d.gone or d.asleep or d.role != "outer":
			continue   # outer disciples: no Elders' meeting to call them away mid-test
		if a == null:
			a = d
		elif b == null:
			b = d
	if b == null:
		fail("need two people")
		H.stop(sim)
		return
	var court: Array = sim.map.reachable_courtyard()
	a._abort()
	b._abort()
	a.tile = court[0]
	b.tile = court[court.size() / 2]
	a.sync_pos()
	b.sync_pos()
	a.plan = [a._approach_step(b.tile, b, "Looking for a friend")]
	a._next_step()
	# Send b off somewhere else entirely.
	var far: Vector2i = court[court.size() - 1]
	b.plan = [{"walk": far, "text": "Wandering"}, {"act": "look", "mins": 120.0, "text": "Looking at the sky"}]
	b._next_step()
	a.think_timer = 999.0
	b.think_timer = 999.0
	var dist := 999
	for i in 90:
		H.advance(sim, 1)
		a.think_timer = 999.0
		b.think_timer = 999.0
		dist = absi(a.tile.x - b.tile.x) + absi(a.tile.y - b.tile.y)
		if a.approach_target != b:
			break   # the walk-up step ended: arrived (or gave up)
	assert_true(dist <= 2, "caught up with them where they went (%d tiles apart, a at %s, b at %s)" % [dist, a.tile, b.tile])
	H.stop(sim)

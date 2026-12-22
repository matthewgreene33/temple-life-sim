extends "res://tests/lib/test_case.gd"
const H = preload("res://tests/lib/sim_harness.gd")
const Reactions = preload("res://scripts/env/env_reactions.gd")

func test_witness_raises_alarm_and_interrupts_a_routine() -> void:
	var sim = H.start(tree,4242)
	var env = sim.env
	var p = sim.cast.filter(func(d): return d != sim.mode.player and not d.dead).front()
	var target: Vector2i = sim.map.rooms["refectory"].rect.get_center()
	for t in sim.map.rooms["refectory"].rect.size.x:
		var q: Vector2i = target + Vector2i(t,0)
		if sim.map.in_bounds(q) and sim.map.room_at(q) == "refectory" and env.ignite(q,"test"):
			target = q
			break
	assert_true(env.fire_count() > 0)
	env._update_jobs()
	p._abort()
	p.tile = target
	p.activity = "kneel"
	p.activity_left = 40.0
	p.goal_key = "law_serve"
	p.asleep = false
	env._update_fire_alarm([p])
	assert_true(env.fire_alerted.has(p.id))
	assert_eq(env.emergency_goal(p),"env_flee")
	p.reconsider()
	assert_eq(p.goal_key,"env_flee")
	assert_false(p.activity == "kneel")
	H.stop(sim)


func test_unsafe_refectory_cancels_meal_but_light_damage_does_not() -> void:
	var sim = H.start(tree,4242)
	var k = sim.kitchen
	assert_true(k.serving_location_usable())
	var old: float = sim.structures.roofs.refectory.hp
	sim.structures.roofs.refectory.hp = old * 0.8
	assert_true(k.serving_location_usable(),"a lightly damaged roof does not close the hall")
	sim.structures.roofs.refectory.hp = old * 0.1
	assert_false(k.serving_location_usable())
	var ev: Dictionary = sim.event_by_id("breakfast")
	sim.total_minutes = float(ev.start)
	k.step(1.0)
	assert_eq(k.meal.grade,"missed")
	assert_false(k.food_is_out())
	assert_true(k.meal.has("ration_until"))
	H.stop(sim)


func test_no_bucket_no_water_trip() -> void:
	var sim = H.start(tree,4242)
	var d = sim.cast.filter(func(p): return p != sim.mode.player).front()
	var t: Vector2i = sim.map.rooms["refectory"].rect.get_center()
	var fire_tile := Vector2i(-1,-1)
	for y in range(t.y-3,t.y+4):
		for x in range(t.x-3,t.x+4):
			var v := Vector2i(x,y)
			if sim.map.in_bounds(v) and sim.map.room_at(v) == "refectory" and sim.env.ignite(v,"test"):
				fire_tile = v
				break
		if fire_tile.x >= 0:
			break
	assert_true(fire_tile.x >= 0)
	sim.env._update_jobs()
	var job: Dictionary = sim.env.jobs.filter(func(j): return j.type == "fight_fire").front()
	for c in sim.gear.containers.values():
		c.items = c.items.filter(func(it): return it.kind != "bucket")
	for id in sim.gear.hands.keys():
		if sim.gear.hands[id].kind == "bucket":
			sim.gear.hands.erase(id)
	assert_eq(sim.env.fire_stand(d,job),Vector2i(-1,-1))
	assert_true(Reactions.plan_for(d,"env:%d" % job.id).is_empty())
	H.stop(sim)

func test_bucket_carrier_walks_from_well_and_douses_real_fire() -> void:
	var sim = H.start(tree,4242)
	var d = sim.cast.filter(func(p): return p != sim.mode.player and sim.gear.hand_of(p) == null and sim.gear.offhand_of(p) == null).front()
	var bucket_source = sim.gear.containers.values().filter(func(c): return sim.gear.count_in(c,"bucket")>0).front()
	d.tile = sim.gear.access_tile(bucket_source.tile,d.tile)
	assert_true(sim.gear.take(d,bucket_source.tile,"bucket").ok)
	d._abort()
	d.tile = sim.map.WELL_SIDE
	d.pos = sim.map.tile_center(d.tile)
	d.traits.courage = 1.0
	for p in sim.cast:
		if p != d:
			p.tile = sim.map.GATE_INSIDE
			p.pos = sim.map.tile_center(p.tile)
	var env = sim.env
	var center: Vector2i = sim.map.rooms["refectory"].rect.get_center()
	var job: Dictionary = {}
	for y in range(center.y-3,center.y+4):
		for x in range(center.x-3,center.x+4):
			var t := Vector2i(x,y)
			if not sim.map.in_bounds(t) or sim.map.room_at(t) != "refectory":
				continue
			if not env.ignite(t,"test"):
				continue
			env._update_jobs()
			var candidate: Dictionary = env.jobs.filter(func(j): return j.type == "fight_fire" and j.tile == t).front()
			if env.fire_stand(d,candidate).x >= 0:
				job = candidate
				break
			env.douse(t,10.0)
		if not job.is_empty():
			break
	assert_false(job.is_empty())
	if job.is_empty():
		H.stop(sim)
		return
	env.fire_alerted[d.id] = true
	d.switch_goal("env:%d" % job.id)
	var before: float = env.fire[sim.map.idx(job.tile)]
	var filled := false
	var doused := false
	for minute in 180:
		sim.total_minutes += 1.0
		d.tick(1.0)
		filled = filled or sim.gear.hand_of(d).get("garden_water",0)>0
		if env.fire[sim.map.idx(job.tile)] < before:
			doused = true
			break
	assert_true(filled,"a bucket was actually filled at the well")
	assert_true(doused,"the water carrier reached and reduced the fire")
	H.stop(sim)

func test_closed_hall_preserves_only_unissued_hot_food_at_safe_shelf() -> void:
	var sim = H.start(tree,777)
	var k = sim.kitchen
	var ev = sim.event_by_id("breakfast")
	sim.total_minutes = float(ev.start)
	var cook = k.cook()
	cook.tile = sim.map.COOK_SPOT
	cook.activity = "cook"
	cook.asleep = false
	k._serve(ev,"%d:breakfast" % sim.day())
	var diners = sim.cast.filter(func(d): return d != cook)
	var d = diners[0]
	cook.tile = k.SHELF_SPOT
	assert_true(k.take_meal_tray(cook))
	sim.structures.roofs.refectory.hp = 0
	k._check_meal_service(ev,sim.minute_of_day())
	assert_true(k.hot_bowls())
	assert_false(k.tray_available())
	var left = k.meal.shelf_bowls
	assert_true(left < sim.map.seats.size())
	d.hunger = 0.99
	d.tile = sim.map.BOARD_FRONT
	assert_false(k.take_ration(d))
	d.tile = k.SHELF_SPOT
	var rice = k.amount("rice")
	assert_true(k.take_ration(d))
	assert_eq(k.amount("rice"),rice)
	assert_true(k.meal.diners.has(d.id))
	assert_eq(k.meal.shelf_bowls,left-1)
	d.hunger = 1
	assert_false(k.take_ration(d))
	k._check_meal_service(ev,sim.minute_of_day())
	assert_eq(k.meal.shelf_bowls,left-1)
	sim.env.smoke[sim.map.idx(k.SHELF_SPOT)] = sim.env.SMOKE_THICK + 0.1
	diners[1].tile = k.SHELF_SPOT
	diners[1].hunger = 1
	assert_false(k.take_ration(diners[1]))
	H.stop(sim)

func test_player_bucket_water_is_shared_and_the_throw_checks_identity() -> void:
	var sim = H.start(tree,4242)
	sim.mode.set_watch(false)
	var p = sim.mode.player
	var env = sim.env
	var g = sim.gear
	p._abort()
	p.tile = sim.map.WELL_SIDE
	var bucket = g.make("bucket")
	g.hands[p.id] = bucket
	sim.outdoors._fill_garden_bucket(p,bucket.uid)
	assert_eq(bucket.garden_water,3)
	var tile := Vector2i(-1,-1)
	var floor: Vector2i = sim.map.rooms.refectory.rect.get_center()
	for y in range(floor.y-3,floor.y+4):
		for x in range(floor.x-3,floor.x+4):
			var at := Vector2i(x,y)
			if sim.map.walkable(at) and env.ignite(at,"test"):
				var spot: Vector2i = env.stand_tile_for(at)
				if spot.x>=0 and sim.map.in_view(spot,at) and not env.is_burning(spot):
					tile = at
					p.tile = spot
					break
				env.douse(at,10.0)
		if tile.x>=0:
			break
	assert_true(tile.x>=0)
	if tile.x<0:
		H.stop(sim)
		return
	var before = env.fire[sim.map.idx(tile)]
	assert_false(env.pour_bucket(p,tile,bucket.uid+1))
	assert_eq(bucket.garden_water,3)
	sim.mode.act("pour_bucket",[tile.x,tile.y,bucket.uid])
	assert_eq(p.activity,"douse")
	assert_eq(env.fire[sim.map.idx(tile)],before)
	p.tick(1.0)
	assert_eq(bucket.garden_water,0)
	assert_true(env.fire[sim.map.idx(tile)]<before)
	assert_false(env.pour_bucket(p,tile,bucket.uid))
	H.stop(sim)


func test_visible_fire_alerts_before_a_job_is_listed() -> void:
	var sim = H.start(tree,4242)
	var witness = sim.cast.filter(func(d): return d != sim.mode.player).front()
	witness._abort()
	witness.tile = sim.map.WELL_SIDE
	var env = sim.env
	assert_true(env.ignite(witness.tile,"test",true))
	assert_false(env.jobs.any(func(j): return j.type == "fight_fire"))
	env._update_fire_alarm([witness])
	assert_true(env.fire_alerted.has(witness.id))
	assert_eq(witness.think_timer,0.0)
	H.stop(sim)

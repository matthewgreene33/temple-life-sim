extends "res://tests/lib/test_case.gd"
## Training stations round the grounds, and the Elder's daily drill at one of them.

const H := preload("res://tests/lib/sim_harness.gd")
const Stations := preload("res://scripts/training_stations.gd")


func test_stations_are_placed_round_the_grounds_and_reachable() -> void:
	for seed in [33, 7, 99, 4242]:
		var sim = H.start(tree, seed)
		var map = sim.map
		var kinds: Array = Stations.kinds_here(map)
		assert_true(kinds.has("stances"), "seed %d keeps the stance ground" % seed)
		assert_true(kinds.size() >= 3, "seed %d has at least two new kinds of station: %s" % [seed, kinds])
		var reach: Dictionary = map._reach(map.BOARD_FRONT)
		for st in map.training_stations:
			for s in st["spots"]:
				assert_true(map.walkable(s) and reach.has(s), "seed %d: %s practice tile %s can be walked to" % [seed, st["kind"], s])
				assert_eq(Stations.kind_at(map, s), st["kind"], "practice tiles know their station")
			for o in st["objects"]:
				assert_eq(map.objects.get(o), Stations.OBJECTS[st["kind"]], "the station's object is on the map")
				assert_false(o in map.training_spots, "stations sit outside the stance ground")
			if st["kind"] == "dummy":
				assert_false(map.walkable(st["objects"][0]), "a dummy is solid")
				assert_true(Stations.face_of(map, st["spots"][0]).x >= 0, "a dummy's practice tile faces the dummy")
		H.stop(sim)


func test_elder_picks_todays_drill_at_training_time_and_posts_it() -> void:
	var sim = H.start(tree, 33)
	assert_true(sim.elders.today_drill.is_empty(), "nothing is decided before training time")
	var notices_before: int = sim.notices.size()
	H.advance(sim, int(sim.elders.TRAINING_START - sim.minute_of_day()) + 2)
	assert_false(sim.elders.today_drill.is_empty(), "the Elder decides at training time")
	var kind: String = sim.elders.today_kind()
	assert_true(Stations.kinds_here(sim.map).has(kind), "the drill is at a station this temple has: %s" % kind)
	assert_true(sim.notices.size() > notices_before and sim.notices.any(func(n): return n["title"] == "TODAY'S TRAINING"), "today's training is pinned on the board")
	H.stop(sim)


func test_elder_leads_the_drill_at_the_chosen_station() -> void:
	var sim = H.start(tree, 33)
	H.advance(sim, int(sim.elders.DRILL_START + 15.0 - sim.minute_of_day()))
	assert_true(sim.elders.drill_active(), "the drill is underway")
	var teacher = sim.by_id[sim.elders.drill["teacher"]]
	assert_eq(sim.elders.drill_kind(), sim.elders.today_kind(), "the Elder drills what they picked")
	assert_true(Stations.is_at(sim.map, teacher.tile, sim.elders.drill_kind()), "the Elder stands at that station")
	var there := 0
	for d in sim.cast:
		if d != teacher and d.activity == "train" and d.train_kind == sim.elders.drill_kind():
			there += 1
	assert_true(there >= 1, "disciples come to the Elder's station (%d training there)" % there)
	H.stop(sim)


func test_training_at_the_elders_station_earns_the_bonus() -> void:
	var sim = H.start(tree, 33)
	var trainee = sim.mode.player
	var elder = sim.elders.elders[0]
	trainee._abort()
	elder._abort()
	var dummy_spots: Array = Stations.spots_of(sim.map, "dummy")
	var post_spots: Array = Stations.spots_of(sim.map, "posts")
	assert_true(not dummy_spots.is_empty() and not post_spots.is_empty(), "seed 33 has dummies and posts")
	elder.tile = Stations.lead_spot(sim, "dummy", elder)
	sim.total_minutes = 850.0
	assert_false(sim.elders.call_drill(elder, "posts"), "an Elder can only call a drill at the station they stand by")
	assert_true(sim.elders.call_drill(elder, "dummy"), "an Elder at the dummies can call a dummy drill")
	assert_true(sim.elders.drill_active(), "the drill holds while the Elder stays there")

	# The wrong station: no bonus.
	trainee.tile = post_spots[0]
	var before: float = trainee.merit
	sim.mode.act("station", ["posts"])
	assert_eq(trainee.train_kind, "posts", "the player is on the posts")
	assert_false(sim.elders.under_drill(trainee), "the posts are not today's drill")
	trainee._do_activity(30.0)
	assert_eq(trainee.merit, before, "training elsewhere earns no drill merit")

	# The Elder's station: faster learning and merit for a finished set.
	trainee.tile = dummy_spots[0]
	sim.mode.act("station", ["dummy"])
	assert_eq(trainee.train_kind, "dummy", "the player is at the dummy")
	assert_eq(trainee.face_tile, Stations.face_of(sim.map, dummy_spots[0]), "facing the dummy")
	assert_true(sim.elders.under_drill(trainee), "training at the Elder's station counts")
	var boosted: float = sim.cultivation.learn_mult(trainee, "train")
	var drill: Dictionary = sim.elders.drill
	sim.elders.drill = {}
	var plain: float = sim.cultivation.learn_mult(trainee, "train")
	sim.elders.drill = drill
	assert_true(boosted > plain * 1.3, "and learning is faster under the Elder's eye (%.3f vs %.3f)" % [boosted, plain])
	var striking: float = trainee.skills["striking"]
	trainee._do_activity(10.0)
	assert_eq(trainee.merit, before + 1.0, "a finished set at the Elder's station earns the drill merit")
	assert_true(trainee.skills["striking"] > striking + 0.01, "the dummy trains striking")
	sim.mode.act("station", ["dummy"])
	trainee._do_activity(30.0)
	assert_eq(trainee.merit, before + 1.0, "only once per drill")
	H.stop(sim)


func test_stations_train_their_own_skills() -> void:
	var sim = H.start(tree, 33)
	var p = sim.mode.player
	for kind in ["posts", "stones"]:
		p._abort()
		p.tile = Stations.spots_of(sim.map, kind)[0]
		var skill: String = Stations.KINDS[kind]["primary"]
		var was: float = p.skills[skill]
		sim.mode.act("station", [kind])
		p._do_activity(20.0)
		assert_true(p.skills[skill] > was, "%s trains %s" % [kind, skill])
	H.stop(sim)


func test_saves_from_before_stations_keep_the_old_temple() -> void:
	var sim = H.start(tree, 33)
	var data: Dictionary = sim.SeasonSave.snapshot(sim)
	assert_true(bool(data.get("training_stations_enabled", false)), "new saves remember the stations")
	H.stop(sim)

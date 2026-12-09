# Season endings (season.gd) and hidden hearts (hidden_hearts.gd).
extends "res://tests/lib/test_case.gd"

const H := preload("res://tests/lib/sim_harness.gd")


func _outer(sim: Node, n: int):
	var outers: Array = sim.cast.filter(func(d): return d.role == "outer")
	return outers[n]


func test_whole_seasons_always_end() -> void:
	for seed in [11, 222, 3333, 44444]:
		var sim := H.start(tree, seed)
		var limit: int = (sim.season.length_days + 1) * 1440
		var m := 0
		while m < limit and not sim.season.ended:
			H.advance(sim, 60)
			m += 60
		assert_true(sim.season.ended, "seed %d: the Season ended by the last day" % seed)
		var data: Dictionary = sim.season.chronicle_data()
		assert_has(["descent", "ruin"], data["ending"], "seed %d: ending kind" % seed)
		assert_eq((data["lives"] as Array).size(), sim.cast.size() + H.escort_lives(sim), "seed %d: a Chronicle line for every life" % seed)
		for l in data["lives"]:
			assert_ne(l["fate"], "", "seed %d: %s has a fate" % [seed, l["name"]])
		H.stop(sim)


func test_great_bell_descent() -> void:
	var sim := H.start(tree, 77)
	H.advance(sim, 600)   # 2:30 p.m. on day 1, everyone awake
	sim.season.hearts.raid = {}
	sim.season.ring_bell("the test", "a test of the bell")
	assert_eq(sim.season.state, "bell", "bell is ringing")
	H.advance(sim, int(sim.season.BELL_MINUTES) + 2)
	assert_true(sim.season.ended, "Season ends when the incense burns out")
	assert_eq(sim.season.ending["kind"], "descent", "a Descent ending")
	var descended := 0
	for d in sim.cast:
		if sim.season.fates.get(d.id, "") == "descended":
			descended += 1
	assert_gte(descended, 6, "most people reached the gate")
	H.stop(sim)


func test_ruin_when_heaven_turns_away() -> void:
	var sim := H.start(tree, 5)
	sim.season.favour = 0.0
	H.advance(sim, 2)
	assert_true(sim.season.ended, "ended")
	assert_eq(sim.season.ending["cause"], "forsaken", "the god turned away")
	H.stop(sim)


func test_ruin_when_seal_breaks() -> void:
	var sim := H.start(tree, 6)
	for n in sim.season.nodes:
		n["charge"] = 0.0
	if sim.structures != null:   # the real Guardian Array (structures.gd) replaces the stand-in stones
		for n in sim.structures.array.nodes:
			n["charge"] = 0.0
	H.advance(sim, 2)
	if sim.structures != null:
		assert_eq(sim.season.ending.get("kind", ""), "ruin", "the seal broke (structures.gd ends the Season)")
	else:
		assert_eq(sim.season.ending.get("cause", ""), "seal", "the seal broke")
	H.stop(sim)


func test_ruin_by_plague() -> void:
	var sim := H.start(tree, 7)
	for i in 7:
		sim.season.hearts.infection[sim.cast[i].id] = 1.0
	H.advance(sim, 3)
	assert_eq(sim.season.ending.get("cause", ""), "plague", "the halls fell silent")
	H.stop(sim)


func test_raid_resolves() -> void:
	var sim := H.start(tree, 8)
	H.advance(sim, 600)
	sim.season.hearts.start_raid_now()
	assert_eq(sim.season.hearts.raid["state"], "active", "raid began")
	assert_gte(sim.season.hearts.units.size(), 3, "raiders on the map")
	var m := 0
	while m < 400 and sim.season.hearts.raid["state"] == "active" and not sim.season.ended:
		H.advance(sim, 10)
		m += 10
	assert_true(sim.season.hearts.raid["state"] != "active" or sim.season.ended, "raid was repelled or won")
	H.stop(sim)


## One raider left at an Array stone, with the cast stood well away from it.
func _lone_raider_at_stone(sim):
	var hh = sim.season.hearts
	hh._plan_raid("banner")
	hh.raid["target_kind"] = "node"
	hh.start_raid_now()
	var u = hh.units[0]
	for o in hh.units.duplicate():
		if o != u:
			hh.units.erase(o)
			o.queue_free()
	var i: int = int(hh.raid["node"])
	u.tile = sim.season.node_tile(i)
	u.target = u.tile
	u.state = "holding"
	var far: Vector2i = sim.map.GATE_INSIDE
	if absi(far.x - u.tile.x) + absi(far.y - u.tile.y) < 6:
		far = sim.map.PRIOR_SPOT
	for d in sim.cast:
		d.tile = far
	return u


func test_raiders_chip_only_when_left_alone() -> void:
	var sim := H.start(tree, 8)
	H.advance(sim, 600)
	var hh = sim.season.hearts
	var u = _lone_raider_at_stone(sim)
	var i: int = int(hh.raid["node"])
	var before: float = sim.season.node_charge(i)
	hh._raid_minute(sim.minute_of_day())
	assert_true(sim.season.node_charge(i) < before, "an undisturbed raider chips at the stone")
	# A defender steps up: while they fight, the stone is left alone.
	var hero = sim.cast[1]
	hero.tile = u.tile + Vector2i(1, 0) if sim.map.walkable(u.tile + Vector2i(1, 0)) else u.tile + Vector2i(-1, 0)
	hero.goal_key = "season:defend"
	before = sim.season.node_charge(i)
	hh._raid_minute(sim.minute_of_day())
	if not u.is_down():
		assert_eq(sim.season.node_charge(i), before, "a raider being fought does not chip")
	H.stop(sim)


func test_beaten_raider_breaks_off_from_the_stone() -> void:
	var sim := H.start(tree, 8)
	H.advance(sim, 600)
	var hh = sim.season.hearts
	var u = _lone_raider_at_stone(sim)
	var i: int = int(hh.raid["node"])
	u.wounds["cut"] = 0.8   # beaten: under a quarter of their strength
	var before: float = sim.season.node_charge(i)
	hh._raid_minute(sim.minute_of_day())
	assert_eq(u.state, "fleeing", "a beaten raider runs")
	assert_eq(sim.season.node_charge(i), before, "and chips no more")
	H.stop(sim)


func test_every_heart_type_exposes() -> void:
	var sim := H.start(tree, 9)
	var hh = sim.season.hearts
	hh.hearts.clear()
	hh._setup_spy(_outer(sim, 0))
	hh._setup_inside_man(_outer(sim, 1))
	hh._setup_carrier(_outer(sim, 2))
	hh._setup_night_blade(_outer(sim, 3))
	hh._setup_yaoguai(_outer(sim, 4))
	hh._setup_thief(_outer(sim, 5))
	hh._setup_schism(_outer(sim, 6))
	assert_eq(hh.hearts.size(), 7, "seven disciple hearts set up")
	for h in hh.hearts:
		assert_gte((h["goals"] as Array).size(), 1, "%s has secret goals" % h["title"])
		h["suspicion"] = 1.0
	H.advance(sim, 2)
	for h in hh.hearts:
		assert_true(h["exposed"], "%s exposed at full suspicion" % h["title"])
		assert_ne(h["fate"], "", "%s has a fate" % h["title"])
	H.advance(sim, 200)
	H.stop(sim)


func test_gate_kicker_fights() -> void:
	var sim := H.start(tree, 10)
	var hh = sim.season.hearts
	var kh: Dictionary = hh._new_heart("gate_kicker", null)
	kh["who_name"] = "Test Kicker"
	kh["data"] = {"arrive": 1, "unit": null, "wins": 0, "losses": 0, "fought": {}, "secret": "debt", "champion": -1, "bout": {}, "next": 0.0}
	hh._goal(kh, "honour", "Defeat three disciples at the gate")
	H.advance(sim, 1020 - 270)   # to 5 p.m. on day 1
	assert_not_null(kh["data"]["unit"], "the Gate Kicker arrived")
	var fought: int = (kh["data"]["fought"] as Dictionary).size()
	assert_gte(fought, 1, "at least one disciple answered the challenge")
	H.stop(sim)

## Runs a simulated Season headlessly and checks the temple stays sane.
extends "res://tests/lib/test_case.gd"

const H := preload("res://tests/lib/sim_harness.gd")
const SEED := 4242
const DAYS := 5


func test_temple_starts_sane() -> void:
	var sim := H.start(tree, SEED)
	if not _sim_ok(sim):
		return
	assert_eq(sim.season_seed, SEED, "seed")
	assert_eq(sim.cast.size(), 13, "cast size (12 generated + the player character)")
	assert_eq(sim.by_id.size(), sim.cast.size(), "ids unique")
	assert_false(sim.focus.is_empty(), "temple has a focus")
	assert_eq(sim.day(), 1, "starts on day 1")
	var roles := {}
	for d in sim.cast:
		roles[d.role] = roles.get(d.role, 0) + 1
		assert_true(d.given_name != "" and d.surname != "", "%d has a name" % d.id)
		assert_true(H.in_bounds(d.tile), "%s spawns on the map" % d.short_name())
		assert_ne(d.dorm, "", "%s has a dorm" % d.short_name())
	assert_eq(roles.get("prior", 0), 1, "one Prior")
	assert_eq(roles.get("cook", 0), 1, "one cook")
	assert_eq(roles.get("incense", 0), 1, "one incense keeper")
	assert_eq(roles.get("outer", 0), 10, "nine outer disciples + the player")
	H.stop(sim)


func test_simulated_season() -> void:
	var sim := H.start(tree, SEED)
	if not _sim_ok(sim):
		return
	var bad := {}
	var check := func(s):
		for d in s.cast:
			if not H.in_bounds(d.tile):
				bad["out of bounds: " + d.short_name()] = true
			for k in ["hunger", "energy"]:
				var v: float = d.get(k)
				if is_nan(v) or v < -0.001 or v > 1.001:
					bad["%s.%s = %s" % [d.short_name(), k, str(v)]] = true
			if is_nan(d.mood) or is_nan(d.fortune):
				bad["NaN mood/fortune: " + d.short_name()] = true
	var t0 := Time.get_ticks_msec()
	H.advance(sim, DAYS * 1440, check)
	print("        simulated %d days in %.1fs" % [DAYS, (Time.get_ticks_msec() - t0) / 1000.0])

	assert_true(bad.is_empty(), "invariants broken: %s" % str(bad.keys().slice(0, 8)))
	assert_eq(sim.day(), DAYS + 1, "clock reached the next day")
	var away: int = sim.kin.away.size() + sim.kin.gone.size() + sim.kin.dead.size() if sim.get("kin") != null else 0
	away += H.on_escort(sim).size()   # off the map on an Elders' escort, still alive and in the Season
	assert_eq(sim.cast.size() + away, 13, "nobody vanished (people leave by letter or die, and both are accounted for)")
	assert_gte(sim.beasts_seen, 1, "the day-2 beast came through the gate")
	assert_gte(sim.notices.size(), 1, "notices were pinned on the board")

	var lines := H.plain_feed(sim)
	var joined := "\n".join(lines)
	for day_n in range(2, DAYS + 2):
		assert_true(("Day %d of the Season" % day_n) in joined, "feed announces day %d" % day_n)
	assert_true("morning prayer" in joined, "morning prayer happened")
	assert_true("Breakfast" in joined or "breakfast" in joined, "breakfast happened")
	assert_true("Lights out" in joined, "bedtime happened")

	# People actually lived: everyone formed some relationship or memory.
	var lonely := 0
	for d in sim.cast:
		if d.rel.is_empty() and d.memories.is_empty():
			lonely += 1
	assert_true(lonely <= 2, "%d people have no relationships or memories after %d days" % [lonely, DAYS])
	H.stop(sim)


func test_same_seed_same_season() -> void:
	var a := H.start(tree, SEED)
	if not _sim_ok(a):
		return
	H.advance(a, 1440)
	var fa := H.plain_feed(a)
	H.stop(a)
	var b := H.start(tree, SEED)
	H.advance(b, 1440)
	var fb := H.plain_feed(b)
	H.stop(b)
	var first_diff := -1
	for i in mini(fa.size(), fb.size()):
		if fa[i] != fb[i]:
			first_diff = i
			break
	if first_diff >= 0:
		fail("feeds diverge at line %d:\n          A: %s\n          B: %s" % [first_diff, fa[first_diff], fb[first_diff]])
	assert_eq(fa.size(), fb.size(), "feed length")


func _sim_ok(sim) -> bool:
	assert_true(sim != null and sim.has_method("_sim_step"), "main scene failed to load")
	return sim != null and sim.has_method("_sim_step")

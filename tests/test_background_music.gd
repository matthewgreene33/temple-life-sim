extends "res://tests/lib/test_case.gd"
## Peaceful background music (scripts/music/background_music.gd): five calm tracks that only play
## while nothing stressful is going on.

const H := preload("res://tests/lib/sim_harness.gd")
const BGM := preload("res://scripts/music/background_music.gd")


func test_five_calm_tracks_ship() -> void:
	var tracks := BGM.find_tracks()
	assert_eq(tracks.size(), 5, "calm tracks")
	for t in tracks:
		var s = load("%s/%s" % [BGM.MUSIC_DIR, t])
		assert_not_null(s, t)
		if s != null:
			assert_between(s.get_length(), 60.0, 240.0, "%s length" % t)


func test_quiet_temple_is_calm_and_trouble_is_not() -> void:
	var sim = H.start(tree, 4242)
	assert_not_null(sim.background_music, "background music node")
	assert_eq(BGM.stress_reasons(sim), [], "a quiet first morning")
	# A fire.
	var t: Vector2i = sim.map.random_courtyard_tile(RandomNumberGenerator.new())
	var lit: bool = sim.env.ignite(sim.map.walkable_near(t), "a test")
	if lit:
		assert_has(BGM.stress_reasons(sim), "fire", "fire")
	H.stop(sim)
	# A Great Beast.
	sim = H.start(tree, 4243)
	sim.combat.summon_beast()
	assert_has(BGM.stress_reasons(sim), "beast", "beast")
	H.stop(sim)


func test_music_starts_when_calm_and_fades_for_trouble() -> void:
	var sim = H.start(tree, 99)
	var bm = sim.background_music
	bm.reasons = []
	var first: String = bm.play_next()
	assert_true(first.begins_with("calm_"), "a calm track plays")
	assert_true(bm.is_playing(), "playing")
	# The whole shuffle comes round without repeats.
	var seen := {first: true}
	for i in 4:
		seen[bm.play_next()] = true
	assert_eq(seen.size(), 5, "all five tracks in one shuffle")
	# Trouble arrives: the music fades out.
	sim.combat.summon_beast()
	bm._check = 0.0
	bm._process(0.5)
	assert_true(bm._fading_out(), "fading out for the beast")
	assert_gte(bm._wait, BGM.CALM_AFTER, "waits for peace before the next track")
	H.stop(sim)

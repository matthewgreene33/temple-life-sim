extends Node
## Peaceful background music for the temple at rest: five calm tracks (assets/generated/music/
## calm_*.wav, made by tools/render_calm_music.gd) played in a shuffled order with a short quiet
## gap between them, only while nothing stressful is going on.
##
## Anything stressful fades the music out within a couple of seconds: a Great Beast in the temple,
## a duel or real fight (friendly spars in the yard don't count, unless the player is in one), a
## fire, the temple in a panic, or the battle screens, which have music of their own. Disciples
## playing instruments for real also hush it, so the two never clash. Once things have been quiet
## for a while (CALM_AFTER) the next track fades in.
##
## Presentation only: it reads the sim and never changes it.

const MUSIC_DIR := "res://assets/generated/music"
const VOLUME_DB := -12.0       # under the world sounds and the instruments people play
const SILENT_DB := -60.0
const FADE_OUT := 2.5          # seconds, when trouble starts
const FADE_IN := 4.0
const CALM_AFTER := 12.0       # seconds of peace before music comes back after trouble
const GAP := Vector2(8.0, 20.0)   # seconds of quiet between tracks
const PANIC_FEAR := 0.55       # a frightened disciple ...
const PANIC_SHARE := 0.25      # ... and this share of the temple frightened is a panic
const CHECK_EVERY := 0.5

static var enabled := true     # one switch for the whole game (tests can turn it off)

var sim
var player: AudioStreamPlayer
var tracks: Array = []         # file names, sorted
var order: Array = []          # what's left of the shuffled order
var reasons: Array = []        # why it's quiet right now (stress_reasons)
var rng := RandomNumberGenerator.new()
var _wait := 4.0               # seconds of calm still needed before the next track
var _check := 0.0
var _tween: Tween


func setup(s) -> void:
	sim = s
	rng.randomize()
	process_mode = Node.PROCESS_MODE_ALWAYS
	player = AudioStreamPlayer.new()
	player.volume_db = SILENT_DB
	player.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(player)
	player.finished.connect(_on_finished)
	tracks = find_tracks()


static func find_tracks() -> Array:
	var out: Array = []
	var d := DirAccess.open(MUSIC_DIR)
	if d == null:
		return out
	for f in d.get_files():
		f = f.trim_suffix(".import").trim_suffix(".remap")
		if f.begins_with("calm_") and f.ends_with(".wav") and not out.has(f):
			out.append(f)
	out.sort()
	return out


func is_playing() -> bool:
	return player != null and player.playing


## What is keeping the temple from peace right now, as short words ([] means all is calm).
static func stress_reasons(s) -> Array:
	var out: Array = []
	if s == null:
		return out
	var c = s.get("combat")
	if c != null:
		if c.beast != null and c.beast_active():
			out.append("beast")
		var me = s.mode.player if s.get("mode") != null else null
		for f in c.fights:
			if f.get("kind", "") != "spar" or f.get("a") == me or f.get("b") == me:
				out.append("fight")
				break
	var env = s.get("env")
	var season = s.get("season")
	if (env != null and env.fire_count() > 0) or (season != null and not season.fires.is_empty()):
		out.append("fire")
	var awake := 0
	var afraid := 0
	for d in s.cast:
		if d.mind == null or d.is_down():
			continue
		awake += 1
		if float(d.mind.emo.get("fear", 0.0)) >= PANIC_FEAR:
			afraid += 1
	if afraid >= 3 and afraid >= awake * PANIC_SHARE:
		out.append("panic")
	var bs = s.get("battle_sim")
	if bs != null and bs.is_open():
		out.append("battle")
	var cv = s.get("combat_view")
	if cv != null and cv.active:
		out.append("battle")
	return out


## Real music being played by someone in the temple (scripts/music/music_system.gd).
static func live_music(s) -> bool:
	var m = s.get("music") if s != null else null
	if m == null:
		return false
	for e in m.ensembles:
		if e.get("perf") != null:
			return true
	return false


func _process(delta: float) -> void:
	if player == null:
		return
	_check -= delta
	if _check > 0.0:
		return
	var dt := CHECK_EVERY - _check
	_check = CHECK_EVERY
	reasons = stress_reasons(sim) if enabled else ["off"]
	var hushed := not reasons.is_empty() or live_music(sim)
	if hushed:
		_wait = maxf(_wait, CALM_AFTER)
		if player.playing and not _fading_out():
			_fade_to(SILENT_DB, FADE_OUT, true)
		return
	if player.playing or tracks.is_empty():
		return
	_wait -= dt
	if _wait <= 0.0:
		play_next()


## Starts the next track of the shuffle, fading it in. Returns its file name.
func play_next() -> String:
	if tracks.is_empty():
		return ""
	if order.is_empty():
		order = tracks.duplicate()
		for i in range(order.size() - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var t = order[i]
			order[i] = order[j]
			order[j] = t
		if order.size() > 1 and player.stream != null and order[0] == player.get_meta("track", ""):
			order.push_back(order.pop_front())   # never the same track twice in a row
	var track: String = order.pop_front()
	var s = load("%s/%s" % [MUSIC_DIR, track])
	if s == null:
		return ""
	player.stream = s
	player.set_meta("track", track)
	player.volume_db = SILENT_DB
	player.play()
	_fade_to(VOLUME_DB, FADE_IN, false)
	return track


func _on_finished() -> void:
	_wait = rng.randf_range(GAP.x, GAP.y)


func _fading_out() -> bool:
	return player.get_meta("fading_out", false)


func _fade_to(db: float, secs: float, stop_after: bool) -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	player.set_meta("fading_out", stop_after)
	_tween = create_tween()
	_tween.tween_property(player, "volume_db", db, secs)
	if stop_after:
		_tween.tween_callback(func():
			player.stop()
			player.set_meta("fading_out", false))

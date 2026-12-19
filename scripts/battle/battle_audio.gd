extends RefCounted
## Battle sounds and music. Effects: assets/generated/sfx (assets/tools/build_battle_sfx.py).
## Music: assets/generated/music/battle_*.wav, composed by the game's own MusicGen in the
## "battle" mood and mixed down by tools/render_battle_music.gd (pipa, erhu, suona, ruan,
## hall drum, opera drum and gong).

const SFX_DIR := "res://assets/generated/sfx"
const MUSIC_DIR := "res://assets/generated/music"
const MUSIC_DB := -9.0

static var _cache := {}


static func _stream(path: String) -> AudioStream:
	if _cache.has(path):
		return _cache[path]
	var s: AudioStream = null
	if ResourceLoader.exists(path):
		s = load(path)
	_cache[path] = s
	return s


## Plays one effect, fire and forget. Missing files are skipped quietly.
static func play(parent: Node, sfx_name: String, db := 0.0, pitch_jitter := 0.06) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var s := _stream("%s/%s.wav" % [SFX_DIR, sfx_name])
	if s == null:
		return
	var p := AudioStreamPlayer.new()
	p.stream = s
	p.volume_db = db
	p.pitch_scale = 1.0 + randf_range(-pitch_jitter, pitch_jitter)
	p.process_mode = Node.PROCESS_MODE_ALWAYS
	parent.add_child(p)
	p.finished.connect(p.queue_free)
	p.play()


## The battle music player (looping), or null when there's no track.
static func music(parent: Node, seed_value: int) -> AudioStreamPlayer:
	var tracks: Array = []
	var d := DirAccess.open(MUSIC_DIR)
	if d != null:
		for f in d.get_files():
			f = f.trim_suffix(".import").trim_suffix(".remap")
			if f.begins_with("battle_") and f.ends_with(".wav") and not tracks.has(f):
				tracks.append(f)
	if tracks.is_empty():
		return null
	tracks.sort()
	var s := _stream("%s/%s" % [MUSIC_DIR, tracks[absi(seed_value) % tracks.size()]])
	if s == null:
		return null
	if s is AudioStreamWAV:
		var w := (s as AudioStreamWAV).duplicate() as AudioStreamWAV
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = int(w.get_length() * w.mix_rate)
		s = w
	var p := AudioStreamPlayer.new()
	p.stream = s
	p.volume_db = MUSIC_DB
	p.process_mode = Node.PROCESS_MODE_ALWAYS
	parent.add_child(p)
	return p

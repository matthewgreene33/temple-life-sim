extends SceneTree
## Mixes the peaceful background tracks into assets/generated/music/calm_*.wav with the game's
## own composer (MusicGen) and soundfont instruments, plus a hall reverb. They play between
## stressful moments (scripts/music/background_music.gd).
##   godot --headless --path . -s res://tools/render_calm_music.gd

const Gen = preload("res://scripts/music/music_gen.gd")
const Render = preload("res://scripts/music/offline_render.gd")

## Each track: a composer seed and mood, how long, which instruments take which parts
## (0 melody, 1 heterophony, 2 bass, 3 drone, 4 percussion), and how wet the hall is.
const TRACKS := [
	{"seed": 108, "title": "Wind in the Bamboo", "mood": "calm", "key": 7, "beats": 136.0, "wet": 0.32, "players": [
		{"inst": "dizi", "parts": [0], "skill": 0.92},
		{"inst": "erhu", "parts": [1], "skill": 0.85},
		{"inst": "yangqin", "parts": [1], "skill": 0.8},
		{"inst": "ruan", "parts": [2], "skill": 0.85},
		{"inst": "sheng", "parts": [3], "skill": 0.9}]},
	{"seed": 3301, "title": "Mist on the Peaks", "mood": "solemn", "key": 2, "beats": 104.0, "wet": 0.42, "players": [
		{"inst": "xiao", "parts": [0], "skill": 0.95},
		{"inst": "guzheng", "parts": [1], "skill": 0.9},
		{"inst": "ruan", "parts": [2], "skill": 0.8}]},
	{"seed": 520, "title": "Flowing Water", "mood": "calm", "key": 0, "beats": 128.0, "wet": 0.36, "players": [
		{"inst": "guzheng", "parts": [0], "skill": 0.95},
		{"inst": "pipa", "parts": [1], "skill": 0.8},
		{"inst": "sheng", "parts": [3], "skill": 0.85}]},
	{"seed": 7777, "title": "Evening Bells at the Temple Gate", "mood": "solemn", "key": 5, "beats": 104.0, "wet": 0.48, "players": [
		{"inst": "bianzhong", "parts": [0], "skill": 0.9},
		{"inst": "xiao", "parts": [1], "skill": 0.9},
		{"inst": "sheng", "parts": [3], "skill": 0.8},
		{"inst": "muyu", "parts": [4], "skill": 0.9}]},
	{"seed": 64, "title": "Plum Blossom by the Old Well", "mood": "calm", "key": 9, "beats": 136.0, "wet": 0.34, "players": [
		{"inst": "erhu", "parts": [0], "skill": 0.95},
		{"inst": "yangqin", "parts": [1], "skill": 0.85},
		{"inst": "guzheng", "parts": [2], "skill": 0.85},
		{"inst": "dizi", "parts": [1], "skill": 0.7}]},
]

const TAIL := 6.0   # seconds of reverb ring-out after the last note


func _init() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://assets/generated/music"))
	var only := -1
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--track="):
			only = int(a.trim_prefix("--track=")) - 1
	for i in TRACKS.size():
		if only >= 0 and i != only:
			continue
		var tr: Dictionary = TRACKS[i]
		var s = Gen.compose(int(tr["seed"]), {"title": tr["title"], "mood": tr["mood"], "key": tr["key"], "beats_min": tr["beats"]})
		_soften_percussion(s)
		var secs := float(s.length) + TAIL
		var pcm := Render.render(s, tr["players"], secs)
		pcm.resize(int(secs * Render.RATE))
		pcm = hall(pcm, float(tr["wet"]))
		_fade(pcm, 0.4, 3.0)
		_normalise(pcm, 0.7)
		var path := "res://assets/generated/music/calm_%d.wav" % (i + 1)
		Render.save_wav(pcm, ProjectSettings.globalize_path(path))
		print("%s  %s  %d bpm  %.1fs" % [path, s.title, int(s.bpm), float(pcm.size()) / Render.RATE])
	quit()


## No big drum or gong strokes in a quiet piece: only the light time-keeping taps, softly.
static func _soften_percussion(s) -> void:
	for p in s.parts:
		if not p.get("perc", false) and p.get("name", "") != "percussion":
			continue
		var kept: Array = []
		for n in p["notes"]:
			if int(n["note"]) >= 60:
				n["vel"] = int(n["vel"] * 0.6)
				kept.append(n)
		p["notes"] = kept


## A plain Schroeder hall: four combs in parallel, two all-passes in series, mixed under the dry.
static func hall(dry: PackedFloat32Array, wet: float) -> PackedFloat32Array:
	var n := dry.size()
	var rev := PackedFloat32Array()
	rev.resize(n)
	var combs := [1557, 1617, 1491, 1422]
	var fb := 0.84
	var damp := 0.3
	for c in combs:
		var buf := PackedFloat32Array()
		buf.resize(c)
		var idx := 0
		var lp := 0.0
		for i in n:
			var y := buf[idx]
			lp = y * (1.0 - damp) + lp * damp
			buf[idx] = dry[i] + lp * fb
			rev[i] += y
			idx += 1
			if idx >= c:
				idx = 0
	for a in [556, 225]:
		var buf := PackedFloat32Array()
		buf.resize(a)
		var idx := 0
		for i in n:
			var b := buf[idx]
			var x := rev[i]
			buf[idx] = x + b * 0.5
			rev[i] = b - x * 0.5
			idx += 1
			if idx >= a:
				idx = 0
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		out[i] = dry[i] * (1.0 - wet * 0.5) + rev[i] * wet * 0.25
	return out


static func _fade(pcm: PackedFloat32Array, fade_in: float, fade_out: float) -> void:
	var n := pcm.size()
	var a := int(fade_in * Render.RATE)
	var b := int(fade_out * Render.RATE)
	for i in mini(a, n):
		pcm[i] *= float(i) / a
	for i in mini(b, n):
		pcm[n - 1 - i] *= float(i) / b


static func _normalise(pcm: PackedFloat32Array, peak: float) -> void:
	var m := 0.0
	for v in pcm:
		m = maxf(m, absf(v))
	if m <= 0.0:
		return
	var g := peak / m
	for i in pcm.size():
		pcm[i] *= g

extends Node2D
## One piece being played: a Score and the people playing it, each on their own instrument and
## part, heard from where they stand (AudioStreamPlayer2D, so it fades with distance).
##
## This is the audio side only. Who is playing, for how long and what the listeners think of it
## lives in music_system.gd, on the sim clock. Here everything runs in real time.

signal finished

const Instruments = preload("res://scripts/music/instruments.gd")
const SoundFont = preload("res://scripts/music/sound_font.gd")

const MAX_VOICES := 12
const TILE_PX := 32.0

var score
var t := 0.0                 # seconds into the piece
var members := {}            # key -> {inst, anchor: Callable, notes, cursor, node: Node2D, voices: [], active: []}
var volume_db := 0.0
var _done := false


func setup(p_score) -> void:
	score = p_score


func playing_keys() -> Array:
	return members.keys()


## Someone starts playing (from wherever the piece has got to).
## anchor: returns their position in world pixels, called every frame.
func add_member(key: String, inst: String, anchor: Callable, part_notes: Array, skill: float, seed_value: int) -> void:
	remove_member(key)
	var node := Node2D.new()
	add_child(node)
	var voices: Array = []
	var loud := float(Instruments.info(inst).get("loud", 8))
	for _i in MAX_VOICES:
		var p := AudioStreamPlayer2D.new()
		p.max_distance = loud * TILE_PX * 1.6
		p.attenuation = 1.4
		p.bus = &"Master"
		node.add_child(p)
		voices.append(p)
	var notes := prepare(inst, part_notes, skill, seed_value)
	var cursor := 0
	while cursor < notes.size() and float(notes[cursor]["t"]) < t - 0.02:
		cursor += 1
	members[key] = {"inst": inst, "anchor": anchor, "notes": notes, "cursor": cursor, "node": node,
		"voices": voices, "active": [], "next_voice": 0}
	_place(members[key])


func remove_member(key: String) -> void:
	if not members.has(key):
		return
	var m: Dictionary = members[key]
	members.erase(key)
	m["node"].queue_free()


func stop() -> void:
	for k in members.keys():
		remove_member(k)
	_done = true


func is_done() -> bool:
	return _done


## The notes one person actually plays: folded into their instrument's range, ornamented in its
## style, and roughened by how well they play (skill 0..1: wrong notes, uneven timing).
static func prepare(inst: String, raw: Array, skill: float, seed_value: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var info := Instruments.info(inst)
	var perc: bool = bool(info.get("perc", false))
	var orn: String = str(info.get("ornament", ""))
	var wrong := clampf((1.0 - skill) * 0.12, 0.0, 0.12)
	var jitter := clampf((1.0 - skill) * 0.05, 0.0, 0.05)
	var out: Array = []
	var last_t := -10.0
	for n in raw:
		var tt: float = float(n["t"]) + rng.randf_range(-jitter, jitter)
		var dur: float = float(n["dur"])
		var vel: int = clampi(int(n["vel"]) + rng.randi_range(-8, 8) * int(skill < 0.6), 20, 127)
		var note: int = int(n["note"])
		if perc:
			note = _perc_note(inst, note)
			if note < 0 or tt - last_t < 0.12:
				continue   # a drum can't follow every note of a melody
			last_t = tt
			out.append({"t": maxf(0.0, tt), "dur": dur, "note": note, "vel": vel})
			continue
		note = Instruments.fold(inst, note)
		if rng.randf() < wrong:
			note = Instruments.fold(inst, note + [-2, -1, 1, 2][rng.randi_range(0, 3)])
		var e := {"t": maxf(0.0, tt), "dur": dur, "note": note, "vel": vel}
		match orn:
			"grace":
				if n.get("grace", false):
					out.append({"t": maxf(0.0, tt - 0.07), "dur": 0.06, "note": Instruments.fold(inst, note + 2), "vel": vel - 10})
			"slide":
				if n.get("bend", 0.0) != 0.0 or (n.get("grace", false) and dur > 0.4):
					e["bend"] = float(n.get("bend", 2.0))
			"tremolo":
				if dur >= 0.7:
					var k := 0.0
					while k < dur - 0.05:
						out.append({"t": maxf(0.0, tt + k), "dur": 0.09, "note": note, "vel": vel - (0 if k == 0.0 else 18)})
						k += 0.085
					continue
			"glissando":
				if n.get("grace", false):
					for j in 3:
						out.append({"t": maxf(0.0, tt - 0.12 + j * 0.04), "dur": 0.2, "note": Instruments.fold(inst, note - 7 + j * 2), "vel": vel - 25})
		out.append(e)
		for c in info.get("chord", []):
			out.append({"t": e["t"], "dur": dur, "note": Instruments.fold(inst, note + int(c)), "vel": vel - 12})
	out.sort_custom(func(a, b): return float(a["t"]) < float(b["t"]))
	return out


## General MIDI drum notes onto a Chinese drum, block or gong (-1: this instrument sits it out).
static func _perc_note(inst: String, note: int) -> int:
	var low := note in [35, 36, 41, 43, 45, 47, 48, 50] or note < 35
	var crash := note in [49, 51, 52, 55, 57, 59]
	if inst == "luo":
		if crash:
			return 40 if note in [49, 57] else 72
		return 40 if note < 40 and low else -1
	if note in [42, 44, 46] and inst == "tanggu":
		return -1
	return 40 if low else 72


func _place(m: Dictionary) -> void:
	var a: Callable = m["anchor"]
	if a.is_valid():
		var p = a.call()
		if p is Vector2:
			m["node"].position = p


func _process(delta: float) -> void:
	if _done or score == null:
		return
	t += delta
	var any_sounding := false
	for key in members.keys():
		var m: Dictionary = members[key]
		_place(m)
		var notes: Array = m["notes"]
		while int(m["cursor"]) < notes.size() and float(notes[m["cursor"]]["t"]) <= t:
			_trigger(m, notes[m["cursor"]])
			m["cursor"] = int(m["cursor"]) + 1
		_update_voices(m, delta)
		if int(m["cursor"]) < notes.size() or not m["active"].is_empty():
			any_sounding = true
	if t > float(score.length) + 0.25 and not any_sounding:
		_done = true
		finished.emit()


func _trigger(m: Dictionary, n: Dictionary) -> void:
	var font = Instruments.font(m["inst"])
	var z: Dictionary = font.pick(int(n["note"]), int(n["vel"]))
	if z.is_empty():
		return
	var voices: Array = m["voices"]
	var vi: int = int(m["next_voice"]) % voices.size()
	m["next_voice"] = vi + 1
	var p: AudioStreamPlayer2D = voices[vi]
	m["active"] = m["active"].filter(func(a): return a["p"] != p)
	var amp := pow(float(n["vel"]) / 127.0, 1.4)
	var base_db: float = linear_to_db(maxf(amp, 0.001)) + float(z["gain_db"]) + volume_db - 4.0
	p.stream = z["stream"]
	var bend: float = float(n.get("bend", 0.0))
	var pitch: float = z["pitch"]
	p.pitch_scale = pitch * pow(2.0, -bend / 12.0)
	p.volume_db = base_db
	p.play()
	m["active"].append({"p": p, "age": 0.0, "dur": float(n["dur"]), "pitch": pitch, "bend": bend,
		"db": base_db, "release": float(z["release"]), "loop": bool(z["loop"]), "off": -1.0, "z": z, "off_db": 0.0,
		"vib": float(Instruments.info(m["inst"]).get("vibrato", 0.0))})


func _update_voices(m: Dictionary, delta: float) -> void:
	var keep: Array = []
	for a in m["active"]:
		var p: AudioStreamPlayer2D = a["p"]
		a["age"] = float(a["age"]) + delta
		var age: float = a["age"]
		# Slides up into the note, then vibrato on held notes.
		var pitch: float = a["pitch"]
		if float(a["bend"]) != 0.0 and age < 0.14:
			pitch *= pow(2.0, -float(a["bend"]) * (1.0 - age / 0.14) / 12.0)
		elif float(a["vib"]) > 0.0 and age > 0.25:
			pitch *= 1.0 + float(a["vib"]) * sin(age * TAU * 5.5) * minf(1.0, (age - 0.25) * 3.0)
		p.pitch_scale = pitch
		# Note off: looped voices (winds, bow) fade at once; strings, bells and drums ring on a little.
		if float(a["off"]) < 0.0 and age >= float(a["dur"]):
			a["off"] = age
			a["off_db"] = SoundFont.env_db(a["z"], age)
		if float(a["off"]) >= 0.0:
			var rel: float = maxf(0.03, float(a["release"]))
			var k := (age - float(a["off"])) / rel
			if k >= 1.0 or not p.playing:
				p.stop()
				continue
			p.volume_db = float(a["db"]) + float(a["off_db"]) + linear_to_db(maxf(0.001, 1.0 - k))
		elif not p.playing:
			continue
		else:
			var e := SoundFont.env_db(a["z"], age)
			if e <= -90.0:
				p.stop()
				continue
			p.volume_db = float(a["db"]) + e
		keep.append(a)
	m["active"] = keep

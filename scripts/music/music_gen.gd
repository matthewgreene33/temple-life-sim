extends RefCounted
## Procedural Chinese music, for NPCs (they have no MIDI files).
##
## How a tune is made:
##   - a pentatonic mode: the five tones gong, shang, jue, zhi, yu (do re mi sol la), with the tune
##     resting on one of them (yu feels sad, zhi bright, gong plain and solemn);
##   - four phrases in the old qi-cheng-zhuan-he shape (起承转合): state an idea, answer it,
##     turn away (higher, busier), come home to the resting tone;
##   - mostly stepwise melody with the odd leap, long notes at phrase ends;
##   - ornaments marked on notes: grace notes (flutes, suona), slides (erhu, guqin), tremolo (pipa);
##   - an ensemble arrangement in heterophony, the way sizhu bands play: everyone plays the same
##     tune their own way, plus a bass, a sheng drone and percussion that only sound if someone
##     is there to play them.

const Score = preload("res://scripts/music/score.gd")

const SCALE := [0, 2, 4, 7, 9]
const MODES := {"gong": 0, "shang": 1, "jue": 2, "zhi": 3, "yu": 4}
const MOODS := {
	"calm": {"modes": ["gong", "zhi", "shang", "yu"], "bpm": [64, 80], "busy": 0.35},
	"sad": {"modes": ["yu", "shang"], "bpm": [54, 66], "busy": 0.2},
	"lively": {"modes": ["zhi", "gong"], "bpm": [100, 124], "busy": 0.6},
	"festive": {"modes": ["zhi", "gong"], "bpm": [120, 140], "busy": 0.75},
	"solemn": {"modes": ["gong", "shang"], "bpm": [48, 60], "busy": 0.15},
	"eerie": {"modes": ["jue", "yu"], "bpm": [50, 62], "busy": 0.25},
	"battle": {"modes": ["yu", "shang", "jue"], "bpm": [136, 150], "busy": 0.9},
}

const SLOW_CELLS := [[2.0], [1.5, 0.5], [1.0, 1.0], [3.0, 1.0], [1.0, 0.5, 0.5], [0.5, 0.5, 1.0], [2.0, 1.0, 1.0]]
const FAST_CELLS := [[0.5, 0.5, 1.0], [1.0, 1.0], [0.5, 0.5, 0.5, 0.5], [1.5, 0.5], [0.25, 0.25, 0.5, 1.0], [0.75, 0.25, 1.0], [1.0, 0.5, 0.5]]

const IMAGES := ["Plum Blossom", "the Autumn Moon", "Wild Geese", "Flowing Water", "Cold Mountain", "the Fisherman",
	"the Spring River", "the Lone Crane", "Falling Snow", "Wind in the Bamboo", "the Jade Hare", "Evening Bells",
	"the Old Ferry", "Peach Blossom", "the Drunken Monk", "the White Snake", "Mist on the Peaks", "the Herd Boy",
	"Rain on Banana Leaves", "the Weaver Girl", "Lanterns", "the Morning Drum"]
const PLACES := ["the Pass", "the Lake", "the Temple Gate", "the Western Hills", "the Willow Bank", "the Sandbar",
	"the Bamboo Grove", "the Long River", "Sword Peak", "the Ninth Bend", "the Moon Gate", "the Old Well"]
const FORMS := {
	"any": ["{i} over {p}", "{i} at {p}", "Song of {i}", "{i}, in Three Variations", "{i} Returns", "Thinking of {i}"],
	"sad": ["Lament for {i}", "{i} Weeps at {p}", "Farewell at {p}", "Thinking of {i}"],
	"lively": ["Dance of {i}", "{i} Chases {i2}", "Happy Day at {p}", "{i} at the Fair"],
	"festive": ["Golden Snake Dances", "Happy Day at {p}", "Dance of {i}", "Beating the Drums for {i}"],
	"solemn": ["Hymn to {i}", "{i} before the Altar", "Evening Bells at {p}"],
	"eerie": ["The Ghost at {p}", "{i} in the Dark", "A Fox at {p}"],
}


## A new tune. opts: mood (see MOODS), key (0..11 for the gong tone), beats_min (stretch to at
## least this many beats by repeating with variations), title.
static func compose(seed_value: int, opts: Dictionary = {}):
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var mood: String = str(opts.get("mood", "calm"))
	if not MOODS.has(mood):
		mood = "calm"
	var m: Dictionary = MOODS[mood]
	var mode_name: String = m["modes"][rng.randi_range(0, m["modes"].size() - 1)]
	var mode_deg: int = MODES[mode_name]
	var gong_pc: int = int(opts.get("key", [0, 2, 5, 7, 9][rng.randi_range(0, 4)]))
	var bpm := float(rng.randi_range(int(m["bpm"][0]), int(m["bpm"][1])))
	var busy: float = m["busy"]
	# The scale laid out over four octaves, as MIDI notes.
	var ladder: Array = []
	for octave in range(3, 8):
		for d in SCALE:
			ladder.append(octave * 12 + gong_pc + d)
	# The resting tone nearest G4.
	var tonic := -1
	for i in ladder.size():
		if i % 5 == mode_deg and (tonic < 0 or absi(ladder[i] - 67) < absi(ladder[tonic] - 67)):
			tonic = i
	var phrase_a := _phrase(rng, tonic, tonic + [2, -1, 3][rng.randi_range(0, 2)], busy, tonic)
	var phrase_a2 := _vary(rng, phrase_a, tonic + [1, -2, 2][rng.randi_range(0, 2)], busy, tonic)
	var phrase_b := _phrase(rng, tonic + 3, tonic + [4, 2][rng.randi_range(0, 1)], minf(1.0, busy + 0.25), tonic + 3)
	var phrase_home := _vary(rng, phrase_a, tonic, busy, tonic)
	var form: Array = [phrase_a, phrase_a2, phrase_b, phrase_home]
	var beats_min: float = float(opts.get("beats_min", 0.0))
	while 32.0 * (form.size() / 4.0) < beats_min:
		# Another verse: the turn is new each time, the return comes home again.
		form.append_array([_vary(rng, phrase_a, tonic + 2, busy, tonic), phrase_a2,
			_phrase(rng, tonic + rng.randi_range(2, 4), tonic + 2, minf(1.0, busy + 0.3), tonic + 3), phrase_home])
	# Melody in beats.
	var mel: Array = []
	var at := 0.0
	for ph in form:
		for n in ph:
			var nn: Dictionary = n.duplicate()
			nn["b"] = at + float(n["b"])
			mel.append(nn)
		at += 8.0
	var total_beats := at
	var beat := 60.0 / bpm
	var s = Score.new()
	s.bpm = bpm
	s.title = str(opts.get("title", "")) if str(opts.get("title", "")) != "" else title(rng, mood)
	var p_mel: Dictionary = s.add_part("melody", false, true, 0, "melody")
	var p_het: Dictionary = s.add_part("heterophony", false, false, 0, "counter")
	var p_bass: Dictionary = s.add_part("bass", false, false, 0, "bass")
	var p_drone: Dictionary = s.add_part("drone", false, false, 0, "drone")
	var p_perc: Dictionary = s.add_part("percussion", true, false, 0, "perc")
	for n in mel:
		var note: int = ladder[clampi(int(n["i"]), 0, ladder.size() - 1)]
		var e := {"t": float(n["b"]) * beat, "dur": float(n["d"]) * beat * 0.95, "note": note,
			"vel": int(n.get("v", 92))}
		if n.get("grace", false):
			e["grace"] = true
		if n.get("bend", 0.0) != 0.0:
			e["bend"] = n["bend"]
		p_mel["notes"].append(e)
		# Heterophony: long notes broken into repeated or neighbour notes an octave down.
		var low: int = note - 12
		if float(n["d"]) >= 1.0 and rng.randf() < 0.7:
			var k := int(float(n["d"]) / 0.5)
			for j in k:
				var nb: int = low
				if j % 2 == 1 and rng.randf() < 0.4:
					nb = ladder[clampi(int(n["i"]) + (1 if rng.randf() < 0.5 else -1), 0, ladder.size() - 1)] - 12
				p_het["notes"].append({"t": (float(n["b"]) + j * 0.5) * beat, "dur": 0.48 * beat, "note": nb, "vel": 78})
		else:
			p_het["notes"].append({"t": float(n["b"]) * beat, "dur": float(n["d"]) * beat * 0.9, "note": low, "vel": 80})
	# Bass and drone, bar by bar.
	var root_note: int = ladder[tonic] - 24
	var fifth_note: int = root_note + 7
	for bar in int(total_beats / 4.0):
		var t := bar * 4.0 * beat
		var last := bar == int(total_beats / 4.0) - 1
		p_bass["notes"].append({"t": t, "dur": (4.0 if last else 2.0) * beat * 0.9, "note": root_note, "vel": 84})
		if not last:
			p_bass["notes"].append({"t": t + 2.0 * beat, "dur": 1.8 * beat, "note": fifth_note if bar % 2 == 0 else root_note + 12, "vel": 76})
		if bar % 2 == 0:
			p_drone["notes"].append({"t": t, "dur": 7.6 * beat, "note": root_note + 24, "vel": 60})
			p_drone["notes"].append({"t": t, "dur": 7.6 * beat, "note": fifth_note + 24, "vel": 54})
		if mood == "battle":
			# a driving gallop on the big drum, the opera drum rattling on top, a gong every four bars
			for b3 in [0.0, 0.75, 1.5, 2.0, 2.75, 3.5]:
				p_perc["notes"].append({"t": t + b3 * beat, "dur": 0.15, "note": 40, "vel": 112 if b3 == 0.0 or b3 == 2.0 else 92})
			for b3 in range(8):
				p_perc["notes"].append({"t": t + b3 * 0.5 * beat, "dur": 0.08, "note": 72, "vel": 80 if b3 % 2 == 0 else 58})
			if bar % 4 == 0:
				p_perc["notes"].append({"t": t, "dur": 1.5, "note": 36, "vel": 118})
			continue
		# Percussion: a low stroke on the downbeat, light strokes on the beats (off-beats when lively).
		p_perc["notes"].append({"t": t, "dur": 0.2, "note": 40, "vel": 100})
		for b2 in range(1, 4):
			p_perc["notes"].append({"t": t + b2 * beat, "dur": 0.1, "note": 70, "vel": 70})
			if busy > 0.5:
				p_perc["notes"].append({"t": t + (b2 + 0.5) * beat, "dur": 0.1, "note": 72, "vel": 55})
		if bar % 2 == 1 and (mood == "festive" or mood == "solemn" or last):
			p_perc["notes"].append({"t": t + 3.0 * beat, "dur": 1.0, "note": 36, "vel": 110})
	s.finish()
	return s


## One phrase: 8 beats of {b, d, i (ladder index), grace, bend}. Starts near `start`, lands on `goal`.
static func _phrase(rng: RandomNumberGenerator, start: int, goal: int, busy: float, centre: int) -> Array:
	var out: Array = []
	var rhythm: Array = []
	var filled := 0.0
	while filled < 6.0:
		var cells: Array = FAST_CELLS if rng.randf() < busy else SLOW_CELLS
		var cell: Array = cells[rng.randi_range(0, cells.size() - 1)]
		var sum := 0.0
		for d in cell:
			sum += float(d)
		if filled + sum > 6.0:
			cell = [6.0 - filled]
			sum = 6.0 - filled
		rhythm.append_array(cell)
		filled += sum
	rhythm.append(2.0)   # the phrase rests on a long note
	var i := start
	var b := 0.0
	for k in rhythm.size():
		var d: float = rhythm[k]
		var left := rhythm.size() - 1 - k
		if k > 0:
			if left == 0:
				i = goal
			else:
				var r := rng.randf()
				var step := 1 if r < 0.55 else (0 if r < 0.62 else (2 if r < 0.9 else 3))
				var toward := signi(goal - i)
				if toward == 0:
					toward = 1 if rng.randf() < 0.5 else -1
				var dir := toward if rng.randf() < 0.45 + 0.4 / float(left + 1) else -toward
				i = clampi(i + dir * step, centre - 4, centre + 7)
		var n := {"b": b, "d": d, "i": i, "v": 96 if fmod(b, 4.0) == 0.0 else 84}
		if d >= 1.0 and rng.randf() < 0.3:
			n["grace"] = true
		elif d >= 1.0 and rng.randf() < 0.25:
			n["bend"] = 2.0 if rng.randf() < 0.6 else 1.0
		out.append(n)
		b += d
	return out


## The same phrase with its second half made anew, landing on `goal`.
static func _vary(rng: RandomNumberGenerator, phrase: Array, goal: int, busy: float, centre: int) -> Array:
	var keep: Array = phrase.filter(func(n): return float(n["b"]) < 4.0)
	var tail := _phrase(rng, int(keep[-1]["i"]) if not keep.is_empty() else centre, goal, busy, centre)
	var out: Array = keep.duplicate(true)
	var used := 0.0
	for n in keep:
		used = maxf(used, float(n["b"]) + float(n["d"]))
	# Squeeze the new tail into the beats that are left.
	var scale := (8.0 - used) / 8.0
	for n in tail:
		var nn: Dictionary = n.duplicate()
		nn["b"] = used + float(n["b"]) * scale
		nn["d"] = float(n["d"]) * scale
		out.append(nn)
	return out


static func title(rng: RandomNumberGenerator, mood: String) -> String:
	var forms: Array = FORMS["any"] + FORMS.get(mood, [])
	var f: String = forms[rng.randi_range(0, forms.size() - 1)]
	var i1: String = IMAGES[rng.randi_range(0, IMAGES.size() - 1)]
	var i2: String = IMAGES[rng.randi_range(0, IMAGES.size() - 1)]
	var t := f.replace("{i2}", i2).replace("{i}", i1).replace("{p}", PLACES[rng.randi_range(0, PLACES.size() - 1)])
	return t.substr(0, 1).to_upper() + t.substr(1)

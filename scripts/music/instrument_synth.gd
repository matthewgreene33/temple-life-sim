extends RefCounted
## Built-in sound fonts: every instrument's voice is drawn in code, sample by sample, the first
## time it is needed, then kept. No audio files ship with the game.
##
## Voices:
##   pluck    Karplus-Strong strings (guqin, guzheng, pipa, ruan; yangqin with doubled strings)
##   wind     looped breath tones built from harmonics (dizi, xiao, sheng, suona, erhu's bow)
##   bell     inharmonic bronze partials (bianzhong)
##   drum, block, gong   one-shot percussion
##
## Pitched voices are baked once per octave and pitched up or down to the note, the way a
## SoundFont does it.

const SoundFont = preload("res://scripts/music/sound_font.gd")
const RATE := 22050

static var _fonts := {}


## The built-in font for a voice spec (instruments.gd VOICES), cached by id.
static func font_for(id: String, spec: Dictionary):
	if _fonts.has(id):
		return _fonts[id]
	var f = SoundFont.new()
	f.name = id
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(id)
	match str(spec.get("kind", "pluck")):
		"pluck":
			for root in _roots(spec):
				var r := _pluck(root, spec, rng)
				f.add_zone(root - 6, root + 5, r[0], r[1], {"release": float(spec.get("release", 0.6)), "gain_db": float(spec.get("gain_db", 0.0))})
		"wind":
			for root in _roots(spec):
				var r2 := _wind(root, spec, rng)
				f.add_zone(root - 6, root + 5, r2[0], r2[1], {"release": float(spec.get("release", 0.15)), "gain_db": float(spec.get("gain_db", 0.0))})
		"bell":
			for root in _roots(spec):
				f.add_zone(root - 6, root + 5, _bell(root, spec), float(root), {"release": 1.5, "gain_db": float(spec.get("gain_db", 0.0))})
		"drum":
			f.add_zone(0, 52, _drum(float(spec.get("low_hz", 70.0)), 0.9, 0.25, rng), 40.0, {"fixed": true, "release": 2.0, "gain_db": float(spec.get("gain_db", 0.0))})
			f.add_zone(53, 127, _drum(float(spec.get("high_hz", 180.0)), 0.25, 0.7, rng), 60.0, {"fixed": true, "release": 2.0, "gain_db": float(spec.get("gain_db", 0.0)) - 3.0})
		"block":
			f.add_zone(0, 64, _block(float(spec.get("low_hz", 520.0))), 60.0, {"fixed": true, "release": 2.0, "gain_db": float(spec.get("gain_db", 0.0))})
			f.add_zone(65, 127, _block(float(spec.get("low_hz", 520.0)) * 1.5), 72.0, {"fixed": true, "release": 2.0, "gain_db": float(spec.get("gain_db", 0.0))})
		"gong":
			f.add_zone(0, 60, _gong(float(spec.get("low_hz", 110.0)), 3.5, -0.08, rng), 48.0, {"fixed": true, "release": 3.0, "gain_db": float(spec.get("gain_db", 0.0))})
			f.add_zone(61, 127, _gong(float(spec.get("high_hz", 330.0)), 1.2, 0.18, rng), 72.0, {"fixed": true, "release": 3.0, "gain_db": float(spec.get("gain_db", 0.0)) - 2.0})
	_fonts[id] = f
	return f


static func _roots(spec: Dictionary) -> Array:
	var out: Array = []
	var lo: int = int(spec.get("lo", 48))
	var hi: int = int(spec.get("hi", 84))
	var n := lo + 6
	while n - 6 <= hi:
		out.append(n)
		n += 12
	return out


static func _hz(note: float) -> float:
	return 440.0 * pow(2.0, (note - 69.0) / 12.0)


static func _note_of(hz: float) -> float:
	return 69.0 + 12.0 * log(hz / 440.0) / log(2.0)


# ---------------------------------------------------------------- plucked and hammered strings

## Returns [stream, true root note].
static func _pluck(root: int, spec: Dictionary, rng: RandomNumberGenerator) -> Array:
	var hz := _hz(root)
	var period := maxi(4, int(round(RATE / hz)))
	var secs: float = float(spec.get("decay", 2.0))
	var bright: float = float(spec.get("bright", 0.5))    # 0 dark .. 1 bright
	var double: bool = spec.get("double", false)
	var n := int(RATE * minf(secs, 3.2))
	var out := PackedFloat32Array()
	out.resize(n)
	var strings := 2 if double else 1
	# The loop filter averages each sample with the one after it, weighted k: the string sounds
	# with a period of (period - k) samples.
	var k := 0.5 - 0.35 * bright
	for s in strings:
		var p := period   # a doubled string (yangqin) is struck again with its own noise: chorus, not detune
		var buf := PackedFloat32Array()
		buf.resize(p)
		var lp := 0.0
		var mean := 0.0
		# The string's shape when let go: a triangle peaking where it was plucked (nearer the end
		# sounds brighter), roughened with a little noise. The triangle keeps the fundamental strong.
		var at_frac := 0.5 - 0.3 * bright + rng.randf_range(-0.03, 0.03)
		for i in p:
			var x := float(i) / p
			var tri := x / at_frac if x < at_frac else (1.0 - x) / (1.0 - at_frac)
			var w := rng.randf_range(-1.0, 1.0)
			lp += (w - lp) * (0.25 + 0.7 * bright)
			buf[i] = tri * 0.8 + lp * (0.15 + 0.3 * bright)
			mean += buf[i]
		mean /= p
		for i in p:
			buf[i] -= mean   # no DC: it would never decay and would click
		# Per-period loss chosen so the note falls 60 dB over `secs`.
		var g := pow(0.001, 1.0 / (secs * hz))
		var idx := 0
		for i in n:
			var a := buf[idx]
			var nx := buf[(idx + 1) % p]
			buf[idx] = g * ((1.0 - k) * a + k * nx)
			out[i] += a / strings
			idx = (idx + 1) % p
	# A short fade at the end, and a plectrum click at the start for bright strings.
	var fade := mini(n, int(RATE * 0.05))
	for i in fade:
		out[n - 1 - i] *= float(i) / fade
	_normalise(out, 0.85)
	return [SoundFont.wav_from(out, RATE), _note_of(RATE / (float(period) - k))]


# ---------------------------------------------------------------- winds, reeds and the bow

## A looped tone: [stream, true root]. The loop is a whole number of waveform periods and of the
## breath-noise table, so it repeats without a click.
static func _wind(root: int, spec: Dictionary, rng: RandomNumberGenerator) -> Array:
	var period := maxi(4, int(round(RATE / _hz(root))))
	var true_hz := float(RATE) / period
	var reps := maxi(1, int(0.35 * RATE / period))
	var loop_len := period * reps
	var n := loop_len * 2
	var harm: Array = spec.get("harmonics", [1.0, 0.3, 0.1])
	var formant: float = float(spec.get("formant", 0.0))
	var saw: float = float(spec.get("saw", 0.0))        # adds 1/n harmonics up to Nyquist (bow, reed)
	# One cycle of the waveform.
	var cycle := PackedFloat32Array()
	cycle.resize(period)
	var nmax := int((RATE * 0.45) / true_hz)
	for h in range(1, nmax + 1):
		var amp := 0.0
		if h <= harm.size():
			amp += float(harm[h - 1])
		if saw > 0.0:
			amp += saw / pow(h, float(spec.get("saw_slope", 1.0)))
		if formant > 0.0:
			var fh := h * true_hz
			amp *= 1.0 + 1.5 * exp(-pow((fh - formant) / (formant * 0.5), 2.0))
		if amp <= 0.0001:
			continue
		var ph := rng.randf() * TAU
		for i in period:
			cycle[i] += amp * sin(TAU * h * i / period + ph)
	# Breath: smoothed noise, the same table every loop.
	var noise_amt: float = float(spec.get("breath", 0.05))
	var noise := PackedFloat32Array()
	noise.resize(loop_len)
	var lp := 0.0
	for i in loop_len:
		lp += (rng.randf_range(-1.0, 1.0) - lp) * 0.3
		noise[i] = lp
	_normalise(cycle, 1.0)
	var attack := float(spec.get("attack", 0.06))
	var chiff: float = float(spec.get("chiff", 0.3))
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := float(i) / RATE
		var env := 1.0 if t >= attack else t / attack
		var ch := 0.0
		if t < 0.12:
			ch = chiff * (1.0 - t / 0.12)
		out[i] = cycle[i % period] * env + noise[i % loop_len] * (noise_amt + ch)
	_normalise(out, 0.7)
	return [SoundFont.wav_from(out, RATE, loop_len, n), _note_of(true_hz)]


# ---------------------------------------------------------------- bronze, skin and wood

static func _bell(root: int, spec: Dictionary) -> AudioStreamWAV:
	var hz := _hz(root)
	var secs: float = float(spec.get("decay", 2.4))
	var n := int(RATE * secs)
	var out := PackedFloat32Array()
	out.resize(n)
	# Partials of a two-tone bronze bell: the strike tone, a minor third, and bright inharmonics.
	var partials := [[1.0, 1.0, 1.0], [1.19, 0.55, 0.8], [2.0, 0.35, 0.5], [2.76, 0.25, 0.3], [4.07, 0.18, 0.18], [5.43, 0.1, 0.1]]
	for pt in partials:
		var f: float = hz * float(pt[0])
		if f > RATE * 0.45:
			continue
		var amp: float = pt[1]
		var dec: float = secs * float(pt[2])
		# A rotating phasor: cheaper than sin() per sample.
		var c := cos(TAU * f / RATE)
		var s := sin(TAU * f / RATE)
		var x := 1.0
		var y := 0.0
		var g := pow(0.001, 1.0 / (dec * RATE))
		var a := amp
		for i in n:
			var nx := x * c - y * s
			y = x * s + y * c
			x = nx
			out[i] += a * y
			a *= g
	_normalise(out, 0.8)
	return SoundFont.wav_from(out, RATE)


static func _drum(hz: float, secs: float, snap: float, rng: RandomNumberGenerator) -> AudioStreamWAV:
	var n := int(RATE * secs)
	var out := PackedFloat32Array()
	out.resize(n)
	var ph := 0.0
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		var f := hz * (1.0 + 0.8 * exp(-t * 30.0))
		ph += TAU * f / RATE
		var body := sin(ph) * exp(-t * 4.0 / secs)
		lp += (rng.randf_range(-1.0, 1.0) - lp) * 0.5
		var skin := lp * snap * exp(-t * 40.0)
		out[i] = body + skin
	_normalise(out, 0.9)
	return SoundFont.wav_from(out, RATE)


static func _block(hz: float) -> AudioStreamWAV:
	var n := int(RATE * 0.25)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := float(i) / RATE
		out[i] = sin(TAU * hz * t) * exp(-t * 28.0) + 0.5 * sin(TAU * hz * 2.7 * t) * exp(-t * 60.0)
	_normalise(out, 0.8)
	return SoundFont.wav_from(out, RATE)


## glide: how far the pitch bends over the note (the opera gong rises, the big gong sags).
static func _gong(hz: float, secs: float, glide: float, rng: RandomNumberGenerator) -> AudioStreamWAV:
	var n := int(RATE * secs)
	var out := PackedFloat32Array()
	out.resize(n)
	var ratios := [1.0, 1.52, 2.11, 2.77, 3.41, 4.3, 5.2]
	for r in ratios:
		var amp := rng.randf_range(0.3, 1.0) / float(r)
		var dec := secs * rng.randf_range(0.4, 1.0)
		var ph := rng.randf() * TAU
		for i in n:
			var t := float(i) / RATE
			var f: float = hz * float(r) * (1.0 + glide * minf(t / 0.4, 1.0))
			ph += TAU * f / RATE
			out[i] += amp * sin(ph) * exp(-t * 6.9 / dec) * minf(1.0, t * 200.0)
	_normalise(out, 0.85)
	return SoundFont.wav_from(out, RATE)


static func _normalise(buf: PackedFloat32Array, peak: float) -> void:
	var m := 0.0
	for v in buf:
		m = maxf(m, absf(v))
	if m <= 0.0:
		return
	var k := peak / m
	for i in buf.size():
		buf[i] *= k

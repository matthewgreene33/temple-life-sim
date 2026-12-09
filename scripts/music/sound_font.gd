extends RefCounted
## One instrument's sound: a set of samples, each covering a range of keys (a "zone").
## A note is played by picking the zone that covers it and pitching that sample up or down.
##
## Fonts come from two places:
##   - built in: every instrument has a voice drawn in code (instrument_synth.gd), so the game
##     ships with no audio files at all;
##   - a real SoundFont (.sf2): drop `<instrument id>.sf2` (for example `pipa.sf2`) into
##     `user://soundfonts/` or `res://assets/soundfonts/` and that instrument uses it instead.
##
## The .sf2 reader understands what nearly every free SoundFont uses: presets, instruments, key and
## velocity ranges, root key overrides, coarse and fine tuning, attenuation, loops and the volume
## envelope (attack, hold, decay, sustain, release). Modulators, filters and LFOs are ignored.

var name := ""
var source := "built-in"   # or the .sf2 path
var zones: Array = []      # {lo, hi, vlo, vhi, stream: AudioStreamWAV, root: float, gain_db, release, loop, fixed,
                           #  attack, hold, decay (seconds), sustain_db}
var pitch_range := Vector2(0.05, 16.0)   # percussion fonts keep near their own pitch


func add_zone(lo: int, hi: int, stream: AudioStreamWAV, root: float, opts: Dictionary = {}) -> Dictionary:
	var z := {"lo": lo, "hi": hi, "vlo": int(opts.get("vlo", 0)), "vhi": int(opts.get("vhi", 127)),
		"stream": stream, "root": root, "gain_db": float(opts.get("gain_db", 0.0)),
		"release": float(opts.get("release", 0.2)), "loop": stream.loop_mode != AudioStreamWAV.LOOP_DISABLED,
		"fixed": bool(opts.get("fixed", false)), "attack": float(opts.get("attack", 0.0)),
		"hold": float(opts.get("hold", 0.0)), "decay": float(opts.get("decay", 0.0)),
		"sustain_db": float(opts.get("sustain_db", 0.0))}
	zones.append(z)
	return z


## {stream, pitch, gain_db, release, loop} for a note, or {} if the font is empty.
func pick(note: int, vel: int = 100) -> Dictionary:
	if zones.is_empty():
		return {}
	var best = null
	var best_d := 1 << 20
	for z in zones:
		var d := 0
		if note < int(z["lo"]):
			d = int(z["lo"]) - note
		elif note > int(z["hi"]):
			d = note - int(z["hi"])
		if vel < int(z["vlo"]) or vel > int(z["vhi"]):
			d += 64
		if d < best_d:
			best_d = d
			best = z
			if d == 0:
				break
	var pitch := 1.0 if best["fixed"] else pow(2.0, (float(note) - float(best["root"])) / 12.0)
	return {"stream": best["stream"], "pitch": clampf(pitch, pitch_range.x, pitch_range.y), "gain_db": best["gain_db"],
		"release": best["release"], "loop": best["loop"], "attack": best["attack"], "hold": best["hold"],
		"decay": best["decay"], "sustain_db": best["sustain_db"]}


## The volume envelope at `age` seconds into a note (before note-off), in dB (0 = full).
## SoundFont decay falls linearly in dB, reaching -100 dB after `decay` seconds, and stops at sustain.
static func env_db(z: Dictionary, age: float) -> float:
	var a: float = z.get("attack", 0.0)
	if age < a:
		return linear_to_db(maxf(0.001, age / a))
	var h: float = z.get("hold", 0.0)
	var d: float = z.get("decay", 0.0)
	if d <= 0.0 or age < a + h:
		return 0.0
	return maxf(-float(z.get("sustain_db", 0.0)), -100.0 * (age - a - h) / d)


# ---------------------------------------------------------------- PCM helpers

## A mono 16-bit sample from floats in -1..1. loop_begin < 0 means no loop.
static func wav_from(samples: PackedFloat32Array, rate: int, loop_begin := -1, loop_end := -1) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		bytes.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32000.0))
	return wav_from_bytes(bytes, rate, loop_begin, loop_end)


static func wav_from_bytes(bytes: PackedByteArray, rate: int, loop_begin := -1, loop_end := -1) -> AudioStreamWAV:
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.stereo = false
	w.data = bytes
	if loop_begin >= 0 and loop_end > loop_begin + 8:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = loop_begin
		w.loop_end = loop_end
	return w


# ---------------------------------------------------------------- SoundFont 2 (.sf2)

const G_START_OFS := 0
const G_END_OFS := 1
const G_LOOP_START_OFS := 2
const G_LOOP_END_OFS := 3
const G_START_COARSE := 4
const G_END_COARSE := 12
const G_LOOP_START_COARSE := 45
const G_LOOP_END_COARSE := 50
const G_ATTACK := 34
const G_HOLD := 35
const G_DECAY := 36
const G_SUSTAIN := 37
const G_RELEASE := 38
const G_INSTRUMENT := 41
const G_KEY_RANGE := 43
const G_VEL_RANGE := 44
const G_ATTENUATION := 48
const G_COARSE_TUNE := 51
const G_FINE_TUNE := 52
const G_SAMPLE := 53
const G_SAMPLE_MODES := 54
const G_ROOT_KEY := 58


## Loads a .sf2 file. preset: a General MIDI program number to look for (bank 0), or -1 for the
## first preset in the file. Returns null (and a warning) if the file can't be read.
static func from_sf2(path: String, preset := -1):
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return null
	var b := f.get_buffer(f.get_length())
	f.close()
	var font = parse_sf2(b, preset)
	if font != null:
		font.source = path
	return font


static func parse_sf2(b: PackedByteArray, preset := -1):
	if b.size() < 12 or b.slice(0, 4).get_string_from_ascii() != "RIFF" or b.slice(8, 12).get_string_from_ascii() != "sfbk":
		push_warning("Not a SoundFont 2 file.")
		return null
	var chunks := {}
	_walk(b, 12, b.size(), chunks)
	for need in ["smpl", "phdr", "pbag", "pgen", "inst", "ibag", "igen", "shdr"]:
		if not chunks.has(need):
			push_warning("SoundFont is missing its %s chunk." % need)
			return null
	var smpl: Array = chunks["smpl"]
	var phdr := _records(b, chunks["phdr"], 38)
	var pbag := _records(b, chunks["pbag"], 4)
	var pgen := _records(b, chunks["pgen"], 4)
	var inst := _records(b, chunks["inst"], 22)
	var ibag := _records(b, chunks["ibag"], 4)
	var igen := _records(b, chunks["igen"], 4)
	var shdr := _records(b, chunks["shdr"], 46)
	if phdr.size() < 2 or shdr.size() < 1:
		return null
	# Pick the preset.
	var pi := 0
	if preset >= 0:
		for i in phdr.size() - 1:
			if b.decode_u16(phdr[i] + 20) == preset and b.decode_u16(phdr[i] + 22) == 0:
				pi = i
				break
	var font = load("res://scripts/music/sound_font.gd").new()
	font.name = _cstr(b, phdr[pi], 20)
	var pz := _zones(b, pbag, pgen, b.decode_u16(phdr[pi] + 24), b.decode_u16(phdr[pi + 1] + 24))
	var pglobal := {}
	if not pz.is_empty() and not pz[0].has(G_INSTRUMENT):
		pglobal = pz.pop_front()
	var cache := {}
	for p in pz:
		if not p.has(G_INSTRUMENT):
			continue
		var ii: int = p[G_INSTRUMENT]
		if ii + 1 >= inst.size():
			continue
		var izs := _zones(b, ibag, igen, b.decode_u16(inst[ii] + 20), b.decode_u16(inst[ii + 1] + 20))
		var iglobal := {}
		if not izs.is_empty() and not izs[0].has(G_SAMPLE):
			iglobal = izs.pop_front()
		for iz in izs:
			var g: Dictionary = iglobal.duplicate()
			g.merge(iz, true)
			if not g.has(G_SAMPLE):
				continue
			var si: int = g[G_SAMPLE]
			if si >= shdr.size():
				continue
			var sh: int = shdr[si]
			if b.decode_u16(sh + 44) & 0x8000:
				continue   # ROM sample
			var krange: Array = _range(g, pglobal, p, G_KEY_RANGE)
			var vrange: Array = _range(g, pglobal, p, G_VEL_RANGE)
			if krange[0] > krange[1] or vrange[0] > vrange[1]:
				continue
			var s_start: int = b.decode_u32(sh + 20) + _gen(g, G_START_OFS) + 32768 * _gen(g, G_START_COARSE)
			var s_end: int = b.decode_u32(sh + 24) + _gen(g, G_END_OFS) + 32768 * _gen(g, G_END_COARSE)
			var l_start: int = b.decode_u32(sh + 28) + _gen(g, G_LOOP_START_OFS) + 32768 * _gen(g, G_LOOP_START_COARSE)
			var l_end: int = b.decode_u32(sh + 32) + _gen(g, G_LOOP_END_OFS) + 32768 * _gen(g, G_LOOP_END_COARSE)
			var rate: int = b.decode_u32(sh + 36)
			var orig: int = b[sh + 40]
			var corr: int = b.decode_s8(sh + 41)
			var modes: int = _gen(g, G_SAMPLE_MODES) & 3
			var looped := modes == 1 or modes == 3
			var root: int = int(g[G_ROOT_KEY]) if g.has(G_ROOT_KEY) and int(g[G_ROOT_KEY]) >= 0 else orig
			var tune: float = _sum(g, pglobal, p, G_COARSE_TUNE) + (_sum(g, pglobal, p, G_FINE_TUNE) + corr) / 100.0
			var atten: float = _sum(g, pglobal, p, G_ATTENUATION) / 10.0
			var rel_tc: float = float(g.get(G_RELEASE, -12000)) + float(pglobal.get(G_RELEASE, 0)) + float(p.get(G_RELEASE, 0))
			var tc := func(oper: int) -> float:   # timecents (instrument, plus the preset's offset) to seconds
				return pow(2.0, (float(g.get(oper, -12000)) + float(pglobal.get(oper, 0)) + float(p.get(oper, 0))) / 1200.0)
			var sustain_cb: float = clampf(_sum(g, pglobal, p, G_SUSTAIN), 0.0, 1440.0)
			var key := "%d:%d:%d:%d:%s" % [s_start, s_end, l_start, l_end, looped]
			if not cache.has(key):
				var a: int = smpl[0] + s_start * 2
				var e: int = smpl[0] + s_end * 2
				if s_start < 0 or e > smpl[0] + smpl[1] or e - a < 8:
					continue
				var data := b.slice(a, e)
				cache[key] = wav_from_bytes(data, rate, l_start - s_start if looped else -1, l_end - s_start if looped else -1)
			font.add_zone(krange[0], krange[1], cache[key], float(root) - tune,
				{"vlo": vrange[0], "vhi": vrange[1], "gain_db": -atten * 0.4,
				"release": clampf(pow(2.0, rel_tc / 1200.0), 0.03, 3.0),
				"attack": clampf(tc.call(G_ATTACK), 0.0, 2.0), "hold": clampf(tc.call(G_HOLD), 0.0, 2.0),
				"decay": clampf(tc.call(G_DECAY), 0.0, 20.0) if g.has(G_DECAY) or pglobal.has(G_DECAY) or p.has(G_DECAY) else 0.0,
				"sustain_db": sustain_cb / 10.0})
	if font.zones.is_empty():
		push_warning("SoundFont preset %s has no playable samples." % font.name)
		return null
	return font


static func _walk(b: PackedByteArray, from: int, to: int, out: Dictionary) -> void:
	var p := from
	while p + 8 <= to:
		var id := b.slice(p, p + 4).get_string_from_ascii()
		var size := b.decode_u32(p + 4)
		if id == "LIST":
			_walk(b, p + 12, mini(p + 8 + size, to), out)
		else:
			out[id] = [p + 8, size]
		p += 8 + size + (size & 1)


static func _records(_b: PackedByteArray, chunk: Array, rec: int) -> Array:
	var out: Array = []
	var n: int = int(chunk[1]) / rec
	for i in n:
		out.append(int(chunk[0]) + i * rec)
	return out


## Generators of the bags [first, last) as {oper: amount}. Ranges are kept as [lo, hi].
static func _zones(b: PackedByteArray, bags: Array, gens: Array, first: int, last: int) -> Array:
	var out: Array = []
	for bi in range(first, mini(last, bags.size() - 1)):
		var g0 := b.decode_u16(bags[bi])
		var g1 := b.decode_u16(bags[bi + 1])
		var z := {}
		for gi in range(g0, mini(g1, gens.size())):
			var at: int = gens[gi]
			var oper := b.decode_u16(at)
			if oper == G_KEY_RANGE or oper == G_VEL_RANGE:
				z[oper] = [b[at + 2], b[at + 3]]
			elif oper == G_INSTRUMENT or oper == G_SAMPLE:
				z[oper] = b.decode_u16(at + 2)
			else:
				z[oper] = b.decode_s16(at + 2)
		out.append(z)
	return out


static func _gen(g: Dictionary, oper: int) -> int:
	return int(g.get(oper, 0))


static func _sum(g: Dictionary, pg: Dictionary, p: Dictionary, oper: int) -> float:
	return float(g.get(oper, 0)) + float(pg.get(oper, 0)) + float(p.get(oper, 0))


static func _range(g: Dictionary, pg: Dictionary, p: Dictionary, oper: int) -> Array:
	var lo := 0
	var hi := 127
	for src in [g, pg, p]:
		if src.has(oper):
			lo = maxi(lo, int(src[oper][0]))
			hi = mini(hi, int(src[oper][1]))
	return [lo, hi]


static func _cstr(b: PackedByteArray, at: int, n: int) -> String:
	var s := b.slice(at, at + n)
	var z := s.find(0)
	if z >= 0:
		s = s.slice(0, z)
	return s.get_string_from_ascii()

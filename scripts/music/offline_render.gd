extends RefCounted
## Mixes a performance into a .wav without the audio server: for tests, and for saving a
## recording of a tune (a scroll of music to give someone, one day).

const Instruments = preload("res://scripts/music/instruments.gd")
const SoundFont = preload("res://scripts/music/sound_font.gd")
const Perf = preload("res://scripts/music/performance.gd")

const RATE := 22050


## players: [{inst, parts: [part indices], skill}]. Returns mono floats.
static func render(score, players: Array, max_secs := 120.0) -> PackedFloat32Array:
	var n := int(minf(float(score.length) + 3.0, max_secs) * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var pcm_cache := {}
	for pi in players.size():
		var pl: Dictionary = players[pi]
		var inst: String = pl["inst"]
		var font = Instruments.font(inst)
		var notes := Perf.prepare(inst, score.notes_of(pl["parts"]), float(pl.get("skill", 0.8)), 1000 + pi)
		for nt in notes:
			var z: Dictionary = font.pick(int(nt["note"]), int(nt["vel"]))
			if z.is_empty():
				continue
			var w: AudioStreamWAV = z["stream"]
			if not pcm_cache.has(w):
				pcm_cache[w] = _floats(w)
			var src: PackedFloat32Array = pcm_cache[w]
			var amp := pow(float(nt["vel"]) / 127.0, 1.4) * db_to_linear(float(z["gain_db"])) * 0.35
			var step: float = float(z["pitch"]) * float(w.mix_rate) / RATE
			var start := int(float(nt["t"]) * RATE)
			var dur := int(float(nt["dur"]) * RATE)
			var rel := int(maxf(0.03, float(z["release"])) * RATE)
			var looped: bool = w.loop_mode != AudioStreamWAV.LOOP_DISABLED
			var lb := float(w.loop_begin)
			var le := float(w.loop_end)
			var pos := 0.0
			var i := 0
			var adsr := 1.0
			while start + i < n:
				if pos >= src.size() - 1:
					if not looped:
						break
				if looped and pos >= le:
					pos = lb + fmod(pos - lb, le - lb)
				var k := int(pos)
				var fr := pos - k
				var v := src[k] * (1.0 - fr) + src[mini(k + 1, src.size() - 1)] * fr
				var env := 1.0
				if i % 64 == 0:
					adsr = db_to_linear(SoundFont.env_db(z, float(mini(i, dur)) / RATE))
					if adsr < 0.00003:
						break
				if i > dur:
					env = 1.0 - float(i - dur) / rel
					if env <= 0.0:
						break
				env *= adsr
				out[start + i] += v * amp * env
				pos += step
				i += 1
	# Soft limit.
	for i in n:
		out[i] = tanh(out[i])
	return out


static func _floats(w: AudioStreamWAV) -> PackedFloat32Array:
	var d := w.data
	var f := PackedFloat32Array()
	f.resize(d.size() / 2)
	for i in f.size():
		f[i] = d.decode_s16(i * 2) / 32768.0
	return f


static func save_wav(samples: PackedFloat32Array, path: String) -> Error:
	var bytes := PackedByteArray()
	bytes.resize(44 + samples.size() * 2)
	bytes.encode_u32(0, 0x46464952)   # RIFF
	bytes.encode_u32(4, 36 + samples.size() * 2)
	bytes.encode_u32(8, 0x45564157)   # WAVE
	bytes.encode_u32(12, 0x20746d66)  # fmt
	bytes.encode_u32(16, 16)
	bytes.encode_u16(20, 1)
	bytes.encode_u16(22, 1)
	bytes.encode_u32(24, RATE)
	bytes.encode_u32(28, RATE * 2)
	bytes.encode_u16(32, 2)
	bytes.encode_u16(34, 16)
	bytes.encode_u32(36, 0x61746164)  # data
	bytes.encode_u32(40, samples.size() * 2)
	for i in samples.size():
		bytes.encode_s16(44 + i * 2, int(clampf(samples[i], -1.0, 1.0) * 32000.0))
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_buffer(bytes)
	f.close()
	return OK

extends RefCounted
## Reads a Standard MIDI File (.mid / .midi, format 0 or 1) into a Score (score.gd).
##
## Each (track, channel) pair with notes becomes one part, so a band arrangement splits naturally
## among the people playing it. Tempo changes are honoured; channel 10 is percussion.

const Score = preload("res://scripts/music/score.gd")

## Parses a MIDI file on disk. Returns {ok, error, score}.
static func load_file(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {"ok": false, "error": "Could not open %s." % path.get_file(), "score": null}
	var bytes := f.get_buffer(f.get_length())
	f.close()
	var r := parse(bytes)
	if r["ok"] and r["score"].title == "":
		r["score"].title = path.get_file().get_basename()
	return r


static func parse(b: PackedByteArray) -> Dictionary:
	if b.size() < 14 or b.slice(0, 4).get_string_from_ascii() != "MThd":
		return {"ok": false, "error": "That isn't a MIDI file.", "score": null}
	var fmt := _u16(b, 8)
	var ntrks := _u16(b, 10)
	var division := _u16(b, 12)
	var smpte_sec := 0.0
	if division & 0x8000:
		var fps := 256 - ((division >> 8) & 0xFF)
		var tpf := division & 0xFF
		smpte_sec = 1.0 / float(maxi(1, fps * tpf))
	if fmt > 2:
		return {"ok": false, "error": "Unknown MIDI format %d." % fmt, "score": null}
	var pos := 8 + _u32(b, 4)
	var tempos: Array = [[0, 500000]]          # [tick, microseconds per quarter]
	var raw: Array = []                       # {tick, end, note, vel, ch, track}
	var programs := {}                        # ch -> [[tick, program]]
	var names := {}                           # track -> name
	var title := ""
	for tr in ntrks:
		if pos + 8 > b.size():
			break
		var tag := b.slice(pos, pos + 4).get_string_from_ascii()
		var length := _u32(b, pos + 4)
		pos += 8
		var end := mini(pos + length, b.size())
		if tag != "MTrk":
			pos = end
			continue
		var tick := 0
		var running := 0
		var open := {}                        # (ch << 8 | note) -> [raw index...]
		var p := pos
		while p < end:
			var vl := _varlen(b, p)
			tick += vl[0]
			p = vl[1]
			if p >= end:
				break
			var status := b[p]
			if status < 0x80:
				status = running           # running status: reuse the last one, this byte is data
			else:
				p += 1
			if status == 0xFF:
				var mtype := b[p]
				var ml := _varlen(b, p + 1)
				var data := b.slice(ml[1], ml[1] + ml[0])
				p = ml[1] + ml[0]
				if mtype == 0x51 and data.size() >= 3:
					tempos.append([tick, (data[0] << 16) | (data[1] << 8) | data[2]])
				elif mtype == 0x03:
					names[tr] = data.get_string_from_utf8().strip_edges()
					if title == "" and tr == 0:
						title = names[tr]
				elif mtype == 0x2F:
					break
				continue
			if status == 0xF0 or status == 0xF7:
				var sl := _varlen(b, p)
				p = sl[1] + sl[0]
				continue
			running = status
			var kind := status & 0xF0
			var ch := status & 0x0F
			match kind:
				0x80, 0x90:
					var note := b[p]
					var vel := b[p + 1]
					p += 2
					var key := (ch << 8) | note
					if kind == 0x90 and vel > 0:
						if not open.has(key):
							open[key] = []
						open[key].append(raw.size())
						raw.append({"tick": tick, "end": -1, "note": note, "vel": vel, "ch": ch, "track": tr})
					elif open.has(key) and not open[key].is_empty():
						raw[open[key].pop_front()]["end"] = tick
				0xA0, 0xB0, 0xE0:
					p += 2
				0xC0:
					if not programs.has(ch):
						programs[ch] = []
					programs[ch].append([tick, b[p]])
					p += 1
				0xD0:
					p += 1
				_:
					p += 1
		# Notes never switched off end with the track.
		for key in open.keys():
			for i in open[key]:
				raw[i]["end"] = tick
		pos = end
	if raw.is_empty():
		return {"ok": false, "error": "That MIDI file has no notes in it.", "score": null}
	tempos.sort_custom(func(x, y): return x[0] < y[0])
	var sec := func(t: int) -> float:
		if smpte_sec > 0.0:
			return t * smpte_sec
		var s := 0.0
		var last_tick := 0
		var us := 500000
		for tp in tempos:
			if tp[0] >= t:
				break
			s += float(tp[0] - last_tick) * us / 1000000.0 / division
			last_tick = tp[0]
			us = tp[1]
		return s + float(t - last_tick) * us / 1000000.0 / division
	var score := Score.new()
	score.title = title
	var parts := {}
	for n in raw:
		var pkey := "%d:%d" % [n["track"], n["ch"]]
		if not parts.has(pkey):
			var prog := 0
			for pc in programs.get(n["ch"], []):
				if pc[0] <= n["tick"]:
					prog = pc[1]
			var nm: String = names.get(n["track"], "")
			parts[pkey] = score.add_part(nm if nm != "" else "Part %d" % (parts.size() + 1),
				n["ch"] == 9, true, prog)
		var t0: float = sec.call(n["tick"])
		var t1: float = sec.call(maxi(n["end"], n["tick"]))
		parts[pkey]["notes"].append({"t": t0, "dur": maxf(0.05, t1 - t0), "note": n["note"], "vel": n["vel"]})
	score.finish()
	return {"ok": true, "error": "", "score": score}


static func _u16(b: PackedByteArray, p: int) -> int:
	return (b[p] << 8) | b[p + 1]


static func _u32(b: PackedByteArray, p: int) -> int:
	return (b[p] << 24) | (b[p + 1] << 16) | (b[p + 2] << 8) | b[p + 3]


static func _varlen(b: PackedByteArray, p: int) -> Array:
	var v := 0
	for _i in 4:
		if p >= b.size():
			break
		var c := b[p]
		p += 1
		v = (v << 7) | (c & 0x7F)
		if c < 0x80:
			break
	return [v, p]


# ---------------------------------------------------------------- writing (tests, export)

## Writes a format-1 MIDI file from a Score (used by tests, and to save an NPC's tune).
static func write(score, bpm := 120.0) -> PackedByteArray:
	var tpq := 480
	var out := PackedByteArray()
	out.append_array("MThd".to_ascii_buffer())
	out.append_array(_be32(6))
	out.append_array(_be16(1))
	out.append_array(_be16(score.parts.size() + 1))
	out.append_array(_be16(tpq))
	var us := int(60000000.0 / bpm)
	var t0 := PackedByteArray([0x00, 0xFF, 0x51, 0x03, (us >> 16) & 0xFF, (us >> 8) & 0xFF, us & 0xFF, 0x00, 0xFF, 0x2F, 0x00])
	out.append_array(_track(t0))
	var qs := 60.0 / bpm
	for i in score.parts.size():
		var part: Dictionary = score.parts[i]
		var ch: int = 9 if part["perc"] else (i % 9)
		var evs: Array = []
		for n in part["notes"]:
			evs.append([int(round(float(n["t"]) / qs * tpq)), 1, int(n["note"]), int(n["vel"])])
			evs.append([int(round((float(n["t"]) + float(n["dur"])) / qs * tpq)), 0, int(n["note"]), 0])
		evs.sort_custom(func(a, b2): return a[0] < b2[0] or (a[0] == b2[0] and a[1] < b2[1]))
		var tb := PackedByteArray()
		var nm: PackedByteArray = str(part["name"]).to_utf8_buffer()
		tb.append_array(_vl(0))
		tb.append_array(PackedByteArray([0xFF, 0x03]))
		tb.append_array(_vl(nm.size()))
		tb.append_array(nm)
		var last := 0
		for e in evs:
			tb.append_array(_vl(e[0] - last))
			last = e[0]
			tb.append_array(PackedByteArray([(0x90 if e[1] == 1 else 0x80) | ch, e[2], e[3]]))
		tb.append_array(PackedByteArray([0x00, 0xFF, 0x2F, 0x00]))
		out.append_array(_track(tb))
	return out


static func _track(body: PackedByteArray) -> PackedByteArray:
	var t := PackedByteArray()
	t.append_array("MTrk".to_ascii_buffer())
	t.append_array(_be32(body.size()))
	t.append_array(body)
	return t


static func _be32(v: int) -> PackedByteArray:
	return PackedByteArray([(v >> 24) & 0xFF, (v >> 16) & 0xFF, (v >> 8) & 0xFF, v & 0xFF])


static func _be16(v: int) -> PackedByteArray:
	return PackedByteArray([(v >> 8) & 0xFF, v & 0xFF])


static func _vl(v: int) -> PackedByteArray:
	var bytes: Array = [v & 0x7F]
	v >>= 7
	while v > 0:
		bytes.push_front((v & 0x7F) | 0x80)
		v >>= 7
	return PackedByteArray(bytes)

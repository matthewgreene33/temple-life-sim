extends RefCounted
## A piece of music: a title, a length, and parts. Each part is a list of notes
## {t: seconds, dur: seconds, note: MIDI number, vel: 1..127, bend: semitones slid up into the note}.
##
## MIDI files and the tune generator both produce Scores, and the same player plays both.
## `core` parts are the piece itself; the others (drone, percussion, bass from the generator) are
## only played when someone is there to take them.

var title := ""
var parts: Array = []        # {name, perc, core, prog, role, notes, avg, lo, hi}
var length := 0.0
var bpm := 0.0               # generated tunes only


func add_part(part_name: String, perc := false, core := true, prog := 0, role := "") -> Dictionary:
	var p := {"name": part_name, "perc": perc, "core": core, "prog": prog, "role": role, "notes": [],
		"avg": 60.0, "lo": 60, "hi": 60}
	parts.append(p)
	return p


func finish() -> void:
	length = 0.0
	for p in parts:
		p["notes"].sort_custom(func(a, b): return float(a["t"]) < float(b["t"]))
		var sum := 0.0
		var lo := 127
		var hi := 0
		for n in p["notes"]:
			sum += float(n["note"])
			lo = mini(lo, int(n["note"]))
			hi = maxi(hi, int(n["note"]))
			length = maxf(length, float(n["t"]) + float(n["dur"]))
		if not p["notes"].is_empty():
			p["avg"] = sum / p["notes"].size()
			p["lo"] = lo
			p["hi"] = hi
	parts = parts.filter(func(p): return not p["notes"].is_empty())


func note_count() -> int:
	var n := 0
	for p in parts:
		n += p["notes"].size()
	return n


## Shares the parts out among the people playing.
## players: [{perc: bool, centre: MIDI note the instrument sits around}], the leader first.
## Returns one Array of part indices for each player.
##   - Percussion parts go to percussion instruments, the rest to pitched ones, nearest register first.
##   - A lone player (or the leader, when parts are left over) plays every core part at once,
##     the way one person plays a whole song on an instrument.
##   - Extra players double the part nearest their register (heterophony, as a Chinese ensemble does).
func assign(players: Array) -> Array:
	var out: Array = []
	for _p in players:
		out.append([])
	if players.is_empty():
		return out
	var pitched: Array = []
	var drums: Array = []
	for i in players.size():
		(drums if players[i]["perc"] else pitched).append(i)
	var mel: Array = []
	var perc: Array = []
	for i in parts.size():
		(perc if parts[i]["perc"] else mel).append(i)
	_share(mel, pitched, players, out)
	_share(perc, drums, players, out)
	# Percussion with no percussion parts to play: keeps time with the busiest melodic part.
	if perc.is_empty() and not mel.is_empty():
		var busiest: int = mel[0]
		for i in mel:
			if parts[i]["notes"].size() > parts[busiest]["notes"].size():
				busiest = i
		for d in drums:
			out[d] = [busiest]
	return out


func _share(part_ids: Array, who: Array, players: Array, out: Array) -> void:
	if who.is_empty() or part_ids.is_empty():
		return
	var free: Array = part_ids.duplicate()
	# The piece itself first (core parts, biggest first), each to the player nearest its register.
	var core: Array = free.filter(func(i): return parts[i]["core"])
	core.sort_custom(func(a, b): return parts[a]["notes"].size() > parts[b]["notes"].size())
	var taken := {}
	for pi in core:
		var best := -1
		var best_d := INF
		for w in who:
			if taken.has(w):
				continue
			var dist: float = absf(float(parts[pi]["avg"]) - float(players[w]["centre"]))
			if dist < best_d:
				best_d = dist
				best = w
		if best < 0:
			break
		out[best].append(pi)
		taken[best] = true
		free.erase(pi)
	# Then the extras (counter-melody, bass, drone) for whoever is left: the biggest ones that fit,
	# lowest part to lowest instrument.
	var idle: Array = who.filter(func(w): return not taken.has(w))
	var extra: Array = free.filter(func(i): return not parts[i]["core"])
	extra.sort_custom(func(a, b): return parts[a]["notes"].size() > parts[b]["notes"].size())
	extra = extra.slice(0, idle.size())
	extra.sort_custom(func(a, b): return float(parts[a]["avg"]) < float(parts[b]["avg"]))
	idle.sort_custom(func(a, b): return float(players[a]["centre"]) < float(players[b]["centre"]))
	for k in extra.size():
		out[idle[k]].append(extra[k])
		free.erase(extra[k])
	# Core parts nobody took: the leader of this group plays them too.
	var lead: int = who[0]
	for pi in free:
		if parts[pi]["core"]:
			out[lead].append(pi)
	# Players with nothing double the part nearest them.
	for w in who:
		if not out[w].is_empty():
			continue
		var best2: int = part_ids[0]
		for pi in part_ids:
			if absf(float(parts[pi]["avg"]) - float(players[w]["centre"])) < absf(float(parts[best2]["avg"]) - float(players[w]["centre"])):
				best2 = pi
		out[w].append(best2)


## All notes of the given parts, merged in time order.
func notes_of(part_ids: Array) -> Array:
	var all: Array = []
	for i in part_ids:
		if i >= 0 and i < parts.size():
			all.append_array(parts[i]["notes"])
	all.sort_custom(func(a, b): return float(a["t"]) < float(b["t"]))
	return all

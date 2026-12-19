extends "res://tests/lib/test_case.gd"
## Instruments, MIDI, sound fonts, generated Chinese music, and playing together (scripts/music/).

const H := preload("res://tests/lib/sim_harness.gd")
const Midi = preload("res://scripts/music/midi_file.gd")
const Score = preload("res://scripts/music/score.gd")
const SoundFont = preload("res://scripts/music/sound_font.gd")
const Instruments = preload("res://scripts/music/instruments.gd")
const Gen = preload("res://scripts/music/music_gen.gd")
const Perf = preload("res://scripts/music/performance.gd")
const Render = preload("res://scripts/music/offline_render.gd")


# ---------------------------------------------------------------- MIDI

func test_midi_round_trip() -> void:
	var s = Gen.compose(5, {"mood": "lively"})
	var bytes := Midi.write(s, s.bpm)
	var r := Midi.parse(bytes)
	assert_true(r["ok"], "a written MIDI file parses: %s" % r["error"])
	var back = r["score"]
	assert_eq(back.parts.size(), s.parts.size(), "every part comes back as its own track")
	assert_eq(back.note_count(), s.note_count(), "every note comes back")
	assert_between(back.length, s.length - 0.1, s.length + 0.1, "same length in seconds")
	var drums: Array = back.parts.filter(func(p): return p["perc"])
	assert_eq(drums.size(), 1, "the percussion part is on channel 10")


func test_midi_running_status_and_tempo() -> void:
	# One track, 96 ticks a quarter: a note at 0, then the tempo halves (120 -> 60 bpm) at tick 96,
	# then two notes written with running status.
	var trk := PackedByteArray([
		0x00, 0x90, 60, 100,       # note on C4
		0x60, 0x80, 60, 0,         # off after one beat (96 ticks)
		0x00, 0xFF, 0x51, 0x03, 0x0F, 0x42, 0x40,   # tempo 1,000,000 us per quarter
		0x00, 0x90, 62, 90,        # note on D4
		0x60, 64, 90,              # running status: note on E4 one beat later (D4 still sounding)
		0x00, 62, 0,               # running status, velocity 0 = D4 off
		0x60, 64, 0,               # E4 off
		0x00, 0xFF, 0x2F, 0x00])
	var b := PackedByteArray()
	b.append_array("MThd".to_ascii_buffer())
	b.append_array(PackedByteArray([0, 0, 0, 6, 0, 0, 0, 1, 0, 96]))
	b.append_array("MTrk".to_ascii_buffer())
	b.append_array(PackedByteArray([0, 0, 0, trk.size()]))
	b.append_array(trk)
	var r := Midi.parse(b)
	assert_true(r["ok"], "parses")
	var notes: Array = r["score"].parts[0]["notes"]
	assert_eq(notes.size(), 3, "three notes")
	assert_between(float(notes[0]["dur"]), 0.49, 0.51, "first beat at 120 bpm lasts half a second")
	assert_between(float(notes[1]["t"]), 0.49, 0.51, "D4 starts after one 120 bpm beat")
	assert_between(float(notes[2]["t"]), 1.49, 1.51, "E4 starts one 60 bpm beat later")
	assert_between(float(notes[1]["dur"]), 0.99, 1.01, "D4 lasts one slow beat")
	assert_false(Midi.parse(PackedByteArray([1, 2, 3]))["ok"], "junk is refused, not crashed on")


# ---------------------------------------------------------------- sound fonts

func test_bundled_soundfonts_load() -> void:
	var bundled := 0
	for id in Instruments.LIST.keys():
		if FileAccess.file_exists("res://assets/soundfonts/%s.sf2" % id):
			bundled += 1
			var f = SoundFont.from_sf2("res://assets/soundfonts/%s.sf2" % id)
			assert_not_null(f, "%s.sf2 loads" % id)
			if f != null:
				assert_true(f.zones.size() > 0, "%s.sf2 has playable zones" % id)
	assert_gte(bundled, 12, "most instruments ship with a SoundFont")
	assert_true(FileAccess.file_exists("res://assets/soundfonts/GeneralUser-GS-LICENSE.txt"), "the fonts' license ships with them")


func test_builtin_fonts_for_every_instrument() -> void:
	for id in Instruments.LIST.keys():
		var f = Instruments.font(id)
		assert_true(f != null and not f.zones.is_empty(), "%s has a sound font" % id)
		var info := Instruments.info(id)
		var mid := int(Instruments.centre(id))
		var z: Dictionary = f.pick(mid, 100)
		assert_true(z["stream"] is AudioStreamWAV and z["stream"].data.size() > 1000, "%s has a real sample" % id)
		if f.source == "built-in":
			assert_between(float(z["pitch"]), 0.5, 2.0, "%s plays mid-range notes near the sample's pitch" % id)
		else:
			assert_between(float(z["pitch"]), 0.25, 4.0, "%s's SoundFont covers its middle range" % id)
		if not bool(info.get("perc", false)):
			assert_between(Instruments.fold(id, 20), int(info["lo"]), int(info["hi"]), "%s folds low notes into range" % id)
			assert_between(Instruments.fold(id, 120), int(info["lo"]), int(info["hi"]), "%s folds high notes into range" % id)


func test_sf2_file_is_read() -> void:
	var font = SoundFont.parse_sf2(_tiny_sf2())
	assert_not_null(font, "a minimal SoundFont parses")
	if font == null:
		return
	assert_eq(font.name, "Test Pipa", "preset name")
	assert_eq(font.zones.size(), 1, "one zone")
	var z: Dictionary = font.pick(72, 100)
	assert_between(float(z["pitch"]), 1.99, 2.01, "an octave above the root plays the sample twice as fast")
	assert_true(z["loop"], "the loop is kept")
	assert_eq(int(z["stream"].loop_end), 900, "loop end relative to the sample start")
	var path := "user://test_music_font.sf2"
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_buffer(_tiny_sf2())
	f.close()
	assert_not_null(SoundFont.from_sf2(path), "loads from disk too")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


## A one-sample SoundFont: a sine at root key 60, keys 0-127, looped.
func _tiny_sf2() -> PackedByteArray:
	var n := 1000
	var smpl := PackedByteArray()
	smpl.resize((n + 46) * 2)
	for i in n:
		smpl.encode_s16(i * 2, int(sin(TAU * i / 84.0) * 12000.0))
	var phdr := PackedByteArray()
	phdr.resize(76)
	_name(phdr, 0, "Test Pipa")
	phdr.encode_u16(24, 0)
	_name(phdr, 38, "EOP")
	phdr.encode_u16(38 + 24, 1)
	var pbag := PackedByteArray([0, 0, 0, 0, 1, 0, 0, 0])
	var pgen := PackedByteArray([41, 0, 0, 0, 0, 0, 0, 0])
	var inst := PackedByteArray()
	inst.resize(44)
	_name(inst, 0, "Pipa")
	inst.encode_u16(20, 0)
	_name(inst, 22, "EOI")
	inst.encode_u16(42, 1)
	var ibag := PackedByteArray([0, 0, 0, 0, 3, 0, 0, 0])
	var igen := PackedByteArray([43, 0, 0, 127, 54, 0, 1, 0, 53, 0, 0, 0, 0, 0, 0, 0])
	var shdr := PackedByteArray()
	shdr.resize(92)
	_name(shdr, 0, "sine")
	shdr.encode_u32(20, 0)
	shdr.encode_u32(24, n)
	shdr.encode_u32(28, 100)
	shdr.encode_u32(32, 900)
	shdr.encode_u32(36, 22050)
	shdr[40] = 60
	shdr.encode_u16(44, 1)
	_name(shdr, 46, "EOS")
	var pdta := PackedByteArray()
	pdta.append_array("pdta".to_ascii_buffer())
	for c in [["phdr", phdr], ["pbag", pbag], ["pmod", PackedByteArray([0, 0, 0, 0, 0, 0, 0, 0, 0, 0])], ["pgen", pgen],
			["inst", inst], ["ibag", ibag], ["imod", PackedByteArray([0, 0, 0, 0, 0, 0, 0, 0, 0, 0])], ["igen", igen], ["shdr", shdr]]:
		pdta.append_array(_chunk(c[0], c[1]))
	var sdta := PackedByteArray()
	sdta.append_array("sdta".to_ascii_buffer())
	sdta.append_array(_chunk("smpl", smpl))
	var body := PackedByteArray()
	body.append_array("sfbk".to_ascii_buffer())
	body.append_array(_chunk("LIST", sdta))
	body.append_array(_chunk("LIST", pdta))
	return _chunk("RIFF", body)


func _chunk(id: String, data: PackedByteArray) -> PackedByteArray:
	var out := PackedByteArray()
	out.append_array(id.to_ascii_buffer())
	var sz := PackedByteArray()
	sz.resize(4)
	sz.encode_u32(0, data.size())
	out.append_array(sz)
	out.append_array(data)
	if data.size() % 2 == 1:
		out.append(0)
	return out


func _name(b: PackedByteArray, at: int, s: String) -> void:
	var a := s.to_ascii_buffer()
	for i in a.size():
		b[at + i] = a[i]


# ---------------------------------------------------------------- generated music

func test_generated_tunes_are_pentatonic_and_come_home() -> void:
	for mood in Gen.MOODS.keys():
		for sd in [1, 2, 3]:
			var s = Gen.compose(sd * 101, {"mood": mood, "key": 2})
			var mel: Array = s.parts[0]["notes"]
			assert_true(mel.size() >= 16, "%s tune has a melody" % mood)
			var ok := true
			for n in mel:
				if not ((int(n["note"]) - 2) % 12 + 12) % 12 in Gen.SCALE:
					ok = false
			assert_true(ok, "%s tune keeps to the five tones of D gong" % mood)
			assert_between(s.length, 8.0, 90.0, "%s tune is a sensible length" % mood)
			assert_true(s.title != "", "it has a name")
	var a = Gen.compose(77, {"mood": "sad"})
	var b = Gen.compose(77, {"mood": "sad"})
	assert_eq(a.title, b.title, "same seed, same tune name")
	assert_eq(a.parts[0]["notes"], b.parts[0]["notes"], "same seed, same tune")
	var long = Gen.compose(77, {"mood": "lively", "beats_min": 64})
	assert_gte(long.length, Gen.compose(77, {"mood": "lively"}).length, "asking for more beats gives a longer piece")


func test_parts_are_shared_out() -> void:
	var s = Gen.compose(9, {"mood": "calm"})
	var solo: Array = s.assign([{"perc": false, "centre": 80.0}])
	assert_eq(solo[0], [0], "alone, a flute plays just the melody of a generated tune")
	var band: Array = s.assign([{"perc": false, "centre": 80.0}, {"perc": false, "centre": 60.0}, {"perc": true, "centre": 60.0}, {"perc": false, "centre": 45.0}])
	var roles: Array = band.map(func(ps): return ps.map(func(i): return s.parts[i]["role"]))
	assert_true(roles[2].has("perc"), "the drum gets the percussion")
	assert_true(roles[0].has("melody") or roles[1].has("melody"), "someone plays the melody")
	assert_true(roles[3].has("bass") or roles[3].has("drone"), "the low instrument plays bass or drone")
	# A MIDI song played alone: every part at once, SS13 style.
	var m = Score.new()
	for k in 3:
		var p: Dictionary = m.add_part("p%d" % k, false, true)
		p["notes"].append({"t": 0.0, "dur": 1.0, "note": 50 + k * 10, "vel": 90})
	m.finish()
	assert_eq(m.assign([{"perc": false, "centre": 70.0}])[0].size(), 3, "one player plays a whole MIDI song")
	var two: Array = m.assign([{"perc": false, "centre": 70.0}, {"perc": false, "centre": 50.0}])
	assert_eq(two[0].size() + two[1].size(), 3, "two players split the song between them")
	assert_true(two[1].has(0), "the low player takes the low part")


func test_playing_style_and_skill() -> void:
	var raw: Array = []
	for i in 40:
		raw.append({"t": i * 0.5, "dur": 1.0, "note": 62 + (i % 5) * 2, "vel": 90})
	var pipa := Perf.prepare("pipa", raw, 0.95, 1)
	assert_gte(pipa.size(), raw.size() * 5, "the pipa rolls long notes into tremolo")
	var sheng := Perf.prepare("sheng", raw, 0.95, 1)
	assert_eq(sheng.size(), raw.size() * 2, "the sheng plays in fifths")
	var good := Perf.prepare("erhu", raw, 1.0, 3)
	var bad := Perf.prepare("erhu", raw, 0.0, 3)
	var diff := 0
	for i in raw.size():
		if int(good[i]["note"]) != int(bad[i]["note"]):
			diff += 1
	assert_true(diff > 0, "a beginner hits wrong notes")
	var drum := Perf.prepare("tanggu", raw, 1.0, 3)
	assert_true(drum.size() <= raw.size(), "a drum keeps time instead of playing every note")


func test_offline_render_makes_sound() -> void:
	var s = Gen.compose(3, {"mood": "lively"})
	var pcm := Render.render(s, [{"inst": "dizi", "parts": [0]}, {"inst": "pipa", "parts": [1]}, {"inst": "bangu", "parts": [4]}], 6.0)
	var e := 0.0
	for v in pcm:
		e += v * v
	assert_true(pcm.size() > 22050 * 5 and e / pcm.size() > 0.0005, "an ensemble renders to audible sound")


# ---------------------------------------------------------------- in the temple

func test_instruments_in_the_temple() -> void:
	var sim = H.start(tree, 321)
	var mu = sim.music
	assert_not_null(mu, "the temple has a music system")
	var found := {}
	for t in sim.gear.ground.keys():
		for it in sim.gear.ground[t]:
			if mu.is_instrument(it):
				found[it["inst"]] = t
				assert_true(sim.map.walkable(t), "%s stands on a floor tile" % it["inst"])
	assert_eq(found.size(), Instruments.STARTING.size(), "every starting instrument is somewhere")
	var p = sim.mode.player
	# A big instrument can't be carried, but it can be dragged.
	var zt: Vector2i = found["guzheng"]
	var zheng: Dictionary = sim.gear.ground_at(zt).filter(func(i): return i.get("inst", "") == "guzheng")[0]
	var r: Dictionary = sim.gear.pick_up(p, zt, int(zheng["uid"]))
	assert_false(r["ok"], "the guzheng is too big to pick up")
	assert_true(sim.gear.ground_at(zt).has(zheng), "and it stays where it was")
	var beside := _free_neighbour(sim, zt)
	p.tile = beside
	assert_true(mu.player_cmd(p, ["drag", zt.x, zt.y, int(zheng["uid"])]).begins_with("You take hold"), "the player takes hold of it")
	# Walk two steps away from it: it follows into the tile just left.
	var path: Array = []
	var cur := beside
	for _i in 2:
		var nxt := _free_neighbour(sim, cur, [zt, beside] + path)
		path.append(nxt)
		p.tile = nxt
		sim.on_step(p, nxt)
		cur = nxt
	assert_true(sim.gear.ground_at(path[0]).has(zheng), "the guzheng was dragged along behind")
	assert_false(sim.gear.ground_at(zt).has(zheng), "and has left its old place")
	mu.player_cmd(p, ["let_go"])
	assert_eq(mu.dragging(p), null, "let go")
	# The right-click menus offer it all.
	sim.gear.hands.erase(p.id)
	sim.gear.hands[p.id] = mu.make_item("erhu")
	var zt2: Vector2i = path[0]
	var labels := _menu_labels(sim, sim.map.tile_center(zt2))
	assert_has(labels, "Drag it", "a big instrument can be dragged from the menu")
	assert_has(labels, "Play a MIDI song on it...", "or played from a MIDI file")
	assert_has(labels, "Play a tune by ear on it", "or by ear")
	var mine := _menu_labels(sim, p.position)
	assert_has(mine, "Play a MIDI song on the erhu...", "what you hold can play a MIDI song")
	assert_has(mine, "Play a tune by ear on the erhu", "or a tune by ear")
	H.stop(sim)


func _menu_labels(sim, world: Vector2) -> Array:
	sim.mode._open_context_menu(world, Vector2(10, 10))
	var out: Array = []
	var menu: PopupMenu = sim.mode._menu
	for i in menu.item_count:
		out.append(menu.get_item_text(i))
	for c in menu.get_children():
		if c is PopupMenu:
			for i in c.item_count:
				out.append(c.get_item_text(i))
	menu.hide()
	return out


func test_playing_together_and_listening() -> void:
	var sim = H.start(tree, 654)
	var mu = sim.music
	var p = sim.mode.player
	H.advance(sim, 60 * 10)   # mid-morning: everyone up
	sim.gear.hands.erase(p.id)
	sim.gear.hands[p.id] = mu.make_item("erhu")
	var msg: String = sim.mode.act("music", ["tune", "lively"])
	assert_true(msg.begins_with("You play"), "the player plays a tune by ear: %s" % msg)
	assert_true(mu.is_playing(p), "and is playing")
	assert_true(sim.mode.inputs.any(func(i): return i["c"] == "music"), "it is in the journal, so a save replays it")
	# An NPC with a pipa beside the player joins in.
	var other = null
	for d in sim.cast:
		if d != p and not d.asleep and not d.is_down():
			other = d
			break
	other.tile = _free_neighbour(sim, p.tile)
	sim.gear.hands.erase(other.id)
	var e: Dictionary = mu.ensemble_of(p)
	var pipa: Dictionary = mu.make_item("pipa")
	sim.gear.hands[other.id] = pipa
	assert_eq(mu.join(e, other, {"item": pipa, "where": "hand"}), "", "the NPC joins in")
	assert_true(mu.ensemble_of(other) == mu.ensemble_of(p), "the NPC is in the player's ensemble")
	var before: float = float(other.rel_to(p.id)["affection"])
	for _i in 5:
		mu._effects(e, 1.0)
	assert_gte(float(other.rel_to(p.id)["affection"]), before + 0.01, "playing together brings them closer")
	var s0: float = float(mu.skill[p.id])
	mu._effects(mu.ensemble_of(p), 10.0)
	assert_true(float(mu.skill[p.id]) > s0, "playing is practice")
	sim.mode.act("music", ["stop"])
	assert_false(mu.is_playing(p), "the player stops")
	assert_false(mu.ensembles.has(e), "when the leader stops, the music ends")
	assert_true(mu.ensemble_of(other).is_empty(), "and the NPC stops with them")
	H.stop(sim)


func test_npcs_play_music_as_a_pastime() -> void:
	var sim = H.start(tree, 987)
	var mu = sim.music
	H.advance(sim, 60 * 11)
	var d = null
	for x in sim.cast:
		if x != sim.mode.player and not x.asleep and not x.is_down():
			d = x
			break
	sim.gear.hands.erase(d.id)
	sim.gear.sleeve_of(d).clear()
	sim.gear.sleeve_of(d).append(mu.make_item("dizi"))
	d.goal_key = "mind:play_flute"
	var steps: Array = mu.npc_begin(d, "play_flute", 20.0)
	assert_eq(steps, [], "with a flute in the sleeve, they just play")
	assert_true(mu.is_playing(d), "the NPC is playing")
	assert_eq(sim.gear.hand_of(d)["inst"], "dizi", "the flute came out of the sleeve")
	var title: String = mu.ensemble_of(d)["title"]
	assert_true(H.plain_feed(sim).any(func(l): return l.contains(title)), "the feed names the tune")
	d.goal_key = "something_else"
	mu.step(1.0)
	assert_false(mu.is_playing(d), "they stop when the pastime is over")
	assert_eq(sim.gear.sleeve_of(d).filter(func(i): return mu.is_instrument(i)).size(), 1, "and tuck the flute away again")
	# With nothing to hand, they walk to fetch one first.
	sim.gear.sleeve_of(d).clear()
	var fetch: Array = mu.npc_begin(d, "play_instrument", 30.0)
	assert_true(fetch.size() == 2 and fetch[0].has("walk"), "otherwise they walk to an instrument first")
	# Composing adds to their repertoire.
	mu.npc_begin(d, "compose_music", 20.0)
	assert_eq(mu.repertoire[d.id].size(), 1, "composing gives them a piece of their own")
	H.stop(sim)


func test_a_season_with_music_runs_clean() -> void:
	var sim = H.start(tree, 2468)
	var mu = sim.music
	var most := {"n": 0}   # (lambdas capture locals by value: count in a dictionary)
	H.advance(sim, 2 * 1440, func(s):
		most["n"] = maxi(int(most["n"]), s.music.ensembles.size())
		for e in s.music.ensembles:
			assert_true(not e["members"].is_empty(), "no empty ensembles"))
	for id in mu.skill.keys():
		assert_between(float(mu.skill[id]), 0.0, 1.0, "skill stays in range")
	print("music: most ensembles at once in two days: %d" % int(most["n"]))
	H.stop(sim)


func _free_neighbour(sim, t: Vector2i, avoid: Array = []) -> Vector2i:
	for dv in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var n: Vector2i = t + dv
		if sim.map.walkable(n) and not avoid.has(n):
			return n
	return t

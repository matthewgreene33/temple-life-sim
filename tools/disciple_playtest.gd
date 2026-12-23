extends SceneTree
## Plays a Season as a human would, through the same orders the menus give (play_mode._order,
## start_chore, _go_to_event, conversation choices), and writes what the player saw and got.
##   godot --headless --path . -s res://tools/disciple_playtest.gd -- --seed=7 --days=3 --persona=diligent --out=/tmp/pt.txt
## Personas: diligent (follows the day, trains, chats), idle (does only what the bell asks),
##           rogue (follows the day but steals and pickpockets when it can).

const H := preload("res://tests/lib/sim_harness.gd")
const Tuning := preload("res://scripts/tuning.gd")

var sim
var mode
var p
var out: Array = []
var persona := "diligent"
var log_seen := 0
var idle_minutes := 0
var walking_minutes := 0
var act_minutes := {}
var player_lines: Array = []   # feed lines naming the player
var npc_approaches := 0
var conversations := 0
var free_cycle := 0
var last_free_order := -999.0
var hourly: Array = []
var pauses := 0


func _init() -> void:
	var seed := 7
	var days := 3
	var path := "/tmp/disciple_playtest.txt"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seed="): seed = int(a.substr(7))
		elif a.begins_with("--days="): days = int(a.substr(7))
		elif a.begins_with("--persona="): persona = a.substr(10)
		elif a.begins_with("--out="): path = a.substr(6)
	await process_frame
	sim = H.start(self, seed)
	mode = sim.mode
	p = mode.player
	sim.speed_index = 1
	var mpf: float = 1.0 / Tuning.GAME_MIN_PER_SEC   # real seconds per game minute at 1x
	var start_snap := snap()
	out.append("SEED %d persona=%s player=%s rank=%s job=%s" % [seed, persona, p.full_title() if p.has_method("full_title") else p.given_name, p.rank, p.job])
	var minutes := days * 1440
	for i in minutes:
		if sim.speed_index == 0:
			pauses += 1   # something paused the game; a player presses Space to carry on
			sim.speed_index = 1
		sim._sim_step(1.0)
		if mode.player != p:
			out.append("!! PLAYER SWITCHED at D%d %s from %s to %s (old controlled=%s)" % [sim.day(), sim.fmt_time(sim.minute_of_day()), p.given_name, mode.player.given_name, p.controlled])
			p = mode.player
		_handle_conversation()
		for key in mode.decisions.keys():
			var dd: Dictionary = mode.decisions[key]
			var pick := 0 if persona == "diligent" else 1
			out.append("DECISION D%d %s: %s -> %s" % [sim.day(), sim.fmt_time(sim.minute_of_day()), dd["text"], dd["options"][pick][0]])
			mode.act("decide", [key, pick])
		# The play mode runs every frame; give it a few frames per game minute so walking is real.
		for f in 4:
			mode._process(mpf / 4.0)
		_decide()
		_account()
		if int(sim.total_minutes) % 60 == 0:
			hourly.append("D%d %s  %-28s %-14s %s" % [sim.day(), sim.fmt_time(sim.minute_of_day()), str(p.goal_text).substr(0, 28), p.activity, sim.map.room_at(p.tile)])
		if int(sim.minute_of_day()) == 0:
			out.append("---- end of day %d: %s" % [sim.day() - 1, JSON.stringify(diff(start_snap, snap()))])
			out.append("     mood %.2f because: %s" % [p.mood, p.mood_reasons(3)])
			out.append("     HUD: %s" % sim.progression.path_line(p) + " | " + mode.favour_line())
	_collect_feed()
	out.append("")
	out.append("== HOURLY")
	out.append_array(hourly)
	out.append("")
	out.append("== WHAT THE PLAYER SAW IN THE FEED (%d lines)" % player_lines.size())
	out.append_array(player_lines)
	out.append("")
	out.append("== TIME USE (minutes): idle %d, walking %d" % [idle_minutes, walking_minutes])
	out.append(JSON.stringify(act_minutes))
	out.append("Times the game paused itself: %d" % pauses)
	out.append("Favours kept %d, broken %d" % [mode.favours.kept, mode.favours.broken])
	out.append("NPCs who came up to talk: %d; conversations: %d" % [npc_approaches, conversations])
	out.append("== FINAL DELTA " + JSON.stringify(diff(start_snap, snap())))
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string("\n".join(PackedStringArray(out)))
	f.close()
	print("wrote ", path)
	H.stop(sim)
	quit()


func snap() -> Dictionary:
	var aff := 0.0
	var resp := 0.0
	var grudge := 0.0
	var friends := 0
	for o in sim.cast:
		if o == p or not o.rel.has(p.id):
			continue
		var r: Dictionary = o.rel[p.id]
		aff += float(r.get("affection", 0.0))
		resp += float(r.get("respect", 0.0))
		grudge += float(r.get("grudge", 0.0))
		if float(r.get("affection", 0.0)) > 0.3:
			friends += 1
	return {"merit": snappedf(p.merit, 0.01), "rank": p.rank, "coins": p.coins, "face": snappedf(p.face, 0.01),
		"fame": snappedf(p.fame, 0.01), "fighting": snappedf(p.fighting, 0.001), "realm": p.realm, "layer": p.layer,
		"qi": snappedf(p.qi, 0.01), "skills": p.skills.duplicate(), "techniques": p.techniques.size(),
		"aff_sum": snappedf(aff, 0.01), "resp_sum": snappedf(resp, 0.01), "grudge_sum": snappedf(grudge, 0.01),
		"friends": friends, "mood": snappedf(p.mood, 0.01), "items": p.items.size()}


func diff(a: Dictionary, b: Dictionary) -> Dictionary:
	var d := {}
	for k in b:
		if k == "skills":
			var s := {}
			for sk in b[k]:
				var dv: float = float(b[k][sk]) - float(a[k].get(sk, 0.0))
				if absf(dv) > 0.0005:
					s[sk] = snappedf(dv * 100.0, 0.1)
			d[k] = s
		elif typeof(b[k]) in [TYPE_FLOAT, TYPE_INT]:
			d[k] = snappedf(float(b[k]) - float(a[k]), 0.01)
		elif a[k] != b[k]:
			d[k] = "%s -> %s" % [a[k], b[k]]
	return d


func _collect_feed() -> void:
	var re := RegEx.new()
	re.compile("\\[[^\\]]*\\]")
	for e in sim.feed:
		if mode.entry_visible(e):
			player_lines.append(re.sub(e["text"], "", true))


func _account() -> void:
	if p.is_stepping() or not mode._walk_path.is_empty():
		walking_minutes += 1
	elif p.activity == "":
		idle_minutes += 1
	else:
		act_minutes[p.activity] = int(act_minutes.get(p.activity, 0)) + 1


func _handle_conversation() -> void:
	var c = sim.conversations
	if c.active.is_empty():
		return
	if c.active.get("_seen", false) == false:
		c.active["_seen"] = true
		conversations += 1
		if c.active["opener"] != p.id:
			npc_approaches += 1
	var replies: Array = c.quick_replies()
	if replies.is_empty():
		mode.act("conversation_leave")
		return
	var pick: Dictionary = replies[randi() % replies.size()]
	if c.active.has("favour"):
		for q in replies:
			if q.idea.i == ("accept" if persona == "diligent" else "refuse") and not q.idea.has("condition"):
				pick = q
	mode.say_line({"ideas": [pick.idea], "tone": pick.tone, "volume": 1, "all": false})
	if not c.active.is_empty() and c.active["log"].size() >= 6:
		mode.act("conversation_leave")


func _busy() -> bool:
	return p.activity != "" or p.is_stepping() or not mode._pending.is_empty() or not mode._walk_path.is_empty() \
		or mode._chore != "" or p.is_down() or p.fight != null or not sim.conversations.active.is_empty()


func _decide() -> void:
	if mode.watch:
		return
	var ev: Dictionary = sim.current_event()
	var m: float = sim.minute_of_day()
	# Sleep is the one thing worth interrupting idling for.
	if (m >= 1260 or m < 290) and p.activity != "sleep" and not _busy():
		mode._order({"kind": "sleep", "tile": p.bed_tile})
		return
	if _busy():
		return
	# Scheduled things first: anything in "your events" starting within 25 minutes.
	for e in mode._my_events():
		var evd: Dictionary = e[1]
		if evd.has("start") and float(evd["start"]) - m <= 25.0 and float(evd.get("end", evd["start"])) > m:
			mode._go_to_event(evd)
			return
	if ev.is_empty():
		return
	match ev["kind"]:
		"prayer":
			if not p.done_events.has(ev["id"]):
				mode._order({"kind": "pray_focus"})
				return
		"meal":
			if not p.done_events.has(ev["id"]) and mode.favours.active.any(func(f): return f["kind"] == "supper") and ev["id"] == "supper":
				var fs = mode.favours.active.filter(func(f): return f["kind"] == "supper")[0]
				mode._go_to_favour(fs)
				return
			if not p.done_events.has(ev["id"]):
				for s in sim.map.objects:
					if sim.map.objects[s] == "seat" and not sim.seat_occ.has(s):
						mode._order({"kind": "eat", "tile": s})
						return
		"chores":
			if not p.chores_done and mode.chore_label() != "":
				if p.job == "dust" and not p.has_tool("broom"):
					_get_broom()
					return
				mode.start_chore("")
				return
	if persona == "idle":
		return
	if ev["kind"] in ["free", "chores"] and sim.total_minutes - last_free_order > 20:
		last_free_order = sim.total_minutes
		_free_time()


func _get_broom() -> void:
	for t in sim.gear.containers:
		var c: Dictionary = sim.gear.containers[t]
		for it in c["items"]:
			if str(it["kind"]) == "broom":
				var near: bool = not sim.map.walkable(t)
				mode._order({"kind": "call", "tile": t, "near": near, "cmd": ["gear", "take", t.x, t.y, "broom"]})
				return


func _free_time() -> void:
	free_cycle += 1
	if persona == "diligent" and not mode.favours.active.is_empty():
		var f: Dictionary = mode.favours.active[0]
		if f["kind"] == "dust" and not p.has_tool("broom"):
			_get_broom()
		elif f["kind"] != "supper":
			mode._go_to_favour(f)
		return
	var others: Array = sim.cast.filter(func(o): return o != p and not o.dead and not o.gone and not o.asleep and not o.is_down())
	if persona == "rogue" and free_cycle % 2 == 0:
		for o in others:
			if o.bed_tile != p.bed_tile and sim.map.room_at(o.tile) != sim.map.room_at(o.bed_tile):
				mode._order({"kind": "call", "tile": o.bed_tile, "cmd": ["steal", o.id]})
				return
	match free_cycle % 4:
		0, 2:
			var spots: Array = sim.map.training_spots.filter(func(t): return not sim.cast.any(func(o): return o.tile == t))
			if not spots.is_empty():
				mode._order({"kind": "act", "tile": spots[0], "want": ["train"]})
				return
		1:
			if not others.is_empty():
				var who = others[randi() % others.size()]
				mode._order({"kind": "talk", "who": who})
				return
		3:
			mode._order({"kind": "call", "tile": sim.map.WELL_SIDE, "cmd": ["breathe"]})
			return

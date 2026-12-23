extends RefCounted
## Favours: people ask the player for things (systems-map.md §1: a life, not a spectator seat).
##
## Is this person waiting on you to spar? (lets you spar them even if they're not mid-drill)
const Why = preload("res://scripts/why/why.gd")
func wants_spar(who) -> bool:
	return active.any(func(f): return f["kind"] == "spar" and int(f["who"]) == who.id)


## Twice a day someone with a reason asks: an Elder wants incense lit, a filthy hall dusted or a
## talisman painted; a peer wants a sparring partner, company at supper or a practice buddy.
## The asker walks up to you and asks in the conversation window; you agree or decline there. Each favour is checked against
## what really happens in the sim, every minute. Keeping it earns merit, affection and respect;
## breaking a promise costs respect. Nothing here runs in watch mode.

const OFFER_TIMES := [440.0, 790.0]   # after breakfast (chores), after the midday meal (free time)

var sim
var mode
var rng := RandomNumberGenerator.new()
var active: Array = []      # {key, kind, who, text, until, room?, progress}
var asking: Array = []      # favours whose asker is still walking over: {f, since}
var _offered := {}          # "day:slot" -> true
var _n := 0
var kept := 0
var broken := 0


func _init(play_mode) -> void:
	mode = play_mode
	sim = play_mode.sim
	rng.seed = int(sim.season_seed) * 31 + 7


func step() -> void:
	if mode.watch or mode.player == null or mode.player.get("gone") or mode.player.get("dead"):
		return
	var m: float = sim.minute_of_day()
	for i in OFFER_TIMES.size():
		var slot := "%d:%d" % [sim.day(), i]
		if m >= OFFER_TIMES[i] and m < OFFER_TIMES[i] + 60.0 and not _offered.has(slot):
			_offered[slot] = true
			_offer(i)
	# A request left unanswered while time runs on (the window is normally paused) lapses.
	var c = sim.conversations
	if c.active.has("favour") and sim.total_minutes - float(c.active.get("said_at", sim.total_minutes)) > 20.0:
		mode._end_conversation()
	for a in asking.duplicate():
		_deliver(a)
	for f in active.duplicate():
		_check(f)


func line() -> String:
	if active.is_empty():
		return ""
	var bits: Array = []
	for f in active:
		bits.append("%s (by %s)" % [f["short"], sim.fmt_time(fmod(float(f["until"]), 1440.0))])
	return "Favours: " + " · ".join(PackedStringArray(bits))


# ---------------------------------------------------------------- offering

func _base(d) -> float:
	return float(sim.day() - 1) * 1440.0


func _offer(slot: int) -> void:
	var p = mode.player
	var choices: Array = []
	var elders: Array = sim.cast.filter(func(d): return d != p and d.role in ["elder", "prior", "incense"] and _able(d))
	var peers: Array = sim.cast.filter(func(d): return d != p and d.role == "outer" and _able(d) and float(d.rel_to(p.id)["grudge"]) < 0.3)
	var base: float = _base(p)
	if slot == 0:
		if not sim.incense_lit and not elders.is_empty():
			choices.append({"kind": "incense", "until": base + 720.0})
		var room := _dusty_room(p)
		if room != "" and not elders.is_empty():
			choices.append({"kind": "dust", "until": base + 1050.0, "room": room})
		if sim.get("rituals") != null and int(sim.rituals.talisman_box) < 3 and not elders.is_empty():
			choices.append({"kind": "talisman", "until": base + 1260.0})
		if not peers.is_empty():
			choices.append({"kind": "supper", "until": base + 1095.0})
			choices.append({"kind": "practice", "until": base + 1020.0})
	else:
		if not peers.is_empty():
			choices.append({"kind": "spar", "until": base + 1020.0})
			choices.append({"kind": "supper", "until": base + 1095.0})
			choices.append({"kind": "practice", "until": base + 1020.0})
		if sim.get("rituals") != null and int(sim.rituals.talisman_box) < 3 and not elders.is_empty():
			choices.append({"kind": "talisman", "until": base + 1260.0})
	choices = choices.filter(func(c): return not active.any(func(a): return a["kind"] == c["kind"]))
	if choices.is_empty():
		return
	var f: Dictionary = choices[rng.randi_range(0, choices.size() - 1)]
	var pool: Array = elders if f["kind"] in ["incense", "dust", "talisman"] else peers
	pool.sort_custom(func(a, b): return float(a.rel_to(p.id)["affection"]) > float(b.rel_to(p.id)["affection"]))
	var who = pool[rng.randi_range(0, mini(2, pool.size() - 1))]
	if sim.social_threads_enabled:
		var creditors := pool.filter(func(d): return sim.conversations.obligations.owed(p,d) > 0 and not active.any(func(job): return job.who == d.id))
		if not creditors.is_empty():
			who = creditors.front()
			f["call_debt"] = true
	f["who"] = who.id
	f["progress"] = 0.0
	_n += 1
	f["key"] = "favour:%d" % _n
	var nm: String = who.short_name()
	match f["kind"]:
		"incense":
			f["text"] = "%s asks you to light fresh incense at the altar before noon." % nm
			f["short"] = "light incense for %s" % nm
			f["ask"] = "Could you light fresh incense at the altar before noon? The god notices such things."
		"dust":
			f["text"] = "%s says the %s is a disgrace and asks you to dust it before supper. (Fetch a broom from a cabinet first.)" % [nm, sim.map.room_name(f["room"])]
			f["short"] = "dust the %s for %s" % [sim.map.room_name(f["room"]), nm]
			f["ask"] = "The %s is a disgrace. Would you dust it before supper? Take a broom from a cabinet." % sim.map.room_name(f["room"])
		"talisman":
			f["text"] = "%s says the talisman box by the altar is nearly empty and asks you to paint one before lights out." % nm
			f["short"] = "paint a talisman for %s" % nm
			f["ask"] = "The talisman box by the altar is nearly empty. Would you paint one before lights out?"
		"spar":
			f["text"] = "%s wants a sparring partner this afternoon. Find them training in the yard and spar (right-click them)." % nm
			f["short"] = "spar with %s" % nm
			f["ask"] = "I need a sparring partner this afternoon. Will you spar with me? Come find me."
		"supper":
			f["text"] = "%s asks you to sit with them at the evening meal." % nm
			f["short"] = "sit with %s at supper" % nm
			f["ask"] = "Will you sit with me at the evening meal?"
		"practice":
			f["text"] = "%s asks you to come and train in the yard this afternoon: half an hour of practice before supper (beside them counts double)." % nm
			f["short"] = "train in the yard, as %s asked" % nm
			f["ask"] = "Come and train in the yard this afternoon? Half an hour before supper. Beside me counts double."
	if f.get("call_debt",false):
		f.ask = "I’d like to call in the favor you owe me. " + f.ask
	asking.append({"f": f, "since": sim.total_minutes, "next_plan": 0.0})


## The asker walks over and asks in person. Re-plans while you move; gives up after 90 minutes.
func _deliver(a: Dictionary) -> void:
	var f: Dictionary = a["f"]
	var p = mode.player
	var who = sim.by_id.get(f["who"])
	if who == null or not _able(who) or sim.total_minutes - float(a["since"]) > 90.0 or sim.total_minutes >= float(f["until"]):
		asking.erase(a)
		if who != null and who.goal_key == "favour:ask":
			who.goal_key = ""
			who._abort()
		return
	var dist: int = absi(who.tile.x - p.tile.x) + absi(who.tile.y - p.tile.y)
	if dist <= 2 and sim.conversations.begin_favour(who, p, f):
		asking.erase(a)
		who.goal_key = ""
		who._abort()
		who.plan = [{"act": "conversation", "mins": 4.0, "text": "Asking %s a favour" % p.short_name(), "face_who": p}]
		who._next_step()
		return
	if dist > 2 and sim.total_minutes >= float(a["next_plan"]) and who.fight == null and who.activity in ["", "look", "sit", "read", "wander", "train", "chat"]:
		a["next_plan"] = sim.total_minutes + 10.0
		var near: Vector2i = p.tile
		for dv in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			if sim.map.walkable(p.tile + dv):
				near = p.tile + dv
				break
		who._abort()
		who.goal_key = "favour:ask"
		var step := {"walk": near, "text": "Looking for %s" % p.short_name()}
		if sim.live_confrontations:
			step["approach"] = p
		who.plan = [step]
		who._next_step()


func _able(d) -> bool:
	return not d.get("dead") and not d.get("gone") and not d.is_down() and not d.asleep


func _dusty_room(p) -> String:
	var best := ""
	var worst := 0.25
	for id in sim.map.rooms.keys():
		var rid: String = str(id)
		if rid == "" or rid == p.duty_room:
			continue
		var a: float = sim.map.room_avg_dust(rid)
		if a > worst:
			worst = a
			best = rid
	return best


func _accept(f: Dictionary) -> void:
	active.append(f)
	var who = sim.by_id.get(f["who"])
	if who != null:
		who.say("Thank you!")
	sim.log_event("You promise %s: %s." % [sim.link(who) if who != null else "them", f["short"]], true)


func _decline(f: Dictionary) -> void:
	var who = sim.by_id.get(f["who"])
	if who == null:
		return
	var r: Dictionary = who.rel_to(mode.player.id)
	if f.get("call_debt",false):
		who.add_grudge(mode.player,0.06,"refused to repay a favor")
	Why.shift(who, mode.player, "affection", float(r["affection"]) - 0.02, "refused to repay a favour")


# ---------------------------------------------------------------- checking

func _check(f: Dictionary) -> void:
	var p = mode.player
	var who = sim.by_id.get(f["who"])
	if who == null or who.get("dead") or who.get("gone"):
		active.erase(f)
		return
	var done := false
	match f["kind"]:
		"incense":
			done = p.activity == "incense" and p.activity_left <= 1.0
		"dust":
			if p.activity == "dust" and sim.map.room_at(p.tile) == f["room"]:
				f["progress"] = float(f["progress"]) + 1.0
			done = float(f["progress"]) >= 10.0 or (float(f["progress"]) >= 3.0 and sim.map.room_avg_dust(f["room"]) < 0.1)
		"talisman":
			done = p.activity == "paint_talisman" and p.activity_left <= 1.0
		"spar":
			done = p.fight != null and who.fight == p.fight
		"supper":
			var ev: Dictionary = sim.current_event()
			done = not ev.is_empty() and ev["id"] == "supper" and p.activity == "eat" and who.activity == "eat" \
				and absi(p.tile.x - who.tile.x) + absi(p.tile.y - who.tile.y) <= 3
		"practice":
			if p.activity == "train":
				var beside: bool = who.activity == "train" and p.tile.distance_to(who.tile) <= 4.0
				f["progress"] = float(f["progress"]) + (2.0 if beside else 1.0)
			done = float(f["progress"]) >= 30.0
	if done:
		_kept(f, who)
	elif sim.total_minutes >= float(f["until"]):
		_broke(f, who)


func _kept(f: Dictionary, who) -> void:
	active.erase(f)
	kept += 1
	var p = mode.player
	if sim.social_threads_enabled:
		var book = sim.conversations.obligations
		if f.get("call_debt",false) and book.owed(p,who) > 0:
			book.credit(p,who,-1)
		else:
			book.credit(who,p)
	var elder: bool = who.role != "outer"
	var merit: float = 1.0 if elder else 0.5
	p.merit += merit
	var r: Dictionary = who.rel_to(p.id)
	Why.shift(who, p, "affection", float(r["affection"]) + 0.15, "did a favour for me")
	Why.shift(who, p, "respect", float(r["respect"]) + (0.15 if elder else 0.08), "did a favour for me")
	p.mood = minf(1.0, p.mood + 0.1)
	who.say("You kept your word. Thank you.")
	sim.log_event("[color=#e0c070]Favour kept:[/color] you %s. %s is grateful. (Merit +%s)" % [f["short"], sim.link(who), str(merit)], true)


func _broke(f: Dictionary, who) -> void:
	active.erase(f)
	broken += 1
	var r: Dictionary = who.rel_to(mode.player.id)
	Why.shift(who, mode.player, "respect", float(r["respect"]) - 0.1, "promised a favour and failed me")
	Why.shift(who, mode.player, "affection", float(r["affection"]) - 0.05, "promised a favour and failed me")
	sim.log_event("You did not %s. %s looks disappointed." % [f["short"], sim.link(who)], true)

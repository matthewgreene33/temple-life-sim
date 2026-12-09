extends RefCounted
## Favours: people ask the player for things (systems-map.md §1: a life, not a spectator seat).
##
## Is this person waiting on you to spar? (lets you spar them even if they're not mid-drill)
func wants_spar(who) -> bool:
	return active.any(func(f): return f["kind"] == "spar" and int(f["who"]) == who.id)


## Twice a day someone with a reason asks: an Elder wants incense lit, a filthy hall dusted or a
## talisman painted; a peer wants a sparring partner, company at supper or a practice buddy.
## You accept or decline (a decision, play_mode.offer_decision). Each favour is checked against
## what really happens in the sim, every minute. Keeping it earns merit, affection and respect;
## breaking a promise costs respect. Nothing here runs in watch mode.

const OFFER_TIMES := [440.0, 790.0]   # after breakfast (chores), after the midday meal (free time)

var sim
var mode
var rng := RandomNumberGenerator.new()
var active: Array = []      # {key, kind, who, text, until, room?, progress}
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
	f["who"] = who.id
	f["progress"] = 0.0
	_n += 1
	f["key"] = "favour:%d" % _n
	var nm: String = who.short_name()
	match f["kind"]:
		"incense":
			f["text"] = "%s asks you to light fresh incense at the altar before noon." % nm
			f["short"] = "light incense for %s" % nm
		"dust":
			f["text"] = "%s says the %s is a disgrace and asks you to dust it before supper. (Fetch a broom from a cabinet first.)" % [nm, sim.map.room_name(f["room"])]
			f["short"] = "dust the %s for %s" % [sim.map.room_name(f["room"]), nm]
		"talisman":
			f["text"] = "%s says the talisman box by the altar is nearly empty and asks you to paint one before lights out." % nm
			f["short"] = "paint a talisman for %s" % nm
		"spar":
			f["text"] = "%s wants a sparring partner this afternoon. Find them training in the yard and spar (right-click them)." % nm
			f["short"] = "spar with %s" % nm
		"supper":
			f["text"] = "%s asks you to sit with them at the evening meal." % nm
			f["short"] = "sit with %s at supper" % nm
		"practice":
			f["text"] = "%s asks you to come and train in the yard this afternoon: half an hour of practice before supper (beside them counts double)." % nm
			f["short"] = "train in the yard, as %s asked" % nm
	var asked: Dictionary = f
	mode.offer_decision(p, f["key"], "%s asks a favour" % nm, "",
		[["Agree", func(): _accept(asked)], ["Politely decline", func(): _decline(asked)]], sim.total_minutes + 45.0, 1)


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
	r["affection"] = float(r["affection"]) - 0.02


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
	var elder: bool = who.role != "outer"
	var merit: float = 1.0 if elder else 0.5
	p.merit += merit
	var r: Dictionary = who.rel_to(p.id)
	r["affection"] = float(r["affection"]) + 0.15
	r["respect"] = float(r["respect"]) + (0.15 if elder else 0.08)
	p.mood = minf(1.0, p.mood + 0.1)
	who.say("You kept your word. Thank you.")
	sim.log_event("[color=#e0c070]Favour kept:[/color] you %s. %s is grateful. (Merit +%s)" % [f["short"], sim.link(who), str(merit)], true)


func _broke(f: Dictionary, who) -> void:
	active.erase(f)
	broken += 1
	var r: Dictionary = who.rel_to(mode.player.id)
	r["respect"] = float(r["respect"]) - 0.1
	r["affection"] = float(r["affection"]) - 0.05
	sim.log_event("You did not %s. %s looks disappointed." % [f["short"], sim.link(who)], true)

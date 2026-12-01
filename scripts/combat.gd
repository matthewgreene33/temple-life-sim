extends RefCounted
## Rudimentary combat: grudge duels, friendly sparring and beast fights.
## Fights resolve automatically, one exchange of blows per game minute, using the
## damage types and Down state from systems-map.md §6. Nobody dies yet.

const Beast = preload("res://scripts/beast.gd")
const TempleMap = preload("res://scripts/temple_map.gd")

const DUEL_START := 960      # Hour of the Monkey, 4:00 p.m.
const DUEL_END := 1010
const DUEL_SPOT_A := Vector2i(21, 21)
const DUEL_SPOT_B := Vector2i(22, 21)
const MAX_ROUNDS := 25

const STYLES := [
	{"name": "Iron Ox Palm", "move": "ox palm", "verb": "slams", "dmg": "internal"},
	{"name": "Swallow-Step Sword", "move": "swallow thrust", "verb": "pierces", "dmg": "cut"},
	{"name": "Drunken Willow Fist", "move": "willow sway", "verb": "staggers into", "dmg": "bruise"},
	{"name": "Crane Wing Staff", "move": "crane sweep", "verb": "sweeps", "dmg": "bruise"},
	{"name": "Alley-Cat Brawling", "move": "cheap kick", "verb": "kicks", "dmg": "bruise"},
	{"name": "Cold Moon Needle Hand", "move": "needle jab", "verb": "jabs", "dmg": "internal"},
	{"name": "Mountain Goat Headbutt", "move": "headbutt", "verb": "headbutts", "dmg": "bruise"},
]
const SIG_A := ["Falling", "Hungry", "Seven-Star", "Weeping", "Thunder", "Lazy", "Iron", "Golden", "Broken", "Midnight"]
const SIG_B := ["Lotus", "Tiger", "Teapot", "Willow", "Dragon", "Moon", "Turnip", "Crane", "Monkey", "River"]
const SIG_C := ["Palm", "Kick", "Sweep", "Thrust", "Fist", "Elbow"]

## Legendary blades: wuxia is sword fantasy. Each power is a damage type plus a trick.
const BLADE_POWERS := {
	"frost": {"dmg": "chill", "effect": "", "glow": Color(0.6, 0.85, 1.0), "names": ["Frost", "Winter", "Pale Moon"],
		"desc": "cold enough to frost the morning tea"},
	"thunder": {"dmg": "internal", "effect": "stun", "glow": Color(1.0, 0.95, 0.4), "names": ["Thunder", "Storm", "Nine Heavens"],
		"desc": "hums before a storm, and stuns what it strikes"},
	"thirst": {"dmg": "cut", "effect": "drain", "glow": Color(0.9, 0.15, 0.2), "names": ["Crimson", "Thirsting", "Red Lotus"],
		"desc": "drinks a little of every wound it opens"},
	"flame": {"dmg": "burn", "effect": "", "glow": Color(1.0, 0.55, 0.15), "names": ["Ember", "Phoenix", "Burning Sky"],
		"desc": "warm to the touch, burns when angry"},
	"jade": {"dmg": "cut", "effect": "", "glow": Color(0.4, 0.95, 0.6), "names": ["Jade", "Emerald", "Spring Rain"],
		"desc": "so sharp it cuts the wind in half"},
}
const BLADE_SUFFIX := ["Whisper", "Fang", "Sorrow", "River", "Song", "Edge", "Oath"]

var sim
var rng: RandomNumberGenerator
var fights: Array = []          # {kind, a, b, yield_at, rounds, event}
var beast = null
var pending_duels: Array = []   # duel events for future days
var duel_count := 0
var _acc := 0.0


# ---------------------------------------------------------------- generation (used by the cast generator)

static func make_style(r: RandomNumberGenerator) -> Dictionary:
	return STYLES[r.randi_range(0, STYLES.size() - 1)].duplicate()


static func make_signature(r: RandomNumberGenerator, style: Dictionary) -> Dictionary:
	var nm := "%s %s %s" % [SIG_A[r.randi_range(0, SIG_A.size() - 1)], SIG_B[r.randi_range(0, SIG_B.size() - 1)], SIG_C[r.randi_range(0, SIG_C.size() - 1)]]
	return {"name": nm, "verb": "unleashes the %s on" % nm, "dmg": style["dmg"], "power": 1.9}


static func make_blade(r: RandomNumberGenerator) -> Dictionary:
	var keys := BLADE_POWERS.keys()
	var power: String = keys[r.randi_range(0, keys.size() - 1)]
	var p: Dictionary = BLADE_POWERS[power]
	var names: Array = p["names"]
	var nm := "%s %s" % [names[r.randi_range(0, names.size() - 1)], BLADE_SUFFIX[r.randi_range(0, BLADE_SUFFIX.size() - 1)]]
	return {"name": nm, "power": power, "dmg": p["dmg"], "effect": p["effect"], "glow": p["glow"], "desc": p["desc"]}


# ---------------------------------------------------------------- main loop

func step(m: float) -> void:
	_acc += m
	while _acc >= 1.0:
		_acc -= 1.0
		_round()


func _round() -> void:
	_check_duels()
	for f in fights.duplicate():
		_fight_round(f)
	_beast_round()


func wound_word(amount: float, dmg: String) -> String:
	var what: String = {"bruise": "bruise", "cut": "cut", "internal": "internal injury", "chill": "frostbite", "burn": "burn"}.get(dmg, dmg)
	if amount < 0.04:
		return "a light " + what
	if amount < 0.09:
		return "a solid " + what
	return "a terrible " + what


## One attack. Fortune quietly tilts the odds (doubly so if the temple's focus is a blade).
func exchange(att, def, kind: String) -> void:
	if att.is_down() or def.is_down():
		return
	if att.stunned > 0:
		att.stunned -= 1
		return
	var move: Dictionary = att.pick_move(rng)
	var luck := 2.0 if sim.focus["blessing"] == "combat" else 1.0
	var chance: float = 0.55 + (att.combat_skill() - def.combat_skill()) * 0.5 + att.fortune * luck - def.fortune * 0.5 * luck - def.evasion
	chance = clampf(chance, 0.1, 0.95)
	var sig: bool = move.get("signature", false)
	if sig:
		att.say(move["name"] + "!!")
	if rng.randf() >= chance:
		if kind == "duel" or sig:
			sim.log_event("%s's %s misses %s." % [att.label(), move["name"], def.label()], true)
		return
	var amount: float = 0.07 * float(move["power"]) * (0.6 + att.combat_skill()) * rng.randf_range(0.7, 1.3)
	if kind == "spar":
		amount *= 0.4
	var dealt: float = def.take_hit(move["dmg"], amount)
	var effect: String = move.get("effect", "")
	if effect == "drain":
		att.heal_some(dealt * 0.6)
	elif effect == "stun" and rng.randf() < 0.35:
		def.stunned = 1
	if kind != "beast" or sig or effect != "":
		var extra := ""
		if effect == "drain":
			extra = " and drinks the strength from it"
		elif effect == "stun" and def.stunned > 0:
			extra = ", leaving them stunned"
		sim.log_event("%s %s %s: %s%s." % [att.label(), move["verb"], def.label(), wound_word(dealt, move["dmg"]), extra], true)
	if def.is_down():
		sim.log_event("[b]%s is Down![/b]" % def.label(), true)
		def.on_downed(att)


# ---------------------------------------------------------------- one-on-one fights

func start_fight(kind: String, a, b, ev: Dictionary) -> void:
	var f := {"kind": kind, "a": a, "b": b, "yield_at": 0.7 if kind == "spar" else 0.35, "rounds": 0, "event": ev}
	fights.append(f)
	a.enter_fight(f, b)
	b.enter_fight(f, a)
	if kind == "duel":
		sim.log_event("[b]The duel begins![/b] %s (%s) faces %s (%s)." % [a.label(), a.style["name"], b.label(), b.style["name"]], true)
	else:
		sim.log_event("%s and %s start sparring in the Training Yard." % [a.label(), b.label()], true)


func start_spar(a, b) -> bool:
	if b.fight != null or b.is_down() or a.fight != null or b.activity != "train":
		return false
	start_fight("spar", a, b, {})
	return true


func _fight_round(f: Dictionary) -> void:
	var a = f["a"]
	var b = f["b"]
	exchange(a, b, f["kind"])
	exchange(b, a, f["kind"])
	f["rounds"] += 1
	var a_out: bool = a.is_down() or a.health() < f["yield_at"]
	var b_out: bool = b.is_down() or b.health() < f["yield_at"]
	if a_out or b_out or f["rounds"] >= MAX_ROUNDS:
		var winner = null
		var loser = null
		if a_out and not b_out:
			winner = b
			loser = a
		elif b_out and not a_out:
			winner = a
			loser = b
		_end_fight(f, winner, loser)


func _end_fight(f: Dictionary, winner, loser) -> void:
	fights.erase(f)
	var a = f["a"]
	var b = f["b"]
	a.leave_fight()
	b.leave_fight()
	if f["kind"] == "spar":
		for d in [a, b]:
			d.fighting = minf(1.0, d.fighting + 0.01)
		a.add_affection(b, 0.05)
		b.add_affection(a, 0.05)
		if winner != null:
			sim.log_event("%s wins the spar against %s. Both bow." % [winner.label(), loser.label()], true)
		return

	var ev: Dictionary = f["event"]
	ev["resolved"] = true
	for d in [a, b]:
		d.done_events[ev["id"]] = true
		d.fighting = minf(1.0, d.fighting + 0.02)
	_end_watchers(ev)
	if winner == null:
		sim.log_event("[b]The duel ends in a draw.[/b] %s and %s are both too stubborn to fall." % [a.label(), b.label()], true)
		if sim.chronicle != null:
			sim.chronicle.record("duel_draw", 0.7, [a, b])
		var ra: Dictionary = a.rel_to(b.id)
		var rb: Dictionary = b.rel_to(a.id)
		ra["respect"] = float(ra["respect"]) + 0.15
		rb["respect"] = float(rb["respect"]) + 0.15
		return
	var yielded := "" if loser.is_down() else " yields"
	sim.log_event("[b]%s wins the duel![/b] %s%s." % [winner.label(), loser.label(), yielded if yielded != "" else " lies in the dust"], true)
	if sim.chronicle != null:
		sim.chronicle.record("duel", 0.85, [winner, loser], {"winner": winner.short_name(), "loser": loser.short_name()}, "courtyard")
		sim.chronicle.tag(winner, "duel_win")
		sim.chronicle.tag(loser, "duel_loss")
	winner.face += 0.2
	winner.fame += 0.1
	winner.mood = minf(1.0, winner.mood + 0.3)
	loser.face -= 0.15
	loser.mood = maxf(-1.0, loser.mood - 0.3)
	winner.add_memory("Won a duel against %s in front of everyone." % loser.short_name(), 0.8)
	loser.add_memory("Lost a duel to %s in front of everyone." % winner.short_name(), 0.8)
	# Honour: the challenger's grudge eases either way; a fair loss earns respect (systems-map.md §13).
	var challenger = sim.by_id[ev["a"]]
	var other = b if challenger == a else a
	var r: Dictionary = challenger.rel_to(other.id)
	if challenger == winner:
		r["grudge"] = maxf(0.0, float(r["grudge"]) - 0.4)
		challenger.add_memory("Honour is satisfied.", 0.5)
	else:
		r["grudge"] = maxf(0.0, float(r["grudge"]) - 0.2)
		r["respect"] = float(r["respect"]) + 0.2
	# The loser may now resent the winner, if they are the proud sort.
	if loser.tv("pride") > 0.7:
		loser.add_grudge(winner, 0.15, "beat me in front of everyone")
	for d in sim.cast:
		if d != winner and d != loser and d.goal_key == "attend:" + ev["id"]:
			var rr: Dictionary = d.rel_to(winner.id)
			rr["respect"] = float(rr["respect"]) + 0.1


func _end_watchers(ev: Dictionary) -> void:
	for d in sim.cast:
		if d.goal_key == "attend:" + ev["id"] and d.activity == "watch":
			d.activity_left = 0.0


# ---------------------------------------------------------------- duels (systems-map.md §25c: public duel)

func issue_challenge(challenger, target) -> void:
	challenger.challenged[target.id] = true
	var accepts: bool = rng.randf() < 0.3 + 0.4 * target.tv("pride") + 0.3 * target.tv("courage")
	challenger.say("%s! I challenge you!" % target.given_name)
	if not accepts:
		target.face -= 0.15
		challenger.face += 0.05
		target.say("Hm. No. I am busy. With... life.")
		sim.log_event("%s challenges %s to a duel. %s refuses and loses face." % [sim.link(challenger), sim.link(target), sim.link(target)], true)
		if sim.chronicle != null:
			sim.chronicle.record("duel_refused", 0.4, [challenger, target])
		return
	duel_count += 1
	var dnum: int = sim.day()
	if sim.minute_of_day() > DUEL_START - 60:
		dnum += 1
	var ev := {"id": "duel%d" % duel_count, "name": "Duel: %s vs %s" % [challenger.short_name(), target.short_name()],
		"kind": "duel", "start": DUEL_START, "end": DUEL_END, "room": "courtyard",
		"a": challenger.id, "b": target.id, "day": dnum}
	var when := "today" if dnum == sim.day() else "tomorrow"
	sim.notices.append({"kind": "duel", "title": "CHALLENGE", "by": challenger.full_title(),
		"text": "CHALLENGE. %s challenge %s to a duel in the Training Yard, Hour of the Monkey (4:00 p.m.), %s. All are invite to witness. Please not to stand too close, blood is hard to wash." % [challenger.full_title(), target.full_title(), when]})
	sim.notices_version += 1
	sim.log_event("%s challenges %s to a duel, and %s accepts! It is set for 4:00 p.m. %s." % [sim.link(challenger), sim.link(target), sim.link(target), when], true)
	if dnum == sim.day():
		sim.events_today.append(ev)
		decide_attendance(ev)
	else:
		pending_duels.append(ev)


## Called by the simulation at the start of each day, after everyone's daily plans reset.
func add_todays_duels() -> void:
	for ev in pending_duels.duplicate():
		if ev["day"] == sim.day():
			sim.events_today.append(ev)
			pending_duels.erase(ev)
	# Challenges made during the morning's rollover land here too.
	for ev in sim.events_today:
		if ev["kind"] == "duel":
			decide_attendance(ev)


func decide_attendance(ev: Dictionary) -> void:
	for d in sim.cast:
		if d.id == ev["a"] or d.id == ev["b"]:
			d.attending[ev["id"]] = true
			continue
		var aff := maxf(float(d.rel_to(ev["a"])["affection"]), float(d.rel_to(ev["b"])["affection"]))
		var chance: float = 0.2 + 0.4 * d.tv("sociability") + 0.3 * d.tv("curiosity") + aff * 0.5
		d.attending[ev["id"]] = rng.randf() < chance


func _check_duels() -> void:
	var m: float = sim.minute_of_day()
	for ev in sim.events_today:
		if ev["kind"] != "duel" or ev.get("resolved", false) or ev.get("started", false):
			continue
		if m < float(ev["start"]):
			continue
		var a = sim.by_id[ev["a"]]
		var b = sim.by_id[ev["b"]]
		var a_here: bool = _near(a.tile, DUEL_SPOT_A, 2) and not a.is_down() and a.fight == null
		var b_here: bool = _near(b.tile, DUEL_SPOT_B, 2) and not b.is_down() and b.fight == null
		if a_here and b_here:
			ev["started"] = true
			start_fight("duel", a, b, ev)
		elif m >= float(ev["start"]) + 30.0:
			ev["resolved"] = true
			_end_watchers(ev)
			for d in [a, b]:
				d.done_events[ev["id"]] = true
			var absent = a if not a_here else b
			absent.face -= 0.25
			sim.log_event("%s never shows up for the duel. Everyone will remember." % sim.link(absent), true)


static func _near(p: Vector2i, q: Vector2i, r: int) -> bool:
	return absi(p.x - q.x) + absi(p.y - q.y) <= r


# ---------------------------------------------------------------- beasts

func beast_active() -> bool:
	return beast != null and (beast.state == "hunting" or beast.state == "fleeing")


func summon_beast() -> void:
	if beast != null:
		return
	beast = Beast.new()
	beast.sim = sim
	beast.map = sim.map
	beast.rng = rng
	beast.generate(sim.beasts_seen == 0)
	sim.beasts_seen += 1
	sim.add_child(beast)
	sim.log_event("[b]A %s comes through the Mountain Gate![/b] %s" % [beast.beast_name, beast.description()], true)
	if sim.chronicle != null:
		sim.chronicle.record("beast_arrives", 0.95, sim.cast.slice(0, 3), {"beast": beast.beast_name, "body": beast.base_id}, "gate")
	sim.notices.append({"kind": "warning", "title": "WARNING", "by": "the Gatekeeper",
		"text": "WARNING. %s is in the temple. Very big. Is not a pilgrim. Brave ones, take staff. Others, please to hide." % beast.beast_name})
	sim.notices_version += 1


func _beast_round() -> void:
	if beast == null:
		return
	beast.tick_minute()
	if beast.state == "gone":
		beast.queue_free()
		beast = null
		return
	if beast.state != "hunting" and beast.state != "fleeing":
		return
	var near: Array = []
	for d in sim.cast:
		if not d.is_down() and _near(d.tile, beast.tile, 2):
			near.append(d)
	for d in near:
		if d.activity == "fight_beast":
			beast.attackers[d.id] = true
			exchange(d, beast, "beast")
	if beast.is_down():
		_slay_beast()
		return
	var targets: Array = near.filter(func(d): return not d.is_down())
	if not targets.is_empty():
		exchange(beast, targets[rng.randi_range(0, targets.size() - 1)], "beast")
	if beast.health() < 0.25 and beast.state == "hunting":
		beast.state = "fleeing"
		sim.log_event("The %s is badly hurt and turns back toward the gate!" % beast.beast_name, true)
		if sim.chronicle != null:
			sim.chronicle.record("beast_fled", 0.6, targets.slice(0, 3), {"beast": beast.beast_name, "body": beast.base_id})


func _slay_beast() -> void:
	beast.state = "slain"
	var heroes: Array = []
	for id in beast.attackers.keys():
		heroes.append(sim.by_id[id])
	var names: Array = []
	for h in heroes:
		names.append(h.short_name())
		h.fame += 0.3
		h.face += 0.2
		h.mood = minf(1.0, h.mood + 0.4)
		h.fighting = minf(1.0, h.fighting + 0.05)
		h.add_memory("Fought the %s and won." % beast.beast_name, 1.0)
	var heroes_txt := ", ".join(PackedStringArray(names))
	if sim.chronicle != null:
		sim.chronicle.record("beast_slain", 1.0, heroes, {"beast": beast.beast_name, "body": beast.base_id, "heroes": heroes_txt})
		for h in heroes:
			sim.chronicle.tag(h, "hero")
	sim.log_event("[b]The %s is slain![/b] Heroes: %s." % [beast.beast_name, heroes_txt], true)
	sim.notices.append({"kind": "heroes", "title": "HEROES", "by": "the Prior",
		"text": "HEROES. The %s is defeat. Thank you to %s. Tonight everybody get extra pickle." % [beast.beast_name, heroes_txt]})
	sim.notices_version += 1
	for d in sim.cast:
		if not beast.attackers.has(d.id) and d.goal_key == "hide":
			d.add_memory("Hid while others fought the %s." % beast.beast_name, 0.6)
			if sim.chronicle != null:
				sim.chronicle.tag(d, "coward")
			if d.tv("pride") > 0.6:
				d.mood = maxf(-1.0, d.mood - 0.2)

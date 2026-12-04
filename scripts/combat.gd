extends RefCounted
## Rudimentary combat: grudge duels, friendly sparring and beast fights.
## Fights resolve automatically, one exchange of blows per game minute, using the
## damage types and Down state from systems-map.md §6. Nobody dies yet.

const Beast = preload("res://scripts/beast.gd")
const MA = preload("res://scripts/martial_arts.gd")
const Encounter = preload("res://scripts/beast_encounter.gd")
const BD = preload("res://scripts/beast_data.gd")
const TempleMap = preload("res://scripts/temple_map.gd")
const BladeForge = preload("res://scripts/items/blade_forge.gd")

const DUEL_START := 960      # Hour of the Monkey, 4:00 p.m.
const DUEL_END := 1010
const MAX_ROUNDS := 25

## Styles and signature moves live in martial_arts.gd. STYLES is kept as an alias for old callers.
const STYLES := MA.STYLES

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

## Every blow, hit or miss, for the combat view (scripts/combat_view/): {att, def, kind, move,
## hit, near, dealt, dmg, part, note, effect, stunned, downed}. Purely a report: listeners must
## not touch the sim's rng, so a Season plays out the same whether anyone watches or not.
signal blow(info: Dictionary)

var sim
var rng: RandomNumberGenerator
var fights: Array = []          # {kind, a, b, yield_at, rounds, event}
var beast = null
var pending_duels: Array = []   # duel events for future days
var duel_count := 0
var encounter = null            # beast_encounter.gd: omens, sealing, taming, bargaining, trophies
var _guard := {}                # fighters with a raised guard this round (the "guard" effect)
var _acc := 0.0


func _get_encounter():
	if encounter == null:
		encounter = Encounter.new()
		encounter.sim = sim
		encounter.rng = rng
	return encounter


# ---------------------------------------------------------------- generation (used by the cast generator)

static func make_style(r: RandomNumberGenerator, disciple_traits: Dictionary = {}) -> Dictionary:
	return MA.make_style(r, disciple_traits)


static func make_signature(r: RandomNumberGenerator, style: Dictionary) -> Dictionary:
	return MA.make_signature(r, style)


static func make_blade(r: RandomNumberGenerator) -> Dictionary:
	# Procedural legendary blades (scripts/items/blade_forge.gd, systems-map.md §26). The dictionary
	# keeps the old shape (name, power, dmg, effect, glow, desc) and adds "item", the full blade Item.
	# The blade gets its own RNG, seeded by the same three draws the old generator made, so the
	# rest of the Season (and every seed-based test) rolls out exactly as before.
	var a := r.randi_range(0, BLADE_POWERS.size() - 1)
	var b := r.randi_range(0, 2)
	var c := r.randi_range(0, BLADE_SUFFIX.size() - 1)
	var sub := RandomNumberGenerator.new()
	sub.seed = hash([r.seed, a, b, c, r.state])
	return BladeForge.combat_dict(sub)


# ---------------------------------------------------------------- main loop

func step(m: float) -> void:
	_acc += m
	while _acc >= 1.0:
		_acc -= 1.0
		_round()


func _round() -> void:
	_guard.clear()
	_get_encounter().foreshadow()
	_get_encounter().tick_whispers()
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


## How hard a fighter is to hit: their own evasion, their style's guard, a raised guard this round.
func _evasion(f) -> float:
	var e: float = f.evasion
	if "style" in f:
		e += float(f.style.get("guard", 0.0))
	if _guard.has(f.get_instance_id()):
		e += 0.15
	return e


## Formations (great-beasts.md §4): disciples who like each other fight a beast better side by side.
func _formation_bonus(att, def) -> float:
	if not (def is Beast) or not ("rel" in att):
		return 0.0
	var bonus := 0.0
	for o in sim.cast:
		if o != att and o.activity == "fight_beast" and _near(o.tile, def.tile, 2) and float(att.rel_to(o.id)["affection"]) > 0.3:
			bonus += 0.04
	return minf(bonus, 0.12)


## One attack. Fortune quietly tilts the odds (doubly so if the temple's focus is a blade).
## Against a beast the blow lands on a body part (beast.gd take_move_hit).
func exchange(att, def, kind: String, move_override: Dictionary = {}) -> void:
	if att.is_down() or def.is_down():
		return
	if att.stunned > 0:
		att.stunned -= 1
		return
	var move: Dictionary = move_override if not move_override.is_empty() else att.pick_move(rng)
	var luck := 2.0 if sim.focus["blessing"] == "combat" else 1.0
	var chance: float = 0.55 + (att.combat_skill() + _formation_bonus(att, def) - def.combat_skill()) * 0.5 + att.fortune * luck - def.fortune * 0.5 * luck - _evasion(def)
	chance = clampf(chance, 0.1, 0.95)
	var sig: bool = move.get("signature", false)
	if sig:
		att.say(move["name"] + "!!")
	var effect: String = move.get("effect", "")
	if effect == "guard":
		_guard[att.get_instance_id()] = true
	var roll := rng.randf()
	if roll >= chance:
		if kind == "duel" or sig:
			sim.log_event("%s's %s misses %s." % [att.label(), move["name"], def.label()], true)
		blow.emit({"att": att, "def": def, "kind": kind, "move": move, "hit": false, "near": roll - chance < 0.08})
		return
	var amount: float = 0.07 * float(move["power"]) * (0.6 + att.combat_skill()) * rng.randf_range(0.7, 1.3)
	if kind == "spar":
		amount *= 0.4
	if att is Beast:
		amount *= 1.0 - 0.12 * att.seal_quarters()   # talismans on its hide weaken its blows
	var dealt := 0.0
	var part_txt := ""
	var note := ""
	if def is Beast:
		var res: Dictionary = def.take_move_hit(move, amount, att)
		dealt = res["dealt"]
		note = res["note"]
		if res["part"] != null and (sig or effect == "sever" or res["broke"]):
			part_txt = " on the %s" % res["part"]["name"]
		# Spines and thorns hurt bare hands.
		if def.has_ability("thorns") and "style" in att and att.style.get("family", "") in ["fist", "palm", "leg"] and not move.get("blade", false):
			att.take_hit("cut", 0.02)
	elif att is Beast:
		var p: float = MA.phase_mult(move.get("element", ""), def.style.get("element", "") if "style" in def else "")
		dealt = def.take_hit(move["dmg"], amount * p)
		if move.get("poison", false):
			dealt += def.take_hit("internal", amount * 0.3)
		# A beast does not stop at Down. The worse the wounds, the likelier it finishes them.
		if def.is_down() and not def.get("dead") and def.has_method("die"):
			if rng.randf() < 0.15 + 0.6 * maxf(0.0, def.raw_wounds() - 1.0):
				def.die("beast", att)
		if encounter != null:
			encounter.on_beast_hit(att, def)
	else:
		var p2: float = MA.phase_mult(move.get("element", ""), def.style.get("element", "") if "style" in def else "")
		dealt = def.take_hit(move["dmg"], amount * p2)
	if effect == "drain":
		att.heal_some(dealt * 0.6)
	elif effect == "stun" and rng.randf() < 0.35:
		def.stunned = 1
	elif effect == "sweep" and not (def is Beast) and rng.randf() < 0.25:
		def.stunned = 1
	var explain: bool = note != "" and encounter != null and encounter.first_note(note)
	if not explain:
		note = ""
	# Duels are told blow by blow; spars and beast fights only report the memorable moments.
	if kind == "duel" or sig or effect in ["drain", "stun"] and def.stunned > 0 and kind != "spar" or explain:
		var extra := ""
		if effect == "drain":
			extra = " and drinks the strength from it"
		elif effect in ["stun", "sweep"] and def.stunned > 0:
			extra = ", leaving them stunned"
		match note:
			"passes through":
				extra += ". The blow passes half through it"
			"overcomes":
				extra += ". The five phases favour the blow"
			"resisted":
				extra += ". It shrugs much of it off"
		sim.log_event("%s %s %s%s: %s%s." % [att.label(), move["verb"], def.label(), part_txt, wound_word(dealt, move["dmg"]), extra], true)
	blow.emit({"att": att, "def": def, "kind": kind, "move": move, "hit": true, "near": false, "dealt": dealt,
		"dmg": move.get("dmg", ""), "part": part_txt.trim_prefix(" on the "), "note": note, "effect": effect,
		"stunned": def.stunned > 0, "downed": def.is_down()})
	if effect == "combo" and not def.is_down() and rng.randf() < 0.6:
		var again := move.duplicate()
		again["effect"] = ""
		again["power"] = float(move["power"]) * 0.6
		again["signature"] = false
		exchange(att, def, kind, again)
		return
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
		var a_here: bool = _near(a.tile, sim.map.DUEL_SPOT_A, 2) and not a.is_down() and a.fight == null
		var b_here: bool = _near(b.tile, sim.map.DUEL_SPOT_B, 2) and not b.is_down() and b.fight == null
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


# ---------------------------------------------------------------- beasts (great-beasts.md)

func beast_active() -> bool:
	return beast != null and (beast.state == "hunting" or beast.state == "fleeing")


func summon_beast() -> void:
	if beast != null:
		return
	var enc = _get_encounter()
	beast = enc.take_pending_beast()
	sim.beasts_seen += 1
	sim.add_child(beast)
	beast.set_arrival()
	sim.log_event(enc.arrival_text(beast), true)
	sim.log_event("[i]%s. %s[/i]" % [beast.title, beast.legend], true)
	if sim.minds != null:
		sim.minds.notice_all(["beast", "blood"], "A %s came through the Mountain Gate." % beast.beast_name, 0.5)
	if sim.chronicle != null:
		sim.chronicle.record("beast_arrives", 0.95, sim.cast.slice(0, 3), {"beast": beast.beast_name, "body": beast.base_id}, "gate")
	sim.notices.append({"kind": "warning", "title": "WARNING", "by": "the Gatekeeper",
		"text": "WARNING. %s (is very bad) is in the temple. Very big. Is not a pilgrim. Brave ones, take staff. Others, please to hide." % beast.beast_name})
	sim.notices_version += 1


func _beast_round() -> void:
	if beast == null:
		return
	var enc = _get_encounter()
	beast.tick_minute()
	if beast.state == "gone":
		enc.on_escaped(beast)
		_remove_beast()
		return
	if beast.state in ["sealed", "tamed", "bargained"]:
		beast.slain_minutes += 1.0
		if beast.slain_minutes > 30.0:
			_end_peacefully()
		return
	if beast.state != "hunting" and beast.state != "fleeing":
		return
	var near: Array = []
	for d in sim.cast:
		if not d.is_down() and _near(d.tile, beast.tile, 2):
			near.append(d)
	enc.round_start(beast, near)
	for d in near:
		if d.activity == "fight_beast":
			beast.attackers[d.id] = true
			if not enc.act(d, beast):
				exchange(d, beast, "beast")
			if beast.state != "hunting" and beast.state != "fleeing":
				break
	enc.process_severed(beast)
	if beast.is_down():
		_slay_beast()
		return
	if beast.state != "hunting" and beast.state != "fleeing":
		return
	var targets: Array = near.filter(func(d): return not d.is_down() and not enc.spares(beast, d))
	var aggression: float = BD.TEMPERAMENTS[beast.temperament]["aggression"]
	if not targets.is_empty() and rng.randf() < aggression:
		var move: Dictionary = beast.pick_move(rng)
		if move.get("swarm", false):
			for t in targets:
				exchange(beast, t, "beast", move)
		else:
			exchange(beast, _pick_target(targets), "beast", move)
	if beast.health() < 0.25 and beast.state == "hunting":
		beast.state = "fleeing"
		beast.path.clear()
		if sim.chronicle != null:
			sim.chronicle.record("beast_fled", 0.6, targets.slice(0, 3), {"beast": beast.beast_name, "body": beast.base_id})
		if beast.can_fly():
			sim.log_event("The %s is badly hurt and beats its wings to escape!" % beast.beast_name, true)
		else:
			sim.log_event("The %s is badly hurt and turns back%s!" % [beast.beast_name, ", wings broken, on foot" if beast.flies == false and beast.total("wing") > 0 else ""], true)


## Vengeful beasts go for whoever hurt them; the rest take what's in reach.
func _pick_target(targets: Array):
	if beast.temperament == "vengeful":
		var best = null
		var best_w := 0.0
		for t in targets:
			var w := float(beast.wounders.get(t.id, 0.0))
			if w > best_w:
				best_w = w
				best = t
		if best != null:
			return best
	if beast.temperament == "hungry":
		var weakest = targets[0]
		for t in targets:
			if t.health() < weakest.health():
				weakest = t
		return weakest
	return targets[rng.randi_range(0, targets.size() - 1)]


func _remove_beast() -> void:
	beast.queue_free()
	beast = null


func _end_peacefully() -> void:
	var how: String = {"sealed": "The last talisman glow fades from the courtyard stones.",
		"tamed": "The tamed %s pads off to its new post on the mountain path." % beast.beast_name,
		"bargained": "The %s is gone. Only the pact remains." % beast.beast_name}.get(beast.state, "")
	sim.log_event(how, true)
	_remove_beast()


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
	_get_encounter().on_slain(beast, heroes)
	for d in sim.cast:
		if not beast.attackers.has(d.id) and d.goal_key == "hide":
			d.add_memory("Hid while others fought the %s." % beast.beast_name, 0.6)
			if sim.chronicle != null:
				sim.chronicle.tag(d, "coward")
			if d.tv("pride") > 0.6:
				d.mood = maxf(-1.0, d.mood - 0.2)

extends RefCounted
## One ATB battle (docs/battle-system-design.md). Rules data and helpers live in atb_rules.gd.
## A GDScript port of tools/battle_sim/engine.js: keep the two in step.
##
## With {"kungfu": arena} the wuxia layer is on (scripts/kungfu/flow.gd, docs/kungfu.md): real
## ground, techniques, openings, tricks and contextual answers. engine.js has only the plain rules.
##
## Drive it with step(): it runs until a fighter the player controls must choose something and
## returns {need = "turn", f}, {need = "react", pending}, {need = "done", result} or {need = "tick"}.
## Answer with choose_turn() or choose_reaction().

const Ground = preload("res://scripts/battle/ground_weapons.gd")
const R = preload("res://scripts/battle/atb_rules.gd")
const Flow = preload("res://scripts/kungfu/flow.gd")


## Only a real foreground battle connects this to the Season clock.
signal minute_elapsed

var T: Dictionary
var rng := RandomNumberGenerator.new()
var mode := "duel"        # "duel", "spar", "hunt"
var terms := "any"        # "any", "kungfu", "sword"
var fire := false
var fighters: Array = []
var last_beast_target := -1
var last_beast_strike := -1000000
var entrants := {}
var tick := 0
var minute := 0
var events: Array = []    # {t, text, kind, att, target, dmg, miss}
var pending = null        # an attack waiting on a reaction
var wait_turn = null      # a player fighter whose turn it is
var combo_f = null        # a player fighter whose attack just landed with qi to spare: offer the next blow
var result := {}
var queue: Array = []
var flow = null           # scripts/kungfu/flow.gd, or null for the plain rules

func _init(o: Dictionary) -> void:
	T = R.default_tuning()
	T.merge(o.get("tuning", {}), true)
	rng.seed = int(o.get("seed", Time.get_ticks_usec()))
	mode = str(o.get("mode", "duel"))
	terms = str(o.get("terms", "any"))
	fire = bool(o.get("fire", false))
	fighters = o.get("fighters", [])
	if o.get("kungfu") != null:
		flow = Flow.new(self, o.kungfu)
		flow.plain = bool(o.get("plain", false))
		for f in fighters:
			flow.enter(f)
	for f in fighters:
		f.cap = R.cap_of(f, T)
		f.atb = minf(f.cap, f.stats.stance * T.atbStartStance + rng.randf() * T.atbStartRandom)
	var intro := "A friendly spar. First to falter yields."
	if mode == "hunt":
		intro = "The beast is upon the temple. This fight is to the death."
	elif mode == "duel":
		intro = "A duel: %s." % {"kungfu": "kung fu only", "sword": "swords only", "any": "anything goes"}[terms]
	say(intro, "info")

func say(text: String, kind := "", extra := {}) -> void:
	var e := {"t": minute, "text": text, "kind": kind}
	e.merge(extra)
	if flow != null:
		var walked: Array = flow.take_moves()
		if not walked.is_empty():
			e["moves"] = walked
	events.append(e)

func side(s: String) -> Array:
	return fighters.filter(func(f): return f.side == s and f.alive())

func foes(f) -> Array:
	return side("enemy" if f.side == "ally" else "ally")

func friends(f) -> Array:
	return side(f.side).filter(func(g): return g != f)

func lethal() -> bool:
	return mode == "hunt"

func pick(a: Array):
	return a[rng.randi_range(0, a.size() - 1)] if not a.is_empty() else null

# ------------------------------------------------------------ the loop
func step(max_ticks := 1000000) -> Dictionary:
	for _n in max_ticks:
		if not result.is_empty():
			return {"need": "done", "result": result}
		if pending != null:
			return {"need": "react", "pending": pending}
		if wait_turn != null:
			return {"need": "turn", "f": wait_turn}
		if combo_f != null:
			var cf = combo_f
			combo_f = null
			if cf.alive() and cf.atb >= T.attackCost and not (cf.team != null and cf.team.get("waiting", false)):
				wait_turn = cf
				return {"need": "turn", "f": cf, "combo": true}
		var ready := fighters.filter(func(f): return f.alive() and wants_to_act(f))
		if not ready.is_empty():
			ready.sort_custom(func(a, b): return a.atb > b.atb if a.atb != b.atb else a.stats.footwork > b.stats.footwork)
			var f = ready[0]
			if f.blade_return:
				f.blade_return = false
				f.disarmed = false
				say("%s's flying blade whistles back into their hand." % f.name, "move")
			if flow != null:
				flow.turn_starts(f)
			if f.control == "player":
				wait_turn = f
				return {"need": "turn", "f": f}
			ai_turn(f)
			continue
		advance()
		check_end()
	return {"need": "tick"}

const Mercy = preload("res://scripts/battle/surrender.gd")
var offered := {}

func wants_to_act(f) -> bool:
	if f.team != null and f.team.get("waiting", false):
		return false
	if f.atb >= f.cap - 0.000001:
		return true
	if f.control == "player":
		return false   # the Act button acts early
	var want := minf(f.cap, T.attackCost + (T.aiReserve if f.cap > T.attackCost else 0.0))
	return f.atb >= want

## The Act button: a player fighter with 100+ ATB acts now.
func act_now(f) -> void:
	if f.control == "player" and f.alive() and f.atb >= T.attackCost and pending == null and result.is_empty() \
			and not (f.team != null and f.team.get("waiting", false)):
		wait_turn = f

func advance() -> void:
	tick += 1
	for f in fighters:
		if not f.alive() or (f.team != null and f.team.get("waiting", false)):
			continue
		f.atb = minf(f.cap, f.atb + R.fill_rate(f, T) * _surrounded(f) * (Flow.Stats.fill(f) if flow != null and flow.plain else 1.0))
		if flow != null:
			flow.tick(f)
	if tick % int(maxf(1.0, T.ticksPerMinute)) == 0:
		minute += 1
		minute_elapsed.emit()
		Ground.bystanders(self)
		if fire:
			for f in fighters:
				if f.alive():
					var p = pick(f.parts.filter(func(x): return not x["severed"]))
					damage(null, f, p, T.fireDamage, {"fire": true})
					say("The fire burns %s's %s (%d)." % [f.name, p["name"], int(T.fireDamage)], "fire")

# ------------------------------------------------------------ choices
func terms_block(t: String) -> bool:
	return mode == "duel" and terms != "any" and terms != t

## Everything a fighter could do now: [{type, label, cost, ok, why, dishonour}]
func actions(f) -> Array:
	var out: Array = []
	if f.kind == "beast":
		return [{"type": "beast", "label": "Attack", "cost": T.attackCost, "ok": true}]
	R.refresh_weapon(f)
	if Mercy.enabled(self, f) and not offered.has(f.id):
		out.append({"type":"surrender", "label":"Offer surrender", "ok":f.atb >= T.attackCost, "cost":T.attackCost})
		if Mercy.can_feign(f, foes(f)[0]):
			out.append({"type":"feign", "label":"Feign surrender", "ok":f.atb >= T.attackCost, "cost":T.attackCost})
	out.append_array(preparations(f))
	out.append_array(Ground.offers(self, f))
	var tool := R.tool_move(f)
	if not tool.is_empty() and mode != "spar":
		out.append({"type": "tool", "label": tool.name, "cost": T.attackCost, "ok": true, "dishonour": terms_block("tool")})
	if f.weapon == "sword":
		if f.disarmed:
			out.append({"type": "recover", "label": "Recover sword", "cost": T.recoverCost, "ok": f.atb >= T.recoverCost})
		else:
			out.append({"type": "sword", "label": "Sword attack", "cost": T.attackCost, "ok": R.has_sword(f), "dishonour": terms_block("sword")})
	out.append({"type": "kungfu", "label": "Kung fu", "cost": T.attackCost, "ok": R.empty_hands(f), "why": "Free both hands", "dishonour": terms_block("kungfu")})
	if R.has_sword(f):
		out.append({"type": "sever", "label": "Sever a crippled limb", "cost": T.attackCost,
			"ok": foes(f).any(func(e): return not severable(e).is_empty()), "dishonour": terms_block("sword")})
		out.append({"type": "disarm", "label": "Strike their sword", "cost": T.attackCost,
			"ok": foes(f).any(func(e): return R.has_sword(e)), "dishonour": terms_block("sword")})
	var partners := team_partners(f)
	if f.control == "player" and not friends(f).is_empty() and (R.empty_hands(f) or R.has_sword(f)):
		out.append({"type": "team", "label": "Offer a team attack", "cost": 0.0, "ok": not partners.is_empty() and f.team == null,
			"why": "" if not partners.is_empty() else "No ally likes you enough"})
	if flow != null:
		out.append_array(flow.offers(f))
	if f.atb >= T.attackCost + 1.0 and f.atb < f.cap:
		out.append({"type": "wait", "label": "Keep charging", "cost": 0.0, "ok": true})
	return out

func team_partners(f) -> Array:
	return friends(f).filter(func(g): return (R.empty_hands(g) or R.has_sword(g)) and g.kind == "disciple" and g.control != "player" and g.affection >= T.teamAffection and g.team == null)

## Would they take a limb off this person? Only in a fight to the death, or out of real hatred.
func maims(f, tgt) -> bool:
	return lethal() or (flow != null and flow.facts(f, tgt).has("grudge"))

func severable(e) -> Array:
	return e.parts.filter(func(p): return p["crippled"] and not p["severed"] and p["kind"] in R.LIMBS)

## c: {type, target, part, partner}
func choose_turn(c: Dictionary) -> void:
	var f = wait_turn
	wait_turn = null
	if f == null or c.get("type", "") == "wait":
		return
	do_turn(f, c)

func do_turn(f, c: Dictionary) -> void:
	var t: String = c["type"]
	if t in ["surrender", "feign"]:
		Mercy.offer(self, f, t == "feign")
		return
	if t in ["grab", "kick"]:
		Ground.begin(self, f, c)
		return
	if t in ["draw", "clear", "swap"]:
		if prepare(f, t) and f.control == "player" and f.atb >= T.attackCost:
			wait_turn = f
		return
	if t in ["tech", "trick", "move"]:
		if flow == null:
			return
		if t == "tech":
			_break_terms(f, "sword" if c.tech.blade else "kungfu")
			flow.do_tech(f, c)
		elif t == "trick":
			flow.do_trick(f, c)
		else:
			flow.do_move(f, c)
		if f.control == "player" and f.alive() and f.atb >= T.attackCost:
			if pending == null and t != "tech":
				wait_turn = f
			else:
				combo_f = f
		return
	if not legal_strike(f, t) or (t == "recover" and f.gear != null):
		return
	if t == "recover":
		f.atb -= T.recoverCost
		f.disarmed = false
		say("%s snatches up the fallen sword." % f.name, "move")
		return
	if t == "team":
		var g = c["partner"]
		if rng.randf() >= 0.35 + g.affection * 0.65:
			say("%s calls to %s for a joint attack. %s pretends not to hear." % [f.name, g.name, g.name], "team")
			f.atb -= 20.0
			return
		f.team = {"partner": g, "target": c["target"], "part": c["part"], "waiting": true, "kind": "sword" if R.has_sword(f) else "kungfu"}
		g.team = {"partner": f, "target": c["target"], "part": c["part"]}
		say("%s and %s lock eyes. A team attack is coming the next time %s is ready." % [f.name, g.name, g.name], "team")
		return
	_break_terms(f, t)
	f.atb -= T.attackCost
	if flow != null and c.get("target") != null:
		f.atb = maxf(Flow.DEBT, f.atb - flow.reach_cost(f, c.target, 3.0))
		flow.approach(f, c.target)
		f.stance = ""
		f.last_tech = null
	if f.control == "player" and f.atb >= T.attackCost:
		combo_f = f     # once this blow is done, they may chain another (or pass and keep the qi)
	declare(f, c)

func _break_terms(f, t: String) -> void:
	if mode == "duel" and terms != "any" and t in ["sword", "kungfu", "sever", "disarm", "tool"]:
		if (terms == "kungfu" and t != "kungfu") or (terms == "sword" and t in ["kungfu", "tool"]):
			f.dishonour += 1
			say("%s breaks the duel's terms! Everyone saw it. (A crime under temple law.)" % f.name, "crime")

## Declare an attack; pause for any reaction the player can make.
func declare(att, c: Dictionary) -> void:
	var kind: String = c["type"]
	if not legal_strike(att, kind):
		return
	att.turns += 1
	var move = R.tool_move(att) if kind == "tool" else c.get("move", null)
	var uid := -1
	if att.gear != null and att.gear.hand_of(att.who) != null:
		uid = att.gear.hand_of(att.who).uid
	var area: bool = c.get("area", false)
	if att.kind == "beast":
		kind = "beast"
	var team = att.team["partner"] if att.team != null and not att.team.get("waiting", true) else null
	var targets: Array = foes(att) if area else [c["target"]]
	var tech = c.get("tech")
	var tags: Array = flow.tags_of(att, kind, move, tech) if flow != null else []
	queue = []
	for def in targets:
		var part = c.get("part", null)
		if area:
			part = pick(R.parts_of(def, "body") + R.parts_of(def, "leg") + R.parts_of(def, "arm"))
			if part == null:
				part = def.parts[0]
		queue.append({"uid": uid, "execution": c.get("execution", false), "att": att, "def": def, "part": part, "kind": kind, "move": move, "area": area, "team": team,
			"sever": kind == "sever", "disarm": kind == "disarm", "tech": tech, "tags": tags, "feint": c.get("feint") if att.control != "player" else c.get("feint", false) == true})
	var t0 = targets[0]
	if kind == "beast":
		last_beast_target = t0.who.id if not area and t0.gear != null else -1
		last_beast_strike = tick
	var ev := {"attack_kind":kind,"att": att.id, "def": t0.id, "team": team.id if team != null else 0, "area": area, "move": move}
	var pn: String = c["part"]["name"] if c.get("part") != null else "body"
	if team != null:
		say("TEAM ATTACK! %s and %s strike together at %s's %s!" % [att.name, team.name, t0.name, pn], "team", ev)
	elif tech != null:
		say(flow.words(_tech_line(tech, c.get("fresh", false)), att, t0, {"part": pn}), "attack", ev)
	elif area:
		say("%s %s the whole line!" % [att.name, move.get("verb", "hits")], "attack", ev)
	elif kind == "beast":
		say("%s %s %s, aiming at the %s." % [att.name, move.get("verb", "attacks"), t0.name, pn], "attack", ev)
	elif kind == "tool":
		say("%s swings the %s at %s's %s." % [att.name, move.item, t0.name, pn], "attack", ev)
	elif kind == "disarm":
		say("%s strikes at %s's sword." % [att.name, t0.name], "attack", ev)
	elif kind == "sever":
		say("%s swings to sever %s's %s." % [att.name, t0.name, pn], "attack", ev)
	else:
		say("%s %s at %s's %s." % [att.name, "slashes" if kind == "sword" else "strikes", t0.name, pn], "attack", ev)
	next_in_queue()

func _tech_line(t: Dictionary, fresh: bool) -> String:
	if t.strike == "":
		return "{me} comes at {foe}'s {part}!"
	var D := Flow.Data
	var verb: String = t.get("verb", "")
	verb = D.row("strikes", t.strike).verb if verb == "" else verb + " at"
	var line := "%s! {me} %s {foe}'s {part}, %s." % [t.name, verb, D.row("steps", t.step).text]
	if fresh:
		line = "{me} takes the %s stance, %s. " % [D.row("stances", t.stance).name, D.row("stances", t.stance).text] + line
	return line

func next_in_queue() -> void:
	while not queue.is_empty():
		var a: Dictionary = queue.pop_front()
		if not a["def"].alive():
			continue
		if flow != null and not a["area"] and a["def"].control != "player":
			var shield = flow.warded(a["def"])
			if shield != null:
				say("%s is standing in the way." % shield.name, "guard", {"guard": shield.id})
				a["def"] = shield
				a["part"] = flow.part_in(shield, a["part"]["group"])
		if flow != null:
			flow.disguise(a, a.get("feint"))
		a["options"] = reactions(a["def"], a)
		a["guards"] = guards(a)
		if a["def"].control == "player" or a["guards"].any(func(g): return g["f"].control == "player"):
			pending = a
			return
		prepare_defence(a)
		resolve(a, ai_reaction(a))
	check_end()

## [{type, label, cost, ok, chance}]
func reactions(def, a: Dictionary) -> Array:
	var out: Array = []
	out.append_array(preparations(def))
	var dodge_cost := R.react_cost(def, "footwork", T)
	var block_cost := R.react_cost(def, "stance", T)
	var pct: float = clampf(T.dodgeBase + (R.evasiveness(def) - R.precision(a["att"])) * T.dodgeStatScale - R.crippled_legs(def) * T.dodgeLegPenalty + (flow.dodge_bonus(def, a) if flow != null and a.has("tags") else 0.0) \
		+ (flow.STALE_DODGE * flow.stale(a["att"], def, a.get("tech")) if flow != null else 0.0), 5.0, 95.0)
	out.append({"type": "dodge", "label": "Dodge roll", "cost": dodge_cost, "ok": def.atb >= dodge_cost, "chance": pct})
	if def.kind == "beast" or (R.working_arms(def) > 0 and (R.empty_hands(def) or R.has_sword(def))):
		out.append({"type": "block", "label": "Block", "cost": block_cost, "ok": def.atb >= block_cost})
	if R.has_sword(def) and a["kind"] in ["sword", "sever", "disarm"]:
		out.append({"type": "deflect", "label": "Deflect", "cost": block_cost, "ok": def.atb >= block_cost})
	out.append({"type": "take", "label": "Take the hit", "cost": 0.0, "ok": true})
	if flow != null and a.has("tags"):
		out.append_array(flow.answers(def, a))
	return out

func guards(a: Dictionary) -> Array:
	if a["area"]:
		return []
	var out: Array = []
	for g in friends(a["def"]):
		if g.kind == "disciple" and R.working_arms(g) > 0 and g.atb >= T.guardCost and not (g.team != null and g.team.get("waiting", false)):
			out.append({"f": g, "cost": T.guardCost})
	return out

## The share of a blow that a block or a deflect lets through.
func guard_mult(a: Dictionary, target, reaction: String) -> float:
	var m: float = T.deflectMult if reaction == "deflect" else (T.blockVsSwordMult if a["kind"] in ["sword", "sever"] else T.blockMult)
	m *= 1.0 - target.stats.stance * T.stanceBlockBonus
	if flow != null and flow.plain:
		m *= Flow.Stats.guard(target, a.get("tech"), reaction)
	return minf(1.0, m)

func estimate(a: Dictionary) -> float:
	return raw_damage(a["att"], a["def"], a["part"], a["kind"], a["move"], a["team"]) * (T.areaMult if a["area"] else 1.0)

func choose_reaction(r: Dictionary) -> void:
	var a = pending
	if a != null and a.kind == "mercy":
		Mercy.answer(self, a, r.type)
		return
	if a != null and a.kind == "claim":
		pending = null
		Ground.resolve(self, a, r)
		check_end()
		return
	if a != null and r.type in ["draw", "clear", "swap"]:
		if prepare(a.def, r.type) and a.def.team != null and a.def.team.get("waiting", false):
			cancel_team(a.def)
		a.options = reactions(a.def, a)
		return
	pending = null
	if a == null:
		return
	resolve(a, r)
	next_in_queue()

func prepare_defence(a: Dictionary) -> void:
	var f = a.def
	if f.gear == null or f.team != null or a.disarm or R.has_sword(f):
		return
	# Keep enough qi to defend against the pending blow after changing grip.
	var reserve := R.react_cost(f, "stance", T)
	for o in a.options:
		if not o.ok or f.atb < o.cost + reserve:
			continue
		var draw: bool = o.type == "draw" and mode != "spar" and not terms_block("sword")
		var clear: bool = o.type == "clear" and (mode == "spar" or terms_block("sword") or (R.tool_move(f).is_empty() and not f.gear.sword_sheathed(f.who)))
		if (draw or clear) and prepare(f, o.type):
			a.options = reactions(f, a)
			return


func promised_guard(a: Dictionary):
	if mode != "hunt" or a.def.gear == null:
		return null
	for option in a.guards:
		var ally = option.f
		if ally.gear != null and ally.control != "player" and ally.who.sim.conversations.obligations.guarding(ally.who,a.def.who):
			return ally
	return null


func ai_reaction(a: Dictionary) -> Dictionary:
	if a.kind == "mercy":
		return {"type": Mercy.ai_answer(self, a)}
	if a.kind == "claim":
		return Ground.ai_response(a)
	var def = a["def"]
	var ally = promised_guard(a)
	if ally != null:
		return {"type":"guard","guard":ally}
	var threat := estimate(a) / maxf(1.0, def.hp)
	if not a["guards"].is_empty() and threat > 0.35 and def.kind == "disciple":
		for g in a["guards"]:
			if g["f"].control != "player" and g["f"].affection > 0.4:
				return {"type": "guard", "guard": g["f"]}
	if threat < 0.08 and not a["disarm"]:
		return {"type": "take"}
	var opts: Array = a["options"].filter(func(o): return o["ok"] and o["type"] != "take")
	if opts.is_empty():
		return {"type": "take"}
	if def.team != null and def.team.get("waiting", false) and threat < 0.4:
		return {"type": "take"}
	if flow != null and def.kind == "disciple":
		var r: Dictionary = flow.ai_answer(a)
		return r if not r.is_empty() else {"type": "take"}
	var by := {}
	for o in opts:
		by[o["type"]] = o
	if by.has("deflect"):
		return {"type": "deflect"}
	if by.has("dodge") and by["dodge"]["chance"] >= 65.0:
		return {"type": "dodge"}
	if by.has("block") and (threat > 0.15 or rng.randf() < 0.6):
		return {"type": "block"}
	if by.has("dodge") and rng.randf() < 0.5:
		return {"type": "dodge"}
	return {"type": "take"}

# ------------------------------------------------------------ resolving
func raw_damage(att, def, part, kind: String, move, team) -> float:
	var base: float
	if att.kind == "beast":
		base = T.beastDamage * float(move.get("power", 1.0) if move != null else 1.0) * att.might * (0.6 + att.skill)
	else:
		base = (T.kungfuDamage if kind in ["kungfu", "tool"] else T.swordDamage) * (0.6 + att.stats.fighting * (T.fightingScale - 0.6)) \
			* (1.0 + att.stats.striking * T.strikingDmg) * (1.0 + att.realm * T.realmDamage)
		if kind == "tool":
			base *= float(move.power)
		if att.parts.any(func(p): return p["group"] == "arm" and (p["crippled"] or p["severed"])):
			base *= T.crippledArmMult
	# Severing is the precision action to disable an already crippled part;
	# a normal full-strength strike remains better for raw health damage.
	if kind == "sever":
		base *= float(T.get("severDamageMult", 0.65))
	if part != null and part["group"] == "neck":
		base *= T.neckMult
	if part != null and part["group"] == "head":
		base *= T.headMult
	if def.kind == "beast":
		base *= 1.0 - minf(0.6, def.armor)
		if att.kind != "beast" and att.realm < T.beastRealmGap and part != null and part["group"] != "eye":
			base *= maxf(T.hideFloor, pow(T.hideMult, T.beastRealmGap - att.realm))      # every hide has seams
	if team != null:
		base *= T.teamMult
	return base

func _option(a: Dictionary, t: String) -> Dictionary:
	for o in a["options"]:
		if o["type"] == t:
			return o
	return {}

func resolve(a: Dictionary, r: Dictionary) -> void:
	var att = a["att"]
	var def = a["def"]
	if att.kind == "beast" and a.get("move") is Dictionary and not R.available_move(att,a.move):
		say("%s can no longer use %s." % [att.name,a.move.name],"move")
		return
	if a.get("part") is Dictionary and a.part.get("severed",false):
		say("That target is already gone.","move")
		return
	if not legal_strike(att, a.kind) or (a.get("uid", -1) >= 0 and (att.gear.hand_of(att.who) == null or a.uid != att.gear.hand_of(att.who).uid)):
		say("%s can no longer make that strike." % att.name, "move")
		return
	if a.kind == "tool":
		var tool = att.gear.hand_of(att.who)
		if tool.kind == "bucket" and tool.get("garden_water", 0) > 0:
			tool.garden_water = 0
			say("The water spills from %s's bucket." % att.name, "move")
	var target = def
	var reaction: String = r.get("type", "take")
	var through := 1.0      # how much of the blow a contextual answer lets past
	if reaction != "take" and def.team != null and def.team.get("waiting", false):
		cancel_team(def, "%s breaks off to defend. The team attack is lost." % def.name)
	if reaction == "guard":
		var g = r["guard"]
		g.atb -= T.guardCost
		target = g
		say("%s throws themself in the way to guard %s!" % [g.name, def.name], "guard", {"guard": g.id})
		reaction = "block"
	elif reaction in ["kf", "build"]:
		through = flow.answer(def, a, r) if flow != null else 1.0
		reaction = "take"
		if not def.alive():
			return
		if through <= 0.0:
			_finish(a, false)
			return
		if not att.alive():
			return
	elif reaction != "take":
		var opt := _option(a, reaction)
		if opt.is_empty() or not opt["ok"]:
			reaction = "take"
		else:
			target.atb -= float(opt["cost"])
	var part = a["part"]
	if target != def:
		var arms := R.parts_of(target, "arm")
		part = arms[0] if not arms.is_empty() else R.parts_of(target, "body")[0]
	if a["disarm"]:
		if not R.has_sword(def):
			return
		var chance := R.aim_chance(att, def, {"group": "x"}, T, T.aimSword - T.aimBody)
		if reaction == "dodge" and rng.randf() * 100.0 < float(_option(a, "dodge").get("chance", 0.0)):
			say("%s twists away; the blades never meet." % def.name, "miss", {"target": def.id, "miss": true})
			return
		if reaction == "deflect":
			say("%s turns the blow aside, blade on blade." % def.name, "block", {"target": def.id})
			return
		if rng.randf() * 100.0 < chance and rng.randf() * 100.0 < T.disarmTarget * (0.5 if reaction == "block" else 1.0) * 2.0:
			disarm(def, "The sword spins out of %s's hand!" % def.name)
		else:
			say("%s keeps a grip on the sword." % def.name, "miss", {"target": def.id, "miss": true})
		return
	var hit_part = part
	if not a["area"] and target == def:
		hit_part = roll(odds(att, def, part, a["kind"], a.get("tech"), a.get("tags", [])))
	if hit_part == null:
		say("%s misses %s completely." % [att.name, def.name], "miss", {"target": def.id, "miss": true})
		_finish(a, false)
		return
	if hit_part != part and not a["area"]:
		say("Missed the %s, but hit the %s!" % [part["name"], hit_part["name"]], "stray")
	var crit_x := 1.0
	if reaction == "dodge":
		if rng.randf() * 100.0 < float(_option(a, "dodge").get("chance", 0.0)):
			say("%s rolls clear!" % target.name, "dodge", {"target": target.id, "miss": true})
			if flow != null:
				flow.apply({"go": "away"}, target, att)
			_finish(a, false)
			return
		crit_x = T.dodgeFailCritX
		say("%s dodges too late!" % target.name, "dodge")
	if a.get("execution", false) and target == def and hit_part.group == "neck" and reaction not in ["block", "deflect"] and Mercy.adjacent(att, def) and R.has_sword(att):
		def.who.die("murder", att.who)
		kill(def, "")
		return
	var dmg: float = raw_damage(att, target, hit_part, a["kind"], a["move"], a["team"]) * (T.areaMult if a["area"] else 1.0) * (0.85 + rng.randf() * 0.3) * through
	if flow != null:
		dmg = dmg * flow.dmg_mult(att, target, hit_part, a) + flow.open_bite(target, hit_part) * through
	var crit := false
	if reaction == "block" or reaction == "deflect":
		dmg *= guard_mult(a, target, reaction)
		say("%s %s." % [target.name, "deflects" if reaction == "deflect" else "blocks"], "block", {"target": target.id})
	elif rng.randf() * 100.0 < (T.critBase + R.precision(att) * T.critStriking) * crit_x:
		crit = true
		dmg *= T.critMult
	dmg = maxf(1.0, roundf(dmg))
	if a["sever"] and hit_part == part and part["crippled"] and reaction != "block" and reaction != "deflect":
		damage(att, target, hit_part, dmg, {"kind": a["kind"]})
		sever(att, target, hit_part)
		_finish(a, true)
		return
	var wound := "bruise" if a.kind == "kungfu" else "cut"
	var technique: String = a.kind
	if a.kind == "tool":
		wound = a.move.dmg
		technique = a.move.name
	elif a.get("tech") != null:
		technique = a.tech.name
	var guarded: bool = reaction == "block" or reaction == "deflect" or through < 0.6
	damage(att, target, hit_part, dmg, {"kind": a["kind"], "crit": crit, "wound": wound, "technique": technique})
	var mv = a["move"]
	if mv != null and str(mv.get("effect", "")) == "stun" and target.alive() and reaction != "block":
		target.atb = maxf(0.0, target.atb - T.stunAtb)
		say("%s is stunned (-%d ATB)." % [target.name, int(T.stunAtb)], "effect")
	if R.has_sword(target) and reaction != "block" and reaction != "deflect" and target.alive():
		if rng.randf() * 100.0 < (T.disarmOnCrit if crit else T.disarmOnHit):
			disarm(target, "The blow knocks %s's sword away!" % target.name)
	if flow != null:
		a.reaction = reaction
		flow.landed(a, target, hit_part, dmg, guarded)
	_finish(a, true)

func _finish(a: Dictionary, hit: bool) -> void:
	if flow != null and a.has("tags"):
		flow.finished(a, hit)
		flow.saw(a["att"], a["def"], a.get("tech"))

## The odds the aiming screen shows and the blow rolls on: aim, plus what the situation adds.
func odds(att, def, part, kind: String, tech = null, tags: Array = []) -> Dictionary:
	var extra: float = T.severBonusAim if kind == "sever" else 0.0
	if flow != null:
		extra += flow.aim_bonus(att, def, part, tech, tags)
	return R.odds_table(att, def, part, T, extra)

func roll(tab: Dictionary):
	var r := rng.randf()
	for row in tab["rows"]:
		r -= row["pct"]
		if r < 0.0:
			return row["part"]
	return null

func damage(att, f, part: Dictionary, dmg: float, o: Dictionary) -> void:
	var limb_x: float = 1.0 + T.kungfuLimbBonus if o.get("kind", "") == "kungfu" and part["kind"] in R.LIMBS else 1.0
	var before: float = part["hp"]
	part["hp"] = maxf(0.0, part["hp"] - dmg * limb_x)
	f.injury += minf(f.hp, dmg)
	if o.get("wound") == "bruise":
		f.blunt += minf(f.hp, dmg)
	f.hp = maxf(0.0, f.hp - dmg)
	f.taken += dmg
	if att != null:
		att.dealt += dmg
	if not o.get("fire", false) and not o.get("bleeding", false):
		var extra := " (+%d%% to the limb)" % int(roundf((limb_x - 1.0) * 100.0)) if limb_x > 1.0 and flow == null else ""
		say("%s's %s takes %d%s.%s" % [f.name, part["name"], int(dmg), extra, " CRITICAL!" if o.get("crit", false) and (flow == null or dmg >= f.max_hp * 0.03) else ""],
			"crit" if o.get("crit", false) else "hit", {"target": f.id, "wound": o.get("wound", "cut"), "technique": o.get("technique", "strike"), "dmg": int(dmg), "part_key": part["key"], "part_kind": part["kind"], "att": att.id if att != null else 0})
	var cripple_now: bool = before > 0.0 and part["hp"] <= 0.0
	if o.get("crit", false) and part["kind"] in R.LIMBS and not part["crippled"]:
		part["hp"] = 0.0
		cripple_now = true
		say("The crit breaks the %s outright!" % part["name"], "crit")
	if cripple_now and not part["crippled"]:
		part["crippled"] = true
		say("%s's %s is crippled!" % [f.name, part["name"]], "cripple")
		on_cripple(f, part)
	check_fighter(f)

func on_cripple(f, part: Dictionary) -> void:
	if f.kind == "beast":
		R.refresh_mobility(f)
		for move in f.moves:
			if move.get("needs","") == part.kind and not R.available_move(f,move):
				say("%s can no longer use %s." % [f.name,move.name],"move")
	if part["group"] == "neck" or (part["group"] == "head" and f.kind == "disciple"):
		if lethal():
			kill(f, "The neck blow is fatal." if part["group"] == "neck" else "The head blow is fatal.")
		else:
			out_of(f, "yields", "%s staggers, clutching the %s, and yields." % [f.name, part["name"]])
	if f.kind == "beast" and part["group"] == "eye":
		f.lost_eye = true
	if f.kind == "beast" and part["kind"] == "head" and f.parts.filter(func(p): return p["kind"] == "head").all(func(p): return p["crippled"] or p["severed"]):
		kill(f, "Its last head falls still.")
	if part.group == "arm" and f.gear != null:
		var g = f.gear
		if g.offhand_of(f.who) != null:
			g.combat_drop(f.who, "offhand")
		if R.working_arms(f) == 0 or g.two_handed(g.hand_of(f.who)):
			g.combat_drop(f.who, "hand")
		R.refresh_weapon(f)
		return
	if part["group"] == "arm" and f.kind == "disciple" and R.working_arms(f) == 0 and f.weapon == "sword" and not f.disarmed:
		disarm(f, "With no working arm, %s drops the sword." % f.name)

func sever(att, f, part: Dictionary) -> void:
	if part.get("severed",false) or not part.get("crippled",false) or part not in f.parts or part.kind not in R.LIMBS:
		return
	part["severed"] = true
	part["severed_by"] = att.who.id if att.who != null and is_instance_valid(att.who) else -1
	part["hp"] = 0.0
	att.severed_count += 1
	say("%s SEVERS %s's %s! It is gone for good." % [att.name, f.name, part["name"]], "sever", {"target": f.id,"part_key":part.key,"part_name":part.name})
	if f.kind == "beast" and part["group"] == "eye":
		f.lost_eye = true
	check_fighter(f)

func disarm(f, text: String) -> void:
	if f.gear != null:
		if f.gear.holds_sword(f.who):
			f.gear.combat_drop(f.who, "hand")
			R.refresh_weapon(f)
			say(text, "disarm", {"target": f.id})
		return
	f.disarmed = true
	if f.blade == "flying":
		f.blade_return = true
		say(text + " (A flying blade: it will return on their next turn.)", "disarm", {"target": f.id})
	else:
		say(text, "disarm", {"target": f.id})

func cancel_team(f, text := "") -> void:
	if f.team != null and f.team.get("partner") != null:
		f.team["partner"].team = null
	f.team = null
	if text != "":
		say(text, "team")

func check_fighter(f) -> void:
	if not f.alive():
		return
	if f.hp <= 0.0:
		if lethal():
			kill(f, "%s falls and does not rise." % f.name)
		else:
			out_of(f, "down", "%s is down." % f.name)
		return
	if f.kind == "disciple" and not lethal() and not Mercy.enabled(self, f):
		var y: float = T.yieldSpar if mode == "spar" else T.yieldDuel
		if flow != null and mode == "spar" and f.turns == 0:
			y *= 0.5      # nobody gives up a friendly spar before they have had a turn
		if f.hp / f.max_hp < y:
			out_of(f, "yields", "%s raises a hand and yields." % f.name)

func kill(f, text: String) -> void:
	# A real person is out of the fight, but only the Season decides whether they die of it
	# (live_battle.gd sync), and it announces that itself. Saying it here started false mourning.
	if f.gear != null:
		out_of(f, "dead", text if "does not rise" in text else ("%s %s does not get up." % [text.replace("is fatal", "lands terribly"), f.name]).strip_edges())
	else:
		out_of(f, "dead", "%s %s is dead." % [text, f.name])

func out_of(f, why: String, text: String) -> void:
	if not f.alive():
		return
	f.out = why
	say(text, "out" if why != "dead" else ("fallen" if f.gear != null else "death"), {"target": f.id, "out": why})
	if f.team != null:
		var g = f.team.get("partner")
		cancel_team(f, "The team attack falls through." if g != null else "")
		if g != null and g.control == "player" and g.alive():
			say("%s acts at once instead." % g.name, "team")
			wait_turn = g
	if wait_turn == f:
		wait_turn = null

func check_end() -> void:
	if not result.is_empty():
		return
	var allies := side("ally")
	var enemies := side("enemy")
	if allies.is_empty() or enemies.is_empty():
		var winner := "ally" if not allies.is_empty() else ("enemy" if not enemies.is_empty() else "none")
		result = {"winner": winner, "minutes": minute, "fled": fighters.any(func(f): return f.out == "fled")}
		say({"ally": "Your side wins.", "enemy": "Your side is beaten.", "none": "Nobody is left standing."}[winner], "end")

# ------------------------------------------------------------ AI
func ai_turn(f) -> void:
	if f.kind == "beast" and wants_to_flee(f):
		f.atb -= T.attackCost
		var wings := R.parts_of(f, "wing").filter(func(p): return not p["crippled"]).size()
		var ok: bool = rng.randf() * 100.0 < T.fleeChance - R.crippled_legs(f) * 25.0 + (20.0 if f.flies and wings > 0 else 0.0)
		if ok:
			out_of(f, "fled", "%s breaks away and flees into the hills!%s" % [f.name, " It will remember who hurt it." if f.temperament == "vengeful" else ""])
			check_end()
		else:
			say("%s tries to flee but can't get away." % f.name, "move")
		return
	# A team partner whose bar filled: the team attack goes off.
	if f.team != null and not f.team.has("waiting") and f.team.get("partner") != null:
		var lead = f.team["partner"]
		var tgt = f.team["target"]
		if lead.alive() and tgt.alive():
			f.atb -= T.attackCost
			lead.atb = maxf(0.0, lead.atb - T.attackCost)
			var part = f.team["part"] if f.team["part"] in tgt.parts and not f.team["part"]["severed"] else R.parts_of(tgt, "body")[0]
			lead.team["waiting"] = false
			var kind: String = lead.team["kind"]
			declare(lead, {"type": kind, "target": tgt, "part": part})
			cancel_team(lead)
			return
		cancel_team(f)
	if flow != null and flow.gives_way(f):
		return
	var c := ai_choice(f)
	if c["type"] == "wait":
		return
	if f.kind == "beast":
		f.atb -= T.attackCost
		if flow != null and c.has("target"):
			flow.approach(f, c.target)
		declare(f, c)
		return
	do_turn(f, c)

## A Great Beast fights everybody at once: the more of them there are, the oftener it moves.
func _surrounded(f) -> float:
	return 1.0 + T.beastPack * (foes(f).size() - 1) if f.kind == "beast" and foes(f).size() > 1 else 1.0


func wants_to_flee(f) -> bool:
	var r: Dictionary = R.RETREAT.get(f.temperament, {"at": 0.3, "eye": false})
	if f.intelligence == "dumb" and f.temperament in R.TO_THE_DEATH:
		return false
	if r["eye"] and f.lost_eye:
		return true
	return f.hp / f.max_hp < r["at"]

func ai_choice(f) -> Dictionary:
	var fs := foes(f)
	if fs.is_empty():
		return {"type": "wait"}
	var decision := Mercy.ai_offer(self, f, fs[0])
	if decision != "":
		return {"type": decision}
	fs.sort_custom(func(a, b): return a.hp / a.max_hp < b.hp / b.max_hp)
	var tgt = fs[0] if rng.randf() < 0.7 else pick(fs)
	if f.lured_by != null:
		if fs.has(f.lured_by) and f.lured_by.status.has("bait"):
			tgt = f.lured_by
		f.lured_by = null
	elif f.prefer != null and fs.has(f.prefer):
		tgt = f.prefer      # the one it is angry with, or came for (live Seasons only)
	if f.kind == "beast":
		var usable: Array = f.moves.filter(func(m): return R.available_move(f,m))
		var move = f.next_move if f.next_move in usable else pick(usable) if not usable.is_empty() else {"name": "thrash", "verb": "thrashes at", "power": 0.8}
		var area: bool = str(move.get("needs", "")) in ["body", "tail", "wing"] and fs.size() > 1 and rng.randf() * 100.0 < T.areaChance
		f.next_move = null
		f.told = false
		return {"type": "beast", "move": move, "area": area, "target": tgt, "part": ai_aim(f, tgt)}
	R.refresh_weapon(f)
	var claim := Ground.ai_turn(self, f)
	if not claim.is_empty():
		return claim
	if f.gear != null and not R.has_sword(f):
		var opts := {}
		for o in preparations(f):
			if o.ok:
				opts[o.type] = true
		if opts.has("draw") and mode != "spar" and not terms_block("sword"):
			return {"type": "draw"}
		if not R.tool_move(f).is_empty() and mode != "spar" and not terms_block("tool"):
			return {"type": "tool", "target": tgt, "part": ai_aim(f, tgt)}
		if opts.has("clear"):
			return {"type": "clear"}
	if f.weapon == "sword" and f.disarmed:
		if f.blade == "flying":
			return {"type": "kungfu", "target": tgt, "part": ai_aim(f, tgt)}
		if not (mode == "duel" and terms == "kungfu") and rng.randf() < 0.6 and f.atb >= T.recoverCost:
			return {"type": "recover"}
	var sword_ok := R.has_sword(f) and not (mode == "duel" and terms == "kungfu")
	var kf_ok := R.empty_hands(f) and not (mode == "duel" and terms == "sword" and R.has_sword(f))
	if not sword_ok and not kf_ok and f.gear != null:
		return {"type": "clear"}
	if sword_ok:
		var sev := severable(tgt)
		if tgt.kind == "disciple" and not maims(f, tgt):
			sev = []
		if not sev.is_empty() and rng.randf() < 0.6:
			return {"type": "sever", "target": tgt, "part": pick(sev)}
		if R.has_sword(tgt) and rng.randf() < 0.12:
			return {"type": "disarm", "target": tgt, "part": tgt.parts[0]}
	if flow != null:
		var plan: Dictionary = flow.ai_choice(f, tgt)
		if not plan.is_empty():
			return plan
	var t := "sword" if sword_ok else "kungfu"
	if sword_ok and kf_ok and tgt.atb > 60.0 and rng.randf() < 0.35:
		t = "kungfu"
	return {"type": t, "target": tgt, "part": ai_aim(f, tgt)}

func ai_aim(f, tgt) -> Dictionary:
	var avail: Array = tgt.parts.filter(func(p): return not p["severed"])
	var necks := avail.filter(func(p): return p["group"] == "neck")
	var legs := avail.filter(func(p): return p["group"] == "leg")
	if not necks.is_empty() and R.leg_count(tgt) > 0 and R.crippled_legs(tgt) >= mini(2, R.leg_count(tgt)) and rng.randf() < 0.7:
		return necks[0]
	if tgt.kind == "beast" and f.kind == "disciple" and f.realm < T.beastRealmGap:
		var eyes := avail.filter(func(p): return p["group"] == "eye" and not p["crippled"])
		if not eyes.is_empty() and rng.randf() < 0.2:
			return pick(eyes)
	var r := rng.randf()
	if not legs.is_empty() and r < 0.35:
		var ok := legs.filter(func(p): return not p["crippled"])
		return pick(ok if not ok.is_empty() else legs)
	if r < 0.5:
		var arms := avail.filter(func(p): return p["group"] == "arm" and not p["crippled"])
		if not arms.is_empty():
			return pick(arms)
	if r < 0.6:
		var heads := avail.filter(func(p): return p["group"] == "head")
		if not heads.is_empty():
			return heads[0]
	var bodies := avail.filter(func(p): return p["group"] == "body")
	return bodies[0] if not bodies.is_empty() else avail[0]


# Both the action and reaction menus quote the same cost. Rebuild the offer
# before spending ATB so stale UI commands cannot conjure a missing sword.
func preparations(f) -> Array:
	if f.gear == null:
		return []
	var g = f.gear
	var h = g.hand_of(f.who)
	var other = g.offhand_of(f.who)
	var held: Array = []
	if h != null:
		held.append(h.name)
	if other != null:
		held.append(other.name)
	var out: Array = []
	if not held.is_empty():
		var price: float = maxf(1, T.dropCost) * held.size()
		out.append({"type": "clear", "label": "Drop %s for kung fu" % " + ".join(held), "cost": price, "ok": f.atb >= price})
	if R.working_arms(f) <= 0:
		return out
	if other != null and R.grip_ok(f):
		var price: float = maxf(1, T.dropCost)
		out.append({"type": "swap", "label": "Ready " + other.name, "cost": price, "ok": f.atb >= price})
	if g.sword_sheathed(f.who) and not g.holds_sword(f.who):
		var drops: Array = []
		if h != null and (other != null or g.two_handed(h) or R.working_arms(f) == 1):
			drops.append("hand")
		if other != null and R.working_arms(f) == 1:
			drops.append("offhand")
		var price: float = maxf(1, T.drawCost) + maxf(1, T.dropCost) * drops.size()
		var names: Array = []
		for slot in drops:
			names.append(h.name if slot == "hand" else other.name)
		var label := "Draw sword" if names.is_empty() else "Drop %s and draw sword" % " + ".join(names)
		out.append({"type": "draw", "label": label, "cost": price, "ok": f.atb >= price, "drops": drops})
	return out


func prepare(f, action: String) -> bool:
	for o in preparations(f):
		if o.type != action or not o.ok:
			continue
		var g = f.gear
		var d = f.who
		if action == "clear":
			for slot in ["hand", "offhand"]:
				g.combat_drop(d, slot)
		elif action == "swap":
			g.swap_hands(d)
		else:
			for slot in o.drops:
				g.combat_drop(d, slot)
			if g.hand_of(d) != null:
				g.offhands[d.id] = g.hands[d.id]
				g.hands.erase(d.id)
			g.draw_sword(d)
		f.atb -= o.cost
		R.refresh_weapon(f)
		say("%s · %s (-%d ATB)" % [f.name, o.label, o.cost], "move")
		return true
	return false


func legal_strike(f, kind: String) -> bool:
	if kind == "tool":
		return not R.tool_move(f).is_empty() and mode != "spar"
	if f.gear == null:
		return true
	if kind in ["sword", "sever", "disarm"]:
		return R.has_sword(f)
	return kind != "kungfu" or R.empty_hands(f)


## Late arrivals use the same evidence in the temple and on the battle screen.
## A slow final approach behind a distracted beast earns initiative, never a free hit.
func arrive(f, beast) -> void:
	var d = f.who
	if entrants.has(d.id):
		f.atb = 0.0
		f.entry = {"returning": true, "atb": 0.0}
		say("%s returns to the fight." % f.name, "move")
		return
	entrants[d.id] = true
	var pace: int = d.approach_pace(d.sim.steps)
	var aware: bool = d.map.in_view(d.tile, beast.tile) and d.limb("eyes") < 0.5
	var ready: bool = R.has_sword(f)
	var full: bool = not ready and not R.empty_hands(f)
	var surprise := false
	if aware and pace == 1 and not full and tick - last_beast_strike <= T.ticksPerMinute:
		var marked: bool = beast.brain != null and d.id in [beast.brain.target_id, beast.brain.angry_at]
		for other in fighters:
			if marked or not other.alive() or other.gear == null or other.who.id != last_beast_target:
				continue
			var focus := Vector2(other.who.tile - beast.tile)
			var approach := Vector2(d.tile - beast.tile)
			surprise = focus.dot(approach) < 0.0
			break
	var training: float = clampf(f.stats.stance, 0, 1) * 30.0
	var equipment := 20.0 if ready else (-10.0 if full else 0.0)
	var haste := 8.0 * clampi(pace - 1, 0, 4)
	var condition: float = d.health() * (0.4 + 0.6 * clampf(d.energy, 0, 1)) * (1.0 - 0.3 * d.worst_leg())
	var base := 15.0 + training + equipment + (15.0 if aware else 0.0) + (25.0 if surprise else 0.0)
	f.atb = clampf(roundf((base - haste) * condition), 0.0, minf(f.cap, T.attackCost))
	f.entry = {"pace": pace, "aware": aware, "drawn": ready, "surprise": surprise, "condition": condition, "atb": f.atb}
	var detail := " from behind" if surprise else ""
	say("%s joins%s with %d ATB." % [f.name, detail, f.atb], "move")

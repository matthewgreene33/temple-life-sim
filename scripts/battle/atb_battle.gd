extends RefCounted
## One ATB battle (docs/battle-system-design.md). Rules data and helpers live in atb_rules.gd.
## A GDScript port of tools/battle_sim/engine.js: keep the two in step.
##
## Drive it with step(): it runs until a fighter the player controls must choose something and
## returns {need = "turn", f}, {need = "react", pending}, {need = "done", result} or {need = "tick"}.
## Answer with choose_turn() or choose_reaction().

const R = preload("res://scripts/battle/atb_rules.gd")


var T: Dictionary
var rng := RandomNumberGenerator.new()
var mode := "duel"        # "duel", "spar", "hunt"
var terms := "any"        # "any", "kungfu", "sword"
var fire := false
var fighters: Array = []
var tick := 0
var minute := 0
var events: Array = []    # {t, text, kind, att, target, dmg, miss}
var pending = null        # an attack waiting on a reaction
var wait_turn = null      # a player fighter whose turn it is
var combo_f = null        # a player fighter whose attack just landed with qi to spare: offer the next blow
var result := {}
var queue: Array = []

func _init(o: Dictionary) -> void:
	T = R.default_tuning()
	T.merge(o.get("tuning", {}), true)
	rng.seed = int(o.get("seed", Time.get_ticks_usec()))
	mode = str(o.get("mode", "duel"))
	terms = str(o.get("terms", "any"))
	fire = bool(o.get("fire", false))
	fighters = o.get("fighters", [])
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
			if f.control == "player":
				wait_turn = f
				return {"need": "turn", "f": f}
			ai_turn(f)
			continue
		advance()
		check_end()
	return {"need": "tick"}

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
		f.atb = minf(f.cap, f.atb + R.fill_rate(f, T))
	if tick % int(maxf(1.0, T.ticksPerMinute)) == 0:
		minute += 1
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
	if f.weapon == "sword":
		if f.disarmed:
			out.append({"type": "recover", "label": "Recover sword", "cost": T.recoverCost, "ok": f.atb >= T.recoverCost})
		else:
			out.append({"type": "sword", "label": "Sword attack", "cost": T.attackCost, "ok": R.has_sword(f), "dishonour": terms_block("sword")})
	out.append({"type": "kungfu", "label": "Kung fu", "cost": T.attackCost, "ok": true, "dishonour": terms_block("kungfu")})
	if R.has_sword(f):
		out.append({"type": "sever", "label": "Sever a crippled limb", "cost": T.attackCost,
			"ok": foes(f).any(func(e): return not severable(e).is_empty()), "dishonour": terms_block("sword")})
		out.append({"type": "disarm", "label": "Strike their sword", "cost": T.attackCost,
			"ok": foes(f).any(func(e): return R.has_sword(e)), "dishonour": terms_block("sword")})
	var partners := team_partners(f)
	if f.control == "player" and not friends(f).is_empty():
		out.append({"type": "team", "label": "Offer a team attack", "cost": 0.0, "ok": not partners.is_empty() and f.team == null,
			"why": "" if not partners.is_empty() else "No ally likes you enough"})
	if f.atb >= T.attackCost + 1.0 and f.atb < f.cap:
		out.append({"type": "wait", "label": "Keep charging", "cost": 0.0, "ok": true})
	return out

func team_partners(f) -> Array:
	return friends(f).filter(func(g): return g.kind == "disciple" and g.control != "player" and g.affection >= T.teamAffection and g.team == null)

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
	if mode == "duel" and terms != "any" and t in ["sword", "kungfu", "sever", "disarm"]:
		if (terms == "kungfu" and t != "kungfu") or (terms == "sword" and t == "kungfu"):
			f.dishonour += 1
			say("%s breaks the duel's terms! Everyone saw it. (A crime under temple law.)" % f.name, "crime")
	f.atb -= T.attackCost
	if f.control == "player" and f.atb >= T.attackCost:
		combo_f = f     # once this blow is done, they may chain another (or pass and keep the qi)
	declare(f, c)

## Declare an attack; pause for any reaction the player can make.
func declare(att, c: Dictionary) -> void:
	var kind: String = c["type"]
	var move = c.get("move", null)
	var area: bool = c.get("area", false)
	if att.kind == "beast":
		kind = "beast"
	var team = att.team["partner"] if att.team != null and not att.team.get("waiting", true) else null
	var targets: Array = foes(att) if area else [c["target"]]
	queue = []
	for def in targets:
		var part = c.get("part", null)
		if area:
			part = pick(R.parts_of(def, "body") + R.parts_of(def, "leg") + R.parts_of(def, "arm"))
			if part == null:
				part = def.parts[0]
		var roll: float = 1.0 + T.dmgRoll * (rng.randf() + rng.randf() - 1.0)
		var hidden: bool = rng.randf() * 100.0 < T.hiddenChance
		var blind: bool = rng.randf() * 100.0 < T.blindSpotChance
		queue.append({"att": att, "def": def, "part": part, "kind": kind, "move": move, "area": area, "team": team,
			"roll": roll, "hidden": hidden, "blind": blind, "sever": kind == "sever", "disarm": kind == "disarm"})
	var t0 = targets[0]
	var ev := {"att": att.id, "def": t0.id, "team": team.id if team != null else 0, "area": area, "move": move}
	var pn: String = c["part"]["name"] if c.get("part") != null else "body"
	if team != null:
		say("TEAM ATTACK! %s and %s strike together at %s's %s!" % [att.name, team.name, t0.name, pn], "team", ev)
	elif area:
		say("%s %s the whole line!" % [att.name, move.get("verb", "hits")], "attack", ev)
	elif kind == "beast":
		say("%s %s %s, aiming at the %s." % [att.name, move.get("verb", "attacks"), t0.name, pn], "attack", ev)
	elif kind == "disarm":
		say("%s strikes at %s's sword." % [att.name, t0.name], "attack", ev)
	elif kind == "sever":
		say("%s swings to sever %s's %s." % [att.name, t0.name, pn], "attack", ev)
	else:
		say("%s %s at %s's %s." % [att.name, "slashes" if kind == "sword" else "strikes", t0.name, pn], "attack", ev)
	next_in_queue()

func next_in_queue() -> void:
	while not queue.is_empty():
		var a: Dictionary = queue.pop_front()
		if not a["def"].alive():
			continue
		a["options"] = reactions(a["def"], a)
		a["guards"] = guards(a)
		if a["def"].control == "player" or a["guards"].any(func(g): return g["f"].control == "player"):
			pending = a
			return
		resolve(a, ai_reaction(a))
	check_end()

## [{type, label, cost, ok, chance}]
func reactions(def, a: Dictionary) -> Array:
	var out: Array = []
	var bx: float = 1.0 + T.blindSpotCost if a.get("blind", false) else 1.0
	var dodge_cost: float = roundf(R.react_cost(def, "footwork", T) * bx)
	var block_cost: float = roundf(R.react_cost(def, "stance", T) * bx)
	var pct: float = clampf(T.dodgeBase + (R.evasiveness(def) - R.precision(a["att"])) * T.dodgeStatScale - R.crippled_legs(def) * T.dodgeLegPenalty, 5.0, 95.0)
	out.append({"type": "dodge", "label": "Dodge roll", "cost": dodge_cost, "ok": def.atb >= dodge_cost, "chance": pct})
	if def.kind == "beast" or R.working_arms(def) > 0:
		out.append({"type": "block", "label": "Block", "cost": block_cost, "ok": def.atb >= block_cost})
	if R.has_sword(def) and a["kind"] in ["sword", "sever", "disarm"]:
		out.append({"type": "deflect", "label": "Deflect", "cost": block_cost, "ok": def.atb >= block_cost})
	out.append({"type": "take", "label": "Take the hit", "cost": 0.0, "ok": true})
	return out

func guards(a: Dictionary) -> Array:
	if a["area"]:
		return []
	var out: Array = []
	for g in friends(a["def"]):
		if g.kind == "disciple" and R.working_arms(g) > 0 and g.atb >= T.guardCost and not (g.team != null and g.team.get("waiting", false)):
			out.append({"f": g, "cost": T.guardCost})
	return out

func estimate(a: Dictionary) -> float:
	return raw_damage(a["att"], a["def"], a["part"], a["kind"], a["move"], a["team"]) * (T.areaMult if a["area"] else 1.0) * float(a.get("roll", 1.0))

## Damage the defender can read off the blow: the average roll when they can't make it out.
func seen_estimate(a: Dictionary) -> float:
	if a.get("hidden", false):
		var b := a.duplicate()
		b["roll"] = 1.0
		return estimate(b)
	return estimate(a)

## How the coming blow reads to the defender: {tier: "fatal"|"hidden"|"fierce"|"fair"|"wimpy", text, blind}.
## Killing intent shows even on a blow they can't make out. Crits are not counted.
func blow_word(a: Dictionary) -> Dictionary:
	var w := _blow_tier(a)
	w["blind"] = a.get("blind", false)
	if w["blind"]:
		w["text"] += "  It comes at your blind spot: reacting costs %d%% more." % roundi(T.blindSpotCost * 100.0)
	return w

func _blow_tier(a: Dictionary) -> Dictionary:
	if a["disarm"]:
		return {"tier": "fair", "text": "It won't wound, but the sword could fly."}
	var def = a["def"]
	var est := estimate(a)
	var roll := float(a.get("roll", 1.0))
	var part = a["part"]
	var headish: bool = part != null and (part["group"] == "neck" or (part["group"] == "head" and def.kind == "disciple"))
	var part_falls: bool = headish and est >= float(part["hp"])
	if lethal():
		if est >= def.hp or part_falls:
			return {"tier": "fatal", "text": "You sense killing intent! A fatal blow."}
	elif def.kind == "disciple":
		var y: float = T.yieldSpar if mode == "spar" else T.yieldDuel
		if est >= def.hp or (def.hp - est) / maxf(1.0, def.max_hp) < y or part_falls:
			return {"tier": "fatal", "text": "A finishing blow! It would end the fight for you."}
	elif est >= def.hp:
		return {"tier": "fatal", "text": "A finishing blow!"}
	if a.get("hidden", false):
		return {"tier": "hidden", "text": "You can't make out much about it."}
	if roll >= T.fierceRoll:
		return {"tier": "fierce", "text": "A fierce blow!"}
	if roll <= T.wimpyRoll:
		return {"tier": "wimpy", "text": "A wimpy blow."}
	return {"tier": "fair", "text": "A fair blow."}

func choose_reaction(r: Dictionary) -> void:
	var a = pending
	pending = null
	if a == null:
		return
	resolve(a, r)
	next_in_queue()

func ai_reaction(a: Dictionary) -> Dictionary:
	var def = a["def"]
	var threat := seen_estimate(a) / maxf(1.0, def.hp)
	# A blow that would finish them is always worth answering.
	if blow_word(a)["tier"] == "fatal":
		threat = maxf(1.0, threat)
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
		base = (T.kungfuDamage if kind == "kungfu" else T.swordDamage) * (0.6 + att.stats.fighting * (T.fightingScale - 0.6)) \
			* (1.0 + att.stats.striking * T.strikingDmg) * (1.0 + att.realm * T.realmDamage)
		if att.parts.any(func(p): return p["group"] == "arm" and (p["crippled"] or p["severed"])):
			base *= T.crippledArmMult
	if part != null and part["group"] == "neck":
		base *= T.neckMult
	if part != null and part["group"] == "head":
		base *= T.headMult
	if def.kind == "beast":
		base *= 1.0 - minf(0.6, def.armor)
		if att.kind != "beast" and att.realm < T.beastRealmGap and part != null and part["group"] != "eye":
			base *= pow(T.hideMult, T.beastRealmGap - att.realm)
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
	var target = def
	var reaction: String = r.get("type", "take")
	if reaction != "take" and def.team != null and def.team.get("waiting", false):
		cancel_team(def, "%s breaks off to defend. The team attack is lost." % def.name)
	if reaction == "guard":
		var g = r["guard"]
		g.atb -= T.guardCost
		target = g
		say("%s throws themself in the way to guard %s!" % [g.name, def.name], "guard", {"guard": g.id})
		reaction = "block"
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
		hit_part = roll(R.odds_table(att, def, part, T, T.severBonusAim if a["sever"] else 0.0))
	if hit_part == null:
		say("%s misses %s completely." % [att.name, def.name], "miss", {"target": def.id, "miss": true})
		return
	if hit_part != part and not a["area"]:
		say("Missed the %s, but hit the %s!" % [part["name"], hit_part["name"]], "stray")
	var crit_x := 1.0
	if reaction == "dodge":
		if rng.randf() * 100.0 < float(_option(a, "dodge").get("chance", 0.0)):
			say("%s rolls clear!" % target.name, "dodge", {"target": target.id, "miss": true})
			return
		crit_x = T.dodgeFailCritX
		say("%s dodges too late!" % target.name, "dodge")
	var dmg: float = raw_damage(att, target, hit_part, a["kind"], a["move"], a["team"]) * (T.areaMult if a["area"] else 1.0) * float(a.get("roll", 1.0))
	var crit := false
	if reaction == "block" or reaction == "deflect":
		var swordish: bool = a["kind"] in ["sword", "sever"]
		var m: float = T.deflectMult if reaction == "deflect" else (T.blockVsSwordMult if swordish else T.blockMult)
		dmg *= m * (1.0 - target.stats.stance * T.stanceBlockBonus)
		say("%s %s." % [target.name, "deflects" if reaction == "deflect" else "blocks"], "block", {"target": target.id})
	elif rng.randf() * 100.0 < (T.critBase + R.precision(att) * T.critStriking) * crit_x:
		crit = true
		dmg *= T.critMult
	dmg = maxf(1.0, roundf(dmg))
	if a["sever"] and hit_part == part and part["crippled"] and reaction != "block" and reaction != "deflect":
		damage(att, target, hit_part, dmg, {"kind": a["kind"]})
		sever(att, target, hit_part)
		return
	damage(att, target, hit_part, dmg, {"kind": a["kind"], "crit": crit})
	var mv = a["move"]
	if mv != null and str(mv.get("effect", "")) == "stun" and target.alive() and reaction != "block":
		target.atb = maxf(0.0, target.atb - T.stunAtb)
		say("%s is stunned (-%d ATB)." % [target.name, int(T.stunAtb)], "effect")
	if R.has_sword(target) and reaction != "block" and reaction != "deflect" and target.alive():
		if rng.randf() * 100.0 < (T.disarmOnCrit if crit else T.disarmOnHit):
			disarm(target, "The blow knocks %s's sword away!" % target.name)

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
	f.hp = maxf(0.0, f.hp - dmg)
	f.taken += dmg
	if att != null:
		att.dealt += dmg
	if not o.get("fire", false):
		var extra := " (+%d%% to the limb)" % int(roundf((limb_x - 1.0) * 100.0)) if limb_x > 1.0 else ""
		say("%s's %s takes %d%s.%s" % [f.name, part["name"], int(dmg), extra, " CRITICAL!" if o.get("crit", false) else ""],
			"crit" if o.get("crit", false) else "hit", {"target": f.id, "dmg": int(dmg), "att": att.id if att != null else 0})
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
	if part["group"] == "neck" or (part["group"] == "head" and f.kind == "disciple"):
		if lethal():
			kill(f, "The neck blow is fatal." if part["group"] == "neck" else "The head blow is fatal.")
		else:
			out_of(f, "yields", "%s staggers, clutching the %s, and yields." % [f.name, part["name"]])
	if f.kind == "beast" and part["group"] == "eye":
		f.lost_eye = true
	if f.kind == "beast" and part["kind"] == "head" and f.parts.filter(func(p): return p["kind"] == "head").all(func(p): return p["crippled"] or p["severed"]):
		kill(f, "Its last head falls still.")
	if part["group"] == "arm" and f.kind == "disciple" and R.working_arms(f) == 0 and f.weapon == "sword" and not f.disarmed:
		f.disarmed = true
		say("With no working arm, %s drops the sword." % f.name, "disarm")

func sever(att, f, part: Dictionary) -> void:
	part["severed"] = true
	part["hp"] = 0.0
	att.severed_count += 1
	say("%s SEVERS %s's %s! It is gone for good." % [att.name, f.name, part["name"]], "sever", {"target": f.id})
	if f.kind == "beast" and part["group"] == "eye":
		f.lost_eye = true
	check_fighter(f)

func disarm(f, text: String) -> void:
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
	if f.kind == "disciple" and not lethal():
		var y: float = T.yieldSpar if mode == "spar" else T.yieldDuel
		if f.hp / f.max_hp < y:
			out_of(f, "yields", "%s raises a hand and yields." % f.name)

func kill(f, text: String) -> void:
	out_of(f, "dead", "%s %s is dead." % [text, f.name])

func out_of(f, why: String, text: String) -> void:
	if not f.alive():
		return
	f.out = why
	say(text, "death" if why == "dead" else "out", {"target": f.id, "out": why})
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
	var c := ai_choice(f)
	if c["type"] == "wait":
		return
	if f.kind == "beast":
		f.atb -= T.attackCost
		declare(f, c)
		return
	do_turn(f, c)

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
	fs.sort_custom(func(a, b): return a.hp / a.max_hp < b.hp / b.max_hp)
	var tgt = fs[0] if rng.randf() < 0.7 else pick(fs)
	if f.prefer != null and fs.has(f.prefer):
		tgt = f.prefer      # the one it is angry with, or came for (live Seasons only)
	if f.kind == "beast":
		var usable: Array = f.moves.filter(func(m): return str(m.get("needs", "")) == "" or f.parts.any(func(p): return p["kind"] == m["needs"] and not p["crippled"] and not p["severed"]))
		var move = pick(usable) if not usable.is_empty() else {"name": "thrash", "verb": "thrashes at", "power": 0.8}
		var area: bool = str(move.get("needs", "")) in ["body", "tail", "wing"] and fs.size() > 1 and rng.randf() * 100.0 < T.areaChance
		return {"type": "beast", "move": move, "area": area, "target": tgt, "part": ai_aim(f, tgt)}
	if f.weapon == "sword" and f.disarmed:
		if f.blade == "flying":
			return {"type": "kungfu", "target": tgt, "part": ai_aim(f, tgt)}
		if not (mode == "duel" and terms == "kungfu") and rng.randf() < 0.6 and f.atb >= T.recoverCost:
			return {"type": "recover"}
	var sword_ok := R.has_sword(f) and not (mode == "duel" and terms == "kungfu")
	var kf_ok := not (mode == "duel" and terms == "sword" and R.has_sword(f))
	if sword_ok:
		var sev := severable(tgt)
		if not sev.is_empty() and rng.randf() < 0.6:
			return {"type": "sever", "target": tgt, "part": pick(sev)}
		if R.has_sword(tgt) and rng.randf() < 0.12:
			return {"type": "disarm", "target": tgt, "part": tgt.parts[0]}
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
		if not eyes.is_empty() and rng.randf() < 0.45:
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

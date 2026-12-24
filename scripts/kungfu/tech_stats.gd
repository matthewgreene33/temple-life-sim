extends RefCounted
## What a technique does in a fight, in numbers a player can plan with (docs/kungfu.md).
##
## Each one has a type (which reaction it beats), an effect (a condition it puts on somebody) and
## often something it is best against, so one technique sets up another. All of it is read from the
## pieces, so a technique made at the bench or saved long ago follows the same rules.
##
## This file knows nothing about the battle around it. The fight calls it and shows card().

const Data = preload("res://scripts/kungfu/kungfu_data.gd")

## dodge: added to the defender's chance to dodge. block, deflect: how much more of the blow gets through.
const TYPES := {
	"swift": {"name": "Swift", "dodge": -20.0, "block": 0.65, "deflect": 0.65, "text": "hard to dodge, easy to block"},
	"heavy": {"name": "Heavy", "dodge": 20.0, "block": 1.6, "deflect": 1.6, "text": "goes through a block, easy to dodge"},
	"twisting": {"name": "Twisting", "dodge": 0.0, "block": 1.0, "deflect": 1.6, "text": "slips round a deflect"},
	"steady": {"name": "Steady", "dodge": 0.0, "block": 1.0, "deflect": 1.0, "text": "no reaction is better than another"},
}
## They last through the target's next turn, and bleeding through three.
const CONDITIONS := {
	"off_balance": {"name": "Off balance", "turns": 2, "text": "easier to hit (+%d) and worse at dodging (-%d)"},
	"slowed": {"name": "Slowed", "turns": 2, "text": "their bar fills %d%% slower"},
	"bleeding": {"name": "Bleeding", "turns": 3, "text": "loses %d%% of full health at the start of each of three turns"},
	"guard_broken": {"name": "Guard broken", "turns": 2, "text": "%d%% more gets through a block or a deflect"},
}
const OFF_BALANCE := 12.0
const SLOWED := 0.3
const BLEEDING := 0.03
const BLEEDING_BEAST := 0.01      # a hall-sized body has a lot of blood in it
const GUARD_BROKEN := 0.5
const BEST := 0.35
const BEST_TEXT := {"off_balance": "someone off balance", "slowed": "someone slowed", "bleeding": "someone bleeding",
	"guard_broken": "a broken guard", "unhurt": "someone unhurt", "hurt": "someone badly hurt"}
const UNHURT := 0.9
const HURT := 0.4
const POWER := [1.0, 1.0, 1.0, 1.25, 1.5]      # Earth and Heaven effects bite harder
const GROUPS := {"leg": "legs", "arm": "arms"}


static func type_of(t: Dictionary) -> String:
	return str(Data.row("strikes", str(t.get("strike", ""))).get("type", "steady"))


## The condition it causes: its qi's, or else the strike's own.
static func effect_of(t: Dictionary) -> String:
	return str(Data.row("qi", str(t.get("qi", ""))).get("effect", Data.row("strikes", str(t.get("strike", ""))).get("effect", "")))


static func best_of(t: Dictionary) -> String:
	return str(Data.row("steps", str(t.get("step", ""))).get("best", ""))


static func power_of(t: Dictionary) -> float:
	return POWER[clampi(int(t.get("tier", 1)), 0, 4)]


# ---------------------------------------------------------------- in a fight

static func has(f, condition: String) -> bool:
	return f.conditions.has(condition)


static func _power(f, condition: String) -> float:
	return float(f.conditions[condition].power) if f.conditions.has(condition) else 0.0


## Is this the moment the technique was made for?
static func is_best(def, t: Dictionary) -> bool:
	match best_of(t):
		"": return false
		"unhurt": return def.hp >= def.max_hp * UNHURT
		"hurt": return def.hp <= def.max_hp * HURT
	return has(def, best_of(t))


## Added to the chance to hit. t may be null for a plain blow.
static func aim(_att, def, t) -> float:
	return OFF_BALANCE * _power(def, "off_balance") + (float(t.get("aim", 0)) if t != null else 0.0)


## Added to the defender's chance to dodge.
static func dodge(def, t) -> float:
	return (float(TYPES[type_of(t)].dodge) if t != null else 0.0) - OFF_BALANCE * _power(def, "off_balance")


## How much more or less a block or a deflect lets through, on top of the ordinary rules.
static func guard(def, t, reaction: String) -> float:
	var x := 1.0 + GUARD_BROKEN * _power(def, "guard_broken")
	if t != null:
		x *= float(TYPES[type_of(t)].get(reaction, 1.0))
	return minf(x, 2.0)       # a guard is never worse than none


## Multiplies the damage of a plain blow.
static func damage(_att, def, t) -> float:
	return 1.0 if t == null else float(t.dmg) * (1.0 + BEST if is_best(def, t) else 1.0)


## A blow has landed: put its effect on them. Returns a line to say, or "". A blocked blow does
## nothing more, except that a heavy one still breaks a guard.
static func landed(_att, def, t, blocked: bool) -> String:
	if t == null or not def.alive():
		return ""
	var e := effect_of(t)
	if e == "" or (blocked and not (e == "guard_broken" and type_of(t) == "heavy")):
		return ""
	var fresh := not has(def, e)
	def.conditions[e] = {"turns": int(CONDITIONS[e].turns), "power": maxf(power_of(t), _power(def, e))}
	if not fresh:
		return ""
	return {"off_balance": "%s is off balance.", "slowed": "%s is slowed.", "bleeding": "%s is bleeding.",
		"guard_broken": "%s's guard is broken."}[e] % def.name


## Their turn begins: what they lose to bleeding, and what wears off. {dmg, text}
static func turn_starts(f) -> Dictionary:
	var out := {"dmg": 0.0, "text": ""}
	if has(f, "bleeding"):
		out.dmg = maxf(1.0, roundf(f.max_hp * (BLEEDING_BEAST if f.kind == "beast" else BLEEDING) * _power(f, "bleeding")))
		out.text = "%s is bleeding (%d)." % [f.name, int(out.dmg)]
	for e in f.conditions.keys():
		f.conditions[e].turns -= 1
		if int(f.conditions[e].turns) <= 0:
			f.conditions.erase(e)
	return out


## Multiplies how fast their bar fills.
static func fill(f) -> float:
	return 1.0 - SLOWED * _power(f, "slowed")


## How much each technique is worth now, for somebody who has to choose: damage for the qi, more when
## this is its moment or when it sets up another they brought.
static func choose(f, foe, techs: Array) -> Array:
	return techs.map(func(t):
		var w: float = damage(f, foe, t) * 100.0 / maxf(50.0, float(t.cost)) * (1.0 + aim(f, foe, t) * 0.008)
		var e := effect_of(t)
		if e != "" and not has(foe, e):
			w += 0.15 * power_of(t)
			if techs.any(func(o): return o.id != t.id and best_of(o) == e):
				w += 0.25
		match type_of(t):
			"heavy":
				w *= 1.15 if has(foe, "off_balance") or foe.atb < 15.0 else 1.0      # they can't get out of its way
			"swift":
				w *= 0.8 + 0.5 * float(foe.stats.get("footwork", 0.3))
		return w)


# ---------------------------------------------------------------- in words

static func effect_text(e: String, power := 1.0) -> String:
	if e == "":
		return ""
	var line: String = CONDITIONS[e].text
	match e:
		"off_balance": return line % [roundi(OFF_BALANCE * power), roundi(OFF_BALANCE * power)]
		"slowed": return line % roundi(SLOWED * power * 100.0)
		"bleeding": return line.replace("%d%%", "%s%%") % String.num(BLEEDING * power * 100.0, 1).trim_suffix(".0")
	return line % roundi(GUARD_BROKEN * power * 100.0)


## Everything worth knowing before you choose it. damage is a percentage of a plain blow.
static func card(t: Dictionary) -> Dictionary:
	var e := effect_of(t)
	var best := best_of(t)
	var c := {"name": str(t.get("name", "")), "type": TYPES[type_of(t)].name, "type_text": TYPES[type_of(t)].text,
		"cost": int(roundf(float(t.cost))), "damage": roundi(float(t.dmg) * 100.0), "aim": roundi(float(t.get("aim", 0))),
		"target": str(Data.row("strikes", str(t.get("strike", ""))).get("aim", "body")),
		"effect": "" if e == "" else str(CONDITIONS[e].name), "effect_text": effect_text(e, power_of(t)),
		"best": "" if best == "" else str(BEST_TEXT[best]), "also": _also(t), "after": _after(t)}
	var lines: Array = ["Damage %d%%, accuracy %+d, %d qi, aimed at the %s." % [c.damage, c.aim, c.cost, c.target],
		"%s: %s." % [c.type, c.type_text]]
	if e != "":
		lines.append("%s: %s." % [c.effect, c.effect_text])
	if best != "":
		lines.append("Best against %s: +%d%% damage." % [c.best, roundi(BEST * 100.0)])
	if c.also != "":
		lines.append("Also %s." % c.also)
	if c.after != "":
		lines.append("Until your next turn: %s." % c.after)
	c.text = "\n".join(PackedStringArray(lines))
	return c


## The things a blow does at once, with no condition to remember.
static func _also(t: Dictionary) -> String:
	var sk := Data.row("strikes", str(t.get("strike", "")))
	var q: Dictionary = Data.row("qi", str(t.get("qi", ""))).get("do", {})
	var out: Array = []
	var qi := -float(sk.get("atb", 0)) - float(q.get("foe_atb", 0))
	if qi > 0.0:
		out.append("knocks %d qi out of them" % int(qi))
	if q.has("steal_atb"):
		out.append("takes %d of their qi for you" % int(q.steal_atb))
	if sk.has("disarm"):
		out.append("has a %d%% chance to disarm when it hits an arm" % roundi(float(sk.disarm) * 100.0))
	if float(sk.get("push", 0)) + float(q.get("push", 0)) >= 2.0:
		out.append("knocks them back")
	return ", ".join(PackedStringArray(out))


## What the stance does for you once the blow is over.
static func _after(t: Dictionary) -> String:
	var h: Dictionary = Data.row("stances", str(t.get("stance", ""))).get("holds", {})
	var out: Array = []
	if h.has("dodge"):
		out.append("+%d to dodge" % int(h.dodge))
	if h.has("guard"):
		out.append("%d%% less damage" % roundi(float(h.guard) * 50.0))
	if str(t.get("flaw", "")) != "":
		var g: String = Data.row("flaws", t.flaw).group
		out.append("your %s left open" % ("%s are" % GROUPS[g] if GROUPS.has(g) else "%s is" % g))
	return ", ".join(PackedStringArray(out))


## What one piece adds at the bench. slot: stance, step, strike, qi or flaw.
static func piece_text(slot: String, id: String) -> String:
	var out: Array = []
	match slot:
		"stance":
			var h: Dictionary = Data.row("stances", id).get("holds", {})
			_plus(out, h)
			if h.has("dodge"):
				out.append("then +%d to dodge" % int(h.dodge))
			if h.has("guard"):
				out.append("then %d%% less damage taken" % roundi(float(h.guard) * 50.0))
		"step":
			var r := Data.row("steps", id)
			var d: Dictionary = r.get("do", {})
			_plus(out, d)
			if float(d.get("cost", 0)) < 0.0:
				out.append("costs %d less qi" % -int(d.cost))
			if r.has("best"):
				out.append("best against %s" % BEST_TEXT[r.best])
		"strike":
			var r := Data.row("strikes", id)
			out = ["%d%% damage" % roundi(float(r.dmg) * float(r.get("hits", 1)) * 100.0), str(TYPES[r.type].name).to_lower()]
			if str(r.effect) != "":
				out.append(str(CONDITIONS[r.effect].name).to_lower())
			out.append("at the %s" % r.aim)
		"qi":
			var r := Data.row("qi", id)
			_plus(out, r.get("do", {}))
			if r.has("effect"):
				out.append(str(CONDITIONS[r.effect].name).to_lower())
			out.append("%d more qi" % int(r.cost) if int(r.cost) > 0 else "keeps the strike's own effect")
		"flaw":
			var g: String = Data.row("flaws", id).group
			out = ["%s left open" % GROUPS.get(g, g)]
	return ", ".join(PackedStringArray(out))


static func _plus(out: Array, d: Dictionary) -> void:
	if d.has("dmg"):
		out.append("+%d%% damage" % roundi(float(d.dmg) * 100.0))
	if d.has("aim"):
		out.append("+%d accuracy" % int(d.aim))

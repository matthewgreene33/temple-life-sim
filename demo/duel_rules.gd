extends RefCounted
## Rules for the combat demo (demo/README.md). Pure data: no scene, so it can be simulated.
## Not used by the game.

const MAX_HP := 100
const MAX_BREATH := 3

## The three blows. `answer` is the one dodge that beats it; `limb` is what it leaves open.
const BLOWS := {
	"high": {"name": "High claw", "short": "claw", "anim": "claw", "hold": 1, "dmg": 28, "answer": "duck", "limb": "arm"},
	"kick": {"name": "Spinning kick", "short": "kick", "anim": "spin_kick", "hold": 2, "dmg": 22, "answer": "sidestep", "limb": "leg"},
	"sweep": {"name": "Leg sweep", "short": "sweep", "anim": "sweep", "hold": 2, "dmg": 14, "answer": "hop", "limb": "leg"},
}
const DODGES := {"duck": "high", "sidestep": "kick", "hop": "sweep"}
const COUNTER_HEAD := 24
const COUNTER_LIMB := 10

static func fighter(name: String) -> Dictionary:
	return {"name": name, "hp": MAX_HP, "breath": 2, "arm": true, "leg": true, "sweeps": 0, "stumbled": false}

static func can_throw(f: Dictionary, blow: String) -> bool:
	if blow == "high":
		return f.arm
	if blow == "sweep":
		return f.leg
	return true

static func can_defend(f: Dictionary, how: String) -> bool:
	if how == "guard":
		return f.arm and f.breath > 0
	if how == "hop":
		return f.leg
	return true

static func can_feint(f: Dictionary) -> bool:
	return f.breath > 0 and blows(f).size() > 1

static func blows(f: Dictionary) -> Array:
	return BLOWS.keys().filter(func(b): return can_throw(f, b))

static func dodges(f: Dictionary) -> Array:
	return DODGES.keys().filter(func(d): return can_defend(f, d))

## A fighter's own turn begins: they get one breath back.
static func new_turn(f: Dictionary) -> void:
	f.breath = mini(MAX_BREATH, f.breath + 1)

static func catch_breath(f: Dictionary) -> void:
	f.breath = mini(MAX_BREATH, f.breath + 2)

## The blow lands or doesn't. `shown` differs from `real` for a feint.
## Returns {result: "dodged"|"guarded"|"hit", dmg, note, feint}
static func resolve(att: Dictionary, def: Dictionary, real: String, shown: String, how: String) -> Dictionary:
	var feint := shown != real
	if feint:
		att.breath -= 1
	var b: Dictionary = BLOWS[real]
	var out := {"result": "hit", "dmg": b.dmg, "note": "", "feint": feint}
	if how == "guard":
		def.breath -= 1
		out.result = "guarded"
		out.dmg = int(ceil(b.dmg / 3.0))
	elif how != "" and b.answer == how:
		out.result = "dodged"
		out.dmg = 0
	elif real == "kick":
		def.breath = maxi(0, def.breath - 1)
		out.note = "Winded: 1 breath lost."
	elif real == "sweep":
		def.sweeps += 1
		if def.sweeps >= 2 and def.leg:
			def.leg = false
			out.note = "The leg gives out. No more sweep or hop."
		else:
			out.note = "The leg is hurt. One more sweep will break it."
	def.hp = maxi(0, def.hp - int(out.dmg))
	return out

## The free strike after a dodge. where: "head" or "limb" (the one `blow` was thrown with).
static func counter(def: Dictionary, blow: String, where: String) -> Dictionary:
	var limb: String = BLOWS[blow].limb
	if where == "limb" and def[limb]:
		def[limb] = false
		def.hp = maxi(0, def.hp - COUNTER_LIMB)
		var note := "Arm broken: no more high claw, no more guard." if limb == "arm" else "Leg broken: no more sweep, no more hop."
		return {"dmg": COUNTER_LIMB, "note": note}
	def.hp = maxi(0, def.hp - COUNTER_HEAD)
	return {"dmg": COUNTER_HEAD, "note": ""}

# ---------------------------------------------------------------- the opponent

## What the rival throws: {real, shown} or {rest: true}.
static func ai_attack(rng: RandomNumberGenerator, me: Dictionary, foe: Dictionary) -> Dictionary:
	if me.breath == 0 and rng.randf() < 0.65:
		return {"rest": true}
	var can := blows(me)
	var real: String = can[rng.randi() % can.size()]
	if foe.leg and foe.sweeps == 1 and "sweep" in can and rng.randf() < 0.4:
		real = "sweep"
	var shown := real
	if can_feint(me) and rng.randf() < 0.4:
		var others := can.filter(func(x): return x != real)
		shown = others[rng.randi() % others.size()]
	return {"real": real, "shown": shown}

## How the rival answers what they see. A foe with no breath can't be faking, and they know it.
static func ai_defend(rng: RandomNumberGenerator, me: Dictionary, foe: Dictionary, shown: String) -> String:
	var dodge: String = BLOWS[shown].answer
	var could_fake := can_feint(foe)
	if can_defend(me, "guard") and could_fake and rng.randf() < 0.4:
		return "guard"
	if can_defend(me, dodge) and rng.randf() < (0.65 if could_fake else 0.85):
		return dodge
	if can_defend(me, "guard"):
		return "guard"
	var all := dodges(me)
	return all[rng.randi() % all.size()]

static func ai_counter(rng: RandomNumberGenerator, def: Dictionary, blow: String) -> String:
	if def.hp <= COUNTER_HEAD or not def[BLOWS[blow].limb]:
		return "head"
	return "limb" if rng.randf() < 0.5 else "head"

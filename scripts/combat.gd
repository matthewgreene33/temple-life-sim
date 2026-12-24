extends RefCounted
## Combat in the live Season: grudge duels, friendly sparring and beast fights.
## Every fight is an ATB battle (scripts/battle/live_battle.gd over atb_battle.gd, the rules of
## docs/battle-system-design.md), stepped one battle minute per game minute, with the result
## written back onto the real people and beast each minute. When you fight, the battle view
## (battle_sim_screen.gd) runs it instead and hands the outcome back. exchange() (one blow, the
## older rules) is still how a hunting beast lashes out at bystanders who are not fighting it.

const Why = preload("res://scripts/why/why.gd")
const Beast = preload("res://scripts/beast.gd")
const MA = preload("res://scripts/martial_arts.gd")
const Encounter = preload("res://scripts/beast_encounter.gd")
const BD = preload("res://scripts/beast_data.gd")
const TempleMap = preload("res://scripts/temple_map.gd")
const BladeForge = preload("res://scripts/items/blade_forge.gd")
const LiveBattle = preload("res://scripts/battle/live_battle.gd")

const DUEL_START := 960      # Hour of the Monkey, 4:00 p.m.
const DUEL_END := 1010
const MAX_ROUNDS := 60   # battle minutes before a duel or spar is called a draw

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
var beast_battle = null         # live_battle.gd: everyone fighting the beast now, or null
var replayed_hunt = null        # the beast a loaded save's journal is fighting in the battle view
var pending_duels: Array = []   # duel events for future days
var duel_count := 0
var encounter = null            # beast_encounter.gd: omens, sealing, taming, bargaining, trophies
var _guard := {}                # fighters with a raised guard this round (the "guard" effect)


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

func step(_m: float) -> void:
	_round()   # main.gd steps the sim in whole game minutes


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
	if "limbs" in f:
		e -= 0.12 * f.worst_leg()   # a bad leg can't step out of the way
	if "style" in f:
		e += float(f.style.get("guard", 0.0))
	if _guard.has(f.get_instance_id()):
		e += 0.15
	var bd = _blade_data(f)
	if bd != null:
		e += bd.evasion   # nine tassels, a shadow that clings to the blade
	return e


# ---------------------------------------------------------------- legendary blades in a fight

## The blade.gd behind someone's legendary blade, or null.
func _blade_data(f):
	if f.has_method("wielded_blade"):
		var held = f.wielded_blade()
		return held.get("data") if held != null else null
	if not ("blade" in f) or f.blade == null or not (f.blade is Dictionary):
		return null
	return f.blade.get("data", null)


## What a blade's banes look at (blade.gd bane_check).
func _bane_ctx(att, def) -> Dictionary:
	var m: float = sim.minute_of_day()
	var ctx := {"day": m > 360.0 and m < 1110.0, "today": sim.day()}
	if sim.get("weather") != null:
		ctx["rain"] = sim.weather.is_raining()
	if def is Beast:
		ctx["target_phase"] = def.phase
		ctx["target_kind"] = BD.BASES[def.base_id]["name"]
	elif "style" in def:
		ctx["target_phase"] = str(def.style.get("element", ""))
	if att.has_method("tv"):
		ctx["honesty"] = att.tv("honesty")
		ctx["kindness"] = att.tv("kindness")
	return ctx


## A blow struck with a legendary blade: its hidden banes may weaken it (and be seen for the first
## time), and a beast it carries the weakness for flinches from it (great-beasts.md §2f, found by
## watching). Returns the damage multiplier.
func _blade_blow(att, def, move: Dictionary, bd) -> float:
	var mult := 1.0
	var bc: Dictionary = bd.bane_check(_bane_ctx(att, def))
	if float(bc["mult"]) < 1.0:
		mult *= float(bc["mult"])
		if bd.learn_bane(str(bc["bane"])):
			sim.log_event("%s's blade, %s, %s. Nobody knew it did that." % [att.label(), bd.blade_name, bd.BANES[bc["bane"]]["flinch"]], true)
	if def is Beast:
		for w in move.get("counters", []):
			if def.weaknesses.has(w) and BD.WEAKNESSES.has(w):
				mult *= float(BD.WEAKNESSES[w]["mult"])
				if encounter != null and encounter.lore.has(def.seed_value) and not encounter.lore[def.seed_value]["known"].has(w):
					sim.log_event("The %s %s as %s bites!" % [def.beast_name, BD.WEAKNESSES[w]["flinch"], bd.blade_name], true)
					encounter.learn(def, w, "watching %s strike it" % bd.blade_name, att)
				break
	return mult


## Blades are worn part by part, the way beasts are hurt: hard hides chip edges, a parried claw
## snaps a tip. The look on the wielder's back follows.
func _blade_wear(d, bd, amount: float, by: String) -> void:
	var res: Dictionary = bd.wear(rng, amount, "", by)
	if res.is_empty():
		return
	var held = d.wielded_blade() if d.has_method("wielded_blade") else d.blade
	var lk = held.get("look", null) if held != null else null
	if lk is Dictionary:
		lk["broken"] = bd.broken_parts()
		lk["chipped"] = bd.chipped_parts()
		lk["snapped"] = bd.is_broken()
	if not res["broke"]:
		return
	if str(res["text"]) != "":
		sim.log_event(str(res["text"]), true)
	if d.has_method("add_memory"):
		d.add_memory("%s was damaged fighting %s." % [bd.blade_name, by], 0.5)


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
	if move_override.is_empty() and "limbs" in att and _lost_turn(att, def, kind):
		return
	var move: Dictionary = move_override
	if move.is_empty():
		move = _maneuver(att, def)
	if move.is_empty():
		move = att.pick_move(rng)
	if move.has("wrestle"):
		_wrestle(att, def, kind, move)
		return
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
		blow.emit({"att": att, "def": def, "kind": kind, "move": move, "hit": false, "near": roll - chance < 0.08, "how": _miss_how(def)})
		return
	var amount: float = 0.07 * float(move["power"]) * (0.6 + att.combat_skill()) * rng.randf_range(0.7, 1.3)
	if "limbs" in att:
		# A hurt arm hits softer; a hurt leg kicks softer.
		var kick: bool = "kick" in str(move.get("verb", "")) or "kick" in str(move.get("name", "")) or str(move.get("aim", "")) == "leg"
		amount *= 1.0 - 0.45 * (att.worst_leg() if kick else att.worst_arm())
	var limb_part := ""
	var limb_line := ""
	if kind == "spar":
		amount *= 0.4
	if att is Beast:
		amount *= 1.0 - 0.12 * att.seal_quarters()   # talismans on its hide weaken its blows
	var att_blade = _blade_data(att) if move.get("blade", false) else null
	if att_blade != null and kind != "spar":
		amount *= _blade_blow(att, def, move, att_blade)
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
		# Hard hides and plates chip blades.
		if att_blade != null and rng.randf() < 0.05 + float(def.armor) * 0.3:
			_blade_wear(att, att_blade, 0.2 + float(def.armor), "the " + def.beast_name)
		if att_blade != null and def.is_down():
			att_blade.feed(sim.day())
			att_blade.on_event("kill_beast", att.id)
	elif att is Beast:
		var p: float = MA.phase_mult(move.get("element", ""), def.style.get("element", "") if "style" in def else "")
		dealt = def.take_hit(move["dmg"], amount * p)
		limb_part = _part_for(move)
		limb_line = def.hurt_limb(limb_part, dealt * 2.0, _struck_by(att)) if "limbs" in def else ""
		if move.get("poison", false):
			dealt += def.take_hit("internal", amount * 0.3)
		# A legendary blade raised to meet the blow takes some of it.
		var def_blade = _blade_data(def)
		if def_blade != null and rng.randf() < 0.06:
			_blade_wear(def, def_blade, 0.3 + float(move.get("power", 1.0)) * 0.2, "the " + att.beast_name)
		# A beast does not stop at Down. The worse the wounds, the likelier it finishes them.
		if def.is_down() and not def.get("dead") and def.has_method("die"):
			if rng.randf() < 0.15 + 0.6 * maxf(0.0, def.raw_wounds() - 1.0):
				def.die("beast", att)
		if encounter != null:
			encounter.on_beast_hit(att, def)
	else:
		var p2: float = MA.phase_mult(move.get("element", ""), def.style.get("element", "") if "style" in def else "")
		dealt = def.take_hit(move["dmg"], amount * p2)
		if "limbs" in def:
			limb_part = _part_for(move)
			limb_line = def.hurt_limb(limb_part, dealt * (1.6 if limb_part == "eyes" else 2.2), _struck_by(att))
	if limb_part != "" and part_txt == "" and "LIMB_NAMES" in def:
		part_txt = " on the %s" % def.LIMB_NAMES.get(limb_part, limb_part)
	if limb_line != "":
		sim.log_event(_cap(limb_line) + "!", true)
		_drop_if_broken(def)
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
		"stunned": def.stunned > 0, "downed": def.is_down(), "limb": limb_part, "limb_line": limb_line})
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


# ---------------------------------------------------------------- the body (Dwarf Fortress-style wrestling)

const WRESTLE_FAMILIES := ["fist", "palm", "leg"]


## Where a strike lands on a person: the move's aim if it has one, else anywhere.
func _part_for(move: Dictionary) -> String:
	match str(move.get("aim", "")):
		"head":
			return "head"
		"eye":
			return "eyes" if rng.randf() < 0.6 else "head"
		"leg":
			return "leg_l" if rng.randf() < 0.5 else "leg_r"
		"body":
			return "torso"
	var r := rng.randf()
	if r < 0.35:
		return "torso"
	if r < 0.55:
		return "head"
	if r < 0.85:
		return "arm_l" if rng.randf() < 0.5 else "arm_r"
	return "leg_l" if rng.randf() < 0.5 else "leg_r"


func _miss_how(def) -> String:
	if def is Beast:
		return "dodge"
	var r := rng.randf()
	if sim.get("gear") != null and sim.gear.holds_sword(def) and r < 0.4:
		return "parry"
	if r < 0.7:
		return "block" if r >= 0.4 else "dodge"
	return "dodge"


## A broken sword arm can't hold the sword.
func _drop_if_broken(d) -> void:
	if not ("limbs" in d) or d.limb("arm_r") < 0.8:
		return
	if sim.get("gear") != null and sim.gear.holds_sword(d) and sim.gear.hand_of(d) != null:
		sim.gear.drop(d, "hand")
		sim.log_event("%s's sword clatters to the ground." % d.label(), true)


## Old injuries cost turns: a battered head makes you dizzy, cracked ribs wind you, a bad leg
## trips you, and someone's grip has to be broken before you can strike.
func _lost_turn(att, def, kind: String) -> bool:
	var why := ""
	var line := ""
	var h: float = att.limb("head")
	if att.held_by != null and (not is_instance_valid(att.held_by) or att.held_by.is_down() or att.held_by.fight == null):
		att.held_by = null
	if att.held_by != null and att.held_by == def:
		var esc: float = 0.3 + 0.35 * float(att.skills.get("strength", 0.0)) - 0.25 * float(def.skills.get("strength", 0.0)) - 0.3 * att.worst_arm()
		if rng.randf() < clampf(esc, 0.1, 0.8):
			att.held_by = null
			why = "free"
			line = "%s wrenches free of %s's grip" % [att.label(), def.label()]
		else:
			why = "held"
			line = "%s struggles in %s's grip" % [att.label(), def.label()]
	elif h > 0.2 and rng.randf() < clampf((h - 0.2) * 0.9, 0.0, 0.55):
		why = "dizzy"
		line = "%s reels, dizzy from that blow to the head" % att.label()
	elif att.limb("torso") > 0.45 and rng.randf() < 0.18:
		why = "winded"
		line = "%s doubles over, too winded to strike" % att.label()
	elif att.worst_leg() > 0.6 and rng.randf() < 0.15:
		why = "stumbles"
		line = "%s stumbles on the bad leg" % att.label()
	if why == "":
		return false
	if kind == "duel" or why in ["dizzy", "free"]:
		sim.log_event("%s." % line, true)
	blow.emit({"att": att, "def": def, "kind": kind, "move": {"name": why}, "hit": false, "skip": why, "line": line})
	return true


## Sometimes a fighter wrestles instead of striking: grabs, throws, arm locks, eye gouges,
## headbutts and trips. Fists and palms wrestle most; sword-holders hardly at all.
func _maneuver(att, def) -> Dictionary:
	if att is Beast or def is Beast or not ("limbs" in att) or not ("limbs" in def):
		return {}
	if def.held_by == att:
		var r := rng.randf()
		if r < 0.45:
			return {"wrestle": "throw", "name": "throw", "verb": "throws", "dmg": "bruise", "power": 1.2}
		if r < 0.8:
			return {"wrestle": "lock", "name": "arm lock", "verb": "twists", "dmg": "internal", "power": 0.9}
		def.held_by = null   # let go to strike freely
		return {}
	var fam: String = str(att.style.get("family", "")) if "style" in att else ""
	var p := 0.12 + (0.18 if fam in WRESTLE_FAMILIES else 0.0)
	if sim.get("gear") != null and sim.gear.holds_sword(att):
		p -= 0.08
	if rng.randf() > p:
		return {}
	var r2 := rng.randf()
	if r2 < 0.4:
		return {"wrestle": "grab", "name": "grab", "verb": "grabs", "dmg": "bruise", "power": 0.0}
	if r2 < 0.6 and fam in ["fist", "palm"]:
		return {"wrestle": "gouge", "name": "eye gouge", "verb": "gouges", "dmg": "cut", "power": 0.6}
	if r2 < 0.8:
		return {"wrestle": "headbutt", "name": "headbutt", "verb": "headbutts", "dmg": "bruise", "power": 1.0}
	return {"wrestle": "trip", "name": "leg hook", "verb": "trips", "dmg": "bruise", "power": 0.5}


func _wrestle(att, def, kind: String, move: Dictionary) -> void:
	var w: String = move["wrestle"]
	var chance: float = 0.5 + (att.combat_skill() - def.combat_skill()) * 0.5 - _evasion(def)
	chance += {"grab": 0.1, "throw": 0.05, "lock": 0.1, "gouge": -0.12, "headbutt": 0.0, "trip": 0.0}.get(w, 0.0)
	chance = clampf(chance, 0.1, 0.9)
	var A: String = att.label()
	var B: String = def.label()
	if rng.randf() >= chance:
		var miss_line: String = {"grab": "%s grabs for %s and catches only air", "throw": "%s tries to throw %s, but they keep their feet",
			"lock": "%s goes for %s's arm, but they twist loose", "gouge": "%s jabs at %s's eyes and misses",
			"headbutt": "%s lunges with a headbutt; %s ducks", "trip": "%s hooks at %s's leg; they step over it"}[w] % [A, B]
		if w in ["throw", "lock"]:
			def.held_by = null
		if kind == "duel":
			sim.log_event("%s." % miss_line, true)
		blow.emit({"att": att, "def": def, "kind": kind, "move": move, "hit": false, "near": false, "line": miss_line, "how": "dodge"})
		return
	var amount: float = 0.07 * float(move["power"]) * (0.6 + att.combat_skill()) * rng.randf_range(0.7, 1.3) * (1.0 - 0.4 * att.worst_arm())
	if kind == "spar":
		amount *= 0.4
	var dealt := 0.0
	var line := ""
	var limb_line := ""
	var part := ""
	match w:
		"grab":
			def.held_by = att
			part = "arm_l" if rng.randf() < 0.5 else "arm_r"
			line = "%s grabs %s by the %s" % [A, B, def.LIMB_NAMES[part]]
		"throw":
			dealt = def.take_hit("bruise", amount)
			def.held_by = null
			def.stunned = 1
			part = "torso" if rng.randf() < 0.7 else "head"
			limb_line = def.hurt_limb(part, dealt * 2.0 + 0.05, _struck_by(att))
			line = "%s throws %s to the ground" % [A, B]
		"lock":
			part = "arm_r" if rng.randf() < 0.6 else "arm_l"
			dealt = def.take_hit("internal", amount * 0.6)
			limb_line = def.hurt_limb(part, 0.22 + amount * 2.0, _struck_by(att))
			line = "%s twists %s's %s behind their back" % [A, B, def.LIMB_NAMES[part]]
		"gouge":
			part = "eyes"
			dealt = def.take_hit("cut", amount * 0.5)
			limb_line = def.hurt_limb("eyes", 0.3 + amount, _struck_by(att))
			line = "%s jabs a thumb into %s's eye" % [A, B]
		"headbutt":
			part = "head"
			dealt = def.take_hit("bruise", amount)
			limb_line = def.hurt_limb("head", dealt * 2.4, _struck_by(att))
			att.hurt_limb("head", 0.05, "butting heads in a fight")
			line = "%s headbutts %s square on the nose" % [A, B]
		"trip":
			part = "leg_l" if rng.randf() < 0.5 else "leg_r"
			dealt = def.take_hit("bruise", amount)
			def.stunned = 1
			limb_line = def.hurt_limb(part, dealt * 1.5, _struck_by(att))
			line = "%s hooks %s's leg and drops them" % [A, B]
	if kind == "duel" or w in ["throw", "gouge", "lock"] or limb_line != "":
		sim.log_event("%s%s." % [line, (". " + _cap(limb_line)) if limb_line != "" else ""], true)
	if limb_line != "":
		_drop_if_broken(def)
	blow.emit({"att": att, "def": def, "kind": kind, "move": move, "hit": true, "near": false, "dealt": dealt,
		"dmg": move["dmg"], "part": def.LIMB_NAMES.get(part, ""), "limb": part, "note": "", "effect": "wrestle:" + w,
		"stunned": def.stunned > 0, "downed": def.is_down(), "line": line, "limb_line": limb_line})
	if def.is_down():
		def.held_by = null
		sim.log_event("[b]%s is Down![/b]" % B, true)
		def.on_downed(att)


# ---------------------------------------------------------------- one-on-one fights

func start_fight(kind: String, a, b, ev: Dictionary) -> void:
	var f := {"kind": kind, "a": a, "b": b, "yield_at": 0.7 if kind == "spar" else 0.35, "rounds": 0, "event": ev}
	var lb = LiveBattle.new(self, kind, rng.randi())
	lb.add(a, "ally")
	lb.add(b, "enemy")
	f["atb"] = lb
	fights.append(f)
	a.enter_fight(f, b)
	b.enter_fight(f, a)
	# Your own duel or spar plays in the battle view; it hands the result back (end_viewed_fight).
	var me = sim.mode.get("player") if sim.get("mode") != null and sim.mode != null else null
	var bs = sim.get("battle_sim")
	# In watch mode your character fights like anyone else, and the clock runs on.
	if me != null and (a == me or b == me) and not sim.mode.watch and sim.replaying:
		f["viewed"] = sim.mode.has_coming_bout(kind)      # the journal has its result
	elif me != null and (a == me or b == me) and not sim.mode.watch and bs != null and bs.has_method("open_real_fight") and not bs.is_open():
		f["viewed"] = true
		bs.open_real_fight(kind, [me], [b if a == me else a], f)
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
	if f.get("viewed", false):
		return      # the battle view is running it (end_viewed_fight)
	var a = f["a"]
	var b = f["b"]
	var lb = f["atb"]
	lb.step_minute()
	f["rounds"] += 1
	if lb.over() or f["rounds"] >= MAX_ROUNDS:
		var fa = lb.fighter_of(a)
		var fb = lb.fighter_of(b)
		var a_out: bool = fa == null or not fa.alive() or a.is_down()
		var b_out: bool = fb == null or not fb.alive() or b.is_down()
		var winner = null
		var loser = null
		if a_out and not b_out:
			winner = b
			loser = a
		elif b_out and not a_out:
			winner = a
			loser = b
		_end_fight(f, winner, loser)


## The battle view finished your duel or spar: winner_side "ally" (you), "enemy" or "none".
func end_viewed_fight(f: Dictionary, me, winner_side: String) -> void:
	if not fights.has(f):
		return
	f["viewed"] = false
	var other = f["b"] if f["a"] == me else f["a"]
	match winner_side:
		"ally":
			_end_fight(f, me, other)
		"enemy":
			_end_fight(f, other, me)
		_:
			_end_fight(f, null, null)


func _end_fight(f: Dictionary, winner, loser) -> void:
	fights.erase(f)
	var a = f["a"]
	var b = f["b"]
	if f.get("atb") != null:
		f["atb"].conclude()
	a.leave_fight()
	b.leave_fight()
	if f["kind"] == "spar":
		for d in [a, b]:
			d.fighting = minf(1.0, d.fighting + 0.01)
		a.add_affection(b, 0.05, "we sparred")
		b.add_affection(a, 0.05, "we sparred")
		if winner != null:
			sim.log_event("%s wins the spar against %s. Both bow." % [winner.label(), loser.label()], true)
		return

	var ev: Dictionary = f["event"]
	ev["resolved"] = true
	for d in [a, b]:
		d.done_events[ev["id"]] = true
		d.fighting = minf(1.0, d.fighting + 0.02)
	_end_watchers(ev)
	if a.dead or b.dead:
		sim.log_event("The duel ends in a death.", true)
		return
	if f.get("betrayal", false):
		sim.log_event("The duel between %s and %s ends after a broken surrender." % [a.label(), b.label()], true)
		return
	if winner == null:
		sim.log_event("[b]The duel ends in a draw.[/b] %s and %s are both too stubborn to fall." % [a.label(), b.label()], true)
		if sim.chronicle != null:
			sim.chronicle.record("duel_draw", 0.7, [a, b])
		var ra: Dictionary = a.rel_to(b.id)
		var rb: Dictionary = b.rel_to(a.id)
		Why.shift(a, b, "respect", float(ra["respect"]) + 0.15, "we fought a fine duel")
		Why.shift(b, a, "respect", float(rb["respect"]) + 0.15, "we fought a fine duel")
		return
	var yielded := "" if loser.is_down() else " yields"
	sim.log_event("[b]%s wins the duel![/b] %s%s." % [winner.label(), loser.label(), yielded if yielded != "" else " lies in the dust"], true)
	if sim.conversations != null:
		sim.conversations.deeds.duel_over(winner, loser)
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
		Why.shift(winner, loser, "grudge", maxf(0.0, float(r["grudge"]) - 0.4), "I beat them, and that settles it")
		challenger.add_memory("Honour is satisfied.", 0.5)
	else:
		Why.shift(loser, winner, "grudge", maxf(0.0, float(r["grudge"]) - 0.2), "the duel let some of it out")
		Why.shift(loser, winner, "respect", float(r["respect"]) + 0.2, "beat me fairly")
	# The loser may now resent the winner, if they are the proud sort.
	if loser.tv("pride") > 0.7:
		loser.add_grudge(winner, 0.15, "beat me in front of everyone")
	for d in sim.cast:
		if d != winner and d != loser and d.goal_key == "attend:" + ev["id"]:
			var rr: Dictionary = d.rel_to(winner.id)
			Why.shift(d, winner, "respect", float(rr["respect"]) + 0.1, "I watched them win a duel")


func _end_watchers(ev: Dictionary) -> void:
	for d in sim.cast:
		if d.goal_key == "attend:" + ev["id"] and d.activity == "watch":
			d.activity_left = 0.0


# ---------------------------------------------------------------- duels (systems-map.md §25c: public duel)

## agreed: they already settled it by talking.
func issue_challenge(challenger, target, agreed := false) -> void:
	challenger.challenged[target.id] = true
	var accepts: bool = agreed or rng.randf() < 0.3 + 0.4 * target.tv("pride") + 0.3 * target.tv("courage")
	if not agreed:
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


func summon_beast(unsealer = null, release_tile := Vector2i.ZERO) -> void:
	if beast != null:
		return
	var enc = _get_encounter()
	beast = enc.take_pending_beast()
	sim.beasts_seen += 1
	sim.add_child(beast)
	if unsealer != null:
		beast.tile = release_tile
		beast.position = sim.map.tile_center(release_tile)
		beast.exit_tile = sim.map.GATE_INSIDE
		if sim.chronicle != null:
			sim.chronicle.record("beast_unsealed", 0.95, [unsealer], {"beast": beast.beast_name, "body": beast.base_id, "tile": str(release_tile)})
		return
	beast.set_arrival()
	var facts: Dictionary = enc.arrival_facts(beast)
	sim.log_event(enc.arrival_text(beast), true)
	sim.log_event("[i]%s. %s[/i]" % [beast.title, beast.legend], true)
	if sim.minds != null:
		sim.minds.notice_all(["beast", "blood"], "A %s %s." % [beast.beast_name, facts.action], 0.5)
	if sim.chronicle != null:
		sim.chronicle.record("beast_arrives", 0.95, [], {"beast": beast.beast_name, "body": beast.base_id, "line": facts.action, "tile": str(beast.tile)}, facts.place)
	sim.notices.append({"kind": "warning", "title": "WARNING", "by": "the Gatekeeper",
		"text": "WARNING. %s (is very bad) is in the temple. Very big. Is not a pilgrim. Brave ones, take staff. Others, please to hide." % beast.beast_name})
	sim.notices_version += 1


func _beast_round() -> void:
	if beast == null:
		return
	# A viewed hunt owns the beast's movement and attacks. Other fights still run.
	var screen = sim.get("battle_sim")
	if (screen != null and screen.is_real() and screen.real.get("beast") == beast) or replayed_hunt == beast:
		beast.minutes_here += 1.0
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
	if beast.broke_away > 0:
		reset_beast_battle()   # it got clear: no one can lay hands on it until they catch up
		return
	var near: Array = []
	for d in sim.cast:
		if not d.is_down() and _near(d.tile, beast.tile, 2):
			near.append(d)
	enc.round_start(beast, near)
	# Those who came to fight join one ATB battle against the beast as they arrive (live_battle.gd);
	# those sealing, taming, bargaining or using a weakness this minute do that instead.
	var fighting: Array = []
	for d in near:
		if d.activity == "fight_beast":
			beast.attackers[d.id] = true
			if not enc.act(d, beast):
				fighting.append(d)
			if beast.state != "hunting" and beast.state != "fleeing":
				break
	if beast.state == "hunting" or beast.state == "fleeing":
		_beast_battle_minute(fighting)
	enc.process_severed(beast)
	if beast == null:
		return
	if beast.is_down() or (beast_battle != null and beast_battle.fighter_of(beast) != null and beast_battle.fighter_of(beast).out == "dead"):
		_slay_beast()
		return
	if beast.state != "hunting" and beast.state != "fleeing":
		return
	if beast_battle != null and beast_battle.fighter_of(beast) != null and beast_battle.fighter_of(beast).out == "fled":
		beast.break_away()
		reset_beast_battle()
		sim.log_event("The %s breaks away from the fight and runs for the way out!" % beast.beast_name, true)
		return
	# Bystanders: while nobody is fighting it, the beast lashes out at whoever is in reach.
	var targets: Array = near.filter(func(d): return not d.is_down() and not enc.spares(beast, d) and not fighting.has(d))
	var aggression: float = BD.TEMPERAMENTS[beast.temperament]["aggression"]
	if fighting.is_empty() and not targets.is_empty() and rng.randf() < aggression:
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
	for target in targets:
		if target.id == beast.escort_rival:
			return target
	# Whoever it is angry with, or came for, if they are in reach (beast_mind.gd).
	if beast.brain != null:
		for target in targets:
			if target.id == beast.brain.angry_at or target.id == beast.brain.target_id:
				return target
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


## One minute of the beast battle: newcomers join, anyone who walked off or stopped fighting
## leaves, then a battle minute is fought and written back (live_battle.gd).
func _beast_battle_minute(fighting: Array) -> void:
	if beast_battle != null and (beast_battle.over() or beast_battle.fighter_of(beast) == null or not beast_battle.fighter_of(beast).alive()):
		beast_battle.conclude()
		beast_battle = null
	if fighting.is_empty():
		if beast_battle != null:
			beast_battle.conclude()
		beast_battle = null
		return
	if beast_battle == null:
		beast_battle = LiveBattle.new(self, "hunt", rng.randi())
		beast_battle.add(beast, "enemy")
	for f in beast_battle.battle.fighters:
		var n = beast_battle.real.get(f.id)
		if f.alive() and f.kind == "disciple" and not fighting.has(n):
			f.out = "fled"     # walked away; no result
	for d in fighting:
		var f = beast_battle.fighter_of(d)
		if f == null:
			beast_battle.add(d, "ally")
		elif not f.alive() and not d.is_down():
			# back in after walking off: a fresh fighter
			beast_battle.real.erase(f.id)
			beast_battle.add(d, "ally")
	beast_battle.step_minute()
	if beast_battle.over():
		beast_battle.conclude()


## The battle view took the beast fight over and wrote its result back: the live battle is
## rebuilt from the real state next minute.
func reset_beast_battle() -> void:
	beast_battle = null


func _remove_beast() -> void:
	beast_battle = null
	beast.queue_free()
	beast = null


func _end_peacefully() -> void:
	var how: String = {"sealed": "The last talisman glow fades from the courtyard stones.",
		"tamed": "The tamed %s pads off to its new post on the mountain path." % beast.beast_name,
		"bargained": "The %s is gone. Only the pact remains." % beast.beast_name}.get(beast.state, "")
	sim.log_event(how, true)
	_remove_beast()


func _slay_beast() -> void:
	beast_battle = null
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


static func _cap(t: String) -> String:
	return t if t == "" else t[0].to_upper() + t.substr(1)


## For the record of an injury: who dealt it.
func _struck_by(att) -> String:
	if att is Beast:
		return "struck by the %s" % att.beast_name
	return "struck by %s" % att.short_name() if att != null and att.has_method("short_name") else "hurt in a fight"

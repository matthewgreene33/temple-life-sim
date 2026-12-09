extends RefCounted
## A legendary blade's data and its simple mind (systems-map.md §26).
## Generation lives in blade_forge.gd; this file is what a blade *is* and how it behaves:
## its form, material, stacked aspects, lineage, will, bonds, curse and flight.
##
## Candidates (would-be wielders) are passed as plain dictionaries so this file does not
## depend on disciple.gd:
##   {id, name, traits: {courage, pride, ...0..1}, fighting 0..1, cultivation 0..1, fortune, fame}

const FORMS := {
	"jian": {"name": "Sword", "long": "straight double-edged sword", "power": 1.0, "speed": 1.0, "hide": 0.3, "ride": true},
	"dao": {"name": "Saber", "long": "broad saber", "power": 1.15, "speed": 0.9, "hide": 0.25, "ride": true},
	"twin": {"name": "Twin Swords", "long": "pair of twin swords", "power": 0.85, "speed": 1.3, "hide": 0.35, "ride": false},
	"great": {"name": "Great-Sword", "long": "long great-sword", "power": 1.35, "speed": 0.7, "hide": 0.05, "ride": true},
	"needle": {"name": "Needle", "long": "needle-thin sword", "power": 0.8, "speed": 1.4, "hide": 0.6, "ride": false},
	"fan": {"name": "Fan", "long": "blade hidden in a folding fan", "power": 0.75, "speed": 1.2, "hide": 0.9, "ride": false},
	"cane": {"name": "Cane", "long": "blade hidden in a walking stick", "power": 0.9, "speed": 1.0, "hide": 0.85, "ride": true},
	"whip": {"name": "Whip-Sword", "long": "whip-sword of linked segments", "power": 0.95, "speed": 1.1, "hide": 0.4, "ride": false},
}

const MATERIALS := {
	"star_iron": {"name": "star iron", "adj": "Star", "sharp": 1.15, "resonance": 1.2, "curse": 0.05, "tint": Color(0.75, 0.8, 1.0)},
	"black_iron": {"name": "black iron", "adj": "Black", "sharp": 1.1, "resonance": 0.9, "curse": 0.12, "tint": Color(0.25, 0.25, 0.3)},
	"jade": {"name": "jade", "adj": "Jade", "sharp": 0.95, "resonance": 1.5, "curse": 0.03, "tint": Color(0.4, 0.95, 0.6)},
	"bronze": {"name": "bronze", "adj": "Bronze", "sharp": 0.9, "resonance": 1.1, "curse": 0.05, "tint": Color(0.85, 0.6, 0.3)},
	"crystal": {"name": "crystal", "adj": "Crystal", "sharp": 1.05, "resonance": 1.4, "curse": 0.04, "tint": Color(0.85, 0.95, 1.0)},
	"beast_bone": {"name": "Calamity Beast bone", "adj": "Bone", "sharp": 1.1, "resonance": 1.3, "curse": 0.3, "tint": Color(0.95, 0.9, 0.78)},
	"beast_horn": {"name": "Calamity Beast horn", "adj": "Horn", "sharp": 1.2, "resonance": 1.3, "curse": 0.25, "tint": Color(0.5, 0.4, 0.3)},
	"meteoric_silver": {"name": "meteoric silver", "adj": "Silver", "sharp": 1.2, "resonance": 1.25, "curse": 0.06, "tint": Color(0.92, 0.92, 0.98)},
}

## Stackable aspects. `dmg`/`effect` feed combat; `legacy` is the old combat.gd power key.
const ASPECTS := {
	"frost": {"adj": "Frost", "noun": "Winter", "dmg": "chill", "effect": "freeze", "glow": Color(0.6, 0.85, 1.0), "legacy": "frost",
		"desc": "cold enough to frost the morning tea", "tell": "frost creeps across whatever it is hidden in"},
	"thunder": {"adj": "Thunder", "noun": "Storm", "dmg": "internal", "effect": "stun", "glow": Color(1.0, 0.95, 0.4), "legacy": "thunder",
		"desc": "crackles, and stuns what it strikes", "tell": "the hair of anyone near it stands up"},
	"burning": {"adj": "Burning", "noun": "Ember", "dmg": "burn", "effect": "ignite", "glow": Color(1.0, 0.55, 0.15), "legacy": "flame",
		"desc": "warm to the touch, burns when angry", "tell": "it scorches its hiding place"},
	"thirsting": {"adj": "Thirsting", "noun": "Crimson", "dmg": "cut", "effect": "drain", "glow": Color(0.9, 0.15, 0.2), "legacy": "thirst",
		"desc": "drinks a little blood or qi from every wound it opens", "tell": "small animals die near it"},
	"singing": {"adj": "Singing", "noun": "Song", "dmg": "cut", "effect": "warn", "glow": Color(0.85, 0.85, 1.0), "legacy": "jade",
		"desc": "hums before danger", "tell": "it hums, and people follow the sound"},
	"weeping": {"adj": "Weeping", "noun": "Sorrow", "dmg": "cut", "effect": "sorrow", "glow": Color(0.55, 0.6, 0.9), "legacy": "jade",
		"desc": "its cuts leave sorrow behind", "tell": "whoever sleeps near it dreams of funerals"},
	"shadow": {"adj": "Shadow", "noun": "Midnight", "dmg": "cut", "effect": "shadow", "glow": Color(0.3, 0.2, 0.45), "legacy": "jade",
		"desc": "vanishes in the dark", "tell": ""},
	"mirror": {"adj": "Mirror", "noun": "Moon", "dmg": "cut", "effect": "reflect", "glow": Color(0.9, 0.95, 1.0), "legacy": "jade",
		"desc": "turns techniques back on their user", "tell": "it catches the light from across the room"},
	"gentle": {"adj": "Gentle", "noun": "Mercy", "dmg": "bruise", "effect": "nonlethal", "glow": Color(1.0, 0.9, 0.95), "legacy": "jade",
		"desc": "cannot kill, only defeat", "tell": ""},
}
## Aspects that cannot share a blade.
const EXCLUSIVE := [["gentle", "thirsting"], ["frost", "burning"], ["gentle", "weeping"]]

const TEMPERAMENTS := ["proud", "hungry", "loyal", "lonely", "cruel", "playful"]
## Which traits each temperament looks for in a wielder.
const TEMPERAMENT_TASTE := {
	"proud": {"pride": 0.6, "courage": 0.6, "fame": 0.8},
	"hungry": {"courage": 0.5, "temper": 0.5, "fighting": 1.0},
	"loyal": {"honesty": 0.8, "diligence": 0.6, "piety": 0.3},
	"lonely": {"kindness": 0.7, "sociability": -0.4, "curiosity": 0.4},
	"cruel": {"temper": 0.8, "kindness": -0.7, "greed": 0.4},
	"playful": {"curiosity": 0.8, "pride": -0.3, "sociability": 0.4},
}
const CURSES := {
	"bloodlust": {"desc": "pushes its wielder toward cruelty", "cruelty": 0.04, "deviation": 0.0, "possess": 0.002},
	"deviation": {"desc": "twists the qi of whoever cultivates with it", "cruelty": 0.0, "deviation": 0.08, "possess": 0.001},
	"hungry_ghost": {"desc": "has someone else living in it", "cruelty": 0.02, "deviation": 0.03, "possess": 0.01},
}

var form := "jian"
var material := "star_iron"
var aspects: Array = []          # aspect keys, strongest first
var blade_name := ""
var lineage: Array = []          # {era, kind, text, wielder, sect, beast}
var legend_told := ""            # what people around the temple say (may be wrong)
var legend_true := ""            # what actually happened (All-seeing only)
var source_beast := ""           # beast name for bone/horn blades
var home_sect := ""              # the sect it was stolen from, if any
var glow := Color.WHITE

# ---- will (§26b). A blade without a will has temperament "".
var temperament := ""
var wants: Array = []            # {kind: "battle"|"taste"|"return"|"worthy", target: String}
var bonds := {}                  # wielder id (String) -> -1..1
var wielder_id := -1
var days_unused := 0
var sulking := false

# ---- curse
var curse := ""                  # "" or a CURSES key
var curse_strength := 0.0        # 0..1, grows with use

# ---- spirit (sword_spirit.gd): {kind: "beast"|"master", who, nature, strength, story}, or {}
var spirit := {}
var known := {}                  # person id (String) -> 0..3: how much they know about this blade


func has_will() -> bool:
	return temperament != ""


func has_aspect(a: String) -> bool:
	return aspects.has(a)


func primary_aspect() -> String:
	return aspects[0] if aspects.size() > 0 else ""


func bond_with(who: int) -> float:
	return float(bonds.get(str(who), 0.0))


func _set_bond(who: int, v: float) -> void:
	bonds[str(who)] = clampf(v, -1.0, 1.0)


## Combat strength multiplier for this wielder: a well-bonded blade is stronger, a sulking one weaker.
func power_for(who: int) -> float:
	var p: float = float(FORMS[form]["power"]) * float(MATERIALS[material]["sharp"])
	if has_will():
		p *= 1.0 + bond_with(who) * 0.3
		if sulking:
			p *= 0.75
	return p


## Chance it fails its wielder at a bad moment (a sulking or badly bonded blade).
func fail_chance(who: int) -> float:
	if not has_will():
		return 0.0
	var b := bond_with(who)
	var c := 0.0
	if b < 0.0:
		c += -b * 0.2
	if sulking:
		c += 0.1
	return c


func describe() -> String:
	var asp: Array = []
	for a in aspects:
		asp.append(ASPECTS[a]["desc"])
	var s := "A %s of %s" % [FORMS[form]["long"], MATERIALS[material]["name"]]
	if source_beast != "":
		s += " (from the %s)" % source_beast
	s += "."
	if asp.size() > 0:
		s += " Its gifts: " + "; ".join(PackedStringArray(asp)) + "."
	if has_will():
		s += " It has a will of its own, and it is %s." % temperament
	if curse != "":
		s += " Cursed: it %s." % CURSES[curse]["desc"]
	return s


## The compact dictionary the slice's combat code already understands
## (combat.gd make_blade: name, power, dmg, effect, glow, desc). `data` points back here.
func to_combat_dict() -> Dictionary:
	var a := primary_aspect()
	var asp: Dictionary = ASPECTS[a] if a != "" else ASPECTS["frost"]
	var effect: String = asp["effect"]
	# The old combat loop only knows drain and stun; other effects ride along under "effects".
	var legacy_effect := effect if effect in ["drain", "stun"] else ""
	var fx: Array = []
	for k in aspects:
		fx.append(ASPECTS[k]["effect"])
	var parts: Array = []
	for k in aspects:
		parts.append(ASPECTS[k]["desc"])
	return {"name": blade_name, "power": asp["legacy"], "dmg": asp["dmg"], "effect": legacy_effect,
		"effects": fx, "glow": glow, "desc": " and ".join(PackedStringArray(parts)), "data": self}


# ---------------------------------------------------------------- choosing a wielder (§26b)

## How worthy a candidate looks to this blade, 0..~1.5. Fortune and cultivation always help.
func worthiness(c: Dictionary) -> float:
	var traits: Dictionary = c.get("traits", {})
	var score := 0.25 * float(c.get("cultivation", 0.0)) + 0.25 * float(c.get("fighting", 0.0)) + float(c.get("fortune", 0.0))
	var taste: Dictionary = TEMPERAMENT_TASTE.get(temperament, {"courage": 0.4, "diligence": 0.4})
	for k in taste:
		var v := 0.0
		if k == "fame":
			v = clampf(float(c.get("fame", 0.0)), 0.0, 1.0)
		elif k == "fighting":
			v = float(c.get("fighting", 0.0))
		else:
			v = float(traits.get(k, 0.5))
		var w: float = float(taste[k])
		if w > 0.0:
			score += w * v * 0.5
		else:
			score += -w * (1.0 - v) * 0.5
	for w in wants:
		if w["kind"] == "return" and str(c.get("sect", "")) == str(w["target"]):
			score += 1.0
	return score


## The "draw it from the stone" event (§25 notice board). Returns
## {winner: id or -1, results: [{id, name, score, text}]}, in the order they tried.
## A blade without a will accepts the first who clears the bar; a willed blade picks the best.
func choose_wielder(candidates: Array, rng: RandomNumberGenerator, bar: float = 0.75) -> Dictionary:
	var results: Array = []
	var best_id := -1
	var best_score := -INF
	for c in candidates:
		var s := worthiness(c) + rng.randf_range(-0.15, 0.15)
		var ok := s >= bar
		var nm := str(c.get("name", "someone"))
		var text := ""
		if ok:
			text = "%s grips the hilt, and %s moves." % [nm, blade_name]
		elif s >= bar - 0.2:
			text = "%s pulls until their face goes red. It shifts, a little, then refuses." % nm
		else:
			text = "%s pulls. Nothing. Someone in the crowd laughs." % nm
		results.append({"id": int(c.get("id", -1)), "name": nm, "score": s, "ok": ok, "text": text})
		if ok and not has_will() and best_id == -1:
			best_id = int(c.get("id", -1))
			best_score = s
		elif ok and has_will() and s > best_score:
			best_score = s
			best_id = int(c.get("id", -1))
	if best_id != -1:
		take_wielder(best_id, clampf((best_score - bar) * 0.8, 0.05, 0.6))
	return {"winner": best_id, "results": results}


func take_wielder(who: int, starting_bond: float = 0.1) -> void:
	wielder_id = who
	days_unused = 0
	sulking = false
	if not bonds.has(str(who)):
		_set_bond(who, starting_bond)


# ---------------------------------------------------------------- bonding and daily life

## Something happened with the blade. kind: "battle", "kill_beast", "cultivate", "polish",
## "neglect", "mistreat" (used for something petty, dropped, pawned), "fled" (wielder ran from a fight),
## "taste" (it struck the beast it wanted). Returns a line for the feed, or "".
func on_event(kind: String, who: int, extra: String = "") -> String:
	var b := bond_with(who)
	var d := 0.0
	match kind:
		"battle":
			d = 0.05 if not has_aspect("gentle") else 0.02
			if temperament == "hungry" or temperament == "proud":
				d += 0.04
			days_unused = 0
		"kill_beast":
			d = 0.2
			days_unused = 0
		"cultivate":
			d = 0.03
			if temperament == "loyal" or temperament == "lonely":
				d += 0.03
		"polish":
			d = 0.02 if temperament != "lonely" else 0.06
		"neglect":
			d = -0.03 if temperament != "lonely" else -0.08
		"mistreat":
			d = -0.15 if temperament != "proud" else -0.3
		"fled":
			d = -0.1 if temperament != "cruel" and temperament != "proud" else -0.25
		"taste":
			d = 0.25
			for w in wants.duplicate():
				if w["kind"] == "taste" and extra.to_lower().contains(str(w["target"]).to_lower()):
					wants.erase(w)
	if curse != "" and (kind == "battle" or kind == "kill_beast"):
		curse_strength = minf(1.0, curse_strength + 0.04)
	_set_bond(who, b + d)
	if has_will() and d >= 0.15:
		return "%s rings in %s's hand, pleased." % [blade_name, extra if extra != "" else "its wielder"]
	return ""


## Once a day. Returns a list of events: {type, text, ...}. Types:
##   "sulk"      the blade is sulking (weaker, may fail)
##   "restless"  it wants battle and has not had it
##   "leave"     it leaves its wielder (callers pick where it goes: choose_wielder or a hiding spot)
##   "whisper"   the curse pushes the wielder toward cruelty: {cruelty}
##   "deviation" extra qi deviation risk while cultivating with it: {risk}
##   "possess"   the blade takes over its wielder for a while
func daily_tick(rng: RandomNumberGenerator, used_today: bool) -> Array:
	var out: Array = []
	if wielder_id < 0:
		return out
	if used_today:
		days_unused = 0
	else:
		days_unused += 1
	if not has_will():
		return out
	if days_unused >= 3:
		on_event("neglect", wielder_id)
	var b := bond_with(wielder_id)
	var was := sulking
	sulking = b < -0.2
	if sulking and not was:
		out.append({"type": "sulk", "text": "%s has gone cold and quiet. It does not want to be drawn." % blade_name})
	for w in wants:
		if w["kind"] == "battle" and days_unused >= 4:
			out.append({"type": "restless", "text": "%s rattles in its scabbard at night." % blade_name})
			break
	if b < -0.6 and rng.randf() < 0.25:
		out.append({"type": "leave", "text": "%s is gone from its rack. It did not want to stay." % blade_name, "from": wielder_id})
		wielder_id = -1
		sulking = false
		return out
	if curse != "":
		var c: Dictionary = CURSES[curse]
		var s := 0.3 + curse_strength
		if float(c["cruelty"]) > 0.0 and rng.randf() < 0.5 * s:
			out.append({"type": "whisper", "cruelty": float(c["cruelty"]) * s,
				"text": "%s whispers about who deserves it." % blade_name})
		if float(c["deviation"]) > 0.0:
			out.append({"type": "deviation", "risk": float(c["deviation"]) * s, "text": ""})
		if rng.randf() < float(c["possess"]) * (1.0 + curse_strength * 4.0) * (1.0 - clampf(b, 0.0, 1.0) * 0.5):
			out.append({"type": "possess", "text": "Something else is looking out of their eyes. %s has taken them." % blade_name})
	return out


# ---------------------------------------------------------------- flying sword (§26d)

## "none", "send" (fling it at range and call it back) or "ride" (stand on it and fly over roofs).
func flight_mode(skill: float, cultivation: float, who: int) -> String:
	var mastery := skill * 0.6 + cultivation * 0.4 + maxf(bond_with(who), 0.0) * 0.2
	if mastery >= 0.8 and FORMS[form]["ride"]:
		return "ride"
	if mastery >= 0.5:
		return "send"
	return "none"


## Range in tiles for a sent sword, and travel speed in tiles per game minute when ridden.
func send_range(skill: float) -> float:
	return 4.0 + skill * 10.0 * float(FORMS[form]["speed"])


func ride_speed(cultivation: float) -> float:
	return 6.0 + cultivation * 10.0


## What gives it away when it is hidden (§14, §26d). "" if nothing does.
func hiding_tells() -> Array:
	var out: Array = []
	for a in aspects:
		var t: String = ASPECTS[a]["tell"]
		if t != "":
			out.append(t)
	return out


## How hard it is to find when hidden, 0..1 (higher = harder). Shadow blades vanish; great-swords don't.
func concealment() -> float:
	var c: float = FORMS[form]["hide"]
	if has_aspect("shadow"):
		c += 0.3
	c -= 0.15 * hiding_tells().size()
	return clampf(c, 0.0, 1.0)


# ---------------------------------------------------------------- save / load

func to_dict() -> Dictionary:
	return {"form": form, "material": material, "aspects": aspects.duplicate(), "name": blade_name,
		"lineage": lineage.duplicate(true), "legend_told": legend_told, "legend_true": legend_true,
		"source_beast": source_beast, "home_sect": home_sect, "glow": glow.to_html(false),
		"temperament": temperament, "wants": wants.duplicate(true), "bonds": bonds.duplicate(),
		"wielder_id": wielder_id, "days_unused": days_unused, "sulking": sulking,
		"curse": curse, "curse_strength": curse_strength, "spirit": spirit.duplicate(true), "known": known.duplicate()}


static func from_dict(d: Dictionary):
	var b = load("res://scripts/items/blade.gd").new()
	b.form = str(d.get("form", "jian"))
	b.material = str(d.get("material", "star_iron"))
	b.aspects = Array(d.get("aspects", [])).duplicate()
	b.blade_name = str(d.get("name", ""))
	b.lineage = Array(d.get("lineage", [])).duplicate(true)
	b.legend_told = str(d.get("legend_told", ""))
	b.legend_true = str(d.get("legend_true", ""))
	b.source_beast = str(d.get("source_beast", ""))
	b.home_sect = str(d.get("home_sect", ""))
	b.glow = Color.html(str(d.get("glow", "ffffff")))
	b.temperament = str(d.get("temperament", ""))
	b.wants = Array(d.get("wants", [])).duplicate(true)
	b.bonds = Dictionary(d.get("bonds", {})).duplicate()
	b.wielder_id = int(d.get("wielder_id", -1))
	b.days_unused = int(d.get("days_unused", 0))
	b.sulking = bool(d.get("sulking", false))
	b.curse = str(d.get("curse", ""))
	b.curse_strength = float(d.get("curse_strength", 0.0))
	b.spirit = Dictionary(d.get("spirit", {})).duplicate(true)
	b.known = Dictionary(d.get("known", {})).duplicate()
	return b

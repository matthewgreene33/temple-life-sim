extends RefCounted
## Martial styles and signature moves (systems-map.md §6, §10; great-beasts.md §4).
##
## A style is a family (fist, palm, leg, sword, staff, hidden weapon), one of the five phases,
## a stance, and a short list of moves. Each move can AIM at a body part ("horn", "eye", "leg"...)
## and carry an EFFECT. Against people the aim is flavour; against a Great Beast it decides which
## part takes the blow, so a Swallow-Step swordsman goes for the eyes and a Crane Wing staff
## sweeps the legs.
##
## Effects (resolved in combat.gd):
##   stun     the target loses its next attack
##   drain    the attacker heals part of what it dealt
##   sever    triple damage to the aimed part (cutting horns, tails, wings)
##   shatter  ignores armour and shell
##   combo    strikes a second time at once
##   sweep    knocks the legs; a beast slows down
##   disrupt  scatters qi: hits ghosts and jade beasts at full strength
##   guard    the attacker's evasion rises for the next exchange

## The five phases. A phase OVERCOMES the next one in this table: water quenches fire,
## fire melts metal, metal cuts wood, wood breaks earth, earth dams water.
const OVERCOMES := {"water": "fire", "fire": "metal", "metal": "wood", "wood": "earth", "earth": "water"}

const STYLES := [
	{"name": "Iron Ox Palm", "family": "palm", "element": "earth", "stance": "feet planted like a millstone",
		"move": "ox palm", "verb": "slams", "dmg": "internal", "guard": 0.0, "fits": "courage",
		"moves": [{"name": "ox palm", "verb": "slams", "dmg": "internal", "power": 1.1, "aim": "body"},
			{"name": "yoke-breaking push", "verb": "drives back", "dmg": "bruise", "power": 1.0, "aim": "head", "effect": "stun"},
			{"name": "plough the field", "verb": "ploughs into", "dmg": "internal", "power": 1.2, "aim": "body", "effect": "shatter"}]},
	{"name": "Swallow-Step Sword", "family": "sword", "element": "metal", "stance": "weight on the toes, blade low",
		"move": "swallow thrust", "verb": "pierces", "dmg": "cut", "guard": 0.08, "fits": "pride",
		"moves": [{"name": "swallow thrust", "verb": "pierces", "dmg": "cut", "power": 1.1, "aim": "eye"},
			{"name": "returning swallow", "verb": "flicks past", "dmg": "cut", "power": 0.8, "aim": "any", "effect": "combo"},
			{"name": "split the eaves", "verb": "cleaves", "dmg": "cut", "power": 1.2, "aim": "horn", "effect": "sever"}]},
	{"name": "Drunken Willow Fist", "family": "fist", "element": "wood", "stance": "swaying, apparently asleep",
		"move": "willow sway", "verb": "staggers into", "dmg": "bruise", "guard": 0.12, "fits": "temper",
		"moves": [{"name": "willow sway", "verb": "staggers into", "dmg": "bruise", "power": 1.0, "aim": "body", "effect": "guard"},
			{"name": "spilled cup", "verb": "lurches into", "dmg": "bruise", "power": 0.9, "aim": "leg", "effect": "sweep"},
			{"name": "hiccup elbow", "verb": "elbows", "dmg": "bruise", "power": 1.1, "aim": "head"}]},
	{"name": "Crane Wing Staff", "family": "staff", "element": "wood", "stance": "one leg raised, staff level",
		"move": "crane sweep", "verb": "sweeps", "dmg": "bruise", "guard": 0.05, "fits": "diligence",
		"moves": [{"name": "crane sweep", "verb": "sweeps", "dmg": "bruise", "power": 1.0, "aim": "leg", "effect": "sweep"},
			{"name": "beak strike", "verb": "jabs the staff into", "dmg": "bruise", "power": 1.1, "aim": "eye"},
			{"name": "wing beat", "verb": "batters", "dmg": "bruise", "power": 1.2, "aim": "wing", "effect": "shatter"}]},
	{"name": "Alley-Cat Brawling", "family": "fist", "element": "", "stance": "no stance, just elbows",
		"move": "cheap kick", "verb": "kicks", "dmg": "bruise", "guard": 0.04, "fits": "temper",
		"moves": [{"name": "cheap kick", "verb": "kicks", "dmg": "bruise", "power": 1.0, "aim": "leg"},
			{"name": "sand in the eyes", "verb": "throws grit at", "dmg": "bruise", "power": 0.5, "aim": "eye", "effect": "stun"},
			{"name": "bite", "verb": "bites", "dmg": "cut", "power": 0.9, "aim": "tail"}]},
	{"name": "Cold Moon Needle Hand", "family": "hidden", "element": "water", "stance": "hands in sleeves, very still",
		"move": "needle jab", "verb": "jabs", "dmg": "internal", "guard": 0.06, "fits": "curiosity",
		"moves": [{"name": "needle jab", "verb": "jabs", "dmg": "internal", "power": 1.0, "aim": "body", "effect": "disrupt"},
			{"name": "moon-cold point", "verb": "seals a point on", "dmg": "chill", "power": 1.1, "aim": "leg", "effect": "stun"},
			{"name": "three needles at dusk", "verb": "flings needles at", "dmg": "cut", "power": 0.8, "aim": "eye", "effect": "combo"}]},
	{"name": "Mountain Goat Headbutt", "family": "fist", "element": "earth", "stance": "chin down, very sure",
		"move": "headbutt", "verb": "headbutts", "dmg": "bruise", "guard": 0.0, "fits": "pride",
		"moves": [{"name": "headbutt", "verb": "headbutts", "dmg": "bruise", "power": 1.2, "aim": "head"},
			{"name": "cliff-edge shove", "verb": "shoves", "dmg": "bruise", "power": 1.0, "aim": "body", "effect": "stun"},
			{"name": "horn-to-horn", "verb": "butts heads with", "dmg": "bruise", "power": 1.3, "aim": "horn", "effect": "shatter"}]},
	{"name": "Red Furnace Palm", "family": "palm", "element": "fire", "stance": "palms glowing faintly, sleeves singed",
		"move": "furnace palm", "verb": "sears", "dmg": "burn", "guard": 0.0, "fits": "temper",
		"moves": [{"name": "furnace palm", "verb": "sears", "dmg": "burn", "power": 1.1, "aim": "body"},
			{"name": "bellows breath", "verb": "blasts heat at", "dmg": "burn", "power": 1.0, "aim": "eye", "effect": "stun"},
			{"name": "melt the bronze", "verb": "melts into", "dmg": "burn", "power": 1.1, "aim": "body", "effect": "shatter"}]},
	{"name": "Falling Plum Leg", "family": "leg", "element": "wood", "stance": "light on the feet, always circling",
		"move": "plum kick", "verb": "kicks", "dmg": "bruise", "guard": 0.1, "fits": "sociability",
		"moves": [{"name": "plum kick", "verb": "kicks", "dmg": "bruise", "power": 1.0, "aim": "head"},
			{"name": "branch-snapping heel", "verb": "stamps on", "dmg": "bruise", "power": 1.1, "aim": "leg", "effect": "sweep"},
			{"name": "petals in the wind", "verb": "spins kicks into", "dmg": "bruise", "power": 0.7, "aim": "any", "effect": "combo"}]},
	{"name": "Weeping Rain Sword", "family": "sword", "element": "water", "stance": "blade held loose, eyes half closed",
		"move": "rain cut", "verb": "slices", "dmg": "cut", "guard": 0.06, "fits": "kindness",
		"moves": [{"name": "rain cut", "verb": "slices", "dmg": "cut", "power": 1.0, "aim": "any"},
			{"name": "eaves drip", "verb": "nicks", "dmg": "cut", "power": 0.7, "aim": "eye", "effect": "combo"},
			{"name": "flood takes the bridge", "verb": "hews", "dmg": "cut", "power": 1.2, "aim": "tail", "effect": "sever"}]},
	{"name": "Bronze Bell Body", "family": "palm", "element": "metal", "stance": "standing still and letting it happen",
		"move": "bell shoulder", "verb": "rings off", "dmg": "bruise", "guard": 0.0, "fits": "piety",
		"moves": [{"name": "bell shoulder", "verb": "shoulders", "dmg": "bruise", "power": 1.0, "aim": "body", "effect": "guard"},
			{"name": "toll", "verb": "palms the skull of", "dmg": "internal", "power": 1.1, "aim": "head", "effect": "disrupt"},
			{"name": "cracked bell", "verb": "rams", "dmg": "bruise", "power": 1.2, "aim": "horn", "effect": "shatter"}]},
	{"name": "Lotus Lantern Chain", "family": "hidden", "element": "fire", "stance": "a weighted chain spinning lazily",
		"move": "chain lash", "verb": "lashes", "dmg": "bruise", "guard": 0.05, "fits": "diligence",
		"moves": [{"name": "chain lash", "verb": "lashes", "dmg": "bruise", "power": 1.0, "aim": "any"},
			{"name": "lantern snare", "verb": "wraps the chain round", "dmg": "bruise", "power": 0.8, "aim": "leg", "effect": "sweep"},
			{"name": "wing tangle", "verb": "snares", "dmg": "bruise", "power": 0.9, "aim": "wing", "effect": "sever"}]},
]

## Signature moves: four words, flavoured by family so a sword never ends in "Headbutt".
const SIG_A := ["Falling", "Hungry", "Seven-Star", "Weeping", "Thunder", "Lazy", "Iron", "Golden", "Broken", "Midnight",
	"Ninth", "Shameless", "Patient", "Drowsy", "Vermilion", "Last"]
const SIG_B := ["Lotus", "Tiger", "Teapot", "Willow", "Dragon", "Moon", "Turnip", "Crane", "Monkey", "River",
	"Abbot", "Lantern", "Goose", "Plum", "Ox", "Cloud"]
const SIG_C := {
	"fist": ["Fist", "Elbow", "Knuckle", "Hundred Punches"],
	"palm": ["Palm", "Push", "Open Hand", "Slap"],
	"leg": ["Kick", "Heel", "Sweep", "Shadowless Leg"],
	"sword": ["Thrust", "Cut", "Seven Cuts", "Sword Without Return"],
	"staff": ["Sweep", "Staff", "Pole-Vault", "Thousand Jabs"],
	"hidden": ["Needle", "Rain of Pins", "Sleeve Trick", "Chain"],
}
const SIG_EFFECT := {
	"fist": ["combo", "stun"], "palm": ["shatter", "stun", "disrupt"], "leg": ["sweep", "combo"],
	"sword": ["sever", "combo"], "staff": ["sweep", "shatter"], "hidden": ["disrupt", "stun", "sever"],
}
const SIG_AIM := {
	"fist": ["head", "body"], "palm": ["body", "head"], "leg": ["leg", "head"],
	"sword": ["horn", "eye", "tail", "wing"], "staff": ["leg", "wing"], "hidden": ["eye", "body"],
}
const ELEMENT_DMG := {"fire": "burn", "water": "chill", "metal": "cut", "earth": "bruise", "wood": "bruise"}


static func make_style(r: RandomNumberGenerator, disciple_traits: Dictionary = {}) -> Dictionary:
	# Personality leans the pick: a proud disciple drifts toward proud styles, but anything can happen.
	var weights: Array = []
	var total := 0.0
	for s in STYLES:
		var w := 1.0 + 2.0 * float(disciple_traits.get(s["fits"], 0.3))
		weights.append(w)
		total += w
	var pick := r.randf() * total
	for i in STYLES.size():
		pick -= float(weights[i])
		if pick <= 0.0:
			return STYLES[i].duplicate(true)
	return STYLES[STYLES.size() - 1].duplicate(true)


static func make_signature(r: RandomNumberGenerator, style: Dictionary) -> Dictionary:
	var fam: String = style.get("family", "fist")
	var c: Array = SIG_C.get(fam, SIG_C["fist"])
	var nm := "%s %s %s" % [SIG_A[r.randi_range(0, SIG_A.size() - 1)], SIG_B[r.randi_range(0, SIG_B.size() - 1)], c[r.randi_range(0, c.size() - 1)]]
	var effs: Array = SIG_EFFECT.get(fam, ["stun"])
	var aims: Array = SIG_AIM.get(fam, ["body"])
	var dmg: String = style.get("dmg", "bruise")
	var el: String = style.get("element", "")
	if el != "" and r.randf() < 0.4:
		dmg = ELEMENT_DMG[el]
	return {"name": nm, "verb": "unleashes the %s on" % nm, "dmg": dmg, "power": r.randf_range(1.8, 2.3),
		"effect": effs[r.randi_range(0, effs.size() - 1)], "aim": aims[r.randi_range(0, aims.size() - 1)],
		"element": el}


## A plain style move for a fighter. Older saves/styles without "moves" fall back to the basic move.
static func pick_style_move(r: RandomNumberGenerator, style: Dictionary) -> Dictionary:
	var moves: Array = style.get("moves", [])
	var m: Dictionary
	if moves.is_empty():
		m = {"name": style.get("move", "punch"), "verb": style.get("verb", "hits"), "dmg": style.get("dmg", "bruise"), "power": 1.0}
	else:
		m = moves[r.randi_range(0, moves.size() - 1)].duplicate()
	m["element"] = style.get("element", "")
	return m


## Five-phase multiplier for an attack of phase `att` against a target of phase `def`.
static func phase_mult(att: String, def: String) -> float:
	if att == "" or def == "":
		return 1.0
	if OVERCOMES.get(att, "") == def:
		return 1.5
	if OVERCOMES.get(def, "") == att:
		return 0.7
	return 1.0


static func describe(style: Dictionary) -> String:
	var el: String = style.get("element", "")
	var phase := (" (%s phase)" % el) if el != "" else ""
	return "%s%s: %s" % [style.get("name", "?"), phase, style.get("stance", "")]

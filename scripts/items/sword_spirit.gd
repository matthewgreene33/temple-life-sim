extends RefCounted
## Sword spirits (剑灵) and who knows what about a blade.
##
## Some legendary blades have someone in them: a creature sealed into the steel, or the memory of a
## past master from the blade's own lineage. The spirit has a nature, and it leans on whoever carries
## it, a little every day: a violent spirit makes its wielder quicker to anger and slower to pity,
## a serene one steadies them. The wielder only learns who is in there when it speaks to them.
##
## Nobody knows a blade just by looking at it. Each blade keeps how much each person knows:
##   0  only how it looks (the sword on their back)
##   1  its name
##   2  the story people tell about it (which may be wrong)
##   3  who lives in it
## The wielder starts at 2. Friends pick it up from the wielder; a well-read Elder may recognise it.
##
##   SwordSpirit.awaken(rng, blade, opts)   maybe give a blade a spirit (blade_forge.gd calls it)
##   SwordSpirit.new_day(sim)               spirits lean on their wielders, word of blades spreads
##   SwordSpirit.knows(blade, who_id)       0..3
##   SwordSpirit.sheet_text(d, viewer_id, all_seeing)   what a character sheet says about d's blade

const NATURES := {
	"violent": {"desc": "violent", "temperament": "hungry",
		"nudge": {"temper": 0.012, "kindness": -0.008, "courage": 0.004},
		"lines": ["Cut them. Why do you wait?", "I remember the taste of it. Don't you want to know?",
			"They looked at you wrong. You saw it.", "Draw me. Just once. Just to see."]},
	"serene": {"desc": "serene", "temperament": "loyal",
		"nudge": {"temper": -0.01, "piety": 0.006, "diligence": 0.004},
		"lines": ["Breathe. The mountain is not in a hurry.", "Sheathed is also a stance.",
			"Sweep the yard well. That is swordwork too."]},
	"sorrowful": {"desc": "grieving", "temperament": "lonely",
		"nudge": {"sociability": -0.008, "kindness": 0.006},
		"lines": ["I outlived everyone who held me.", "Do you hear the rain? It rained that day too.",
			"Don't leave me on the rack again."]},
	"proud": {"desc": "proud", "temperament": "proud",
		"nudge": {"pride": 0.01, "courage": 0.006, "honesty": -0.003},
		"lines": ["You carry me like a broom handle. Stand up straight.", "I have cut better men than your Elders.",
			"They should bow when we pass."]},
	"cunning": {"desc": "sly", "temperament": "playful",
		"nudge": {"honesty": -0.01, "curiosity": 0.006, "greed": 0.004},
		"lines": ["Nobody counts the coins in the offering box twice.", "Tell them what they want to hear.",
			"The cellar key hangs by the kitchen door. I'm only saying."]},
	"vengeful": {"desc": "vengeful", "temperament": "cruel",
		"nudge": {"temper": 0.008, "kindness": -0.01, "honesty": -0.003},
		"lines": ["Someone in this temple wronged me once. I can smell their kin.", "Remember every slight. I do.",
			"Forgiveness is how they get you."]},
}
## Which natures fit which blade aspects (blade.gd ASPECTS).
const ASPECT_NATURE := {"thirsting": "violent", "burning": "violent", "thunder": "proud", "frost": "serene",
	"weeping": "sorrowful", "singing": "serene", "shadow": "cunning", "mirror": "cunning", "gentle": "serene"}
const MASTER_FATES := ["died with it in hand", "drowned holding it", "was poisoned at a banquet and never drew it",
	"lost a duel at dawn", "starved in a siege", "was buried with it, and dug up", "simply vanished"]
const SEAL_WAYS := ["sealed into the steel while it was still hot", "trapped in it by a Daoist with a talisman",
	"bound in it after the blade struck its heart", "pressed into the blade by a dying abbot"]


static func _pick(rng: RandomNumberGenerator, arr: Array):
	return arr[rng.randi_range(0, arr.size() - 1)]


## Maybe give the blade a spirit. opts: kind ("beast" | "master" | "none" | "" = random),
## nature (a NATURES key or "" = from the blade's aspects), chance (default 0.55).
static func awaken(rng: RandomNumberGenerator, b, opts: Dictionary = {}) -> void:
	var kind: String = str(opts.get("kind", ""))
	if kind == "none":
		return
	if kind == "" and rng.randf() >= float(opts.get("chance", 0.55)):
		return
	var masters: Array = []
	for e in b.lineage:
		if str(e.get("wielder", "")) != "" and e.get("kind", "") != "stolen":
			masters.append(e)
	if kind == "":
		kind = "beast" if (b.source_beast != "" and rng.randf() < 0.7) or masters.is_empty() else "master"
	var nature: String = str(opts.get("nature", ""))
	if not NATURES.has(nature):
		nature = ASPECT_NATURE.get(b.primary_aspect(), "")
		if nature == "" or rng.randf() < 0.35:
			nature = str(_pick(rng, NATURES.keys()))
	var sp := {"kind": kind, "nature": nature, "strength": rng.randf_range(0.3, 0.9)}
	if kind == "beast":
		var beast: String = b.source_beast
		if beast == "":
			for e in b.lineage:
				if e.get("kind", "") == "slew":
					beast = str(e["beast"])
		if beast == "":
			beast = "%s %s" % [_pick(rng, ["Weeping", "Ninth", "Hundred-Eyed", "Pale", "Iron", "Drowned"]),
				_pick(rng, ["Fox", "Serpent", "Carp", "Crane", "Tiger", "Centipede", "Moth"])]
		sp["who"] = "the " + beast
		sp["story"] = "The %s is %s." % [beast, _pick(rng, SEAL_WAYS)]
	else:
		var e: Dictionary = _pick(rng, masters) if not masters.is_empty() else {"wielder": "a nameless swordsman", "era": "a forgotten Season"}
		var who := str(e["wielder"])
		sp["who"] = who
		sp["story"] = "What is left of %s, who carried it in %s and %s." % [who, e.get("era", "a forgotten Season"), _pick(rng, MASTER_FATES)]
	b.spirit = sp
	# A blade with a spirit has a will, and the spirit's nature is its temper.
	if not b.has_will() or rng.randf() < 0.6:
		b.temperament = NATURES[nature]["temperament"]
	if b.wants.is_empty():
		b.wants.append({"kind": "battle" if nature in ["violent", "proud", "vengeful"] else "worthy", "target": ""})


static func spirit_text(b) -> String:
	if b == null or b.spirit.is_empty():
		return ""
	var sp: Dictionary = b.spirit
	var what: String = ("a sealed creature, %s" % sp["who"]) if sp["kind"] == "beast" else ("the memory of %s" % sp["who"])
	return "Something lives in it: %s. It is %s. %s" % [what, NATURES[sp["nature"]]["desc"], sp["story"]]


# ---------------------------------------------------------------- knowing a blade

static func knows(b, who_id: int) -> int:
	if b == null:
		return 0
	return int(b.known.get(str(who_id), 0))


static func learn(b, who_id: int, level: int) -> bool:
	if b == null or level <= knows(b, who_id):
		return false
	b.known[str(who_id)] = clampi(level, 0, 3)
	return true


static func blade_of(d):
	if d == null or d.blade == null or not (d.blade is Dictionary):
		return null
	return d.blade.get("data", null)


## What one person's sheet says about another's blade (unit_sheet.gd).
static func sheet_text(d, viewer_id: int, all_seeing: bool) -> String:
	if d.blade == null:
		return ""
	var b = blade_of(d)
	var look: Dictionary = d.blade.get("look", {})
	var looks: String = str(look.get("desc", "a sword")) if not look.is_empty() else "a sword"
	var glow: Color = d.blade.get("glow", Color.WHITE)
	var col := glow.to_html(false)
	if b == null:
		return "Carries [color=#%s]%s[/color].\n" % [col, d.blade.get("name", "a blade")]
	var lvl := 3 if all_seeing else knows(b, viewer_id)
	var s := "On their back: %s.\n" % looks
	if lvl == 0:
		return s + "[i]You don't know anything else about it.[/i]\n"
	s += "It is called [color=#%s]%s[/color]%s.\n" % [col, b.blade_name, (", a %s" % b.kind_name) if str(b.get("kind_name")) != "" else ""]
	if lvl >= 2:
		s += b.legend_told + "\n"
		if b.has_method("move_names"):
			s += "Its techniques: %s.\n" % ", ".join(PackedStringArray(b.move_names()))
			if not b.broken_parts().is_empty():
				s += "Damage: %s.\n" % b.part_report()
			var seen: Array = b.banes.filter(func(x): return all_seeing or b.banes_known.has(x))
			if not seen.is_empty():
				s += "Weaker against: %s.\n" % ", ".join(PackedStringArray(seen.map(func(x): return str(b.BANES[x]["name"]))))
	if lvl >= 3 and not b.spirit.is_empty():
		s += "[color=#c0a0ff]%s[/color]\n" % spirit_text(b)
	if all_seeing:
		s += "[color=#888888]What really happened: %s[/color]\n" % b.legend_true
		if b.spirit.is_empty():
			s += "[color=#888888]Nobody lives in it.[/color]\n"
		var n := 0
		for k in b.known.keys():
			if int(k) != d.id and int(b.known[k]) > 0:
				n += 1
		s += "[color=#888888]%d other people know anything about it.[/color]\n" % n
	return s


# ---------------------------------------------------------------- once a day

## Seeds what people know at the start of the Season, then every day: spirits lean on their
## wielders and speak to them now and then, and word of a blade passes between friends.
static func new_day(sim) -> void:
	if sim == null:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([int(sim.season_seed), int(sim.day()), "sword-spirits"])
	for d in sim.cast:
		var b = blade_of(d)
		if b == null or d.get("dead") == true:
			continue
		if not b.known.has(str(d.id)):
			_first_day(sim, d, b, rng)
		if b.wielder_id != d.id:
			b.take_wielder(d.id, 0.15)
		_lean(sim, d, b, rng)
		_spread(sim, d, b, rng)


static func _first_day(sim, d, b, rng: RandomNumberGenerator) -> void:
	learn(b, d.id, 2)
	for o in sim.cast:
		if o == d or int(o.rank_level) < 3:
			continue
		# An old, curious Elder may have read about it, or seen it before.
		if rng.randf() < 0.15 + 0.4 * o.tv("curiosity"):
			learn(b, o.id, 1 if rng.randf() < 0.75 else 2)


static func _lean(sim, d, b, rng: RandomNumberGenerator) -> void:
	if b.spirit.is_empty():
		return
	var sp: Dictionary = b.spirit
	var nat: Dictionary = NATURES.get(sp["nature"], {})
	if nat.is_empty():
		return
	# The closer the bond, the louder the spirit.
	var k: float = float(sp["strength"]) * (0.6 + maxf(b.bond_with(d.id), 0.0))
	for t in nat["nudge"].keys():
		if d.traits.has(t):
			d.traits[t] = clampf(float(d.traits[t]) + float(nat["nudge"][t]) * k, 0.02, 0.98)
	if rng.randf() < 0.12 + 0.25 * float(sp["strength"]):
		var line: String = _pick(rng, nat["lines"])
		d.add_memory("The sword on my back spoke: \"%s\"" % line, 0.55)
		if learn(b, d.id, 3):
			sim.log_event("%s hears a voice from %s: \"%s\" %s" % [sim.link(d), b.blade_name, line, spirit_text(b)], false)
		elif sp["nature"] in ["violent", "vengeful"] and rng.randf() < 0.4:
			sim.log_event("%s keeps touching the hilt of %s, as if listening." % [sim.link(d), b.blade_name], false)


static func _spread(sim, d, b, rng: RandomNumberGenerator) -> void:
	var mine := knows(b, d.id)
	for o in sim.cast:
		if o == d or o.get("dead") == true:
			continue
		var r: Dictionary = d.rel.get(o.id, {})
		var close: float = float(r.get("affection", 0.0))
		if close < 0.3:
			continue
		# A friend gets told about it; who lives in it is only told to the closest friends.
		var cap := mini(mine, 3 if close > 0.7 else 2)
		if knows(b, o.id) < cap and rng.randf() < 0.1 + 0.3 * close * d.tv("sociability"):
			learn(b, o.id, knows(b, o.id) + 1)

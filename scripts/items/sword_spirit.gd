extends RefCounted
## Stories and temperaments for spirits bound to legendary swords.

const NATURES := {
	"violent": {"desc": "violent", "temperament": "hungry"},
	"serene": {"desc": "serene", "temperament": "loyal"},
	"sorrowful": {"desc": "grieving", "temperament": "lonely"},
	"proud": {"desc": "proud", "temperament": "proud"},
	"cunning": {"desc": "sly", "temperament": "playful"},
	"vengeful": {"desc": "vengeful", "temperament": "cruel"},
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

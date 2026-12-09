extends RefCounted
## Where families come from (systems-map.md §29a).
##
## Real clans are generated once per world by the world/clan generator, which lives elsewhere.
## This file is the one place the ghosts, letters and feuds read families from, so swapping the
## stub for the real thing is a one-file change.
##
## If the simulation has a `clans` object (sim.clans), every call below is forwarded to it when it
## has a method of the same name. Anything it doesn't provide falls back to the stub here, which
## invents a family per surname in the cast plus a handful of links between them.
##
## Shapes (the real generator should return the same keys; extra keys are fine):
##   family_of(d) -> {
##       surname, region, trade, status (0..1: how well connected, so how fast others recognise
##       the name), wealth (0..1), heirloom, expectation (what they want from the disciple),
##       hardliner (name of the relative who keeps the feud alive),
##       relatives: [{name, relation ("mother", "elder brother", ...), alive}],
##       history: [String]   # short timeline lines, oldest first
##   }
##   relation(surname_a, surname_b) -> {
##       kind: "feud" | "rivals" | "allied" | "fought_together" | "owes_gratitude" | "like_minded"
##             | "same_region" | "reconciled" | "",
##       intensity: 0..1 (feuds: cold < 0.3, burning > 0.7),
##       debtor: surname that owes the debt (owes_gratitude only),
##       story: String
##   }
##   record(surname_a, surname_b, kind, intensity, text)   # world memory (§29d)

const TRADES := ["rice farmers", "salt merchants", "a fallen noble house", "a martial clan",
	"bandits gone respectable", "tea growers", "river boatmen", "silk weavers", "physicians", "scholars"]
const HEIRLOOMS := ["a cracked jade seal", "great-grandfather's spear", "a lacquered ancestor tablet",
	"a bronze mirror", "a book of family sword forms", "a silver longevity lock"]
const RELATIONS := ["mother", "father", "elder brother", "younger sister", "grandmother", "uncle", "aunt", "cousin"]
const RELATIVE_GIVEN := ["Fu", "Shu", "Hong", "Lian", "Gui", "Bo", "Cui", "De", "Zhi", "Ping", "An", "Xiu"]
const EXPECT := ["bring honour to the family name", "become an Inner Disciple by spring",
	"send silver home", "learn a skill worth money", "find a good match", "never forget what was done to us"]
const FEUD_STORIES := [
	"Three generations ago the {a} family accused the {b} family of poisoning a well. Two sons died in the duel that followed.",
	"The {a} and {b} families have quarrelled over the same river field for sixty years. Last spring someone burned the boundary stones.",
	"A {b} daughter's engagement to an {a} son was broken off in public, at the wedding feast itself.",
	"An {a} grandfather lost the family heirloom to a {b} cheat at dice. Or so the {a} family says.",
	"A {b} magistrate had an {a} uncle flogged in the market square. Nobody in either family has forgotten.",
]
const RIVAL_STORIES := [
	"The {a} and {b} families sell the same goods in the same market and smile at each other with teeth.",
	"An {a} and a {b} met in the final of the county tournament. Both families still say they won.",
]
const ALLY_STORIES := [
	"The {a} and {b} families have married into each other for four generations.",
	"The {a} family lent the {b} family their ox in the famine year. The {b}s repaid it twice over.",
]
const FOUGHT_STORIES := [
	"Grandfathers of the {a} and {b} families held the bridge together at Red Ford against the bandits.",
	"An {a} and a {b} hunted down the man-eating tiger of the eastern pass together.",
]
const DEBT_STORIES := [
	"The {a} family pulled a drowning {b} child out of the flood. The {b} family has never forgotten it.",
	"When the {b} family house burned, the {a} family took them in for a whole winter.",
]
const LIKE_STORIES := [
	"The {a} and {b} families both still burn incense to the old river god, which few do now.",
	"The {a} and {b} families are both in the same trade and think alike about most things.",
]

var sim
var rng := RandomNumberGenerator.new()
var families := {}      # surname -> family dict
var relations := {}     # "a|b" (sorted) -> relation dict


func _init(s, seed_value: int) -> void:
	sim = s
	rng.seed = seed_value


func _clans():
	if sim == null:
		return null
	var c = sim.get("clans")
	return c if c is Object else null


static func pair_key(a: String, b: String) -> String:
	return a + "|" + b if a < b else b + "|" + a


func family_of(d) -> Dictionary:
	var c = _clans()
	if c != null and c.has_method("family_of"):
		var f = c.family_of(d)
		if f is Dictionary and not f.is_empty():
			return f
	var sn: String = d.surname
	if not families.has(sn):
		families[sn] = _stub_family(d)
	return families[sn]


func relation(a: String, b: String) -> Dictionary:
	if a == b:
		return {"kind": "", "intensity": 0.0, "story": ""}
	var c = _clans()
	if c != null and c.has_method("relation"):
		var r = c.relation(a, b)
		if r is Dictionary:
			return r
	return relations.get(pair_key(a, b), {"kind": "", "intensity": 0.0, "story": ""})


## Changes a relation and writes it into world memory (§29d). Returns the new relation.
func record(a: String, b: String, kind: String, intensity: float, text: String) -> Dictionary:
	var c = _clans()
	if c != null and c.has_method("record"):
		c.record(a, b, kind, intensity, text)
	var key := pair_key(a, b)
	var r: Dictionary = relations.get(key, {"kind": "", "intensity": 0.0, "story": ""})
	r["kind"] = kind
	r["intensity"] = clampf(intensity, 0.0, 1.0)
	if r["story"] == "":
		r["story"] = text
	relations[key] = r
	for sn in [a, b]:
		if families.has(sn):
			families[sn]["history"].append("Season %s: %s" % [str(sim.season_seed) if sim != null else "?", text])
	return r


## Called once at the start of a Season with every person present.
## The stub invents links between surnames; a real clan generator already has them.
func seed_links(people: Array) -> void:
	for d in people:
		family_of(d)
	var c = _clans()
	if c != null and c.has_method("relation"):
		return
	var names: Array = []
	var homes := {}
	for d in people:
		if not names.has(d.surname):
			names.append(d.surname)
			homes[d.surname] = d.home
	var feuds := 0
	for i in names.size():
		for j in range(i + 1, names.size()):
			var a: String = names[i]
			var b: String = names[j]
			var roll := rng.randf()
			var kind := ""
			if roll < 0.035:
				kind = "feud"
			elif roll < 0.065:
				kind = "rivals"
			elif roll < 0.095:
				kind = "allied"
			elif roll < 0.12:
				kind = "fought_together"
			elif roll < 0.14:
				kind = "owes_gratitude"
			elif roll < 0.16:
				kind = "like_minded"
			elif homes[a] == homes[b]:
				kind = "same_region"
			if kind != "":
				_make_link(a, b, kind)
				if kind == "feud":
					feuds += 1
	# Every Season should have at least one feud with somewhere to go (outer disciples, ideally).
	if feuds == 0 and names.size() >= 2:
		var outers: Array = people.filter(func(d): return d.get("role") == "outer")
		var pool: Array = outers if outers.size() >= 2 else people
		var a = pool[rng.randi_range(0, pool.size() - 1)]
		var b = a
		for _i in 20:
			b = pool[rng.randi_range(0, pool.size() - 1)]
			if b.surname != a.surname:
				break
		if b.surname != a.surname:
			_make_link(a.surname, b.surname, "feud")


func _make_link(a: String, b: String, kind: String) -> void:
	var pool: Array = []
	var intensity := 0.0
	match kind:
		"feud":
			pool = FEUD_STORIES
			intensity = rng.randf_range(0.2, 0.95)
		"rivals":
			pool = RIVAL_STORIES
			intensity = rng.randf_range(0.1, 0.3)
		"allied":
			pool = ALLY_STORIES
		"fought_together":
			pool = FOUGHT_STORIES
		"owes_gratitude":
			pool = DEBT_STORIES
		"like_minded":
			pool = LIKE_STORIES
		_:
			pool = ["The {a} and {b} families come from the same place and eat the same pickles."]
	var story: String = pool[rng.randi_range(0, pool.size() - 1)]
	story = story.format({"a": a, "b": b})
	var r := {"kind": kind, "intensity": intensity, "story": story}
	if kind == "owes_gratitude":
		r["debtor"] = b
	relations[pair_key(a, b)] = r
	for sn in [a, b]:
		if families.has(sn):
			families[sn]["history"].append(story)


func _stub_family(d) -> Dictionary:
	var rels: Array = []
	var used := {}
	for _i in rng.randi_range(2, 4):
		var rel: String = RELATIONS[rng.randi_range(0, RELATIONS.size() - 1)]
		if used.has(rel):
			continue
		used[rel] = true
		rels.append({"name": "%s %s" % [d.surname, RELATIVE_GIVEN[rng.randi_range(0, RELATIVE_GIVEN.size() - 1)]],
			"relation": rel, "alive": true})
	var hard: String = rels[0]["name"] if not rels.is_empty() else "Uncle " + d.surname
	return {
		"surname": d.surname,
		"region": d.home,
		"trade": TRADES[rng.randi_range(0, TRADES.size() - 1)],
		"status": rng.randf(),
		"wealth": rng.randf(),
		"heirloom": HEIRLOOMS[rng.randi_range(0, HEIRLOOMS.size() - 1)],
		"expectation": EXPECT[rng.randi_range(0, EXPECT.size() - 1)],
		"hardliner": hard,
		"relatives": rels,
		"history": [],
	}


## Short label for the inspect panel: "old allies", "blood feud (burning)" ...
static func relation_label(r: Dictionary) -> String:
	var i: float = float(r.get("intensity", 0.0))
	match String(r.get("kind", "")):
		"feud":
			return "blood feud (%s)" % ("burning" if i > 0.7 else ("bitter" if i > 0.3 else "cold"))
		"rivals":
			return "old rivals"
		"allied":
			return "allied by marriage"
		"fought_together":
			return "fought side by side"
		"owes_gratitude":
			return "a debt of gratitude"
		"like_minded":
			return "like-minded"
		"same_region":
			return "same home region"
		"reconciled":
			return "a feud now ended"
	return ""

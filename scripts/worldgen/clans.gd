extends RefCounted
## Families and clans (systems-map.md §29). Generated once per world, like the pantheon:
## surname, home region, trade or status, reputation, heirlooms, patron god, a short history
## timeline, and alliances and feuds with other clans. Plain data, saveable as JSON.
##
## Entry points:
##   generate(world_seed, pantheon)          -> Array of clan Dictionaries (index == clan["id"])
##   find_by_surname(clans, surname)         -> clan or {}
##   link_between(clans, a_id, b_id)         -> the relation of a toward b, or {}
##   starting_modifier(clans, a_id, b_id)    -> {affection, respect, grudge, reason, greeting}
##   apply_to_cast(cast, clans, rng)         -> gives each disciple a family and pre-existing
##                                              feelings toward the families of the others

## Every surname the cast generator can roll is a clan, plus some more for the wider world.
const Why = preload("res://scripts/why/why.gd")
const SURNAMES := ["Zhao", "Qian", "Sun", "Li", "Zhou", "Wu", "Zheng", "Wang", "Feng", "Chen",
	"Xu", "Lin", "Pang", "Bai", "Tang", "Han", "Lu", "Gao", "Song", "Yan",
	"Ma", "Hu", "Guo", "He", "Luo", "Liang", "Xie", "Cao", "Deng", "Jiang", "Shi", "Ye"]
const REGIONS := ["the river delta", "the northern steppe", "a salt-merchant town", "the southern hills",
	"the capital", "a fishing village", "a mountain hamlet", "a tea plantation"]
const STATUSES := [
	{"id": "farmers", "text": "rice farmers", "rep": 0.3, "values": ["hard work", "family"]},
	{"id": "merchants", "text": "salt merchants", "rep": 0.55, "values": ["cleverness", "trade"]},
	{"id": "fallen_nobles", "text": "a fallen noble house", "rep": 0.6, "values": ["pride", "ancestors"]},
	{"id": "martial", "text": "a martial clan with its own sword school", "rep": 0.7, "values": ["courage", "honour"]},
	{"id": "bandits", "text": "bandits gone respectable", "rep": 0.35, "values": ["loyalty", "cunning"]},
	{"id": "scholars", "text": "scholar-officials", "rep": 0.65, "values": ["learning", "duty"]},
	{"id": "fishers", "text": "river fishers", "rep": 0.25, "values": ["patience", "family"]},
	{"id": "physicians", "text": "a family of physicians", "rep": 0.5, "values": ["charity", "learning"]},
	{"id": "smiths", "text": "swordsmiths", "rep": 0.5, "values": ["hard work", "honour"]},
	{"id": "opera", "text": "travelling opera players", "rep": 0.3, "values": ["music", "cunning"]},
]
const HEIRLOOMS := ["a jade seal with a chipped corner", "grandfather's war fan", "a lacquered rice bowl from the old capital",
	"a sword with no name", "a book of recipes nobody may read", "a silver lock for a firstborn", "a bronze mirror that fogs before bad news",
	"a tea brick sixty years old", "an imperial pardon, slightly forged", "a tiger-skin saddle", "a set of carved go stones",
	"a hairpin from a princess (allegedly)", "a map to a mine that is not there"]
const PLACES := ["Red Ford", "Willow Bridge", "the salt road", "Three Pines Pass", "the old granary", "Crow Hill",
	"the river market", "the Magistrate's court", "the dragon-boat race", "the spring fair", "Broken Wall village"]

## Relation kinds, with their starting effect per systems-map.md §29b-bis.
## Feud and rivalry grudges are kept modest: they are a head start, not a verdict.
const EFFECTS := {
	"fought_together": {"affection": 0.25, "respect": 0.2, "grudge": 0.0},
	"intermarried": {"affection": 0.2, "respect": 0.05, "grudge": 0.0},
	"allied": {"affection": 0.15, "respect": 0.1, "grudge": 0.0},
	"owes_debt": {"affection": 0.05, "respect": 0.2, "grudge": 0.0},   # a's family owes b's family
	"owed_debt": {"affection": 0.05, "respect": 0.0, "grudge": 0.0},
	"like_minded": {"affection": 0.08, "respect": 0.03, "grudge": 0.0},
	"same_region": {"affection": 0.05, "respect": 0.0, "grudge": 0.0},
	"old_rivals": {"affection": -0.05, "respect": 0.05, "grudge": 0.08},
	"blood_feud": {"affection": -0.15, "respect": 0.0, "grudge": 0.1},  # grudge also scales with intensity
}


static func generate(world_seed: int, pantheon: Array) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = world_seed * 104729 + 3
	var clans: Array = []
	for i in SURNAMES.size():
		var st: Dictionary = STATUSES[rng.randi_range(0, STATUSES.size() - 1)]
		var c := {
			"id": i,
			"surname": SURNAMES[i],
			"region": REGIONS[rng.randi_range(0, REGIONS.size() - 1)],
			"status": st["id"],
			"status_text": st["text"],
			"values": st["values"].duplicate(),
			"reputation": clampf(float(st["rep"]) + rng.randf_range(-0.2, 0.2), 0.05, 1.0),
			"heirlooms": _pick_n(rng, HEIRLOOMS, rng.randi_range(1, 2)),
			"patron_god": -1,
			"patron_name": "",
			"relations": {},   # str(other id) -> {kind, intensity, place, since}
			"history": [],     # {generations_ago, text}
			"expects": "",
		}
		if not pantheon.is_empty():
			var g: Dictionary = pantheon[rng.randi_range(0, pantheon.size() - 1)]
			c["patron_god"] = g["id"]
			c["patron_name"] = g["name"]
		clans.append(c)
	_make_relations(rng, clans)
	for c in clans:
		_make_history(rng, c, clans)
		c["expects"] = _expectation(rng, c, clans)
	return clans


static func find_by_surname(clans: Array, surname: String) -> Dictionary:
	for c in clans:
		if c["surname"] == surname:
			return c
	return {}


static func link_between(clans: Array, a_id: int, b_id: int) -> Dictionary:
	if a_id < 0 or a_id >= clans.size():
		return {}
	return clans[a_id]["relations"].get(str(b_id), {})


## What someone from clan a feels toward someone from clan b before they have ever met
## (systems-map.md §29b-bis). Adds up the clan link, same region and like-minded values.
static func starting_modifier(clans: Array, a_id: int, b_id: int) -> Dictionary:
	var out := {"affection": 0.0, "respect": 0.0, "grudge": 0.0, "reasons": [], "greeting": "", "kind": ""}
	if a_id == b_id or a_id < 0 or b_id < 0 or a_id >= clans.size() or b_id >= clans.size():
		return out
	var a: Dictionary = clans[a_id]
	var b: Dictionary = clans[b_id]
	var link: Dictionary = link_between(clans, a_id, b_id)
	if not link.is_empty():
		var kind: String = link["kind"]
		var e: Dictionary = EFFECTS[kind]
		out["affection"] += e["affection"]
		out["respect"] += e["respect"]
		out["grudge"] += e["grudge"]
		out["kind"] = kind
		if kind == "blood_feud":
			out["grudge"] += 0.25 * float(link["intensity"])
			out["affection"] -= 0.15 * float(link["intensity"])
		out["reasons"].append(describe_link(clans, a_id, b_id))
		out["greeting"] = _greeting(kind, link, b)
	if a["region"] == b["region"]:
		var e2: Dictionary = EFFECTS["same_region"]
		out["affection"] += e2["affection"]
		out["reasons"].append("both families are from %s" % a["region"])
	var shared: Array = a["values"].filter(func(v): return b["values"].has(v))
	if not shared.is_empty() or (a["patron_god"] >= 0 and a["patron_god"] == b["patron_god"]):
		var e3: Dictionary = EFFECTS["like_minded"]
		out["affection"] += e3["affection"]
		out["respect"] += e3["respect"]
		out["reasons"].append("like-minded families (%s)" % (("both prize " + shared[0]) if not shared.is_empty() else "the same patron god, " + a["patron_name"]))
	return out


## "Lu (your family's old allies, fought bandits together at Red Ford)" for the inspect panel.
static func describe_link(clans: Array, a_id: int, b_id: int) -> String:
	var link: Dictionary = link_between(clans, a_id, b_id)
	var b: Dictionary = clans[b_id]
	if link.is_empty():
		return "%s (no history)" % b["surname"]
	var place: String = link.get("place", "")
	match link["kind"]:
		"fought_together":
			return "%s (fought side by side at %s)" % [b["surname"], place]
		"intermarried":
			return "%s (intermarried, practically cousins)" % b["surname"]
		"allied":
			return "%s (old allies)" % b["surname"]
		"owes_debt":
			return "%s (they saved your family at %s; a debt of gratitude)" % [b["surname"], place]
		"owed_debt":
			return "%s (your family saved theirs at %s)" % [b["surname"], place]
		"old_rivals":
			return "%s (old rivals since %s)" % [b["surname"], place]
		"blood_feud":
			return "%s (blood feud, %s, since %s)" % [b["surname"], feud_heat(float(link["intensity"])), place]
	return b["surname"]


static func feud_heat(intensity: float) -> String:
	if intensity < 0.34:
		return "cold"
	if intensity < 0.67:
		return "warm"
	return "burning"


## Gives each disciple their family and the head start from family history.
## Uses only the public Disciple API (surname, rel_to, add_memory, backstory, set_meta).
## A disciple only feels a family link once they know of it: well-known families are
## recognised at once, others land in meta "family_links_unknown" for gossip to reveal later.
static func apply_to_cast(cast: Array, clans: Array, rng: RandomNumberGenerator) -> Array:
	var applied: Array = []
	for d in cast:
		var c: Dictionary = find_by_surname(clans, d.surname)
		d.set_meta("clan_id", c.get("id", -1))
		if not c.is_empty() and rng.randf() < 0.6 and not c["history"].is_empty():
			var h: Dictionary = c["history"][rng.randi_range(0, c["history"].size() - 1)]
			d.backstory.append("Family lore: %s" % h["text"])
	for a in cast:
		var ca: int = a.get_meta("clan_id", -1)
		var unknown: Array = []
		for b in cast:
			if a == b:
				continue
			var cb: int = b.get_meta("clan_id", -1)
			if ca < 0 or cb < 0:
				continue
			var m: Dictionary = starting_modifier(clans, ca, cb)
			if m["reasons"].is_empty():
				continue
			var knows: bool = rng.randf() < 0.35 + 0.6 * float(clans[cb]["reputation"]) or m["kind"] == "blood_feud" and rng.randf() < 0.7
			if not knows:
				unknown.append(b.id)
				continue
			var r: Dictionary = a.rel_to(b.id)
			var family := "between our families: %s" % m["reasons"][0]
			Why.shift(a, b, "affection", clampf(float(r["affection"]) + m["affection"], -1.0, 1.0), family, 0)
			Why.shift(a, b, "respect", clampf(float(r["respect"]) + m["respect"], -1.0, 1.0), family, 0)
			Why.shift(a, b, "grudge", clampf(float(r["grudge"]) + m["grudge"], 0.0, 1.0), family, 0)
			r["family"] = m["reasons"][0]
			applied.append({"from": a.id, "to": b.id, "kind": m["kind"], "reason": m["reasons"][0]})
			if m["kind"] == "blood_feud":
				a.add_memory("A %s is here. Our families have blood between us." % clans[cb]["surname"], 0.6)
			elif m["kind"] == "fought_together" or m["kind"] == "intermarried":
				a.add_memory("%s is a %s. %s" % [b.short_name(), clans[cb]["surname"], m["greeting"]], 0.35)
		a.set_meta("family_links_unknown", unknown)
	return applied


# ---------------------------------------------------------------- generation

static func _make_relations(rng: RandomNumberGenerator, clans: Array) -> void:
	var kinds := ["fought_together", "intermarried", "allied", "owes_debt", "old_rivals", "blood_feud"]
	var weights := [1.0, 1.0, 1.2, 0.8, 1.4, 1.2]
	for c in clans:
		var want: int = rng.randi_range(2, 4) - (c["relations"] as Dictionary).size()
		var guard := 0
		while want > 0 and guard < 30:
			guard += 1
			var o: Dictionary = clans[rng.randi_range(0, clans.size() - 1)]
			if o["id"] == c["id"] or c["relations"].has(str(o["id"])):
				continue
			var kind: String = kinds[_pick_index(rng, weights)]
			# Martial clans and bandits feud more; physicians and farmers ally more.
			if (c["status"] == "martial" or c["status"] == "bandits") and rng.randf() < 0.3:
				kind = "blood_feud"
			var place: String = PLACES[rng.randi_range(0, PLACES.size() - 1)]
			var since := rng.randi_range(0, 4)
			var intensity := rng.randf()
			if kind == "blood_feud" and since == 0:
				intensity = maxf(intensity, 0.7)   # recent blood burns
			var back := kind
			if kind == "owes_debt":
				back = "owed_debt"
			c["relations"][str(o["id"])] = {"kind": kind, "intensity": intensity, "place": place, "since": since}
			o["relations"][str(c["id"])] = {"kind": back, "intensity": intensity, "place": place, "since": since}
			want -= 1


static func _make_history(rng: RandomNumberGenerator, c: Dictionary, clans: Array) -> void:
	var h: Array = []
	h.append({"generations_ago": rng.randi_range(5, 9), "text": "The %s family came to %s as %s." % [c["surname"], c["region"], c["status_text"]]})
	for key in c["relations"].keys():
		var rel: Dictionary = c["relations"][key]
		var o: Dictionary = clans[int(key)]
		var g: int = rel["since"]
		var t := ""
		match rel["kind"]:
			"blood_feud":
				var starts := ["accused the %s family of poisoning a well" % o["surname"], "caught a %s son stealing %s" % [o["surname"], c["heirlooms"][0]],
					"lost a %s daughter to a %s duel" % [c["surname"], o["surname"]], "were cheated by the %s family at the river market" % o["surname"]]
				t = "The %s %s at %s. Two sons died in the duel that followed." % [c["surname"], starts[rng.randi_range(0, starts.size() - 1)], rel["place"]]
				if rel["intensity"] > 0.66:
					h.append({"generations_ago": 0, "text": "Last spring a %s cousin was beaten on %s. Everyone knows who did it." % [c["surname"], PLACES[rng.randi_range(0, PLACES.size() - 1)]]})
				elif rel["intensity"] < 0.34:
					h.append({"generations_ago": 0, "text": "The %s and %s quarrel is old now. The young ones barely know why." % [c["surname"], o["surname"]]})
			"fought_together":
				t = "%s and %s men held %s together against bandits." % [c["surname"], o["surname"], rel["place"]]
			"intermarried":
				t = "A %s daughter married into the %s family. The wedding lasted four days." % [c["surname"], o["surname"]]
			"allied":
				t = "The %s and %s families swore friendship over wine at %s." % [c["surname"], o["surname"], rel["place"]]
			"owes_debt":
				t = "The %s family pulled the %s out of the fire at %s. The debt is not forgotten." % [o["surname"], c["surname"], rel["place"]]
			"owed_debt":
				t = "The %s family saved the %s at %s, and reminds them often." % [c["surname"], o["surname"], rel["place"]]
			"old_rivals":
				t = "The %s and %s families have competed at %s for as long as anyone remembers." % [c["surname"], o["surname"], rel["place"]]
		h.append({"generations_ago": g, "text": t})
	if rng.randf() < 0.5:
		var misc := ["A %s ancestor passed the imperial exam on the ninth try." % c["surname"],
			"The %s family lost %s in a flood, then found it in a fish." % [c["surname"], c["heirlooms"][0]],
			"A %s great-aunt became a nun, then a bandit, then a nun again." % c["surname"],
			"The %s family's engagement with a magistrate's son was broken off in public." % c["surname"]]
		h.append({"generations_ago": rng.randi_range(1, 4), "text": misc[rng.randi_range(0, misc.size() - 1)]})
	h.sort_custom(func(x, y): return int(x["generations_ago"]) > int(y["generations_ago"]))
	c["history"] = h


static func _expectation(rng: RandomNumberGenerator, c: Dictionary, clans: Array) -> String:
	for key in c["relations"].keys():
		var rel: Dictionary = c["relations"][key]
		if rel["kind"] == "blood_feud" and rel["intensity"] > 0.5:
			return "Remember what the %s did." % clans[int(key)]["surname"]
	var opts := ["Bring honour to the %s name." % c["surname"], "Do not come home empty-handed.",
		"Become an Elder. Your mother has told everyone already.", "Send money. Also letters. Mostly money."]
	return opts[rng.randi_range(0, opts.size() - 1)]


static func _greeting(kind: String, link: Dictionary, b: Dictionary) -> String:
	match kind:
		"fought_together":
			return "Our grandfathers held %s together!" % link["place"]
		"intermarried":
			return "Practically cousins!"
		"owes_debt":
			return "My family owes the %s a great debt." % b["surname"]
		"blood_feud":
			return "..."
	return ""


static func _pick_index(rng: RandomNumberGenerator, weights: Array) -> int:
	var total := 0.0
	for w in weights:
		total += w
	var r := rng.randf() * total
	for i in weights.size():
		r -= weights[i]
		if r <= 0.0:
			return i
	return weights.size() - 1


static func _pick_n(rng: RandomNumberGenerator, from: Array, n: int) -> Array:
	var pool := from.duplicate()
	var out: Array = []
	for _i in mini(n, pool.size()):
		var j := rng.randi_range(0, pool.size() - 1)
		out.append(pool[j])
		pool.remove_at(j)
	return out

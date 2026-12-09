extends RefCounted
## Lets the ghosts, letters and feuds (scripts/kin/) read the world's real clans
## (scripts/worldgen/clans.gd) instead of the stand-in families in family_source.gd.
## family_source.gd forwards to this object when sim.clans exists.

const Clans = preload("res://scripts/worldgen/clans.gd")
const FamilySource = preload("res://scripts/kin/family_source.gd")
const KIND_MAP := {"blood_feud": "feud", "old_rivals": "rivals", "owes_debt": "owes_gratitude", "owed_debt": "owes_gratitude", "intermarried": "allied"}

var sim
var clans: Array = []
var _extra := {}   # world memory written during play: "a|b" -> relation


func _init(s) -> void:
	sim = s
	if not s.world.is_empty():
		clans = s.world["clans"]


func _clan(surname: String) -> Dictionary:
	return Clans.find_by_surname(clans, surname)


func family_of(d) -> Dictionary:
	var c := _clan(d.surname)
	if c.is_empty():
		return {}
	var hist: Array = []
	for h in c["history"]:
		hist.append(str(h["text"]))
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(d.surname)
	var rels: Array = []
	var used := {}
	for _i in rng.randi_range(2, 4):
		var rel: String = FamilySource.RELATIONS[rng.randi_range(0, FamilySource.RELATIONS.size() - 1)]
		if used.has(rel):
			continue
		used[rel] = true
		rels.append({"name": "%s %s" % [d.surname, FamilySource.RELATIVE_GIVEN[rng.randi_range(0, FamilySource.RELATIVE_GIVEN.size() - 1)]], "relation": rel, "alive": true})
	return {
		"surname": c["surname"], "region": c["region"], "trade": c["status_text"],
		"status": float(c["reputation"]), "wealth": clampf(float(c["reputation"]) - 0.1, 0.0, 1.0),
		"heirloom": c["heirlooms"][0] if not c["heirlooms"].is_empty() else "an old family seal",
		"expectation": c["expects"] if c["expects"] != "" else "bring honour to the family name",
		"hardliner": rels[0]["name"] if not rels.is_empty() else "Uncle " + d.surname, "relatives": rels, "history": hist,
	}


func relation(a: String, b: String) -> Dictionary:
	var key := a + "|" + b if a < b else b + "|" + a
	if _extra.has(key):
		return _extra[key]
	var ca := _clan(a)
	var cb := _clan(b)
	if ca.is_empty() or cb.is_empty():
		return {}
	var link: Dictionary = Clans.link_between(clans, int(ca["id"]), int(cb["id"]))
	if link.is_empty():
		return {"kind": "", "intensity": 0.0, "story": ""}
	var kind: String = KIND_MAP.get(link["kind"], link["kind"])
	var out := {"kind": kind, "intensity": float(link.get("intensity", 0.4)), "story": Clans.describe_link(clans, int(ca["id"]), int(cb["id"]))}
	if link["kind"] == "owes_debt":
		out["debtor"] = a
	elif link["kind"] == "owed_debt":
		out["debtor"] = b
	return out


func record(a: String, b: String, kind: String, intensity: float, text: String) -> void:
	var key := a + "|" + b if a < b else b + "|" + a
	_extra[key] = {"kind": kind, "intensity": clampf(intensity, 0.0, 1.0), "story": text}

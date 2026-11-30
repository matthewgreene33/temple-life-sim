extends RefCounted
## The optional "Build on the ruins" setting (systems-map.md §18).
##
## At the end of a Season we write down what the temple leaves behind: graves, statues of
## heroes and beasts, a scorched foundation, and any Eternal objects still lying where they were.
## When the setting is on, the next temple may be generated on or near those ruins. The remains
## appear as lore: NPCs tell (half-remembered) stories about them, you can visit the grave of a
## disciple you once were, and Eternal things left there can be found again.
##
## The record keeps the last MAX_LAYERS temples, so very old ruins can sit under newer ones.

const MAX_LAYERS := 3
const ON_RUINS_CHANCE := 0.65          # with the setting on: on the ruins, else near them

## How stories fade with each generation (layer age 0 = last Season).
const HEARSAY := ["", "People say ", "Grandmothers say ", "Nobody really knows, but "]

## layers: newest first. Each: {season, season_name, temple_name, scorched, graves: [], statues: [], relics: [ids], notes: []}
var layers: Array = []


## Starts a record of the Season that just ended. graves: [{name, died, honoured, was_player}],
## statues: [{of, kind: "hero"|"beast"|"abbot", text}], relic_ids: Eternal items left at the site.
func record_season(season: int, season_name: String, temple_name: String, scorched: bool,
		graves: Array, statues: Array, relic_ids: Array, notes: Array = []) -> void:
	layers.push_front({"season": season, "season_name": season_name, "temple_name": temple_name,
		"scorched": scorched, "graves": graves.duplicate(true), "statues": statues.duplicate(true),
		"relics": relic_ids.duplicate(), "notes": notes.duplicate()})
	while layers.size() > MAX_LAYERS:
		layers.pop_back()


## New Season with the setting on. Returns {placement: "on"|"near"|"none", features: [...], stories: [...],
## relic_ids: [...]} where each feature is {kind, name, lore, age, was_player}. The map generator
## decides where to put them; the cast generator can hand `stories` to NPCs to tell.
func plan_new_season(rng: RandomNumberGenerator, enabled: bool) -> Dictionary:
	var out := {"placement": "none", "features": [], "stories": [], "relic_ids": []}
	if not enabled or layers.is_empty():
		return out
	out["placement"] = "on" if rng.randf() < ON_RUINS_CHANCE else "near"
	for age in layers.size():
		var L: Dictionary = layers[age]
		# Things further back are more likely to have crumbled.
		var keep := 1.0 - age * 0.25
		var pre: String = HEARSAY[mini(age + 1 if out["placement"] == "near" else age, HEARSAY.size() - 1)]
		if L["scorched"] and rng.randf() < keep + 0.2:
			out["features"].append({"kind": "foundation", "name": "Scorched foundation of %s" % L["temple_name"], "age": age,
				"lore": "%s%s burned in the Season %s." % [pre, L["temple_name"], L["season_name"]], "was_player": false})
		elif rng.randf() < keep:
			out["features"].append({"kind": "foundation", "name": "Old foundation stones of %s" % L["temple_name"], "age": age,
				"lore": "%sthere was a temple here once, called %s." % [pre, L["temple_name"]], "was_player": false})
		for g in L["graves"]:
			if rng.randf() > keep + (0.3 if g.get("honoured", false) else 0.0):
				continue
			var lore := "%s%s is buried here. %s" % [pre, g["name"], g.get("died", "")]
			out["features"].append({"kind": "grave", "name": "Grave of %s" % g["name"], "age": age,
				"lore": lore.strip_edges(), "was_player": g.get("was_player", false), "honoured": g.get("honoured", false)})
			if g.get("honoured", false):
				out["stories"].append("%s%s died a hero in the Season %s. Light incense when you pass." % [pre, g["name"], L["season_name"]])
		for s in L["statues"]:
			if rng.randf() > keep + 0.2:
				continue
			out["features"].append({"kind": "statue", "name": "Statue of %s" % s["of"], "age": age,
				"lore": "%s%s" % [pre, s.get("text", "this is %s." % s["of"])], "was_player": false, "statue_kind": s.get("kind", "hero")})
			if s.get("kind", "") == "beast":
				out["stories"].append("%sthe %s came out of the mountain in the Season %s. Do not go near the old well at night." % [pre, s["of"], L["season_name"]])
		for n in L["notes"]:
			out["stories"].append(pre + str(n))
		out["relic_ids"].append_array(L["relics"])
	return out


func to_dict() -> Dictionary:
	return {"layers": layers.duplicate(true)}


static func from_dict(d: Dictionary):
	var r = load("res://scripts/items/ruins.gd").new()
	r.layers = Array(d.get("layers", [])).duplicate(true)
	return r

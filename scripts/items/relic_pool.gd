extends RefCounted
## The world's relic pool: Eternal objects that outlive a Season (systems-map.md §18).
##
## At the end of a Season, the few most resonant objects may become Eternal and join the pool.
## When a new Season is generated, the generator may draw from it. A relic keeps its name,
## history and power, and its legend grows each time it comes back. It belongs to the world,
## not the player: your old bowl can turn up in a stranger's hands.
##
## Limits keep each one special: at most PER_SEASON join each Season, and the pool holds POOL_CAP.

const Item = preload("res://scripts/items/item.gd")
const Resonance = preload("res://scripts/items/resonance.gd")

const POOL_CAP := 24
const PER_SEASON := 3
## How a relic comes back (§18). weight, and which items suit it.
const RETURN_MODES := {
	"found": {"weight": 3.0, "text": "Foragers bring back %s from the hills, wrapped in an old robe."},
	"dug_up": {"weight": 2.0, "text": "Builders digging a new foundation strike %s."},
	"sacred_focus": {"weight": 1.0, "text": "The temple is founded around %s. It is what everyone here prays to."},
	"visiting_master": {"weight": 1.5, "text": "A visiting master arrives carrying %s, and says it chose them."},
	"rival_sect": {"weight": 1.0, "text": "A rival sect claims %s is theirs, and has it to prove it."},
	"beast_lair": {"weight": 1.5, "text": "%s lies in a beast's lair, among the bones of the last person who came for it."},
	"haunted": {"weight": 2.0, "text": "%s is found in the old well. Nobody who touches it sleeps well."},
}
## Broken-translated legend lines added each time something returns.
const RETURN_LEGEND := [
	"This %s is come back in the %s. It remember.",
	"In the %s the %s is return again, more famous than before.",
	"Old people say the %s was already old in the %s.",
	"The %s did not stay lost in the %s. It never does.",
]

## Each entry: {item: Dictionary, joined_season, joined_name, appearances: [{season, season_name, mode}],
##              in_play: bool, lost: bool}
var entries: Array = []


func size() -> int:
	return entries.size()


func _find(id: String) -> int:
	for i in entries.size():
		if str(entries[i]["item"].get("id", "")) == id:
			return i
	return -1


func _points(e: Dictionary) -> float:
	return float(e["item"].get("resonance", {}).get("points", 0.0))


## End of Season: offer the Season's candidates (item_world.gd eternal_candidates). Returns the
## Items that became Eternal. When the pool is full a newcomer must outshine the weakest relic,
## and the weakest one fades from the world.
func consider(candidates: Array, season: int, season_name: String) -> Array:
	var accepted: Array = []
	for it in candidates:
		if accepted.size() >= PER_SEASON:
			break
		if _find(it.id) != -1:
			continue
		if entries.size() >= POOL_CAP:
			var weakest := -1
			for i in entries.size():
				if entries[i]["in_play"]:
					continue
				if weakest == -1 or _points(entries[i]) < _points(entries[weakest]):
					weakest = i
			if weakest == -1 or _points(entries[weakest]) >= it.resonance.points:
				continue
			entries.remove_at(weakest)
		it.resonance.make_eternal(season)
		it.add_history(season, 0, "Became Eternal at the end of the Season %s." % season_name)
		entries.append({"item": it.to_dict(), "joined_season": season, "joined_name": season_name,
			"appearances": [], "in_play": false, "lost": false})
		accepted.append(it)
	return accepted


## New Season: draw relics to place in the world. Returns [{item, mode, text}], each Item
## ready to spawn into the new Season's ItemWorld with no owner (its old owners stay in owners_past).
## `count` -1 rolls it: usually 0 to 2, so a return still feels like an event.
## `want_focus` asks for one relic suitable to be the new temple's Sacred Focus.
func draw(rng: RandomNumberGenerator, season: int, season_name: String, count: int = -1, want_focus: bool = false) -> Array:
	var avail: Array = []
	for e in entries:
		if not e["in_play"] and not e["lost"]:
			avail.append(e)
	if count < 0:
		count = 0
		for _i in 2:
			if rng.randf() < 0.45:
				count += 1
	count = mini(count, avail.size())
	var out: Array = []
	for n in count:
		# Older, more powerful relics come back a little more often.
		var total := 0.0
		for e in avail:
			total += 1.0 + _points(e) / 100.0
		var r := rng.randf() * total
		var pick = avail[0]
		for e in avail:
			r -= 1.0 + _points(e) / 100.0
			if r <= 0.0:
				pick = e
				break
		avail.erase(pick)
		var it = Item.from_dict(pick["item"])
		var mode := "sacred_focus" if want_focus and n == 0 else _pick_mode(rng, it)
		_grow_legend(rng, it, season_name)
		it.resonance.add("return", -season)
		it.owner_id = Item.NO_OWNER if mode != "sacred_focus" else Item.TEMPLE
		it.holder = ""
		it.hidden = mode in ["dug_up", "beast_lair", "haunted"]
		pick["in_play"] = true
		pick["appearances"].append({"season": season, "season_name": season_name, "mode": mode})
		it.add_history(season, 0, "Returned in the Season %s (%s)." % [season_name, mode.replace("_", " ")])
		out.append({"item": it, "mode": mode, "text": RETURN_MODES[mode]["text"] % it.display_name()})
	return out


func _pick_mode(rng: RandomNumberGenerator, it) -> String:
	var w := {}
	for k in RETURN_MODES:
		w[k] = float(RETURN_MODES[k]["weight"])
	if it.is_blade():
		w["beast_lair"] *= 3.0
		w["visiting_master"] *= 2.0
		w["rival_sect"] *= 2.0
	else:
		w["beast_lair"] *= 0.3
	if it.tags.has("haunted") or it.resonance.emotion != "":
		w["haunted"] *= 3.0
	else:
		w["haunted"] *= 0.2
	if it.kind in ["statue", "bell", "lamp"] or it.resonance.main_source() == "prayer":
		w["sacred_focus"] *= 3.0
	var total := 0.0
	for k in w:
		total += float(w[k])
	var r := rng.randf() * total
	for k in w:
		r -= float(w[k])
		if r <= 0.0:
			return k
	return "found"


func _grow_legend(rng: RandomNumberGenerator, it, season_name: String) -> void:
	var noun: String = it.kind if it.kind != "blade" else "sword"
	var t: String = RETURN_LEGEND[rng.randi_range(0, RETURN_LEGEND.size() - 1)]
	var line := ""
	if t.begins_with("This"):
		line = t % [noun, "Season " + season_name]
	elif t.begins_with("In the"):
		line = t % ["Season " + season_name, it.display_name()]
	else:
		line = t % [it.display_name(), "Season " + season_name]
	# A blade's legend names the beast it is famous for, in the temple's mangled way (§18).
	if it.is_blade():
		for e in it.blade.lineage:
			if e.get("kind", "") == "slew":
				line += " This sword is kill the %s." % e["beast"]
				break
	it.resonance.legend = (it.resonance.legend + " " + line).strip_edges()


## End of Season, for relics that were in play: write their new state back (more Resonance,
## new owners, new legend). Destroyed ones are lost for good, but remembered in `lost`.
func sync_back(world) -> void:
	for e in entries:
		if not e["in_play"]:
			continue
		var it = world.get_item(str(e["item"]["id"]))
		e["in_play"] = false
		if it == null:
			continue
		if it.destroyed:
			e["lost"] = true
		e["item"] = it.to_dict()


func to_dict() -> Dictionary:
	return {"entries": entries.duplicate(true)}


static func from_dict(d: Dictionary):
	var p = load("res://scripts/items/relic_pool.gd").new()
	p.entries = Array(d.get("entries", [])).duplicate(true)
	# Anything still marked in play came from a Season that never finished: free it.
	for e in p.entries:
		e["in_play"] = false
	return p

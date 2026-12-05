extends RefCounted
## One object in the world: a bowl, a broom, a love letter, a legendary blade.
## systems-map.md §14 (belongings), §18 (Resonance and eternal things), §26 (blades).
##
## Ownership and possession are kept apart on purpose:
##   owner_id   who it belongs to (the "mark" on it proves this)
##   holder     where it physically is right now (a container id, see item_world.gd)
## When they disagree, something has happened: a theft, a loan, a gift not yet given.

const Resonance = preload("res://scripts/items/resonance.gd")

const NO_OWNER := -1
const TEMPLE := -2             # owned by the temple itself (altar vessels, the treasury)

## Item kinds. "bonus" is the small Touched bonus each kind gets (§18 table).
const KINDS := {
	"bowl": {"bonus": "food tastes a little better", "stat": "meal_mood", "amount": 0.05},
	"cup": {"bonus": "tea stays warm longer", "stat": "rest_mood", "amount": 0.04},
	"broom": {"bonus": "sweeps faster", "stat": "dust_rate", "amount": 0.25},
	"brush": {"bonus": "characters come out cleaner", "stat": "study", "amount": 0.08},
	"beads": {"bonus": "prayer sinks deeper", "stat": "prayer", "amount": 0.08},
	"scripture": {"bonus": "the words stick", "stat": "study", "amount": 0.1},
	"robe": {"bonus": "warmer than it should be", "stat": "cold_resist", "amount": 0.1},
	"letter": {"bonus": "reading it calms the heart", "stat": "mood", "amount": 0.08},
	"keepsake": {"bonus": "holding it steadies the breath", "stat": "mood", "amount": 0.05},
	"staff": {"bonus": "strikes land a little truer", "stat": "combat", "amount": 0.05},
	"weapon": {"bonus": "strikes land a little truer", "stat": "combat", "amount": 0.05},
	"blade": {"bonus": "the edge never dulls", "stat": "combat", "amount": 0.08},
	"bell": {"bonus": "its ring carries further", "stat": "alarm", "amount": 0.2},
	"statue": {"bonus": "prayers here feel heard", "stat": "prayer", "amount": 0.1},
	"lamp": {"bonus": "burns longer on the same oil", "stat": "oil", "amount": 0.2},
	"tool": {"bonus": "work goes a little quicker", "stat": "work", "amount": 0.1},
	"trinket": {"bonus": "a faint warmth in the palm", "stat": "mood", "amount": 0.03},
}

var id := ""                       # unique across Seasons, e.g. "s3-17"
var kind := "trinket"
var name := ""                     # the plain name ("chipped blue bowl")
var true_name := ""                # given when Awakened ("Bowl of the Patient Saint")
var value := 1.0                   # in copper strings (§11)
var weight := 1.0                  # sleeve = 2, pouch = 4, chest = 40
var owner_id: int = NO_OWNER
var mark := ""                     # family seal, brushed name, tassel (§14). "" = unmarked
var holder := ""                   # container id in the ItemWorld, "" = nowhere (lost / destroyed)
var hidden := false                # tucked under a mattress, buried, in a hollow pillar
var fake_of := ""                  # a swapped-in fake names the item it imitates
var tags: Array = []               # "holy", "fragile", "loud", "hot", "haunted", ...
var born_season := 0
var maker := ""                    # "the smith Wen", "a Calamity Beast's horn", ...
var history: Array = []            # {season, day, text}: provenance, owner changes, legend moments
var owners_past: Array = []        # {name, season} so it can be recognised in later Seasons
var resonance = null               # Resonance
var blade = null                   # blade data (blade.gd) when kind == "blade"
var sword_look := {}
var destroyed := false


func _init() -> void:
	resonance = Resonance.new()


func display_name() -> String:
	return true_name if true_name != "" else name


func is_blade() -> bool:
	return blade != null


func is_eternal() -> bool:
	return resonance.stage == Resonance.ETERNAL


## The Touched bonus for this kind, or {} if not Touched yet.
func bonus() -> Dictionary:
	if resonance.stage < Resonance.TOUCHED:
		return {}
	var k: Dictionary = KINDS.get(kind, KINDS["trinket"])
	var mult := 1.0
	if resonance.stage == Resonance.AWAKENED:
		mult = 2.5
	elif resonance.stage == Resonance.ETERNAL:
		mult = 4.0
	return {"stat": k["stat"], "amount": float(k["amount"]) * mult, "text": k["bonus"]}


func add_history(season: int, day: int, text: String) -> void:
	history.append({"season": season, "day": day, "text": text})


## What you'd see on close inspection (§24c). `knows_owner` hides the owner's name for strangers.
func inspect_text(names: Dictionary = {}) -> String:
	var lines: Array = [display_name()]
	if true_name != "" and name != "":
		lines.append("(once just a %s)" % name)
	if mark != "":
		lines.append("Marked with %s." % mark)
	if owner_id >= 0 and names.has(owner_id):
		lines.append("Belongs to %s." % names[owner_id])
	elif owner_id == TEMPLE:
		lines.append("Belongs to the temple.")
	var glow: String = resonance.glow_text()
	if glow != "":
		lines.append(glow)
	if resonance.legend != "":
		lines.append(resonance.legend)
	if blade != null:
		lines.append(blade.describe())
	if fake_of != "":
		lines.append("Something about it is not quite right.")
	return "\n".join(PackedStringArray(lines))


# ---------------------------------------------------------------- save / load

func to_dict() -> Dictionary:
	var d := {
		"id": id, "kind": kind, "name": name, "true_name": true_name, "value": value, "weight": weight,
		"owner_id": owner_id, "mark": mark, "holder": holder, "hidden": hidden, "fake_of": fake_of,
		"tags": tags.duplicate(), "born_season": born_season, "maker": maker,
		"history": history.duplicate(true), "owners_past": owners_past.duplicate(true),
		"resonance": resonance.to_dict(), "destroyed": destroyed,
	}
	if blade != null:
		d["blade"] = blade.to_dict()
	if not sword_look.is_empty():
		d["sword_look"] = sword_look.duplicate(true)
	return d


static func from_dict(d: Dictionary):
	var Self = load("res://scripts/items/item.gd")
	var it = Self.new()
	it.id = str(d.get("id", ""))
	it.kind = str(d.get("kind", "trinket"))
	it.name = str(d.get("name", ""))
	it.true_name = str(d.get("true_name", ""))
	it.value = float(d.get("value", 1.0))
	it.weight = float(d.get("weight", 1.0))
	it.owner_id = int(d.get("owner_id", NO_OWNER))
	it.mark = str(d.get("mark", ""))
	it.holder = str(d.get("holder", ""))
	it.hidden = bool(d.get("hidden", false))
	it.fake_of = str(d.get("fake_of", ""))
	it.tags = Array(d.get("tags", [])).duplicate()
	it.born_season = int(d.get("born_season", 0))
	it.maker = str(d.get("maker", ""))
	it.history = Array(d.get("history", [])).duplicate(true)
	it.owners_past = Array(d.get("owners_past", [])).duplicate(true)
	it.resonance = Resonance.from_dict(d.get("resonance", {}))
	it.destroyed = bool(d.get("destroyed", false))
	it.sword_look = Dictionary(d.get("sword_look", {})).duplicate(true)
	if d.has("blade"):
		var Blade = load("res://scripts/items/blade.gd")
		it.blade = Blade.from_dict(d["blade"])
	return it


## Wraps one of the slice's original item dictionaries (cast_generator.gd) so the
## new systems can track it. The dictionary stays the source for the old theft code.
static func from_legacy(d: Dictionary, season: int):
	var Self = load("res://scripts/items/item.gd")
	var it = Self.new()
	it.id = "s%d-legacy-%s" % [season, str(d.get("id", 0))]
	it.name = str(d.get("name", "thing"))
	it.kind = guess_kind(it.name)
	it.value = float(d.get("value", 1))
	it.owner_id = int(d.get("owner", NO_OWNER))
	it.mark = str(d.get("mark", ""))
	it.born_season = season
	return it


static func guess_kind(item_name: String) -> String:
	var n := item_name.to_lower()
	for k in ["bowl", "cup", "broom", "brush", "beads", "robe", "letter", "bell", "lamp", "statue", "staff"]:
		if n.contains(k):
			return k
	if n.contains("sutra") or n.contains("scroll") or n.contains("manual"):
		return "scripture"
	if n.contains("sword") or n.contains("blade") or n.contains("saber"):
		return "blade"
	if n.contains("comb") or n.contains("hairpin") or n.contains("pendant") or n.contains("jade"):
		return "keepsake"
	return "trinket"

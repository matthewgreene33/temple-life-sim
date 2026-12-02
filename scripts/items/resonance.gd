extends RefCounted
## Resonance: the power worship, praise and cultivation quietly put into things (systems-map.md §18).
##
##   Dormant  -> Touched  : a small bonus and a faint glow on close inspection
##   Touched  -> Awakened : real power, a name and a short legend; blades may grow a will (§26b)
##   Awakened -> Eternal  : enters the world's relic pool and can return in future Seasons
##
## Points come from sources, each with its own weight. Repetition has diminishing returns
## per day, so one disciple praying at a bowl all night does not make a god of it; many
## people and big moments do.

const DORMANT := 0
const TOUCHED := 1
const AWAKENED := 2
const ETERNAL := 3

const STAGE_NAMES := ["Dormant", "Touched", "Awakened", "Eternal"]
const THRESHOLDS := [0.0, 12.0, 45.0, 120.0]

## Base points per source event.
const SOURCES := {
	"prayer": 0.6,        # prayed to (shrine, statue, the Sacred Focus, a grave visited often)
	"daily_use": 0.15,    # the bowl a saint ate from every day, the master's staff
	"cultivation": 1.2,   # carried through a breakthrough
	"battle": 1.5,        # wielded in a great duel or a beast fight
	"kill_beast": 12.0,   # the blade that killed the beast
	"chronicle": 6.0,     # present at a big Chronicle moment
	"retelling": 0.8,     # told about in a story
	"emotion": 3.0,       # steeped in emotion: a love letter never sent, a murdered disciple's robe
	"return": 5.0,        # came back in a new Season (its legend grows)
}
## How much of each source can count per day before it stops mattering.
const DAILY_CAP := {
	"prayer": 6.0, "daily_use": 0.6, "cultivation": 6.0, "battle": 9.0, "retelling": 4.0, "emotion": 9.0,
}

var points := 0.0
var stage := DORMANT
var by_source := {}               # source -> lifetime points (shapes the legend)
var _today := {}                  # source -> points counted today
var _today_day := -1
var legend := ""                  # short legend, written on Awakening
var emotion := ""                 # dominant feeling, if any ("grief", "longing", "rage")
var eternal_season := -1          # Season it became Eternal in


## Adds resonance. Returns the new stage if this crossed a threshold, else -1.
func add(source: String, day: int, scale: float = 1.0) -> int:
	if day != _today_day:
		_today_day = day
		_today.clear()
	var amount: float = float(SOURCES.get(source, 0.5)) * scale
	if DAILY_CAP.has(source):
		var room: float = float(DAILY_CAP[source]) - float(_today.get(source, 0.0))
		amount = clampf(amount, 0.0, maxf(room, 0.0))
	if amount <= 0.0:
		return -1
	_today[source] = float(_today.get(source, 0.0)) + amount
	by_source[source] = float(by_source.get(source, 0.0)) + amount
	points += amount
	var before := stage
	# Eternal is never reached by points alone: the relic pool has to accept it (relic_pool.gd).
	while stage < AWAKENED and points >= THRESHOLDS[stage + 1]:
		stage += 1
	return stage if stage != before else -1


## True once it has enough points to be considered for the relic pool.
func ready_for_eternity() -> bool:
	return stage == AWAKENED and points >= THRESHOLDS[ETERNAL]


func make_eternal(season: int) -> void:
	stage = ETERNAL
	eternal_season = season


func stage_name() -> String:
	return STAGE_NAMES[stage]


## The source that gave it the most power: "prayer", "battle", ...
func main_source() -> String:
	var best := ""
	var best_v := -1.0
	for k in by_source:
		if float(by_source[k]) > best_v:
			best_v = float(by_source[k])
			best = k
	return best


func glow_text() -> String:
	match stage:
		TOUCHED:
			return "Looked at closely, it has a faint glow."
		AWAKENED:
			return "It glows softly, even in daylight. Something in it is awake."
		ETERNAL:
			return "It is old in a way that has nothing to do with years. The air around it hums."
	return ""


func to_dict() -> Dictionary:
	return {"points": points, "stage": stage, "by_source": by_source.duplicate(), "legend": legend,
		"emotion": emotion, "eternal_season": eternal_season}


static func from_dict(d: Dictionary):
	var r = load("res://scripts/items/resonance.gd").new()
	r.points = float(d.get("points", 0.0))
	r.stage = int(d.get("stage", DORMANT))
	r.by_source = Dictionary(d.get("by_source", {})).duplicate()
	r.legend = str(d.get("legend", ""))
	r.emotion = str(d.get("emotion", ""))
	r.eternal_season = int(d.get("eternal_season", -1))
	return r

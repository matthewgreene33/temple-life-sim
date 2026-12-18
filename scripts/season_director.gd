extends RefCounted
## The Season's story director: a pacing budget so not every storyline happens every Season.
##
## Each Season gets a *flavour* (a quiet Season, a Season of guests, a Season of steel...) and a
## drama budget. At the start of the Season the director picks a varied, limited set of storylines
## that fit the budget and the world (low Divine Favour brings more pilgrims to pray for help, a
## famous temple draws rival sects, unhappy disciples invite poachers), and gives each a day.
## Storylines that ran in the last Seasons are less likely to come straight back.
##
## Other systems use it, duck-typed, through `sim.director` (also `sim.pacing`):
##
##   register(kind, spec)           -> a storyline the director may plan ahead at Season start.
##       spec: {cost: int, weight: float 0..1, tags: Array, min_day: int, max_from_end: int,
##              condition: Callable(sim) -> bool, weight_fn: Callable(sim) -> float}
##       Register before the first day (in your setup()). Late registrations are planned at once.
##   planned(kind) -> bool          -> was it picked for this Season?
##   day_for(kind) -> int           -> the day it was given (-1 if not planned).
##   request(kind, weight = 0.5, min_day = 1) -> bool
##                                  -> "may this beat start now?" for things that come up
##                                     mid-Season. Planned kinds say yes from their day on; other
##                                     kinds are rolled against the budget left, today's load,
##                                     the flavour and how recently that kind ran.
##   note(kind)                     -> it actually happened (spends budget, feeds the history).
##
## Small things (chats, chores, a single theft) do not need to ask. Ask for anything that should
## not be in every Season: beasts after the first, raids, tournaments, visitors, madness...

const FLAVOURS := [
	{"id": "quiet", "name": "a Quiet Season", "budget": -2, "line": "The mountain is quiet. Even the crows are whisper.",
		"tags": {"quiet": 1.8, "combat": 0.5, "outside": 0.8}},
	{"id": "guests", "name": "a Season of Guests", "budget": 0, "line": "Many sandal is on the steps. Sweep twice.",
		"tags": {"outside": 2.2, "combat": 0.8}},
	{"id": "steel", "name": "a Season of Steel", "budget": 1, "line": "Everyone is sharpen something. Even the cook.",
		"tags": {"combat": 2.0, "quiet": 0.6}},
	{"id": "omens", "name": "a Season of Omens", "budget": 0, "line": "Strange thing is in the mist. Ghost is in the mist also.",
		"tags": {"spirit": 2.0, "beast": 1.5}},
	{"id": "troubled", "name": "a Troubled Season", "budget": 1, "line": "Trouble is come from every direction, like rain.",
		"tags": {"outside": 1.3, "combat": 1.3, "spirit": 1.3}},
	{"id": "ordinary", "name": "an Ordinary Season", "budget": 0, "line": "Nothing special is planned. This is never true.",
		"tags": {}},
]

## Storylines the director owns. Other threads register theirs the same way.
const BUILTIN := {
	"raid": {"cost": 3, "weight": 0.45, "tags": ["combat", "outside"], "min_day": 3, "max_from_end": 1},
	"gate_kicker": {"cost": 2, "weight": 0.45, "tags": ["combat", "outside"], "min_day": 2, "max_from_end": 1},
	"wandering_beast": {"cost": 2, "weight": 0.4, "tags": ["beast", "combat"], "min_day": 3, "max_from_end": 1},
	"visiting_sect": {"cost": 2, "weight": 0.55, "tags": ["outside", "combat"], "min_day": 2, "max_from_end": 2},
	"pilgrims": {"cost": 1, "weight": 0.75, "tags": ["outside", "quiet"], "min_day": 2, "max_from_end": 1},
	"petitioner_trouble": {"cost": 1, "weight": 0.45, "tags": ["outside"], "min_day": 3, "max_from_end": 1},
}
const HISTORY_SEASONS := 3     # how many past Seasons dampen a repeat
const MAX_PER_TAG := 2         # no more than two combat (or two outside...) storylines per Season

## Kinds that ran in recent Seasons, newest last: [[kind, kind], [kind]...]. Survives New Season.
static var history: Array = []

var sim
var rng: RandomNumberGenerator
var flavour: Dictionary = {}
var budget := 5
var spent := 0
var specs := {}                # kind -> spec
var plan := {}                 # kind -> day
var happened := {}             # kind -> times this Season
var day_load := {}             # day -> cost of beats on that day
var is_planned := false
var log_lines: Array = []      # for the Chronicle / tests


func _init(s, r: RandomNumberGenerator) -> void:
	sim = s
	rng = r
	flavour = FLAVOURS[rng.randi_range(0, FLAVOURS.size() - 1)]
	for k in BUILTIN.keys():
		register(k, BUILTIN[k].duplicate())


# ---------------------------------------------------------------- registering and planning

func register(kind: String, spec: Dictionary) -> void:
	var s := {"cost": 1, "weight": 0.5, "tags": [], "min_day": 2, "max_from_end": 1}
	s.merge(spec, true)
	specs[kind] = s
	if is_planned:
		_try_plan(kind)


func _season_days() -> int:
	if sim.season != null:
		return int(sim.season.length_days)
	return Tuning.SEASON_DAYS_MAX


## Picks this Season's storylines. Runs once, the first time anyone asks (or on day 1).
func ensure_plan() -> void:
	if is_planned:
		return
	is_planned = true
	budget = clampi(4 + int(_season_days() / 3.0) + int(flavour["budget"]) + rng.randi_range(-1, 1), 3, 9)
	var pool: Array = specs.keys()
	pool.sort()   # deterministic order before the weighted draw
	var tag_count := {}
	while true:
		var total := 0.0
		var weights := {}
		for k in pool:
			var w := _weight(k)
			var s: Dictionary = specs[k]
			if w <= 0.0 or spent + int(s["cost"]) > budget:
				continue
			var crowded := false
			for t in s["tags"]:
				if int(tag_count.get(t, 0)) >= MAX_PER_TAG:
					crowded = true
			if crowded:
				continue
			weights[k] = w
			total += w
		if weights.is_empty():
			break
		# Not every slot gets filled: the stronger the leftover pull, the likelier another storyline.
		if plan.size() >= 2 and rng.randf() > minf(0.85, total / 2.5):
			break
		var r := rng.randf() * total
		var pick := ""
		for k in weights.keys():
			r -= float(weights[k])
			if r <= 0.0:
				pick = k
				break
		if pick == "":
			pick = weights.keys()[weights.size() - 1]
		pool.erase(pick)
		if _place(pick):
			for t in specs[pick]["tags"]:
				tag_count[t] = int(tag_count.get(t, 0)) + 1
	var parts: Array = []
	var kinds: Array = plan.keys()
	kinds.sort_custom(func(a, b): return int(plan[a]) < int(plan[b]))
	for k in kinds:
		parts.append("%s (Day %d)" % [k.replace("_", " "), plan[k]])
	var line := "(director) This is %s, drama budget %d. Planned: %s." % [flavour["name"], budget, ", ".join(parts) if not parts.is_empty() else "nothing"]
	log_lines.append(line)
	if sim.has_method("log_event"):
		sim.log_event("[color=#c0a0ff]%s[/color]" % line, false)


func _try_plan(kind: String) -> void:
	if _weight(kind) <= 0.0 or spent + int(specs[kind]["cost"]) > budget:
		return
	if rng.randf() < _weight(kind):
		_place(kind)


## Gives a storyline a day, avoiding days that already hold a big beat. Spends its cost.
func _place(kind: String) -> bool:
	var s: Dictionary = specs[kind]
	var lo: int = maxi(1, int(s["min_day"]))
	var hi: int = maxi(lo, _season_days() - int(s["max_from_end"]))
	var days: Array = []
	for dday in range(lo, hi + 1):
		days.append(dday)
	for i in range(days.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t = days[i]
		days[i] = days[j]
		days[j] = t
	var cost: int = int(s["cost"])
	for dday in days:
		if int(day_load.get(dday, 0)) + cost <= 3 and not (cost >= 2 and int(day_load.get(dday, 0)) >= 2):
			plan[kind] = dday
			day_load[dday] = int(day_load.get(dday, 0)) + cost
			spent += cost
			return true
	return false


## How strongly this storyline pulls this Season: its base weight, the world, the flavour, history.
func _weight(kind: String) -> float:
	var s: Dictionary = specs[kind]
	if s.has("condition") and s["condition"] is Callable and (s["condition"] as Callable).is_valid():
		if not bool((s["condition"] as Callable).call(sim)):
			return 0.0
	var w: float = float(s["weight"])
	if s.has("weight_fn") and s["weight_fn"] is Callable and (s["weight_fn"] as Callable).is_valid():
		w = float((s["weight_fn"] as Callable).call(sim))
	w *= _world_bias(kind)
	for t in s["tags"]:
		w *= float(flavour["tags"].get(t, 1.0))
	w *= recent_damp(kind)
	return w


## The world state nudges what comes: low favour sends villagers up to pray, fame draws rivals,
## unhappy disciples draw poachers.
func _world_bias(kind: String) -> float:
	var favour := 0.55
	if sim.season != null:
		favour = float(sim.season.favour)
	var unhappy := 0
	var fame := 0.0
	for d in sim.cast:
		if float(d.mood) < -0.2:
			unhappy += 1
		fame += float(d.fame)
	match kind:
		"pilgrims", "petitioner_trouble":
			return 1.0 + maxf(0.0, 0.5 - favour)
		"visiting_sect":
			return 1.0 + minf(0.6, fame * 0.15) + 0.08 * unhappy
	return 1.0


## 1.0 if the kind has not run lately; less the more recent Seasons it appeared in.
func recent_damp(kind: String) -> float:
	var damp := 1.0
	for past in history:
		if (past as Array).has(kind):
			damp *= 0.4
	return damp


# ---------------------------------------------------------------- queries and requests

func planned(kind: String) -> bool:
	ensure_plan()
	return plan.has(kind)


func day_for(kind: String) -> int:
	ensure_plan()
	return int(plan.get(kind, -1))


## Should this beat start now? Planned kinds: yes from their day on (once). Others: a roll.
func request(kind: String, weight: float = 0.5, min_day: int = 1) -> bool:
	ensure_plan()
	var today: int = sim.day()
	if today < min_day:
		return false
	if plan.has(kind):
		return today >= int(plan[kind]) and int(happened.get(kind, 0)) == 0
	var cost := 1 if weight < 0.6 else (2 if weight < 0.85 else 3)
	if spent + cost > budget:
		return false
	if int(day_load.get(today, 0)) + cost > 3:
		return false
	if int(happened.get(kind, 0)) > 0 and rng.randf() > 0.25:
		return false   # the same kind twice in one Season is rare
	var chance := clampf(weight, 0.05, 1.0) * recent_damp(kind)
	if specs.has(kind):
		for t in specs[kind]["tags"]:
			chance *= float(flavour["tags"].get(t, 1.0))
	if rng.randf() >= clampf(chance, 0.0, 0.95):
		return false
	spent += cost
	day_load[today] = int(day_load.get(today, 0)) + cost
	return true


func note(kind: String) -> void:
	happened[kind] = int(happened.get(kind, 0)) + 1
	log_lines.append("Day %d: %s" % [sim.day(), kind])


## Called when the Season ends: what ran goes into the history for the next Seasons.
func season_over() -> void:
	var ran: Array = happened.keys()
	for k in plan.keys():
		if not ran.has(k):
			ran.append(k)
	history.append(ran)
	while history.size() > HISTORY_SEASONS:
		history.pop_front()


func summary() -> String:
	ensure_plan()
	var ran: Array = happened.keys()
	ran.sort()
	return "%s. %s Storylines: %s." % [flavour["name"].capitalize(), flavour["line"], ", ".join(ran) if not ran.is_empty() else "none"]

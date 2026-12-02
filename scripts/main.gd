extends Node2D
## The temple simulation for the first playable slice (watch mode, systems-map.md §24b).
## Owns the clock, the map, the cast, the notice board and the event feed, and resolves
## anything that involves more than one disciple (seating, gossip, theft, praise).

const TempleMap = preload("res://scripts/temple_map.gd")
const Disciple = preload("res://scripts/disciple.gd")
const CastGenerator = preload("res://scripts/cast_generator.gd")
const TempleUI = preload("res://scripts/ui.gd")
const PlayMode = preload("res://scripts/watch/play_mode.gd")
const Lines = preload("res://scripts/lines.gd")
const Combat = preload("res://scripts/combat.gd")
const WorldGen = preload("res://scripts/worldgen/world_gen.gd")
const TempleLore = preload("res://scripts/worldgen/temple_lore.gd")
const Clans = preload("res://scripts/worldgen/clans.gd")
const MindSystem = preload("res://scripts/mind/mind_system.gd")
const Progression = preload("res://scripts/progression.gd")
const Cultivation = preload("res://scripts/cultivation.gd")
const Season = preload("res://scripts/season.gd")
const Kitchen = preload("res://scripts/kitchen.gd")
const Elders = preload("res://scripts/elders.gd")
const EnvSim = preload("res://scripts/env/environment_sim.gd")
const Outdoors = preload("res://scripts/outdoors/outdoors.gd")
const Rituals = preload("res://scripts/rituals.gd")

## 0 = pick a random seed each Season. Set a number to replay the same Season.
@export var season_seed := 0
## The world (pantheon and clans) stays the same across Seasons; the Season seed picks this
## Season's god and temple from it. (Saving a per-player world is a later step.)
@export var world_seed := 1
## Off = the hand-made map from the first slice, with a random focus.
@export var generate_temple := true

static var _next_seed := 0

# Game minutes per real second; 1x is set by Tuning.DAY_REAL_MINUTES (the old build was 1.0, i.e. 24 real minutes a day).
const SPEEDS := [0.0, Tuning.GAME_MIN_PER_SEC, Tuning.GAME_MIN_PER_SEC * 2, Tuning.GAME_MIN_PER_SEC * 4, Tuning.GAME_MIN_PER_SEC * 8, Tuning.GAME_MIN_PER_SEC * 16, Tuning.GAME_MIN_PER_SEC * 32]
const START_MINUTE := 270.0   # 4:30 a.m. on day 1
const DAY_ROLLOVER := 240.0   # new day's bookkeeping at 4:00 a.m.
const PERIODS := ["Rat", "Ox", "Tiger", "Rabbit", "Dragon", "Snake", "Horse", "Goat", "Monkey", "Rooster", "Dog", "Pig"]
## The holy focus of the temple's cultivation. Not always a Buddha: anything epic enough.
const FOCI := [
	{"id": "buddha", "name": "the Great Buddha", "hall": "Hall of the Great Buddha", "short": "Buddha",
		"blessing": "fortune", "blessing_text": "extra Fortune"},
	{"id": "sword", "name": "the Sword Sealed in the Mountain", "hall": "Hall of the Sealed Sword", "short": "Sealed Sword",
		"blessing": "combat", "blessing_text": "Fortune counts double in a fight, and training goes faster"},
	{"id": "lamp", "name": "the Ever-Burning Lotus Lamp", "hall": "Hall of the Lotus Lamp", "short": "Lotus Lamp",
		"blessing": "mood", "blessing_text": "a lighter heart for the day"},
	{"id": "pearl", "name": "the Sleeping Dragon Pearl", "hall": "Hall of the Dragon Pearl", "short": "Dragon Pearl",
		"blessing": "health", "blessing_text": "wounds heal"},
	{"id": "bell", "name": "the Thunder Bell of the First Abbot", "hall": "Hall of the Thunder Bell", "short": "Thunder Bell",
		"blessing": "energy", "blessing_text": "a burst of energy"},
]
const DUTY_ROOMS := ["buddha_hall", "west_dorm", "east_dorm", "refectory", "woodshed"]

## The daily routine. The Prior pins it on the notice board each morning (§25).
const SCHEDULE := [
	{"id": "bell", "name": "Morning bell", "kind": "bell", "start": 300, "end": 305, "room": "courtyard"},
	{"id": "prayer", "name": "Morning prayer", "kind": "prayer", "start": 315, "end": 360, "room": "buddha_hall"},
	{"id": "breakfast", "name": "Breakfast", "kind": "meal", "start": 375, "end": 420, "room": "refectory"},
	{"id": "chores", "name": "Chores (see duty rota)", "kind": "chores", "start": 435, "end": 690, "room": ""},
	{"id": "lunch", "name": "Midday meal", "kind": "meal", "start": 705, "end": 750, "room": "refectory"},
	{"id": "training", "name": "Training and free time", "kind": "free", "start": 780, "end": 1020, "room": "courtyard"},
	{"id": "supper", "name": "Evening meal", "kind": "meal", "start": 1050, "end": 1095, "room": "refectory"},
	{"id": "evening", "name": "Free time", "kind": "free", "start": 1095, "end": 1260, "room": ""},
	{"id": "lights_out", "name": "Lights out", "kind": "sleep", "start": 1260, "end": 1440, "room": ""},
]

var rng := RandomNumberGenerator.new()
var focus: Dictionary = {}
var world: Dictionary = {}     # pantheon + clans (scripts/worldgen/world_gen.gd)
var temple: Dictionary = {}    # this Season's god, layout, precepts, festivals, history
var combat
var minds                      # scripts/mind/mind_system.gd: gossip, gatherings, appraisal
var progression
var cultivation
var season               # the Season clock, endings and hidden hearts (season.gd)
var kitchen
var elders                     # scripts/elders.gd: how many Elders, their strictness, inspection rounds and discipline
var outdoors            # weather, garden, Medicine Hall, sickness (scripts/outdoors/)
var weather             # the same weather object as outdoors.weather, for other systems
var rituals
var beasts_seen := 0
var beast_at := -1.0
var map
var env                        # fire, smoke and temperature (scripts/env/environment_sim.gd)
var ui
var mode            # play/watch mode, the player character, camera and director (watch/play_mode.gd)
var camera: Camera2D
var cast: Array = []
var by_id := {}
var items: Array = []

var total_minutes := START_MINUTE
var speed_index := 1
var speed_before_pause := 1
var day_started := -1
var fired := {}
var events_today: Array = []
var daily_posted := false
var incense_lit := false
var dust_credit := {}          # disciple id -> dust removed today
var seat_occ := {}             # Vector2i -> disciple id
var cushion_occ := {}
var print_clues: Array = []    # strangers' footprints that dusters swept away

var notices: Array = []
var notices_version := 0
var feed: Array = []           # {text, public, n, t} + where/ids/known/interest from play_mode.gd
var _feed_n := 0
var all_seeing := false
var selected = null
var selected_tile := Vector2i(-1, -1)
var info: Dictionary = {}   # lore page shown in the inspect panel: {title, sub, body}
var follow := false
var _map_redraw := 0.0
var _ui_refresh := 0.0


func _ready() -> void:
	var s := season_seed
	if _next_seed != 0:
		s = _next_seed
	if s == 0:
		s = randi() % 1000000 + 1
	season_seed = s
	rng.seed = s

	world = WorldGen.get_world(world_seed)
	if generate_temple:
		temple = WorldGen.generate_temple(world, rng)
	if not temple.is_empty() and not temple["layout"].is_empty():
		map = TempleMap.new(temple["layout"])
		focus = temple["focus"]
	else:
		map = TempleMap.new()
		focus = FOCI[rng.randi_range(0, FOCI.size() - 1)]
	add_child(map)
	map.seed_dust(rng)
	rituals = Rituals.new()   # drawn just above the map, below people
	add_child(rituals)
	map.focus_id = focus["id"]
	map.rooms["buddha_hall"]["name"] = focus["hall"]
	env = EnvSim.new()
	add_child(env)   # before the cast, so fire is drawn under people (smoke draws over them)
	env.setup(map, self, s)
	env.env_event.connect(_on_env_event)
	combat = Combat.new()
	combat.sim = self
	combat.rng = rng
	kitchen = Kitchen.new()
	kitchen.sim = self
	kitchen.rng = rng
	add_child(kitchen)

	minds = MindSystem.new(self)
	cast = CastGenerator.generate(rng, map, self)
	for d in cast:
		by_id[d.id] = d
		items.append_array(d.items)
		add_child(d)
	if not world.is_empty():
		Clans.apply_to_cast(cast, world["clans"], rng)
	progression = Progression.new()
	progression.setup(self)
	cultivation = Cultivation.new()
	cultivation.setup(self)
	kitchen.setup()
	elders = Elders.new()
	elders.sim = self
	elders.setup()

	outdoors = Outdoors.new()
	add_child(outdoors)
	move_child(outdoors, map.get_index() + 1)   # draw the garden under people
	outdoors.setup(self)
	weather = outdoors.weather

	camera = Camera2D.new()
	camera.position = map.temple_center() + Vector2(120, 0)
	camera.zoom = Vector2(0.85, 0.85)
	add_child(camera)
	camera.make_current()

	mode = PlayMode.new()
	mode.sim = self
	add_child(mode)

	ui = TempleUI.new()
	ui.sim = self
	add_child(ui)

	season = Season.new()
	season.sim = self
	season.rng = rng
	add_child(season)
	season.setup()
	rituals.setup(self)

	log_event("[b]A new Season begins at the mountain temple.[/b] (seed %d)" % season_seed, true)
	log_event("This temple's cultivation centres on [b]%s[/b]. Praying before it at dawn brings %s." % [focus["name"], focus["blessing_text"]], true)
	if not temple.is_empty():
		for line in WorldGen.intro_lines(temple):
			log_event(line, true)
	elders.announce()
	_new_day()
	for d in cast:
		d.asleep = true
		d.activity = "sleep"
		d.activity_left = 600.0
		d.goal_key = "sleep"
	ui.refresh()


# ---------------------------------------------------------------- clock

func day() -> int:
	return int(total_minutes / 1440.0) + 1


func minute_of_day() -> float:
	return fmod(total_minutes, 1440.0)


func is_night_for(d) -> bool:
	var m := minute_of_day()
	return m >= 1260.0 or m < d.wake_minute


static func fmt_time(m: float) -> String:
	var h := int(m / 60.0) % 24
	var mm := int(m) % 60
	var suffix := "a.m." if h < 12 else "p.m."
	var h12 := h % 12
	if h12 == 0:
		h12 = 12
	return "%d:%02d %s" % [h12, mm, suffix]


func period_name() -> String:
	var h := int(minute_of_day() / 60.0)
	return "Hour of the " + PERIODS[int((h + 1) / 2) % 12]


func current_event() -> Dictionary:
	var m := minute_of_day()
	for ev in events_today:
		if m >= float(ev["start"]) and m < float(ev["end"]):
			return ev
	return {}


func event_by_id(id: String) -> Dictionary:
	for ev in events_today:
		if ev["id"] == id:
			return ev
	return {}


func speed() -> float:
	if mode != null and mode.skipping:
		return mode.speed_override()
	return SPEEDS[speed_index]


func set_speed(i: int) -> void:
	speed_index = clampi(i, 0, mode.max_speed_index() if mode != null else SPEEDS.size() - 1)
	if speed_index > 0:
		speed_before_pause = speed_index
	ui.refresh()


func toggle_pause() -> void:
	set_speed(speed_before_pause if speed_index == 0 else 0)


# ---------------------------------------------------------------- main loop

func _process(delta: float) -> void:
	_move_camera(delta)
	var mins := delta * speed()
	while mins > 0.0 and not season.ended:
		var step := minf(mins, 1.0)
		_sim_step(step)
		mins -= step
	_map_redraw -= delta
	if _map_redraw <= 0.0:
		_map_redraw = 0.25
		map.queue_redraw()
	_ui_refresh -= delta
	if _ui_refresh <= 0.0:
		_ui_refresh = 0.2
		ui.refresh()


func _sim_step(m: float) -> void:
	total_minutes += m
	var mod := minute_of_day()
	if day() != day_started and mod >= DAY_ROLLOVER:
		_new_day()
	_fire_hooks(mod)
	map.add_dust(m)
	outdoors.step(m)
	for d in cast:
		d.tick(m)
	combat.step(m)
	cultivation.step(m)
	progression.step(m)
	season.step(m)
	kitchen.step(m)
	elders.step(m)
	env.step(m, cast)
	rituals.step(m)


func _once(key: String) -> bool:
	var k := "%d:%s" % [day(), key]
	if fired.has(k):
		return false
	fired[k] = true
	return true


func _fire_hooks(m: float) -> void:
	for ev in events_today:
		if m >= float(ev["start"]) and _once("start:" + ev["id"]):
			match ev["kind"]:
				"bell":
					pass   # rituals.gd reports how the morning drum and bell went (§30b)
				"prayer":
					log_event("Incense smoke and chanting: [b]morning prayer[/b] begins in the %s." % map.room_name("buddha_hall"), true)
				"meal":
					log_event("Gong! [b]%s[/b] in the Refectory." % ev["name"], true)
				"chores":
					log_event("Chores begin. Brooms out, excuses ready.", true)
				"sleep":
					log_event("The evening drum. Lights out.", true)
	if m >= 320.0 and not daily_posted and _once("fallback_post"):
		post_daily_notices(null)
	if m >= 1060.0 and _once("praise"):
		_evening_praise()
	if beast_at >= 0.0 and total_minutes >= beast_at:
		beast_at = -1.0
		combat.summon_beast()


func _new_day() -> void:
	season.new_day()
	day_started = day()
	daily_posted = false
	incense_lit = false
	dust_credit.clear()
	events_today = SCHEDULE.duplicate(true)
	progression.assign_duties()
	elders.new_day()
	for d in cast:
		d.new_day()
	if outdoors != null:
		outdoors.new_day()
	combat.add_todays_duels()
	progression.new_day()
	rituals.new_day()
	# Beasts (procedural, Forgotten Beast style): the first one always comes on day 2.
	if day() == 2 and beasts_seen == 0:
		beast_at = (day() - 1) * 1440.0 + 900.0
	elif day() > 2 and combat.beast == null and rng.randf() < 0.25:
		beast_at = (day() - 1) * 1440.0 + rng.randf_range(540.0, 1080.0)
	map.forget_old_prints(total_minutes, 2880.0)
	env.new_day()
	if day() > 1:
		log_event("[b]Day %d of the Season.[/b]" % day(), true)


# ---------------------------------------------------------------- fire, smoke and temperature

## Start a fire. The second argument may be a cause (String) or a culprit (a person);
## reason is the cause text when a culprit is given. Used by weather (lightning) and villains.
func start_fire(tile: Vector2i, culprit_or_cause = "", reason: String = "") -> bool:
	var culprit = null
	var cause := reason
	if culprit_or_cause is String:
		cause = culprit_or_cause if reason == "" else reason
	else:
		culprit = culprit_or_cause
	return env.ignite(tile, cause, false, culprit)


## Watch-mode nudge (L): a lamp is knocked over in a room where someone is.
func knock_over_lamp() -> void:
	var spots: Array = []
	for d in cast:
		if map.is_indoor_floor(d.tile):
			spots.append(d.tile)
	var t: Vector2i = spots[rng.randi_range(0, spots.size() - 1)] if not spots.is_empty() else Vector2i(6, 5)
	env.ignite(t, "a knocked-over oil lamp", true)


func _on_env_event(kind: String, data: Dictionary) -> void:
	var room: String = str(data.get("room", ""))
	match kind:
		"fire_started":
			var cause: String = str(data.get("cause", ""))
			log_event("[color=orange][b]Fire![/b][/color] The %s catches in the %s%s." % [data.get("material", "wood"), room, (" (" + cause + ")") if cause != "" else ""], true)
		"fire_spread":
			log_event("The fire spreads through the %s." % room, true)
		"fire_out":
			log_event("The last flames die. Smoke drifts over blackened timber.", true)
		"smoke_thick":
			log_event("Thick smoke fills the %s." % room, true)
		"wall_broken":
			log_event("A %s gives way%s." % [data.get("what", "wall"), " in the fire" if data.get("cause", "") == "fire" else ""], true)
		"wall_repaired":
			log_event("The %s is mended." % data.get("what", "wall"), true)
		"chimney_dirty":
			log_event("The chimney over the %s is thick with soot. Someone should sweep it." % room, false)
		"chimney_blocked":
			log_event("The chimney over the %s is blocked by %s." % [room, data.get("why", "something")], false)
		"chimney_fire":
			log_event("[color=orange]Soot catches fire in the %s chimney![/color]" % room, true)
		"chimney_swept":
			log_event("Someone sweeps the chimney clean.", true)
		"object_burned":
			log_event("The %s in the %s burns to ash." % [data.get("object", "thing"), room], true)
		"room_vented":
			var by = data.get("by")
			log_event("%s throws open the doors and windows of the %s." % [link(by) if by != null else "Someone", room], true)
		"person_overcome":
			var p = data.get("person")
			var why: String = {"smoke": "the smoke", "fire": "the flames", "cold": "the cold", "heat": "the heat"}.get(data.get("cause", ""), "the air")
			log_event("[b]%s is overcome by %s and goes Down.[/b]" % [link(p), why], true)


# ---------------------------------------------------------------- feed

## The one way any system ends the Season (systems-map.md §1). kind: "descent" or "ruin".
func end_season(kind: String, cause: String, blame: String = "") -> void:
	season.end_season(kind, cause, blame)


func link(d) -> String:
	return "[url=%d]%s[/url]" % [d.id, d.short_name()]


func log_event(text: String, public: bool) -> void:
	var line := "[color=#a89a80]Day %d %s[/color]  %s" % [day(), fmt_time(minute_of_day()), text]
	if not public:
		line = "[color=#7fb0d0](secret)[/color] " + line
	_feed_n += 1
	var entry := {"text": line, "public": public, "n": _feed_n, "t": total_minutes}
	feed.append(entry)
	if feed.size() > Tuning.FEED_CAP:
		feed.remove_at(0)
	if mode != null:
		mode.on_event(entry)   # who/where it happened, what the player knows, director interest
	var shown: bool = mode.entry_visible(entry) if mode != null else (public or all_seeing)
	if ui != null and shown:
		ui.append_feed(entry)


# ---------------------------------------------------------------- duels

## A spot in the ring of spectators around the duelling ground.
func duel_watch_spot(d) -> Vector2i:
	var ring: Array = []
	var c: Vector2i = map.DUEL_SPOT_A
	for y in range(c.y - 4, c.y + 5):
		for x in range(c.x - 4, c.x + 6):
			var t := Vector2i(x, y)
			var dist := absi(x - c.x) + absi(y - c.y)
			if dist >= 3 and dist <= 4 and map.walkable(t) and map.room_at(t) == "courtyard":
				ring.append(t)
	if ring.is_empty():
		return map.BOARD_FRONT
	return ring[(d.id * 5) % ring.size()]


# ---------------------------------------------------------------- footprints

func on_step(d, t: Vector2i) -> void:
	map.leave_print(t, {"who": d.id, "sandal": d.sandal, "size": d.foot_size, "t": total_minutes})
	if env != null:
		env.on_step(d, t)


# ---------------------------------------------------------------- notice board

func post_daily_notices(by) -> void:
	daily_posted = true
	notices = notices.filter(func(n): return n["kind"] != "daily")
	var poster: String = "the Prior" if by == null else by.full_title()
	var sched := "NOTICE. Day %d of the Season.\n" % day()
	for ev in events_today:
		if ev["kind"] in ["bell", "prayer", "meal", "chores", "free"]:
			var where := ""
			if map.rooms.has(ev["room"]):
				where = ", " + map.room_name(ev["room"])
			sched += "  %s: %s%s\n" % [fmt_time(ev["start"]), ev["name"], where]
	sched += "Please not to be late. The congee is wait for nobody."
	notices.append({"kind": "daily", "title": "Today's routine", "by": poster, "text": sched})

	var rota: String = progression.rota_text()
	notices.append({"kind": "daily", "title": "Duty rota", "by": poster, "text": rota})
	notices_version += 1
	if by != null:
		log_event("%s pins today's routine and duty rota on the notice board." % link(by), true)
	else:
		log_event("Today's routine and duty rota appear on the notice board.", true)


func post_lost_notice(d) -> void:
	var it = d.pending_notice
	d.pending_notice = null
	if it == null:
		return
	var reward := 5 + int(it["value"]) * 5
	var text := "LOST: %s, marked with %s. Is very precious to %s. If you find, please return. Reward: %d coin and big thank." % [it["name"], it["mark"], d.full_title(), reward]
	if d.suspects.has(it["id"]) and d.tv("pride") > 0.5 and d.tv("honesty") < 0.6:
		var s = by_id[d.suspects[it["id"]]]
		text += " Somebody who wear %s is know what I mean." % s.sandal
	text += " Who take it, %s is watching you." % focus["short"]
	notices.append({"kind": "lost", "title": "LOST", "by": d.full_title(), "text": text})
	notices_version += 1
	log_event("%s pins a LOST notice for their %s on the board." % [link(d), it["name"]], true)


func read_board(d) -> void:
	d.notices_read = notices_version


# ---------------------------------------------------------------- prayer and fortune

func light_incense(d) -> void:
	incense_lit = true
	log_event("%s lights fresh incense before %s." % [link(d), focus["name"]], true)


func grant_fortune(d, minutes_prayed: float) -> void:
	if minutes_prayed < 20.0:
		return
	var altar_clean: float = 1.0 - map.room_avg_dust("buddha_hall")
	var f: float = 0.03 + 0.08 * altar_clean + 0.05 * d.tv("piety") + (0.04 if incense_lit else 0.0)
	f = rituals.adjust_fortune(d, f)
	d.fortune = f
	match focus["blessing"]:
		"fortune":
			d.fortune += 0.03
		"mood":
			d.mood = minf(1.0, d.mood + 0.15)
		"health":
			d.heal_some(0.15)
		"energy":
			d.energy = minf(1.0, d.energy + 0.2)
	log_event("%s leaves prayer with hidden Fortune +%d%% (altar %d%% clean%s)." % [link(d), int(f * 100.0), int(altar_clean * 100.0), ", incense lit" if incense_lit else ""], false)
	if f > 0.13:
		d.bark("fortune")
	if mode != null and mode.is_player(d):
		ui.toast("Your prayer brings Fortune +%d%%. %s%s" % [int(f * 100.0), "The altar is clean. " if altar_clean > 0.8 else "A dusty altar dims it. ", "Draw a fortune stick by the altar for today's omen." if rituals != null else ""], 7.0)


## A roll that Fortune quietly tilts in the disciple's favour (systems-map.md §8).
func roll(d, chance_good: float) -> bool:
	return rng.randf() < chance_good + d.fortune


# ---------------------------------------------------------------- refectory seating

func choose_seat(d) -> Vector2i:
	if d.fav_seat.x >= 0:
		if not seat_occ.has(d.fav_seat):
			_take_seat(d, d.fav_seat)
			return d.fav_seat
		var squatter = by_id[seat_occ[d.fav_seat]]
		if squatter != d:
			d.bark("seat_taken")
			d.add_grudge(squatter, 0.12 * d.tv("pride"), "sat in my seat")
			log_event("%s finds %s sitting in their usual seat." % [link(d), link(squatter)], true)
	var best := Vector2i(-1, -1)
	var best_score := -INF
	var soc: float = d.tv("sociability")
	for s in map.seats:
		if seat_occ.has(s):
			continue
		var score := rng.randf() * 0.1
		var neighbours: Array = []
		for n in map.seat_neighbors(s):
			if seat_occ.has(n):
				neighbours.append(by_id[seat_occ[n]])
		if neighbours.is_empty():
			score += (1.0 - soc) * 0.4
		for o in neighbours:
			var r: Dictionary = d.rel_to(o.id)
			score += (float(r["affection"]) - float(r["grudge"]) * 1.5 + 0.1) * soc
			if o.role == "prior":
				score += d.tv("pride") * 0.3 - (1.0 - d.tv("courage")) * 0.3
		if map.is_head_seat(s):
			score += 2.0 if d.role == "prior" else -0.3
		if score > best_score:
			best_score = score
			best = s
	if best.x >= 0:
		_take_seat(d, best)
	return best


func _take_seat(d, s: Vector2i) -> void:
	seat_occ[s] = d.id
	d.seat = s


func release_seat(d) -> void:
	if seat_occ.get(d.seat, -1) == d.id:
		seat_occ.erase(d.seat)
	d.seat = Vector2i(-1, -1)


func claim_cushion(d) -> Vector2i:
	for c in map.cushions:
		if not cushion_occ.has(c):
			cushion_occ[c] = d.id
			d.cushion = c
			return c
	return Vector2i(-1, -1)


func release_cushion(d) -> void:
	if cushion_occ.get(d.cushion, -1) == d.id:
		cushion_occ.erase(d.cushion)
	d.cushion = Vector2i(-1, -1)


## Breakfast-table relationships (systems-map.md §8): who you finish a meal beside matters.
func meal_finished(d) -> void:
	if d.seat.x < 0:
		return
	var neighbours: Array = []
	for s in map.seat_neighbors(d.seat):
		if seat_occ.has(s):
			var n = by_id[seat_occ[s]]
			if n.activity == "eat":
				neighbours.append(n)
	if neighbours.is_empty():
		d.mood = minf(1.0, d.mood + 0.05 * (1.0 - d.tv("sociability")))
		if rng.randf() < 0.3:
			d.bark("eat_alone")
		return
	var elder_near := false
	for n in neighbours:
		if n.role == "prior":
			elder_near = true
	if elder_near and rng.randf() < 0.4:
		d.bark("elder_near")

	var p_spill: float = 0.04 + (0.18 if elder_near else 0.0) + 0.05 * d.tv("temper")
	if not roll(d, 1.0 - p_spill):
		_spill(d, neighbours)

	for n in neighbours:
		var amount: float = 0.04 + 0.06 * (d.tv("sociability") + n.tv("sociability")) * 0.5
		d.add_affection(n, amount)
		n.add_affection(d, amount)
		if n.role == "prior":
			var rr: Dictionary = d.rel_to(n.id)
			rr["respect"] = float(rr["respect"]) + 0.05
		share_gossip(d, n)
		share_gossip(n, d)
	if rng.randf() < 0.3:
		d.bark("eat_friend")


func _spill(d, neighbours: Array) -> void:
	d.bark("spill")
	d.face -= 0.05
	log_event("%s spills congee all down their robe." % link(d), true)
	for n in neighbours:
		if n.role != "prior" and n.tv("kindness") < 0.35:
			n.bark("mock")
			d.face -= 0.1
			log_event("%s laughs at %s." % [link(n), link(d)], true)
			d.add_grudge(n, 0.12 + 0.3 * d.tv("pride"), "laughed when I spilled congee")
		elif n.tv("kindness") > 0.6:
			n.bark("help")
			d.add_affection(n, 0.15)
		elif n.role == "prior":
			log_event("%s raises one eyebrow at %s." % [link(n), link(d)], true)


func _evening_praise() -> void:
	var prior = null
	for d in cast:
		if d.role == "prior":
			prior = d
	var best = null
	var best_amt := 0.0
	for id in dust_credit.keys():
		if dust_credit[id] > best_amt:
			best_amt = dust_credit[id]
			best = by_id[id]
	if best == null or prior == null:
		return
	# The Prior can only praise someone who is within earshot at supper.
	if absi(prior.tile.x - best.tile.x) + absi(prior.tile.y - best.tile.y) > 12:
		return
	prior.say("%s dust like a storm today. Everyone, look and learn." % best.given_name)
	log_event("At supper, %s praises %s: \"Dust like a storm today. Everyone, look and learn.\"" % [link(prior), link(best)], true)
	best.face += 0.1
	best.mood = minf(1.0, best.mood + 0.3)
	best.bark("praised")
	best.add_memory("The Prior praised my dusting in front of everyone.", 0.7)
	# Jealousy (systems-map.md §13): the proud who already dislike them take it badly.
	for d in cast:
		if d == best or d.role == "prior":
			continue
		var g: float = d.rel_to(best.id)["grudge"]
		if d.tv("pride") > 0.5 and g > 0.1:
			d.bark("jealous", {"target": best.given_name})
			d.add_grudge(best, 0.1 + 0.2 * d.tv("pride"), "everyone praises them")
		elif d.tv("pride") > 0.85:
			d.add_grudge(best, 0.05, "the Prior's favourite")


func add_dust_credit(d, amount: float) -> void:
	dust_credit[d.id] = float(dust_credit.get(d.id, 0.0)) + amount


# ---------------------------------------------------------------- chatting and gossip

func pick_chat_partner(d):
	var best = null
	var best_score := -INF
	for o in cast:
		if o == d or o.asleep or o.activity in ["pray", "lead_prayer", "cook", "steal", "hide"]:
			continue
		var r: Dictionary = d.rel_to(o.id)
		if float(r["grudge"]) > 0.3:
			continue
		var dist := absi(o.tile.x - d.tile.x) + absi(o.tile.y - d.tile.y)
		var score := float(r["affection"]) * 2.0 - float(dist) * 0.02 + rng.randf() * 0.3
		if score > best_score:
			best_score = score
			best = o
	return best


func chat_finished(a, b) -> void:
	var dist := absi(a.tile.x - b.tile.x) + absi(a.tile.y - b.tile.y)
	if dist > 3:
		a.bark("chat_missed", {"friend": b.given_name})
		return
	var amount: float = 0.03 + 0.05 * a.tv("sociability")
	a.add_affection(b, amount)
	b.add_affection(a, amount)
	a.bark("chat")
	share_gossip(a, b)
	share_gossip(b, a)
	minds.gossip(a, b)
	minds.gossip(b, a)
	minds.share_story(a, b)


## Beliefs travel between people who eat and talk together (npc-minds.md §6).
func share_gossip(teller, listener) -> void:
	kitchen.share_gossip(teller, listener)
	for key in teller.beliefs.keys():
		if listener.beliefs.has(key):
			continue
		var b: Dictionary = teller.beliefs[key]
		var thief = by_id[b["thief"]]
		if teller == thief:
			continue
		if teller.tv("honesty") < 0.25 and rng.randf() < 0.5:
			continue
		var copy := b.duplicate()
		copy["source"] = "heard from " + teller.short_name()
		listener.beliefs[key] = copy
		if listener.id == b["victim"]:
			listener.suspects[b["item_id"]] = thief.id
			listener.bark("heard_rumour", {"thief": thief.given_name})
			listener.add_grudge(thief, 0.35, "was seen at my chest")
			log_event("%s hears from %s that %s was seen at their chest." % [link(listener), link(teller), link(thief)], true)
		else:
			log_event("%s whispers to %s about %s and the %s." % [link(teller), link(listener), link(thief), b["item"]], false)


# ---------------------------------------------------------------- theft (systems-map.md §14)

func theft_window(thief, victim) -> bool:
	var m := minute_of_day()
	if m >= 1260.0 or m < 300.0:
		return false
	var has_loot := false
	for it in victim.items:
		if it["location"] == "chest":
			has_loot = true
	if not has_loot:
		return false
	if map.room_at(victim.tile) == victim.dorm:
		return false
	var dist := absi(victim.tile.x - victim.bed_tile.x) + absi(victim.tile.y - victim.bed_tile.y)
	if dist < 12:
		return false
	for d in cast:
		if d != thief and not d.asleep and map.room_at(d.tile) == victim.dorm:
			return false
	return true


func do_theft(thief, victim) -> void:
	var best = null
	var best_score := -1.0
	for it in victim.items:
		if it["location"] != "chest":
			continue
		var s: float = float(it["value"]) * (0.5 + thief.tv("greed")) + rng.randf()
		if s > best_score:
			best_score = s
			best = it
	if best == null:
		thief.scheme.clear()
		return
	best["location"] = "carried by " + thief.short_name()
	thief.carrying = best
	thief.scheme["stage"] = "carrying"
	thief.add_memory("Took %s's %s from their chest." % [victim.short_name(), best["name"]], 0.9)
	log_event("%s takes %s's %s (marked with %s) from the chest in the %s." % [link(thief), link(victim), best["name"], best["mark"], map.room_name(victim.dorm)], false)
	# Anyone awake in the room might see it. Good Fortune helps the thief stay unseen.
	for d in cast:
		if d == thief or d.asleep:
			continue
		var dist := absi(d.tile.x - thief.tile.x) + absi(d.tile.y - thief.tile.y)
		if dist > 6:
			continue
		# Same room: likely to notice. Outside: only through the paper walls.
		var notice: float = 0.4 + 0.4 * d.tv("curiosity")
		if map.room_at(d.tile) != victim.dorm:
			notice = 0.15 + 0.2 * d.tv("curiosity")
		if not roll(thief, 1.0 - notice):
			var key: String = "theft:%d" % best["id"]
			d.beliefs[key] = {"thief": thief.id, "victim": victim.id, "item": best["name"], "item_id": best["id"], "source": "saw it"}
			d.bark("witness", {"thief": thief.given_name, "victim": victim.given_name})
			d.add_memory("Saw %s open %s's chest." % [thief.short_name(), victim.short_name()], 0.8)
			log_event("%s sees %s at %s's chest!" % [link(d), link(thief), link(victim)], false)


func hide_loot(thief) -> void:
	var it = thief.carrying
	if it == null:
		return
	it["location"] = "hidden in a hollow log in the Woodshed"
	thief.carrying = null
	thief.scheme["stage"] = "done"
	var victim = by_id[thief.scheme["target"]]
	var r: Dictionary = thief.rel_to(victim.id)
	r["grudge"] = maxf(0.0, float(r["grudge"]) - 0.3)
	thief.mood = minf(1.0, thief.mood + 0.2)
	thief.bark("hide")
	thief.add_memory("Hid the %s in the hollow log. Feels even now." % it["name"], 0.7)
	log_event("%s hides the %s in a hollow log in the Woodshed. Grudge eases." % [link(thief), it["name"]], false)


## Dusting is detective work (systems-map.md §9, §14): a duster who wipes away
## strangers' footprints beside a bed remembers them.
func note_prints_while_dusting(duster, t: Vector2i) -> void:
	var dorm_id: String = map.room_at(t)
	if dorm_id != "west_dorm" and dorm_id != "east_dorm":
		return
	var resident := _resident_feet(dorm_id)
	for p in map.prints_near(t):
		var k: String = p["sandal"] + "|" + p["size"]
		if resident.has(k):
			continue
		print_clues.append({"dorm": dorm_id, "sandal": p["sandal"], "size": p["size"], "who": p["who"],
			"by": duster.id, "t": total_minutes})
		duster.add_memory("Swept away %s %s prints near a bed in the %s." % [p["size"], p["sandal"], map.room_name(dorm_id)], 0.3)
		log_event("%s sweeps away %s %s prints near a bed in the %s." % [link(duster), p["size"], p["sandal"], map.room_name(dorm_id)], false)


func _resident_feet(dorm_id: String) -> Dictionary:
	var resident := {}
	for d in cast:
		if d.dorm == dorm_id:
			resident[d.sandal + "|" + d.foot_size] = true
	return resident


## Owners check their chest at bedtime. A missing item starts the detective work.
func check_chest(d) -> void:
	for it in d.items:
		if it["location"] == "chest" or it["missed"]:
			continue
		it["missed"] = true
		d.mood = maxf(-1.0, d.mood - 0.4)
		d.bark("loss", {"item": it["name"]})
		d.add_memory("My %s is gone from my chest." % it["name"], 0.9)
		log_event("%s opens their chest: the %s is gone!" % [link(d), it["name"]], true)
		_investigate(d, it)
		d.pending_notice = it


func _investigate(victim, it) -> void:
	if victim.suspects.has(it["id"]):
		return
	# Footprints in the dust that don't belong to anyone who sleeps in this room.
	var resident := _resident_feet(victim.dorm)
	var foreign: Array = []
	for p in map.prints_in_room(victim.dorm):
		var k: String = p["sandal"] + "|" + p["size"]
		if not resident.has(k):
			foreign.append(p)
	var p0: Dictionary = {}
	if not foreign.is_empty():
		p0 = foreign[foreign.size() - 1]
	else:
		# The floor was dusted since. Ask whoever swept it today (if they'll talk).
		for c in print_clues:
			if c["dorm"] != victim.dorm or total_minutes - float(c["t"]) > 1440.0:
				continue
			var sweeper = by_id[c["by"]]
			if sweeper == victim or (sweeper.tv("honesty") > 0.3 and float(sweeper.rel_to(victim.id)["grudge"]) < 0.3):
				p0 = c
				if sweeper != victim:
					log_event("%s asks around. %s remembers sweeping away %s %s prints by the beds this morning." % [link(victim), link(sweeper), c["size"], c["sandal"]], true)
	if p0.is_empty():
		log_event("%s searches the floor. The dust shows nothing strange." % link(victim), false)
		return
	var matches: Array = cast.filter(func(d): return d.dorm != victim.dorm and d.sandal == p0["sandal"] and d.foot_size == p0["size"])
	victim.bark("suspect")
	if matches.size() == 1:
		var s = matches[0]
		victim.suspects[it["id"]] = s.id
		victim.add_grudge(s, 0.3, "footprints by my chest")
		log_event("%s studies %s %s prints in the dust and thinks of %s." % [link(victim), p0["size"], p0["sandal"], link(s)], false)
	else:
		var names: Array = []
		for s in matches:
			names.append(s.short_name())
		log_event("%s finds %s %s prints in the dust. Could be %s." % [link(victim), p0["size"], p0["sandal"], " or ".join(PackedStringArray(names))], false)


# ---------------------------------------------------------------- camera and input

func _move_camera(delta: float) -> void:
	if mode != null:
		mode.update_camera(delta)   # pan, follow, return-to-player, auto-director
		return
	var dir := Vector2.ZERO
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		dir.x -= 1
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		dir.x += 1
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		dir.y -= 1
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		dir.y += 1
	if dir != Vector2.ZERO:
		follow = false
		camera.position += dir * 600.0 * delta / camera.zoom.x
	elif follow and selected != null:
		camera.position = camera.position.lerp(selected.position, minf(1.0, delta * 5.0))


func _unhandled_input(event: InputEvent) -> void:
	if mode != null and mode.handle_input(event):
		return
	if event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_LEFT:
				_click(get_global_mouse_position())
			MOUSE_BUTTON_WHEEL_UP:
				if _mouse_over_panel():
					return
				camera.zoom = (camera.zoom * 1.1).clamp(Vector2(0.4, 0.4), Vector2(3, 3))
			MOUSE_BUTTON_WHEEL_DOWN:
				if _mouse_over_panel():
					return
				camera.zoom = (camera.zoom / 1.1).clamp(Vector2(0.4, 0.4), Vector2(3, 3))
	elif event is InputEventMouseMotion and (event.button_mask & (MOUSE_BUTTON_MASK_RIGHT | MOUSE_BUTTON_MASK_MIDDLE)) != 0:
		follow = false
		camera.position -= event.relative / camera.zoom.x
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_SPACE:
				toggle_pause()
			KEY_1:
				set_speed(1)
			KEY_2:
				set_speed(2)
			KEY_3:
				set_speed(3)
			KEY_4:
				set_speed(4)
			KEY_5:
				set_speed(5)
			KEY_6:
				set_speed(6)
			KEY_N:
				ui.toggle_board()
			KEY_TAB:
				set_all_seeing(not all_seeing)
			KEY_T:
				show_temple_info()
			KEY_F:
				follow = selected != null and not follow
			KEY_R:
				new_season()
			KEY_B:
				combat.summon_beast()
			KEY_G:
				season.ring_bell("a nudge from Heaven", "the watcher's wish")
			KEY_H:
				season.hearts.start_raid_now()
			KEY_K:
				kitchen.nudge_poison()
			KEY_L:
				knock_over_lamp()
			KEY_Y:
				env.show_temps = not env.show_temps
			KEY_ESCAPE:
				select(null)
				ui.close_board()


## True when the cursor is over a side panel (inspect, feed, board...), so the wheel scrolls
## it instead of zooming the world.
func _mouse_over_panel() -> bool:
	var h := get_viewport().gui_get_hovered_control()
	if h == null:
		return false
	var vp := get_viewport().get_visible_rect().size
	var r := h.get_global_rect()
	return r.size.x < vp.x * 0.9 or r.size.y < vp.y * 0.9


func _click(world: Vector2) -> void:
	var best = null
	var best_d := 22.0
	for d in cast:
		var dist: float = d.position.distance_to(world)
		if dist < best_d:
			best_d = dist
			best = d
	if best != null:
		select(best)
		return
	var t: Vector2i = map.world_to_tile(world)
	if t == map.BOARD or t == map.BOARD_FRONT:
		ui.toggle_board()
		return
	if map.objects.get(t, "") == "statue":
		show_focus_info()
		return
	select(null)
	selected_tile = t
	ui.refresh()


func show_focus_info() -> void:
	select(null)
	info = TempleLore.focus_page(temple, focus)
	ui.refresh()


func show_temple_info() -> void:
	select(null)
	info = TempleLore.temple_page(temple, focus)
	info["body"] = str(info["body"]) + elders.roster_text()
	ui.refresh()


func select(d) -> void:
	info = {}
	if selected != null:
		selected.selected = false
	selected = d
	selected_tile = Vector2i(-1, -1)
	if d != null:
		d.selected = true
	else:
		follow = false
	ui.refresh()


func set_all_seeing(on: bool) -> void:
	if on and mode != null and not mode.allows_all_seeing():
		on = false   # All-seeing is watch mode only (systems-map.md §24d)
	all_seeing = on
	ui.rebuild_feed()
	ui.refresh()


func new_season() -> void:
	_next_seed = randi() % 1000000 + 1
	get_tree().reload_current_scene()


# ---------------------------------------------------------------- inspect text (systems-map.md §24c)

func describe(d) -> String:
	var s := "[b]%s[/b]  (%s, %d)\n%s · %s · from %s\n" % [d.full_title(), d.rank, d.age, d.hall, "dorm: " + map.room_name(d.dorm), d.home]
	var doing: String = d.goal_text
	if not all_seeing and d.cover_text != "":
		doing = d.cover_text
	s += "\n[b]Right now:[/b] %s\n" % doing
	s += "[b]Mood:[/b] %s   [b]Hunger:[/b] %d%%   [b]Energy:[/b] %d%%\n" % [_mood_word(d.mood), int(d.hunger * 100), int(d.energy * 100)]
	if d.mind != null:
		s += d.mind.describe(all_seeing)
	s += "[b]Habits you've seen:[/b] %s\n" % ", ".join(PackedStringArray(d.quirks))
	s += "[b]Feet:[/b] %s, %s\n" % [d.foot_size, d.sandal]
	s += "[b]Fights with:[/b] %s, %s (%s)\n" % [d.style["name"], _skill_word(d.fighting), d.style.get("stance", "")]
	if d.blade != null:
		s += "[b]Carries:[/b] [color=#%s]%s[/color], a legendary blade %s\n" % [d.blade["glow"].to_html(false), d.blade["name"], d.blade["desc"]]
	var hurt: Array = []
	for k in d.wounds.keys():
		if float(d.wounds[k]) > 0.03:
			hurt.append(k if k != "internal" else "internal injury")
	if d.down:
		s += "[color=#ff8080][b]DOWN[/b][/color] "
	if not hurt.is_empty():
		s += "[b]Wounds:[/b] %s (health %d%%)\n" % [", ".join(PackedStringArray(hurt)), int(d.health() * 100.0)]
	s += outdoors.describe_extra(d)
	if d.fame > 0.0:
		s += "[b]Fame:[/b] %.1f\n" % d.fame
	s += elders.describe_line(d)
	s += progression.describe(d, all_seeing)
	if all_seeing:
		s += "\n[b]Traits[/b]\n"
		for t in CastGenerator.TRAITS:
			s += "  %-12s %s %.2f\n" % [t, _bar(d.tv(t)), d.tv(t)]
		s += "[b]Signature move:[/b] %s   [b]Fighting skill:[/b] %.2f\n" % [d.signature["name"], d.fighting]
		s += "[b]Coping:[/b] %s   [b]Says:[/b] \"%s\"\n" % [d.coping, d.catchphrase]
		s += "[b]Fortune today:[/b] +%d%%%s\n" % [int(d.fortune * 100.0), "" if d.fortune > 0.0 else " (did not pray)"]
		s += "[b]Backstory:[/b] %s\n" % " ".join(PackedStringArray(d.backstory))
		if not d.scheme.is_empty():
			s += "[color=#ff8080][b]Scheme:[/b] steal from %s (%s)[/color]\n" % [by_id[d.scheme["target"]].short_name(), d.scheme["stage"]]
	else:
		s += "\n[b]Traits:[/b] ???  (Tab: all-seeing view)\n"
	s += "\n[b]Between them and others[/b]\n"
	var rows: Array = []
	for oid in d.rel.keys():
		var r: Dictionary = d.rel[oid]
		rows.append([absf(r["affection"]) + float(r["grudge"]), oid, r])
	rows.sort_custom(func(a, b): return a[0] > b[0])
	var shown := 0
	for row in rows:
		if shown >= 5:
			break
		var r: Dictionary = row[2]
		var o = by_id[row[1]]
		var word := "friendly" if r["affection"] >= 0.3 else ("warm" if r["affection"] > 0.08 else "neutral")
		if all_seeing:
			s += "  %s: affection %.2f, grudge %.2f\n" % [o.short_name(), r["affection"], r["grudge"]]
		elif word != "neutral":
			s += "  %s: %s\n" % [o.short_name(), word]
		else:
			continue
		shown += 1
	if shown == 0:
		s += "  (nobody in particular yet)\n"
	s += season.describe_extra(d)
	s += rituals.describe_person(d)
	s += "\n[b]Belongings[/b]\n"
	for it in d.items:
		if all_seeing:
			s += "  %s, marked with %s: %s\n" % [it["name"], it["mark"], it["location"]]
		else:
			s += "  %s, marked with %s%s\n" % [it["name"], it["mark"], "  (missing!)" if it["missed"] else ""]
	if all_seeing:
		s += "\n[b]Memories[/b]\n"
		var mems: Array = d.memories.slice(maxi(0, d.memories.size() - 6))
		for mm in mems:
			s += "  Day %d %s: %s\n" % [mm["day"], fmt_time(mm["time"]), mm["text"]]
	s += kitchen.describe_person(d)
	var env_line: String = env.status_text(d) if env != null else ""
	if env_line != "":
		s += "\n[b]Air[/b]: %s\n" % env_line
	return s


func describe_tile(t: Vector2i) -> String:
	var s := "[b]%s[/b]  tile %d,%d\n" % [map.room_name(map.room_at(t)), t.x, t.y]
	if map.is_indoor_floor(t):
		s += "Dust: %d%%\n" % int(map.dust[map.idx(t)] * 100.0)
		s += "Room average dust: %d%%\n" % int(map.room_avg_dust(map.room_at(t)) * 100.0)
	var arr: Array = map.prints.get(t, [])
	if arr.is_empty():
		s += "No footprints here."
	else:
		s += "[b]Footprints in the dust:[/b]\n"
		for p in arr:
			var who := ""
			if all_seeing:
				who = "  (%s)" % by_id[p["who"]].short_name()
			s += "  %s %s, Day %d %s%s\n" % [p["size"], p["sandal"], int(p["t"] / 1440.0) + 1, fmt_time(fmod(p["t"], 1440.0)), who]
	s += kitchen.describe_tile(t)
	if env != null:
		s += "\n" + env.describe_tile(t)
	s += outdoors.describe_tile(t)
	return s


static func _skill_word(v: float) -> String:
	if v > 0.75:
		return "a master"
	if v > 0.5:
		return "skilled"
	if v > 0.3:
		return "competent"
	if v > 0.15:
		return "a beginner"
	return "hopeless"


static func _mood_word(m: float) -> String:
	if m > 0.4:
		return "happy"
	if m > 0.1:
		return "content"
	if m > -0.1:
		return "calm"
	if m > -0.4:
		return "low"
	return "miserable"


static func _bar(v: float) -> String:
	var n := int(round(v * 10.0))
	return "#".repeat(n) + ".".repeat(10 - n)

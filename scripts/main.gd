extends Node2D
## The temple simulation for the first playable slice (watch mode, systems-map.md §24b).
## Owns the clock, the map, the cast, the notice board and the event feed, and resolves
## anything that involves more than one disciple (seating, gossip, theft, praise).

const Why = preload("res://scripts/why/why.gd")
const TempleTraitsScript = preload("res://scripts/worldgen/temple_traits.gd")
const TempleFeaturesScript = preload("res://scripts/temple_features.gd")
const TempleMap = preload("res://scripts/temple_map.gd")
const Disciple = preload("res://scripts/disciple.gd")
const CastGenerator = preload("res://scripts/cast_generator.gd")
const SeasonBeasts = preload("res://scripts/season_beasts.gd")
const TempleUI = preload("res://scripts/ui.gd")
const PlayMode = preload("res://scripts/watch/play_mode.gd")
const Lines = preload("res://scripts/lines.gd")
const Combat = preload("res://scripts/combat.gd")
const WorldGen = preload("res://scripts/worldgen/world_gen.gd")
const TempleLore = preload("res://scripts/worldgen/temple_lore.gd")
const FocusDesign = preload("res://scripts/worldgen/focus_design.gd")
const Clans = preload("res://scripts/worldgen/clans.gd")
const MindSystem = preload("res://scripts/mind/mind_system.gd")
const Progression = preload("res://scripts/progression.gd")
const Cultivation = preload("res://scripts/cultivation.gd")
const Lineage = preload("res://scripts/lineage.gd")
const Season = preload("res://scripts/season.gd")
const Kitchen = preload("res://scripts/kitchen.gd")
const Elders = preload("res://scripts/elders.gd")
const EnvSim = preload("res://scripts/env/environment_sim.gd")
const Outdoors = preload("res://scripts/outdoors/outdoors.gd")
const Rituals = preload("res://scripts/rituals.gd")
const Crime = preload("res://scripts/crime.gd")
const Discipline = preload("res://scripts/discipline.gd")
const Word = preload("res://scripts/word.gd")
const Kin = preload("res://scripts/kin/kin.gd")
const ClanAdapter = preload("res://scripts/kin/clan_adapter.gd")
const Structures = preload("res://scripts/structures.gd")
const ItemWorld = preload("res://scripts/items/item_world.gd")
const Gear = preload("res://scripts/items/gear.gd")
const MusicSystem = preload("res://scripts/music/music_system.gd")
const BackgroundMusic = preload("res://scripts/music/background_music.gd")
const SwordHall = preload("res://scripts/items/sword_hall.gd")
const SwordSpirit = preload("res://scripts/items/sword_spirit.gd")
const Pantheon = preload("res://scripts/worldgen/pantheon.gd")
const RoofLayer = preload("res://scripts/render/roof_layer.gd")
const LightingLayer = preload("res://scripts/render/lighting_layer.gd")
const PropPlacer = preload("res://scripts/worldgen/prop_placer.gd")
const TrainingStations = preload("res://scripts/training_stations.gd")
const SceneryLayer = preload("res://scripts/render/scenery_layer.gd")
const TallProp = preload("res://scripts/render/tall_prop.gd")
const ObjectLabels = preload("res://scripts/object_labels.gd")
const VectoraithTiles = preload("res://scripts/render/vectoraith_tiles.gd")
const Chronicle = preload("res://scripts/chronicle/chronicle.gd")
const Divination = preload("res://scripts/voice/divination.gd")
const GameSetup = preload("res://scripts/game_setup.gd")
const HistorySim = preload("res://scripts/history_sim.gd")
const GameMenu = preload("res://scripts/ui/game_menu.gd")
const DebugMenu = preload("res://scripts/ui/debug_menu.gd")
const BattleSimScreen = preload("res://scripts/battle/battle_sim_screen.gd")
const BugNote = preload("res://scripts/ui/bug_note.gd")
const Settings = preload("res://scripts/ui/title/settings.gd")
const UnitSheet = preload("res://scripts/ui/unit_sheet.gd")
const SeasonSave = preload("res://scripts/save/season_save.gd")
const WorldMemory = preload("res://scripts/items/world_memory.gd")
const CombatView = preload("res://scripts/combat_view/combat_view.gd")
const Standing = preload("res://scripts/standing.gd")
const Animals = preload("res://scripts/animals.gd")
const Authority = preload("res://scripts/authority.gd")
const SeasonDirector = preload("res://scripts/season_director.gd")
const Visitors = preload("res://scripts/visitors/visitors.gd")

## 0 = pick a random seed each Season. Set a number to replay the same Season.
@export var season_seed := 0
## Every Season is its own world: by default (0) the pantheon and clans are drawn fresh from the
## Season seed, so nothing carries over. Set a number to pin one world for testing.
@export var world_seed := 0
## Off = the hand-made map from the first slice, with a random focus.
@export var generate_temple := true

static var _next_seed := 0
static var _pending_load := {}   # a saved Season to rebuild after the scene reloads (load_season)
static var _booted := false       # the "continue your Season?" offer shows once per launch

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
var crime        # theft, clues and the grudge ladder (crime.gd)
var law          # the Hall of Discipline (discipline.gd)
var lineage      # masters and personal disciples, secret manuals, forced qi (lineage.gd)
var word         # witnesses walking to an Elder with news of a misdeed (word.gd)
var clans                      # the world's real clans, seen through the adapter the kin systems read
var kin                        # ghosts, letters from home, family feuds (scripts/kin/)
var structures   # breakable temple, Hall of Works and the Guardian Array (structures.gd)
var features     # what this temple's character does to play (temple_features.gd)
var chronicle             # the Season's Chronicle (scripts/chronicle/chronicle.gd)
var director              # pacing: which storylines this Season gets (scripts/season_director.gd)
var pacing                # the same object as director (other systems ask for it by either name)
var visitors              # visiting sects, envoys, pilgrims and petitioners (scripts/visitors/)
var beasts_seen := 0
var beast_at := -1.0
var map
var env                        # fire, smoke and temperature (scripts/env/environment_sim.gd)
var ui
var combat_view     # the cinematic fight view (scripts/combat_view/combat_view.gd)
var mode            # play/watch mode, the player character, camera and director (watch/play_mode.gd)
var conversations
var camera: Camera2D
var cast: Array = []
var by_id := {}
var items: Array = []
var scenery                    # the valley outside the walls (scripts/render/scenery_layer.gd)
var lighting                   # day/night tint and lamp glows (scripts/render/lighting_layer.gd)
var roofs                      # tile roofs that fade on hover or when someone is inside
var wardrobe
var gear                       # hands, scabbards, sleeves, containers, things on the ground (scripts/items/gear.gd)
var item_world                 # every item, container and owner (scripts/items/item_world.gd)
var annals: Array = []         # years of history before the Season (history_sim.gd), oldest first
var game_menu                  # the Esc menu (scripts/ui/game_menu.gd)
static var diorama_on := true   # the diorama view is the default; O turns it off, and that choice carries to the next Season
var diorama_view               # O: the lit HD-2D diorama view of the Season (scripts/render/diorama_view.gd)
var battle_sim                 # F6: practice battles with the new ATB rules (scripts/battle/battle_sim_screen.gd)
var debug_menu                 # F1: spawn instruments and other things for testing (scripts/ui/debug_menu.gd)
var bug_note                   # F2: write a bug report or note, saved with a screenshot and context (scripts/ui/bug_note.gd)
var standing                   # face, secret societies and gambling consequences (scripts/standing.gd)
var animals                    # pets, temple cats and visiting animals (scripts/animals.gd)
var music                      # instruments, playing, listening (scripts/music/music_system.gd)
var background_music           # calm tracks while nothing stressful is happening (scripts/music/background_music.gd)
var authority                  # who can scold or punish whom (scripts/authority.gd)
var _to_bury: Array = []       # the newly dead, taken out of the cast at the start of the next step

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
var _talk_n := 0               # talk results count down, so they never share a number with an event
var feed: Array = []           # {text, public, n, t} + where/ids/known/interest from play_mode.gd
var _feed_n := 0
var all_seeing := false
var selected = null
var selected_tile := Vector2i(-1, -1)
var info: Dictionary = {}   # lore page shown in the inspect panel: {title, sub, body}
var follow := false
var _map_redraw := 0.0
var _carry := 0.0   # game minutes owed to the sim, below one whole step
## At most this many sim steps (game minutes) per frame; skip mode asks for about 4 at 60 fps.
const MAX_STEPS_PER_FRAME := 16
var _ui_refresh := 0.0

## Saving (scripts/save/season_save.gd). Off in tests, so they never touch the player's files.
var persist := true
var steps := 0                 # whole game minutes simulated since the Season began
var began_watch := false       # the mode the Season started in (a save replays from it)
var world_memory               # what the world remembers between Seasons (scripts/items/world_memory.gd)
var world_memory_start := {}   # ... as it stood when this Season began (saved with the Season)
var replay := {}               # the save being restored, while replaying
var replaying := false
var season_beast_replay: Array = []   # the save's Season beast picks (beast_encounter.gd season_picks)
var elder_duties_enabled := true
var fullplay_rules := true
var carried_poison_rules := true
var required_medicine_hall := true
var rescue_transport_enabled := true
var drag_rules_enabled := true
var contested_drag_enabled := true
var emergency_rescue_enabled := true
var drag_distress_enabled := true
var escort_meetings_enabled := true
var escort_encounters_enabled := true
var player_escorts_enabled := true
var conversations_enabled := true
var witness_conversations_enabled := true
var interest_conversations_enabled := true
var social_threads_enabled := true
var training_stations_enabled := true   # dummies, posts and weights round the grounds; off for saves made before them
var temple_resilience_enabled := true
var calmer_season_enabled := true   # fewer machine fires and raider lines, no dirty-robe loop, no trials of the dead; off for older saves
var fire_buckets_enabled := true   # buckets at the well and a gong for big fires; off for older saves
var player_needs_effects := true
var live_confrontations := true
var _min_carry := 0.0          # part of a game minute owed to the clock
var _loading_t0 := 0


func _ready() -> void:
	var s := season_seed
	if GameSetup.active and GameSetup.season_seed != 0 and _next_seed == 0:
		s = GameSetup.season_seed
	if _next_seed != 0:
		s = _next_seed
	if not _pending_load.is_empty():
		# Loading a saved Season: build exactly the same temple, then replay the journal.
		replay = _pending_load
		elder_duties_enabled = bool(replay.get("elder_duties_enabled", false))
		fullplay_rules = bool(replay.get("fullplay_rules", false))
		carried_poison_rules = bool(replay.get("carried_poison_rules", false))
		required_medicine_hall = bool(replay.get("required_medicine_hall", false))
		rescue_transport_enabled = bool(replay.get("rescue_transport_enabled", false))
		drag_rules_enabled = bool(replay.get("drag_rules_enabled", false))
		contested_drag_enabled = bool(replay.get("contested_drag_enabled", false))
		emergency_rescue_enabled = bool(replay.get("emergency_rescue_enabled", false))
		drag_distress_enabled = bool(replay.get("drag_distress_enabled", false))
		escort_meetings_enabled = bool(replay.get("escort_meetings_enabled", false))
		escort_encounters_enabled = bool(replay.get("escort_encounters_enabled", false))
		player_escorts_enabled = bool(replay.get("player_escorts_enabled", false))
		conversations_enabled = bool(replay.get("conversations_enabled", false))
		witness_conversations_enabled = bool(replay.get("witness_conversations_enabled", false))
		interest_conversations_enabled = bool(replay.get("interest_conversations_enabled", false))
		social_threads_enabled = bool(replay.get("social_threads_enabled", false))
		training_stations_enabled = bool(replay.get("training_stations_enabled", false))
		temple_resilience_enabled = bool(replay.get("temple_resilience_enabled", false))
		fire_buckets_enabled = bool(replay.get("fire_buckets_enabled", false))
		calmer_season_enabled = bool(replay.get("calmer_season_enabled", false))
		player_needs_effects = bool(replay.get("player_needs_effects", false))
		live_confrontations = bool(replay.get("live_confrontations", false))
		_pending_load = {}
		# The New Game choices the Season was made with (temple size, cast, history, hand-made people).
		if replay.get("game_setup") is Dictionary and not replay["game_setup"].is_empty():
			GameSetup.from_dict(replay["game_setup"])
		else:
			GameSetup.reset()
		s = int(replay["season_seed"])
		season_beast_replay = replay.get("season_beast_picks", []) if replay.get("season_beast_picks") is Array else []
		world_seed = int(replay.get("world_seed", world_seed))
		generate_temple = bool(replay.get("generate_temple", generate_temple))
		PlayMode.start_watch = bool(replay.get("start_watch", false))
	if s == 0:
		s = randi() % 1000000 + 1
	season_seed = s
	rng.seed = s
	SeasonBeasts.start(s)   # this Season's own beasts start rendering in the background

	world = WorldGen.get_world(world_seed if world_seed != 0 else s)
	if generate_temple:
		temple = WorldGen.generate_temple(world, rng, -1, GameSetup.size_scale() if GameSetup.active else 1.0, required_medicine_hall)
	if not temple.is_empty() and not temple["layout"].is_empty():
		map = TempleMap.new(temple["layout"])
		focus = temple["focus"]
	else:
		map = TempleMap.new({}, required_medicine_hall)
		focus = FOCI[rng.randi_range(0, FOCI.size() - 1)]
	add_child(map)
	map.seed_dust(rng)
	if training_stations_enabled:
		TrainingStations.place(map, s)   # dummies, plum-blossom posts, stone weights round the grounds
	_apply_courtyard_theme()
	_make_building_styles()
	rituals = Rituals.new()   # drawn just above the map, below people
	add_child(rituals)
	structures = Structures.new()
	structures.setup(self, map, rng)
	add_child(structures)
	map.focus_id = focus["id"]
	map.rooms["buddha_hall"]["name"] = focus["hall"]
	env = EnvSim.new()
	add_child(env)   # before the cast, so fire is drawn under people (smoke draws over them)
	env.setup(map, self, s)
	env.env_event.connect(_on_env_event)
	director = SeasonDirector.new(self, rng)
	pacing = director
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
	if GameSetup.active and GameSetup.history_years > 0:
		annals = HistorySim.run(self, GameSetup.history_years)
		if not temple.is_empty():
			temple["annals"] = annals
	map.focus_design = FocusDesign.make(temple, focus, annals)   # after the annals: they leave marks too
	progression = Progression.new()
	progression.setup(self)
	for d in cast:
		if not d.custom.is_empty():
			d.sister = bool(d.custom["sister"])   # progression reads it from the honorific; Elders are all "Elder"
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
	crime = Crime.new()
	crime.setup(self)

	clans = ClanAdapter.new(self)
	kin = Kin.new()
	add_child(kin)
	item_world = ItemWorld.new(1)
	item_world.adopt_cast(cast)
	kin.setup(self)
	gear = Gear.new()
	add_child(gear)
	move_child(gear, outdoors.get_index() + 1)   # things on the ground draw under people

	chronicle = Chronicle.new()
	add_child(chronicle)
	chronicle.begin(self)
	_begin_world_memory()

	y_sort_enabled = true   # people sort against tall props (trees) by their feet
	for t in map.objects.keys():
		var what: String = map.objects[t]
		if what.begins_with("prop:"):
			var pp = TallProp.new()
			add_child(pp)
			pp.setup(map, t, what.substr(5), what)
		elif what == "board" and VectoraithTiles.has_prop("notice_board"):
			var board_art = TallProp.new()
			add_child(board_art)
			board_art.setup(map, t, "notice_board", what)
		elif (what == "tree" or what == "lantern") and VectoraithTiles.has(what):
			var tp = TallProp.new()
			add_child(tp)
			tp.setup(map, t, what, what)
	scenery = SceneryLayer.new()
	add_child(scenery)
	move_child(scenery, 0)
	scenery.setup(self)
	lighting = LightingLayer.new()
	lighting.sim = self
	add_child(lighting)
	roofs = RoofLayer.new()
	roofs.sim = self
	add_child(roofs)

	camera = Camera2D.new()
	camera.position = map.temple_center() + Vector2(120, 0)
	camera.zoom = Vector2(0.85, 0.85 * TempleMap.OBLIQUE_Y)
	add_child(camera)
	camera.make_current()

	mode = PlayMode.new()
	conversations = preload("res://scripts/social/conversation.gd").new(self)
	mode.sim = self
	add_child(mode)
	gear.setup(self)   # PlayMode adds the player character to the cast.
	if not item_world.containers.has(ItemWorld.chest_of(mode.player.id)):
		item_world.adopt_cast([mode.player])
	wardrobe = preload("res://scripts/items/wardrobe.gd").new(self)
	began_watch = mode.watch

	ui = TempleUI.new()
	ui.sim = self
	add_child(ui)
	combat_view = CombatView.new()
	combat_view.sim = self
	add_child(combat_view)
	combat.blow.connect(combat_view.on_blow)

	season = Season.new()
	season.sim = self
	season.rng = rng
	add_child(season)
	season.setup()
	rituals.setup(self)
	features = TempleFeaturesScript.new()
	add_child(features)
	features.setup(self)
	visitors = Visitors.new()
	add_child(visitors)
	visitors.setup(self)

	log_event("[b]A new Season begins at the mountain temple.[/b] (seed %d)" % season_seed, true)
	if features.intro() != "":
		log_event(features.intro(), true)
	log_event("This temple's cultivation centres on [b]%s[/b]. Praying before it at dawn brings %s." % [focus["name"], focus["blessing_text"]], true)
	if not temple.is_empty():
		for line in WorldGen.intro_lines(temple):
			log_event(line, true)
	elders.announce()
	if not annals.is_empty():
		var notable: Array = annals.filter(func(e): return e["notable"])
		log_event("[b]%d years of history[/b] lie behind this Season (%d entries in the annals; press [b]T[/b] to read them)." % [GameSetup.history_years, annals.size()], true)
		for e in notable.slice(maxi(0, notable.size() - 3)):
			log_event("%s: %s" % ["Last year" if int(e["ago"]) == 1 else "%d years ago" % int(e["ago"]), e["text"]], true)
	law = Discipline.new()
	law.setup(self)
	lineage = Lineage.new()
	lineage.setup(self)
	HistorySim.settle(self)
	standing = Standing.new()
	standing.setup(self, season_seed * 31 + 5)
	authority = Authority.new()
	authority.setup(self, season_seed * 41 + 3)
	animals = Animals.new()
	add_child(animals)
	animals.setup(self, season_seed * 37 + 11)
	music = MusicSystem.new()
	add_child(music)
	music.setup(self, season_seed * 43 + 7)
	background_music = BackgroundMusic.new()
	add_child(background_music)
	background_music.setup(self)
	word = Word.new()
	word.setup(self)
	_new_day()
	for d in cast:
		d.asleep = true
		d.activity = "sleep"
		d.activity_left = 600.0
		d.goal_key = "sleep"
	game_menu = GameMenu.new()
	game_menu.sim = self
	add_child(game_menu)
	battle_sim = BattleSimScreen.new()
	battle_sim.sim = self
	add_child(battle_sim)
	debug_menu = DebugMenu.new()
	debug_menu.sim = self
	add_child(debug_menu)
	debug_menu.guide = load("res://scripts/ui/playtest_guide.gd").new()
	add_child(debug_menu.guide)
	add_child(load("res://scripts/ui/fps_counter.gd").new())   # F3: frame rate
	add_child(load("res://scripts/ui/graphics_toggles.gd").new())   # F4: switch graphics effects off and on
	bug_note = BugNote.new()
	bug_note.sim = self
	add_child(bug_note)
	if diorama_on and DisplayServer.get_name() != "headless":   # tests and tools stay on the flat map
		toggle_diorama()
	if replay.is_empty() and (GameSetup.active or Settings.loaded):
		set_speed(Settings.start_speed)
	ui.refresh()
	if not replay.is_empty():
		_start_replay()
	elif persist and not _booted and SeasonSave.exists():
		ui.offer_continue(SeasonSave.peek_label())
	_booted = true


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


func _battle_owns_clock() -> bool:
	return battle_sim != null and (battle_sim.is_real() or battle_sim.is_open())


func speed() -> float:
	if _battle_owns_clock():
		return 0.0
	if mode != null and mode.skipping:
		return mode.speed_override()
	if combat_view != null and combat_view.active:
		return combat_view.speed_override(SPEEDS[speed_index])
	return SPEEDS[speed_index]


func set_speed(i: int) -> void:
	if mode != null and not mode.escort_route.is_empty():
		mode.skipping = false
	speed_index = clampi(i, 0, mode.max_speed_index() if mode != null else SPEEDS.size() - 1)
	if speed_index > 0:
		speed_before_pause = speed_index
	ui.refresh()


func pause_at_step() -> void:
	set_speed(0)
	# The frame loop still consumes the current game minute after returning from _sim_step.
	_min_carry = minf(_min_carry, 1.0)


func toggle_pause() -> void:
	if mode != null and mode.skipping and not mode.escort_route.is_empty():
		set_speed(0)
		return
	set_speed(speed_before_pause if speed_index == 0 else 0)


# ---------------------------------------------------------------- main loop

## Things that stand upright are scaled back against the camera's vertical squash.
func _stand_upright() -> void:
	var inv: float = 1.0 / TempleMap.OBLIQUE_Y
	for d in cast:
		if d.scale.y != inv:
			d.scale = Vector2(1.0, inv)
	if combat != null and combat.beast != null and combat.beast.scale.y != inv:
		combat.beast.scale = Vector2(1.0, inv)
	if season != null and season.hearts != null:
		for u in season.hearts.units:
			if is_instance_valid(u) and u.scale.y != inv:
				u.scale = Vector2(1.0, inv)


func _process(delta: float) -> void:
	if bug_note != null and bug_note.is_open():
		return
	_stand_upright()
	_move_camera(delta)
	if replaying:
		_replay_chunk()
	else:
		# Whole minutes only, with the remainder carried: the sim then runs the same at any frame
		# rate, which is what lets a saved Season replay exactly.
		_min_carry += delta * speed()
		var n := 0
		while _min_carry >= 1.0 and not season.ended and n < 64 and not _battle_owns_clock():
			_sim_step(1.0)
			_min_carry -= 1.0
			n += 1
		if _battle_owns_clock():
			# A fight can open inside _sim_step during fast-forward.
			_min_carry = fposmod(_min_carry, 1.0)
		elif n >= 64:
			_min_carry = 0.0
	_map_redraw -= delta
	if _map_redraw <= 0.0:
		_map_redraw = 0.25
		if not FlatView.hidden:
			map.queue_redraw()
	_ui_refresh -= delta
	if _ui_refresh <= 0.0:
		_ui_refresh = 0.2
		ui.refresh()


## Called by disciple.die(): leaves the cast (safely, between steps) but the body stays on the map.
func bury(d) -> void:
	if not _to_bury.has(d):
		_to_bury.append(d)


## One minute on demand, while the clock is stopped: a line of conversation takes that long.
func pass_minute() -> void:
	if not season.ended and not _battle_owns_clock():
		_sim_step(1.0)


func _sim_step(m: float) -> void:
	if mode != null:
		mode.before_step(steps)   # the player's journaled choices for this minute, tea parties
	steps += 1
	for d in _to_bury:
		cast.erase(d)
		if selected == d:
			pass   # the player can still look at the body
	_to_bury.clear()
	total_minutes += m
	var mod := minute_of_day()
	if day() != day_started and mod >= DAY_ROLLOVER:
		_new_day()
	_fire_hooks(mod)
	map.add_dust(m)
	outdoors.step(m)
	for d in cast:
		d.tick(m)
	Disciple.settle_crowd(cast)   # nobody ends the minute standing on anybody
	combat.step(m)
	cultivation.step(m)
	if lineage != null:
		lineage.step(m)
	progression.step(m)
	season.step(m)
	kitchen.step(m)
	elders.step(m)
	env.step(m, cast)
	rituals.step(m)
	wardrobe.step(m)
	crime.step(m)
	law.step(m)
	if kin != null:
		kin.step(m)
	structures.step(m)
	if animals != null:
		animals.step(m)
	if music != null:
		music.step(m)
	if authority != null:
		authority.npc_step(m)
	if social_threads_enabled:
		conversations.encounters.step()
		conversations.restitution.step()
		conversations.threads.step()
		conversations.obligations.step(m)
		conversations.step()
	if live_confrontations:
		word.step_confrontations()
	mode.check_conversation()
	if visitors != null:
		visitors.step(m)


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


## The god's character shapes the grounds: a natural deity gets grass, ponds and trees, a
## contemplative one raked sand, a craft god bare earth, a martial or lawful one flagstones.
func _apply_courtyard_theme() -> void:
	if temple.is_empty() or temple["layout"].is_empty():
		return
	var god: Dictionary = temple["god"]
	var domains: Array = god["domains"]
	var group: String = Pantheon.group_of(str(domains[0]))
	var wet: bool = domains.any(func(d): return d in ["Rivers", "Springs", "Sea", "Rain"])
	var name_ := "stone"
	var ponds := 0
	var trees := 3
	match group:
		"life":
			name_ = "grass"
			ponds = 2
			trees = 10
		"sky":
			name_ = "grass"
			ponds = 1 + (1 if wet else 0)
			trees = 5
		"earth":
			name_ = "grass" if wet else "dirt"
			ponds = 2 if wet else 0
			trees = 6
		"craft":
			name_ = "dirt"
			trees = 3
		"mind":
			name_ = "sand"
			ponds = 1
			trees = 4
		_:
			name_ = "stone"
			trees = 3
	var trng := RandomNumberGenerator.new()
	trng.seed = season_seed * 977 + int(god["id"])
	map.apply_theme(name_, trng, ponds, trees)
	PropPlacer.place(map, trng, name_, float(temple.get("wealth", 0.5)))


## Every building gets its own procedurally chosen look when the temple is made: wall material
## and roof, shaped by what the building is, how rich the temple is and a little random jitter
## so no two buildings match exactly.
func _make_building_styles() -> void:
	# A generated temple has a colour theme (temple_traits.gd): every building takes its colours
	# from it, with a little variation, so the whole temple belongs together.
	if map.traits.has("theme"):
		for id in map.rooms.keys():
			if id == "courtyard":
				continue
			var c: Dictionary = TempleTraitsScript.building_colours(map.traits, id, season_seed)
			map.building_styles[id] = {"wall": "wall_white", "tint": Color(c["wall"]) / Color(0.86, 0.83, 0.76),
				"roof_tint": Color(c["roof"]) / Color(0.55, 0.56, 0.60), "gold": c["gold"], "pillar": c["pillar"],
				"band": c["band"], "wall_name": c["theme_name"], "roof_name": c["theme_name"]}
		return
	var wealth: float = float(temple.get("wealth", 0.5)) if not temple.is_empty() else 0.5
	var walls := [
		{"wall": "wall_white", "tint": Color(1.0, 0.97, 0.9), "name": "whitewash"},
		{"wall": "wall_white", "tint": Color(0.66, 0.50, 0.34), "name": "timber"},
		{"wall": "wall_white", "tint": Color(0.80, 0.84, 0.88), "name": "grey stone"},
		{"wall": "wall_white", "tint": Color(0.95, 0.82, 0.55), "name": "ochre plaster"},
		{"wall": "wall_white", "tint": Color(0.45, 0.34, 0.25), "name": "dark planks"},
		{"wall": "wall_red", "tint": Color(1, 0.94, 0.9), "name": "red lacquer"},
	]
	var roofs := [
		{"gold": false, "roof_tint": Color(1, 1, 1), "name": "slate"},
		{"gold": false, "roof_tint": Color(0.84, 0.76, 0.66), "name": "weathered slate"},
		{"gold": true, "roof_tint": Color(1.0, 0.62, 0.46), "name": "terracotta"},
		{"gold": true, "roof_tint": Color(0.62, 0.9, 0.7), "name": "jade green"},
		{"gold": true, "roof_tint": Color(0.72, 0.82, 1.0), "name": "blue-grey"},
		{"gold": true, "roof_tint": Color(1, 1, 1), "name": "golden"},
	]
	for id in map.rooms.keys():
		if id == "courtyard":
			continue
		var r := RandomNumberGenerator.new()
		r.seed = season_seed * 7919 + absi(hash(id))
		var w: Dictionary
		var rf: Dictionary
		match id:
			"buddha_hall":   # the sacred hall: lacquer red, and golden if the temple can afford it
				w = walls[5]
				rf = roofs[5] if wealth > 0.45 else roofs[r.randi_range(0, 2)]
			"west_dorm", "east_dorm":
				w = walls[[0, 1, 3][r.randi_range(0, 2)]]
				rf = roofs[[0, 1, 2][r.randi_range(0, 2)]]
			"refectory":
				w = walls[[0, 3, 1][r.randi_range(0, 2)]]
				rf = roofs[[2, 0, 3][r.randi_range(0, 2)]]
			"woodshed":
				w = walls[4]
				rf = roofs[1]
			_:
				w = walls[r.randi_range(0, walls.size() - 1)]
				var gold_ok: bool = wealth > 0.3
				rf = roofs[r.randi_range(0, roofs.size() - 1 if gold_ok else 1)]   # poor temples only afford slate
		var jit := func(c: Color) -> Color:
			return Color(clampf(c.r * r.randf_range(0.92, 1.06), 0.0, 1.0), clampf(c.g * r.randf_range(0.92, 1.06), 0.0, 1.0), clampf(c.b * r.randf_range(0.92, 1.06), 0.0, 1.0))
		map.building_styles[id] = {"wall": w["wall"], "tint": jit.call(w["tint"]), "roof_tint": jit.call(rf["roof_tint"]), "gold": rf["gold"], "wall_name": w["name"], "roof_name": rf["name"]}


func _new_day() -> void:
	if combat.encounter != null:
		combat.encounter.minds_new_day()
		combat.encounter.check_pacts()
		combat.encounter.check_contraband()   # before incense_lit resets: yesterday's incense counts
	season.new_day()
	day_started = day()
	daily_posted = false
	incense_lit = false
	dust_credit.clear()
	events_today = SCHEDULE.duplicate(true)
	SwordHall.night(self)   # before duties turn over: last night's guard answers for the blades
	progression.assign_duties()
	elders.new_day()
	for d in cast.duplicate():
		d.new_day()
	# Bodies are carried to the Buddha Hall for the wake overnight.
	for d in by_id.values():
		if d.get("dead") == true and d.visible and day() > int(d.died_day):
			d.visible = false
			d.set_process(false)
	if outdoors != null:
		outdoors.new_day()
	combat.add_todays_duels()
	progression.new_day()
	rituals.new_day()
	crime.new_day()
	law.new_day()
	# Beasts (procedural, Forgotten Beast style): the first one always comes on day 2.
	if day() == 2 and beasts_seen == 0:
		beast_at = (day() - 1) * 1440.0 + 900.0
	elif day() > 2 and combat.beast == null and rng.randf() < (features.beast_chance() if features != null else 0.25) \
			and (director == null or director.request("wandering_beast", 0.7, 3)):
		if director != null:
			director.note("wandering_beast")
		beast_at = (day() - 1) * 1440.0 + rng.randf_range(540.0, 1080.0)
	map.forget_old_prints(total_minutes, 2880.0)
	env.new_day()
	if chronicle != null:
		Divination.morning_draw(self, chronicle.rng)
	if day() > 1:
		log_event("[b]Day %d of the Season.[/b]" % day(), true)
	if kin != null:
		kin.new_day()
	if day() > 1 and persist and not replaying:
		call_deferred("save_season", true, true)   # autosave and recovery copy at dawn
	if standing != null:
		standing.new_day()
	if authority != null:
		authority.new_day()
	SwordSpirit.new_day(self)   # sword spirits lean on their wielders; word of blades spreads
	if visitors != null:
		visitors.new_day()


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
	var lit: bool = env.ignite(tile, cause, false, culprit)
	if lit and culprit != null and word != null and by_id.get(culprit.get("id")) == culprit:
		word.saw_deed(culprit, "arson", "setting a fire in the %s" % map.room_name(map.room_at(tile)))
	return lit


## Watch-mode nudges (keys B, G, H, K, L here; others in structures, kin and outdoors).
## They go through mode.act() so a saved Season replays them: what = "system:name".
func nudge(what: String, a: Array = []) -> void:
	var sys := what.get_slice(":", 0)
	var name_ := what.get_slice(":", 1)
	if sys != "main":
		var target = get(sys)
		if target != null and target.has_method("nudge"):
			target.nudge(name_, a)
		return
	match name_:
		"beast":
			combat.summon_beast()
		"bell":
			season.ring_bell("a nudge from Heaven", "the watcher's wish")
		"raid":
			season.hearts.start_raid_now()
		"poison":
			kitchen.nudge_poison()
		"lamp":
			knock_over_lamp()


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
			if conversations != null:
				conversations.news.happened("fire", [], data.tile)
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
			log_event("The %s in the %s burns to ash." % [str(data.get("object", "thing")).replace("_", " "), room], true)
		"room_vented":
			var by = data.get("by")
			log_event("%s throws open the doors and windows of the %s." % [link(by) if by != null else "Someone", room], true)
		"person_overcome":
			var p = data.get("person")
			var why: String = {"smoke": "the smoke", "fire": "the flames", "cold": "the cold", "heat": "the heat"}.get(data.get("cause", ""), "the air")
			if conversations != null:
				conversations.news.happened("down", [p.id], p.tile)
			log_event("[b]%s is overcome by %s and goes Down.[/b]" % [link(p), why], true)


## Dynamic legacy objects use one creation boundary. No holder/title mirror
## or narrative publication may appear until the physical identity exists.
func register_legacy_item(legacy: Dictionary, container: String) -> bool:
	if not legacy.has("id") or legacy.has("item_id") or items.any(func(it): return it.id == legacy.id):
		return false
	var Item = preload("res://scripts/items/item.gd")
	var physical = Item.from_legacy(legacy,item_world.season)
	if not item_world.spawn(physical,container):
		return false
	legacy.item_id = physical.id
	items.append(legacy)
	var owner = by_id.get(int(legacy.get("owner",-1)))
	if owner != null:
		owner.items.append(legacy)
	return true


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
		# What the people in it were doing at the time, for "why?" on this line.
		var then := {}
		for id in entry.get("ids", []).slice(0, 3):
			if by_id.has(id):
				then[id] = by_id[id].choice
		entry["then"] = then
	var shown: bool = mode.entry_visible(entry) if mode != null else (public or all_seeing)
	if ui != null and shown and not replaying:   # a replay rebuilds the feed once at the end
		ui.append_feed(entry)


## What came of a conversation (scripts/talk/outcome.gd). It goes in the feed for the person at the
## screen only: nobody in the temple sees it, and it leaves the numbering of real events alone.
func log_talk(text: String, who: Array) -> void:
	_talk_n -= 1
	var entry := {"text": "[color=#a89a80]Day %d %s[/color]  %s" % [day(), fmt_time(minute_of_day()), text],
		"public": false, "n": _talk_n, "t": total_minutes, "talk": who, "where": by_id[who[0]].tile, "ids": who}
	feed.append(entry)
	if feed.size() > Tuning.FEED_CAP:
		feed.remove_at(0)
	if ui != null and mode != null and mode.entry_visible(entry) and not replaying:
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
	d.record_crossing(steps)
	map.leave_print(t, {"who": d.id, "sandal": d.sandal, "size": d.foot_size, "t": total_minutes})
	if crime != null:
		crime.notice_ground_valuable(d, t)
	if env != null:
		env.on_step(d, t)
	if contested_drag_enabled and d.is_dragging():
		outdoors.check_drag_step(d)
	if music != null:
		music.on_step(d, t)


# ---------------------------------------------------------------- notice board

func post_daily_notices(by) -> void:
	daily_posted = true
	notices = notices.filter(func(n): return n["kind"] != "daily")
	var poster: String = "the Prior" if by == null else by.full_title()
	var sched := "NOTICE. Day %d of the Season.\n" % day()
	for ev in events_today:
		if ev["kind"] in ["bell", "prayer", "meal", "chores", "free", "elder_meeting"]:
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
	if d.fav_seat.x >= 0 and kitchen.seat_usable(d.fav_seat):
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
	var company: int = conversations.errands.companion(d)   # somebody they agreed to dine with
	for s in map.seats:
		if not kitchen.seat_usable(s) or seat_occ.has(s):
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
			if o.id == company:
				score += 5.0
			if o.role == "prior":
				score += d.tv("pride") * 0.3 - (1.0 - d.tv("courage")) * 0.3
		if map.is_head_seat(s):
			score += 2.0 if d.role == "prior" else -0.3
		if company >= 0 and neighbours.is_empty() and map.seat_neighbors(s).any(func(n): return kitchen.seat_usable(n) and not seat_occ.has(n)):
			score += 1.0   # leave them room to sit down too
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
		d.add_affection(n, amount, "we ate together")
		n.add_affection(d, amount, "we ate together")
		if n.role == "prior":
			var rr: Dictionary = d.rel_to(n.id)
			Why.shift(d, n, "respect", float(rr["respect"]) + 0.05, "we ate at the same table")
		share_gossip(d, n)
		share_gossip(n, d)
	if rng.randf() < 0.3:
		d.bark("eat_friend")


func _spill(d, neighbours: Array) -> void:
	d.bark("spill")
	d.face -= 0.05
	var garment = gear.robes.get(d.id)
	var dish: String = kitchen.meal.get("dish","food")
	if garment != null:
		garment.wear = wardrobe.WEAR_MINUTES
		log_event("%s spills %s on their %s. It needs washing." % [link(d),dish,garment.name],true)
	else:
		log_event("%s spills %s in their lap." % [link(d),dish],true)
	chronicle.record("spill", 0.3, [d] + neighbours.slice(0, 1))
	chronicle.tag(d, "spiller")
	for n in neighbours:
		if n.role != "prior" and n.tv("kindness") < 0.35:
			n.bark("mock")
			d.face -= 0.1
			log_event("%s laughs at %s." % [link(n), link(d)], true)
			d.add_grudge(n, 0.12 + 0.3 * d.tv("pride"), "laughed when I spilled my food")
			if social_threads_enabled:
				conversations.history.remember(d,n,"mockery",dish)
				conversations.deeds.note(n, "mock", d.id)
		elif n.tv("kindness") > 0.6:
			n.bark("help")
			d.add_affection(n, 0.15, "helped me when I spilled my food")
			if social_threads_enabled:
				conversations.history.remember(d,n,"kindness",dish)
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
	if best == prior or prior.asleep or prior.gone or prior.dead or prior.is_down() or best.asleep or best.gone or best.dead or best.is_down() or not map.in_view(prior.tile,best.tile) or absi(prior.tile.x - best.tile.x) + absi(prior.tile.y - best.tile.y) > 12:
		return
	prior.say("%s dust like a storm today. Everyone, look and learn." % best.given_name)
	log_event("At supper, %s praises %s: \"Dust like a storm today. Everyone, look and learn.\"" % [link(prior), link(best)], true)
	best.face += 0.1
	best.mood = minf(1.0, best.mood + 0.3)
	best.bark("praised")
	chronicle.record("praise", 0.3, [best, prior])
	chronicle.tag(best, "praised")
	best.add_memory("The Prior praised my dusting.", 0.7)
	# Jealousy (systems-map.md §13): the proud who already dislike them take it badly.
	for d in cast:
		if d == best or d.role == "prior" or d.asleep or d.dead or d.gone or d.is_down() or not map.in_view(prior.tile,d.tile) or d.tile.distance_to(prior.tile)>12:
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
	if social_threads_enabled:
		var remembered = conversations.threads.wanted_person(d, conversations)
		if remembered != null:
			return remembered
	var best = null
	var best_score := -INF
	for o in cast:
		if o == d or o.asleep or o.activity in ["pray", "lead_prayer", "cook", "steal", "hide"]:
			continue
		if conversations_enabled and not conversations.can_approach(d, o):
			continue
		var r: Dictionary = d.rel_to(o.id)
		if float(r["grudge"]) > 0.3:
			continue
		var dist := absi(o.tile.x - d.tile.x) + absi(o.tile.y - d.tile.y)
		var score := float(r["affection"]) * 2.0 - float(dist) * 0.02 + rng.randf() * 0.3
		if interest_conversations_enabled and not d.mind.shared_interests_with(o.id).is_empty():
			score += 0.18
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
	a.add_affection(b, amount, "we had a chat")
	b.add_affection(a, amount, "we had a chat")
	a.bark("chat")
	share_gossip(a, b)
	share_gossip(b, a)
	minds.share_story(a, b)


## Beliefs travel between people who eat and talk together (npc-minds.md §6).
## Every place people talk passes on all three kinds of news: kitchen rumours, crime beliefs, mind rumours.
func share_gossip(teller, listener) -> void:
	kitchen.share_gossip(teller, listener)
	crime.share_gossip(teller, listener)
	if minds != null:
		minds.gossip(teller, listener)


# ---------------------------------------------------------------- theft (systems-map.md §14)

## The theft loop itself lives in crime.gd; these stay here for callers in other files.
func theft_window(thief, victim) -> bool:
	return crime.theft_window(thief, victim)


func do_theft(thief, victim) -> void:
	crime.do_theft(thief, victim)


func hide_loot(thief) -> void:
	crime.hide_loot(thief)


## Dusting is detective work (systems-map.md §9, §14): a duster who wipes away
## strangers' footprints beside a bed remembers them.
func note_prints_while_dusting(duster, t: Vector2i) -> void:
	var dorm_id: String = map.room_at(t)
	if dorm_id != "west_dorm" and dorm_id != "east_dorm":
		return
	var resident := _resident_feet(dorm_id)
	var seen := {}   # one memory and feed line per kind of print, not one per footprint
	for p in map.prints_near(t):
		var k: String = p["sandal"] + "|" + p["size"]
		if resident.has(k):
			continue
		print_clues.append({"dorm": dorm_id, "sandal": p["sandal"], "size": p["size"], "who": p["who"],
			"by": duster.id, "t": total_minutes})
		if seen.has(k):
			continue
		seen[k] = true
		duster.add_memory("Swept away %s %s prints near a bed in the %s." % [p["size"], p["sandal"], map.room_name(dorm_id)], 0.3)
		log_event("%s sweeps away %s %s prints near a bed in the %s." % [link(duster), p["size"], p["sandal"], map.room_name(dorm_id)], false)


func _resident_feet(dorm_id: String) -> Dictionary:
	var resident := {}
	for d in cast:
		if d.dorm == dorm_id:
			resident[d.sandal + "|" + d.foot_size] = true
	return resident


## Owners check their chest at bedtime. A missing item starts the detective work (crime.gd).
func check_chest(d) -> void:
	crime.check_chest(d)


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
		camera.position += view_dir(dir) * 600.0 * delta / camera.zoom
	elif follow and selected != null:
		camera.position = camera.position.lerp(selected.position, minf(1.0, delta * 5.0))


func _unhandled_input(event: InputEvent) -> void:
	if replaying:
		if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
			cancel_load()
		get_viewport().set_input_as_handled()
		return
	if mode != null and mode.handle_input(event):
		return
	if event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_LEFT:
				_click(mouse_world())
			MOUSE_BUTTON_WHEEL_UP:
				if _mouse_over_panel():
					return
				if _diorama_shown() and event.shift_pressed:
					diorama_view.tilt(4.0)
					return
				var zz: float = clampf(camera.zoom.x * 1.1, 0.4, _max_zoom())
				camera.zoom = Vector2(zz, zz * TempleMap.OBLIQUE_Y)
			MOUSE_BUTTON_WHEEL_DOWN:
				if _mouse_over_panel():
					return
				if _diorama_shown() and event.shift_pressed:
					diorama_view.tilt(-4.0)
					return
				var zz2: float = clampf(camera.zoom.x / 1.1, 0.4, _max_zoom())
				camera.zoom = Vector2(zz2, zz2 * TempleMap.OBLIQUE_Y)
	elif event is InputEventMouseMotion and _diorama_shown() and (event.button_mask & MOUSE_BUTTON_MASK_MIDDLE) != 0:
		diorama_view.orbit(event.relative)
	elif event is InputEventMouseMotion and (event.button_mask & (MOUSE_BUTTON_MASK_RIGHT | MOUSE_BUTTON_MASK_MIDDLE)) != 0:
		follow = false
		camera.position -= view_dir(event.relative) / camera.zoom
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
			KEY_I:
				visit_focus()
			KEY_F:
				follow = selected != null and not follow
			KEY_R:
				new_season()
			KEY_B:
				mode.act("nudge", ["main:beast"])
			KEY_G:
				mode.act("nudge", ["main:bell"])
			KEY_H:
				mode.act("nudge", ["main:raid"])
			KEY_K:
				mode.act("nudge", ["main:poison"])
			KEY_L:
				mode.act("nudge", ["main:lamp"])
			KEY_Y:
				env.show_temps = not env.show_temps
			KEY_V:
				open_chronicle()
			KEY_Z:
				chronicle.open_archive()
			KEY_O:
				toggle_diorama()
			KEY_BRACKETLEFT:
				if _diorama_shown():
					diorama_view.turn(-45.0)
			KEY_BRACKETRIGHT:
				if _diorama_shown():
					diorama_view.turn(45.0)
			KEY_HOME:
				if _diorama_shown():
					diorama_view.reset_view()
			KEY_ESCAPE:
				if selected == null and info.is_empty() and not ui.board.visible:
					game_menu.open()
					return
				select(null)
				ui.close_board()


## O: switch between the lit HD-2D diorama (the default view) and the flat map (scripts/render/diorama_view.gd).
## The view's script is loaded only when it is first wanted, so a problem in it can't stop the
## rest of the game from starting. The choice is remembered for the next Season.
func toggle_diorama() -> void:
	if diorama_view == null:
		var script = load("res://scripts/render/diorama_view.gd")
		if script == null or not script.can_instantiate():
			log_event("The diorama view could not be loaded.", true)
			return
		diorama_view = script.new()
		add_child(diorama_view)
		diorama_view.setup(self)
	diorama_view.show_view(not diorama_view.visible)
	diorama_on = diorama_view.visible


func _diorama_shown() -> bool:
	return diorama_view != null and diorama_view.visible


## The diorama's free camera can come right down among the people; the flat map stops sooner.
func _max_zoom() -> float:
	return 10.0 if _diorama_shown() else 3.0


## A direction on screen as a direction on the map: the same on the flat map, turned with the
## camera in the diorama, so W, drags and arrow keys always go "away from the camera".
func view_dir(v: Vector2) -> Vector2:
	return diorama_view.screen_to_ground(v) if _diorama_shown() else v


## Where the mouse points in the flat world, in pixels. In the diorama view the 3D camera's ray
## is cast onto the ground, so clicks land on what you see.
func mouse_world() -> Vector2:
	if diorama_view != null and diorama_view.visible:
		return diorama_view.screen_to_world(get_viewport().get_mouse_position())
	return get_global_mouse_position()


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
	var best = person_at(world)
	if best != null:
		select(best)
		return
	var critter = creature_at(world)
	if critter != null:
		select(null)
		info = creature_info(critter)
		ui.refresh()
		return
	var raw: Vector2i = map.world_to_tile(world)
	if raw == map.BOARD or raw == map.BOARD_FRONT:
		ui.toggle_board()
		return
	var t: Vector2i = tile_at(world)
	if t == map.BOARD:
		ui.toggle_board()
		return
	if map.objects.get(t, "") == "statue":
		show_focus_info()
		return
	inspect_tile(t)


func inspect_tile(t: Vector2i) -> void:
	if not map.in_bounds(t):
		return
	select(null)
	selected_tile = t
	ui.refresh()


## The person whose figure is under the cursor. People stand upright, so the whole body counts,
## not just a circle round their feet; when two overlap, the one in front wins.
func person_at(world: Vector2):
	var best = null
	var best_y := -INF
	for d in cast:
		if not is_instance_valid(d) or not d.is_visible_in_tree():
			continue
		var l: Vector2 = d.to_local(world)
		var on_body: bool = absf(l.x) <= 16.0 and l.y >= -50.0 and l.y <= 14.0
		if (on_body or d.position.distance_to(world) < 22.0) and d.position.y > best_y:
			best_y = d.position.y
			best = d
	return best


## An animal, beast or outsider under the cursor (the frontmost), or null.
func creature_at(world: Vector2):
	var found: Array = []
	if animals != null:
		for a in animals.all:
			found.append([a, Rect2(-14, -22, 28, 30)])
	if combat != null and combat.beast != null:
		found.append([combat.beast, Rect2(-40, -70, 80, 84)])
	if season != null and season.hearts != null:
		for u in season.hearts.units:
			found.append([u, Rect2(-16, -50, 32, 64)])
	var best = null
	var best_y := -INF
	for f in found:
		var n = f[0]
		if not is_instance_valid(n) or not n.is_visible_in_tree():
			continue
		if f[1].has_point(n.to_local(world)) and n.position.y > best_y:
			best_y = n.position.y
			best = n
	return best


func creature_info(n) -> Dictionary:
	if n.has_method("combat_skill") and n.get("beast_name") != null:   # a Great Beast
		var b = n
		var body: String = str(b.legend) if str(b.legend) != "" else "Nobody knows where it came from."
		if b.has_method("traits_text"):
			body += "\n\n" + b.traits_text()
		return {"title": b.title if str(b.title) != "" else "The " + b.beast_name, "sub": "Great Beast: " + b.beast_name, "body": body}
	if n.get("display_name") != null:   # someone from outside the walls
		var state: String = {"down": "Down and not getting up.", "fleeing": "Running for the gate.", "gone": "Gone."}.get(n.state, "Here to fight.")
		return {"title": n.display_name, "sub": "Outsider: " + str(n.kind), "body": state}
	var kind: String = str(n.kind)
	var title: String = n.pet_name if n.pet_name != "" else kind.capitalize()
	var sub := "A visiting %s" % kind
	if n.temple:
		sub = "Temple %s" % kind
	elif n.owner_id >= 0:
		var owner = by_id.get(n.owner_id)
		sub = "%s's %s" % [owner.short_name() if owner != null else "Someone", kind]
	return {"title": title, "sub": sub, "body": "A %s. It does what it likes." % kind}


## The tile you meant when you clicked at `world`: tall props (lantern posts, trees, the pagoda,
## hanging lanterns) are hit by their picture, not just their base tile; a click just above
## something that pokes up out of its tile (the Great Bell, an altar) finds it; and the filler
## tiles of a wide prop (the far post of a lantern string) report the prop they belong to.
func tile_at(world: Vector2) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_y := -INF
	for tp in get_tree().get_nodes_in_group("tall_props"):   # drawn over the map, so they come first
		if tp.get_parent() == self and tp.hit(world) and tp.position.y > best_y:
			best_y = tp.position.y
			best = tp.tile
	if best.x >= 0:
		return best
	var t: Vector2i = map.world_to_tile(world)
	if map.objects.has(t):
		return owner_of_filler(t)
	for dy in range(1, 4):   # furniture drawn taller than its tile (shelves, the Great Bell, steles)
		var o := t + Vector2i(0, dy)
		var w: String = map.objects.get(o, "")
		if TempleMap.PROP_ART.has(w):
			var r: Array = VectoraithTiles.prop_rect(TempleMap.PROP_ART[w], Vector2(o * map.TILE), float(map.TILE))
			if VectoraithTiles.hits(r, world):
				return o
	return t


## A "prop:none" tile is filler for the wide prop beside it (the far post of a lantern string,
## the sides of a pagoda): it reports that prop. Anything else is its own owner.
func owner_of_filler(t: Vector2i) -> Vector2i:
	if map.objects.get(t) == "prop:lantern_anchor":
		var left := t - Vector2i(VectoraithTiles.LANTERN_SPAN, 0)
		return left if map.has_lantern_span(left) else t
	if map.objects.get(t, "") != "prop:none":
		return t
	for dx in [1, -1, 2, 3, 4]:   # left post up to 4 tiles left; a pagoda either side
		var o := t - Vector2i(dx, 0)
		if map.objects.get(o, "") in ["prop:pagoda", "prop:lantern_string"]:
			return o
	return t


## What the inspect panel calls a clicked tile: whatever stands on it, else the ground itself.
func tile_title(t: Vector2i) -> String:
	var what: String = map.objects.get(owner_of_filler(t), "")
	if what == "secret_door" and all_seeing:
		return "Secret door"
	if what != "" and what != "prop:none":
		return ObjectLabels.title(what)
	if gear != null and not gear.ground_at(t).is_empty():
		var on: Array = gear.ground_at(t)
		return "%s on the ground" % str(on[0]["name"]).capitalize() if on.size() == 1 else "%d things on the ground" % on.size()
	return ObjectLabels.ground_title(map, t)


func tile_subtitle(t: Vector2i) -> String:
	var room: String = map.room_name(map.room_at(t))
	room = room if room != "" else "Outside the walls"
	var c = gear.container_at(owner_of_filler(t)) if gear != null else null
	if c != null:
		room += " · holds %s (%d of %d)" % [gear.contents_text(c), c["items"].size(), c["capacity"]]
	return room


func show_focus_info() -> void:
	select(null)
	info = TempleLore.focus_page(temple, focus, map.focus_design.get("marks", []))
	ui.refresh()


## "Focus (I)": the camera goes to the Sacred Focus and its page opens beside it.
func visit_focus() -> void:
	for t in map.objects:
		if map.objects[t] == "statue" and map.objects.get(t - Vector2i(1, 0), "") != "statue":
			show_focus_info()
			mode.jump_camera_to(t)
			# Aim just west and short of the wall behind (beyond it, the wall would fade), so it
			# sits clear of the clock above and the page beside it.
			camera.position = Vector2(t.x + 0.3, t.y + 0.1) * TempleMap.TILE
			camera.zoom = Vector2(2.3, 2.3 * TempleMap.OBLIQUE_Y)
			if _diorama_shown():
				diorama_view.view_pitch = 34.0   # low enough that the hall's roof lifts
			return


func show_temple_info() -> void:
	select(null)
	ui.inspect.why_pages.clear()
	info = TempleLore.temple_page(temple, focus)
	info["body"] = str(info["body"]) + elders.roster_text() + HistorySim.annals_text(annals, 200, all_seeing and mode != null and mode.watch)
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


## Peek at the Chronicle so far (the Season-ending system calls chronicle.show(data) for the real one).
func open_chronicle() -> void:
	set_speed(0)
	chronicle.show({"ending": "unfinished", "day": day()})


# ---------------------------------------------------------------- saving and loading a Season

## Saves the Season in progress (one slot). quiet = an autosave: no toast unless it fails.
func save_season(quiet := false, dawn := false) -> bool:
	if not persist or replaying or season == null or season.ended:
		return false
	var err := SeasonSave.write(self, SeasonSave.PATH, dawn)
	if err != OK:
		ui.toast("[color=#ff8080]Could not save the Season (error %d).[/color]" % err, 8.0)
		return false
	if not quiet:
		ui.toast("Season saved: %s." % SeasonSave.label_for(self))
	return true


## Rebuilds the saved Season: reloads the scene, then replays it (see _start_replay).
func load_season() -> void:
	var data := SeasonSave.read()
	if data.is_empty():
		ui.toast("There is no saved Season yet.")
		return
	if data.has("error"):
		ui.toast("[color=#ff8080]%s[/color]" % data["error"], 10.0)
		return
	_pending_load = data
	get_tree().reload_current_scene()


func _start_replay() -> void:
	replaying = true
	mode.begin_replay(Array(replay.get("inputs", [])))
	speed_index = 0
	_loading_t0 = Time.get_ticks_msec()
	ui.show_loading("Returning to %s..." % str(replay.get("label", "the Season")), 0.0)


func cancel_load() -> void:
	if replaying:
		get_tree().change_scene_to_file("res://scenes/title.tscn")


## Yield frequently enough for the progress bar and Cancel button to stay responsive.
func _replay_chunk() -> void:
	var target := int(replay.get("steps", 0))
	var t0 := Time.get_ticks_msec()
	while steps < target and not season.ended and Time.get_ticks_msec() - t0 < 40:
		_sim_step(1.0)
	ui.show_loading("Returning to %s...  Day %d" % [str(replay.get("label", "the Season")), day()],
		float(steps) / maxf(1.0, float(target)))
	if steps >= target or season.ended:
		_finish_replay()


func _finish_replay() -> void:
	mode.end_replay()
	replaying = false
	var k = mode.knowledge
	var kd: Dictionary = replay.get("knowledge", {})
	if kd.has("people"):
		k.people.clear()
		for id in kd["people"].keys():
			k.people[int(id)] = Dictionary(kd["people"][id])
		k.visited = Dictionary(kd.get("visited", k.visited))
		k.hearsay.clear()
	var cam: Array = replay.get("camera", [])
	if cam.size() == 3:
		camera.position = Vector2(float(cam[0]), float(cam[1]))
		camera.zoom = Vector2(float(cam[2]), float(cam[2]) * TempleMap.OBLIQUE_Y)
	ui.hide_loading()
	ui.rebuild_feed()
	set_speed(0)
	if not conversations.active.is_empty():
		mode.show_conversation()
	var same: bool = SeasonSave.fingerprint(self) == str(replay.get("check", ""))
	print("Season restored in %.1f s (%d minutes replayed, %s)" % [(Time.get_ticks_msec() - _loading_t0) / 1000.0, steps, "exact" if same else "DRIFTED"])
	if same:
		var source := str(replay.get("recovered_from", ""))
		var restored := "Season restored" if source == "" else "Season recovered from " + source
		ui.toast("[b]%s:[/b] %s. Paused: pick a speed to carry on." % [restored, str(replay.get("label", ""))], 8.0)
	else:
		push_warning("Season replay drifted from the save: %s vs %s" % [SeasonSave.fingerprint(self), replay.get("check", "")])
		ui.toast("[color=#ffb060]Season restored, but it came back a little different from how you left it.[/color]", 10.0)
	replay = {}


## The world remembers across Seasons (systems-map.md §18): load it, and let it shape this one.
func _begin_world_memory() -> void:
	if not replay.is_empty():
		world_memory = WorldMemory.from_dict(Dictionary(replay.get("world_memory", {})))
	elif persist:
		world_memory = WorldMemory.load_from()
	else:
		world_memory = WorldMemory.new()
	world_memory_start = world_memory.to_dict()
	var mrng := RandomNumberGenerator.new()   # its own stream: the Season's rng is left untouched
	mrng.seed = season_seed * 131 + 17
	var start: Dictionary = world_memory.begin_season(mrng, chronicle.season_name)
	item_world.season = int(start["season"])
	item_world.season_name = chronicle.season_name
	for r in start["relics"]:
		if item_world.spawn(r["item"], ""):
			log_event("[color=#d8c080]%s[/color]" % r["text"], true)
	if world_memory.seasons_played > 0:
		var names: Array = world_memory.season_names.slice(maxi(0, world_memory.season_names.size() - 3))
		log_event("This is Season %d on the mountain. Before it: %s." % [int(start["season"]), ", ".join(PackedStringArray(names))], true)
	if world_memory.recovered_from != "":
		log_event("[color=#ffb060]The world's memory could not be read, so it starts afresh. The old file is kept as %s.[/color]" % world_memory.recovered_from.get_file(), true)


## Called by season.gd when the Season closes: the world remembers it, and the save is spent.
func on_season_ended(kind: String, cause: String) -> void:
	if not persist or replaying:
		return
	# Read the world as it is on disk now (another Season may have ended since this one began).
	var mem = WorldMemory.load_from()
	var temple_name: String = str(temple.get("name", "the mountain temple")) if not temple.is_empty() else "the mountain temple"
	mem.end_season(item_world, temple_name, kind == "ruin" and cause == "fire")
	var err: Error = mem.save_to()
	if err != OK:
		push_warning("Could not save world memory (error %d)" % err)
	SeasonSave.clear()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		save_season(true)   # closing the window keeps your place


func new_season() -> void:
	chronicle.archive_now({"ending": "unfinished", "day": day()})
	_next_seed = randi() % 1000000 + 1
	get_tree().reload_current_scene()


# ---------------------------------------------------------------- inspect text (systems-map.md §24c)

## The whole inspect sheet as one string (the panel shows it as tabs: scripts/ui/unit_sheet.gd).
func describe(d) -> String:
	var s := "[b]%s[/b]  (%s, %d)\n" % [d.full_title(), d.rank, d.age]
	return s + UnitSheet.joined(UnitSheet.tabs(self, d, all_seeing))


func describe_tile(t: Vector2i) -> String:
	var s := ""
	var what: String = map.objects.get(owner_of_filler(t), "")
	var blurb := ObjectLabels.blurb(what)
	if what == "secret_door" and all_seeing:
		blurb = "A loose panel behind the statue that opens onto the grounds behind the Hall. Almost nobody knows."
	if blurb != "":
		s += "[i]%s[/i]\n" % blurb
	s += "[b]%s[/b]  tile %d,%d\n" % [map.room_name(map.room_at(t)), t.x, t.y]
	if map.is_indoor_floor(t):
		s += "Dust: %d%%\n" % int(map.dust[map.idx(t)] * 100.0)
		s += "Room average dust: %d%%\n" % int(map.room_avg_dust(map.room_at(t)) * 100.0)
	if all_seeing:
		s += crime.describe_tile(t)
	if structures != null:
		s += structures.describe_tile(t)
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
	var part: Dictionary = structures.parts.get(t, {}) if structures != null else {}
	if part.has("why") and (part.broken or part.cracked):
		s += "\n[b]The %s is %s.[/b]%s\n" % [part.name, "broken" if part.broken else "cracked",
			"   [url=why:broke:%d:%d][color=#d8b060]why?[/color][/url]" % [t.x, t.y] if all_seeing and mode != null and mode.watch else ""]
	return s



extends Node
## Play mode and watch mode (systems-map.md §1, §24, §25b).
##
## Owns everything about how a person experiences the simulation, so main.gd stays the sim:
##   - the player character (spawned into the cast) and their controls
##   - play mode vs watch mode (P), the speed cap in play mode, "skip to next event"
##   - the camera: free pan, follow, return-to-you, and the auto-director's cuts
##   - what the player knows (knowledge.gd) and the shroud over unvisited rooms
##   - reminders, the journal, and notices the player posts (tea, LOST, CHALLENGE, free text)
##
## main.gd calls into this node from a handful of one-line hooks:
##   _ready (create), speed()/set_speed() (skip and cap), _move_camera(), _unhandled_input(),
##   log_event() (on_event + entry_visible), set_all_seeing() (allows_all_seeing).

const BoutRecord := preload("res://scripts/battle/bout_record.gd")
const Learning = preload("res://scripts/kungfu/learning.gd")
const TrainingStations = preload("res://scripts/training_stations.gd")
const TempleMap = preload("res://scripts/temple_map.gd")
const GameSetup = preload("res://scripts/game_setup.gd")
const SeasonSave = preload("res://scripts/save/season_save.gd")
const CastGenerator = preload("res://scripts/cast_generator.gd")
const Combat = preload("res://scripts/combat.gd")
const Lines = preload("res://scripts/lines.gd")
const PlayerCharacter = preload("res://scripts/player/player_character.gd")
const MindGenerator = preload("res://scripts/mind/mind_generator.gd")
const Knowledge = preload("res://scripts/watch/knowledge.gd")
const Director = preload("res://scripts/watch/director.gd")
const Shroud = preload("res://scripts/watch/shroud.gd")
const TalkData = preload("res://scripts/talk/talk_data.gd")
const ConversationPanel = preload("res://scripts/ui/conversation_panel.gd")
const Settings = preload("res://scripts/ui/title/settings.gd")
const Favours = preload("res://scripts/player/favours.gd")

const PLAY_MAX_SPEED := 3          # index into main.SPEEDS: 4x is the fastest in play mode
const SKIP_SPEED := 240.0          # game minutes per real second while skipping
const PAN_SPEED := 600.0
const TEA_PLACES := [
	{"name": "the well", "room": "courtyard", "spot": Vector2i(29, 17)},
	{"name": "the Refectory", "room": "refectory", "spot": Vector2i(7, 22)},
	{"name": "the Training Yard", "room": "courtyard", "spot": Vector2i(22, 22)},
	{"name": "the old tree in the east courtyard", "room": "courtyard", "spot": Vector2i(37, 16)},
]

## Survives "New Season" (the scene reloads), so watchers stay watchers.
static var start_watch := false

var sim
var watch := false
var player = null
var knowledge
var director
var shroud
var detached := false
var skipping := false
var skip_until := 0.0
var skip_reason := ""
var escort_route := ""
var escort_was_watching := false
var escort_needs_replacement := false
var reminders: Array = []          # {key, name, day, start, fired}
var journal := {}                  # key -> {name, day, start, where}
var gatherings: Array = []         # tea parties the player hosts
var _tea_count := 0
var _url_re := RegEx.new()
var _chime: AudioStreamPlayer
var _last_day := 0
var _walk_path: Array = []         # tiles still to walk (click-to-walk / context menu)
var _pending: Dictionary = {}      # action to perform on arrival: {kind, who?, tile?}
var _menu: PopupMenu
var _menu_actions: Array = []
var _rc_pos := Vector2.ZERO
var _rc_dragged := false
var _conversation_panel
## Choices the game puts to you instead of rolling dice for your character (a plea at your hearing,
## a letter asking you to come home...). key -> {title, text, options: [[label, Callable]], until, default}
var decisions := {}
var _decision_dialog: AcceptDialog
var _conversation_speed := 0
var favours   # scripts/player/favours.gd: people ask you for things


func _ready() -> void:
	_url_re.compile("\\[url=(\\d+)\\]")
	knowledge = Knowledge.new()
	knowledge.sim = sim
	director = Director.new()
	director.sim = sim
	_spawn_player()
	favours = Favours.new(self)
	shroud = Shroud.new()
	shroud.sim = sim
	shroud.z_index = 20
	sim.add_child(shroud)
	_chime = AudioStreamPlayer.new()
	_chime.stream = _make_chime()
	_chime.volume_db = -6.0
	add_child(_chime)
	watch = start_watch
	player.set_controlled(not watch)
	_last_day = sim.day()


# ---------------------------------------------------------------- the player character

func _spawn_player() -> void:
	var g := RandomNumberGenerator.new()
	g.seed = int(sim.season_seed) * 31 + 7
	var p = PlayerCharacter.new()
	p.sim = sim
	p.map = sim.map
	p.rng = sim.rng
	p.id = sim.cast.size()
	var used := {}
	for d in sim.cast:
		used[d.surname] = true
	var nm: Array = CastGenerator._unique_name(g, used)
	p.surname = nm[0]
	p.given_name = nm[1]
	p.honorific = "Sister" if g.randf() < 0.5 else "Brother"
	for t in CastGenerator.TRAITS:
		p.traits[t] = CastGenerator._spiky(g)
	p.role = "outer"
	p.rank = "Outer disciple"
	p.hall = "No hall"
	p.age = g.randi_range(15, 19)
	p.robe = Color(0.62, 0.62, 0.64).lerp(Color(0.85, 0.7, 0.35), 0.18)
	p.skin = Color(0.93, 0.78, 0.62).lerp(Color(0.62, 0.45, 0.32), g.randf())
	p.home = CastGenerator.HOMES[g.randi_range(0, CastGenerator.HOMES.size() - 1)]
	p.quirks = CastGenerator._pick_n(g, CastGenerator.QUIRKS, 2)
	p.coping = CastGenerator.COPING[g.randi_range(0, CastGenerator.COPING.size() - 1)]
	p.catchphrase = Lines.CATCHPHRASES[g.randi_range(0, Lines.CATCHPHRASES.size() - 1)]
	p.backstory = ["Arrived at the Mountain Gate three days ago with one bundle and a lot of hope."]
	p.sandal = CastGenerator.SANDALS[g.randi_range(0, CastGenerator.SANDALS.size() - 1)]
	p.foot_size = CastGenerator.SIZES[g.randi_range(0, CastGenerator.SIZES.size() - 1)]
	var elder_start := GameSetup.player_is_elder()
	if elder_start:
		p.role = "elder"
		p.robe = Color(0.55, 0.18, 0.16)
	var bed := _free_bed(p.id, elder_start)
	p.bed_tile = bed["tile"]
	p.dorm = bed["dorm"]
	p.tile = p.bed_tile
	var next_item := 0
	for it in sim.items:
		next_item = maxi(next_item, int(it["id"]) + 1)
	for it in CastGenerator._pick_n(g, CastGenerator.ITEMS, 1):
		var item := {"id": next_item, "name": it["name"], "value": it["value"], "owner": p.id,
			"mark": CastGenerator.MARKS[g.randi_range(0, CastGenerator.MARKS.size() - 1)], "location": "chest", "missed": false}
		p.items.append(item)
	p.fighting = g.randf_range(0.12, 0.32)
	p.style = Combat.make_style(g)
	p.signature = Combat.make_signature(g, p.style)
	var mine: Dictionary = GameSetup.player_character() if GameSetup.active else {}
	if not mine.is_empty():
		# Apply the character maker's identity and traits after generating the defaults.
		CastGenerator.apply_identity(p, mine)
		CastGenerator.apply_nature(g, p, mine)
		if not elder_start and not (str(mine["role"]) in ["outer", "inner", "core"]):
			p.rank = "Outer disciple"
		if elder_start and str(mine["backstory"]).strip_edges() == "":
			p.backstory = ["Holds office in the Elders' Court."]
	sim.cast.append(p)
	sim.by_id[p.id] = p
	if elder_start:
		sim.elders.register_player_elder(p)
	MindGenerator.add_one(sim.rng, p)
	if sim.progression != null:
		sim.progression.setup_disciple(p)
	if elder_start:
		p.sister = bool(mine["sister"])
	if sim.cultivation != null:
		sim.cultivation.setup_disciple(p)
	sim.items.append_array(p.items)
	sim.add_child(p)
	player = p
	if sim.get("crime") != null:
		sim.crime.register(p)
	if sim.get("law") != null:
		sim.law.register(p)


func _free_bed(id: int, elder_start := false) -> Dictionary:
	var taken := {}
	for d in sim.cast:
		taken[d.bed_tile] = true
	if elder_start:
		for b in sim.map.elder_beds:
			if not taken.has(b["tile"]):
				return b
	var want: int = (id % 2) * 8 + id / 2
	if want < sim.map.beds.size() and not taken.has(sim.map.beds[want]["tile"]):
		return sim.map.beds[want]
	for b in sim.map.beds:
		if not taken.has(b["tile"]):
			return b
	return sim.map.beds[0]


## Anyone can cook. At the stove from up to an hour before a meal until it is served.
## Go at the great beast: walk up to it, then fight (or tame, seal, bargain) in two-minute
## bouts through the same combat rounds the NPCs use, chasing it if it moves, until it is
## gone, you go down, or you do something else.
func engage_beast(how: String) -> void:
	var c = sim.combat
	if c == null or c.beast == null or not c.beast_active():
		return
	var enc = c._get_encounter()
	enc.approach[player.id] = how
	_order({"kind": "call", "who": c.beast, "cmd": ["beast_bout", how]})


func _beast_bout(how: String) -> void:
	var c = sim.combat
	if c == null or c.beast == null or not c.beast_active() or player.is_down():
		return
	var b = c.beast
	if b.tile != player.tile:
		player.facing = (b.tile - player.tile).sign()
	if b.broke_away > 0:
		sim.log_event("The %s has broken clear of you. You can't catch it yet." % b.beast_name, true)
		return
	# Fighting it opens the battle view: you, and whoever else is already fighting it close by,
	# against the real beast. Taming, sealing and bargaining keep their bouts.
	if how == "fight" and _open_real_battle(b):
		return
	var words := {"fight": "Fighting", "tame": "Calming", "seal": "Sealing", "bargain": "Bargaining with"}
	player._start("fight_beast", 2.0, "%s the %s" % [words.get(how, "Fighting"), b.beast_name],
		func(): _beast_again(how))


## Opens the battle view (battle_sim_screen.gd open_real_beast_fight) on the real beast, unless
## there is no battle screen (tests that build play mode alone). True if it opened.
func _open_real_battle(b) -> bool:
	var bs = sim.get("battle_sim")
	if replaying and has_coming_bout("hunt"):
		player.activity = ""
		player.goal_text = "Fighting the %s" % b.beast_name
		return true      # the journal's bout entries play it out
	if replaying or bs == null or not bs.has_method("open_real_beast_fight") or bs.is_open():
		return false
	var people: Array = [player]
	for d in sim.cast:
		if d != player and not d.gone and not d.dead and not d.is_down() and d.fight == null and d.activity == "fight_beast" and people.size() < 5 and not sim.combat._get_encounter().is_peaceful(d) \
				and absi(d.tile.x - b.tile.x) + absi(d.tile.y - b.tile.y) <= 2 and sim.map.in_view(d.tile, b.tile):
			people.append(d)
	player.activity = ""
	player.goal_text = "Fighting the %s" % b.beast_name
	bs.open_real_beast_fight(b, people)
	return true


func _beast_again(how: String) -> void:
	var c = sim.combat
	if c == null or c.beast == null or not c.beast_active() or player.is_down() or not _pending.is_empty():
		return
	var b = c.beast
	if absi(b.tile.x - player.tile.x) + absi(b.tile.y - player.tile.y) <= 2:
		_beast_bout(how)
	else:
		engage_beast(how)


# ---------------------------------------------------------------- chores that keep going

var _chore := ""          # "dust:<room>", "sweep", "water", "wood"; "" = not doing a chore


## The self-menu entry for today's assigned chore, or "" if there is none left.
func chore_label() -> String:
	if player.chores_done or player.job == "":
		return ""
	if player.job == "dust":
		return "Do your chore: dust the %s" % sim.map.room_name(player.duty_room) if player.duty_room != "" else ""
	var J: Dictionary = sim.progression.JOBS.get(player.job, {})
	if J.is_empty():
		return ""
	return "Do your chore: %s (%d/%d)" % [J["name"].to_lower(), player.job_count, int(J["quota"])]


## Start a chore and keep at it, moving from spot to spot, until it is done or you do something else.
## "" means today's assigned chore.
func start_chore(which: String) -> void:
	if watch or player.is_down() or player.fight != null:
		return
	if which == "":
		which = ("dust:" + player.duty_room) if player.job == "dust" else player.job
	if which.is_empty() or (not which.begins_with("dust:") and (which == "dust" or not sim.progression.JOBS.has(which))):
		return
	if which.begins_with("dust:") and not player.has_tool("broom"):
		_toast("You need a broom from the woodshed to dust.")
		return
	_order({"kind": "walk", "tile": player.tile})   # clears whatever you were doing
	_pending = {}
	_chore = which
	_chore_queue.clear()
	_chore_step()


func _chore_stop(msg: String) -> void:
	_chore = ""
	_chore_queue.clear()
	if not player.is_dragging():
		player.burden = ""
	if msg != "":
		_toast(msg)


func _begin_garden_chore(job := "", tile := Vector2i(-1, -1)) -> void:
	if watch or player.gone or player.is_down() or player.fight != null:
		return
	var steps: Array
	if job == "fill":
		steps = sim.outdoors.garden_water_steps()
	elif job == "":
		steps = sim.outdoors.next_player_garden_steps(player)
	else:
		steps = sim.outdoors.player_garden_steps(player, job, tile)
	if steps.is_empty():
		_toast("No garden work suits the tools you're carrying right now.")
		return
	_chore_stop("")
	_pending = {}
	_walk_path.clear()
	_resume_for_action()
	_interrupt_rescue()
	_chore = "garden" if job == "" else "garden_once"
	_chore_queue = steps
	_run_chore_step()


func _chore_step() -> void:
	var map = sim.map
	if _chore.begins_with("garden"):
		if _chore_queue.is_empty() and _chore == "garden":
			_chore_queue = sim.outdoors.next_player_garden_steps(player)
		if _chore_queue.is_empty():
			_chore_stop("Done tending the garden.")
		else:
			_run_chore_step()
		return
	if _chore.begins_with("dust:"):
		var room: String = _chore.substr(5)
		var t: Vector2i = map.dustiest_tile(room, player.id)
		if t.x < 0 or map.dust[map.idx(t)] <= 0.12 or map.room_avg_dust(room) < 0.08:
			_chore_stop("The %s is clean." % map.room_name(room))
			return
		if not player.has_tool("broom"):
			_chore_stop("You need a broom to keep dusting.")
			return
		_order({"kind": "dust", "tile": t, "chore": true})
	else:
		var J: Dictionary = sim.progression.JOBS[_chore]
		if player.job == _chore and player.job_count >= int(J["quota"]):
			if not player.chores_done:
				player.chores_done = true
				sim.log_event("%s finishes %s." % [sim.link(player), J["name"].to_lower()], true)
			_chore_stop("Chore done: %s." % J["name"].to_lower())
			return
		if _chore_queue.is_empty():
			var job: String = _chore
			_chore_queue = sim.progression.steps_for(player, job, func(): _chore_rep_for(job))
		_run_chore_step()
		return
	if _pending.is_empty() and player.activity == "":
		_chore_stop("")   # couldn't get there: stop instead of trying every frame


var _chore_queue: Array = []   # remaining steps of the current repetition (progression.steps_for)


## Walk steps become walking orders; act steps start the action with its facing and done.
func _run_chore_step() -> void:
	while not _chore_queue.is_empty():
		var st: Dictionary = _chore_queue.pop_front()
		if st.has("call"):
			var more = st["call"].call()
			if more is Array and not more.is_empty():
				_chore_queue = more + _chore_queue
			continue
		if st.has("walk"):
			if st["walk"] == player.tile:
				continue
			if replaying:
				return   # The journal's movement entries take the player to this step's destination.
			_order({"kind": "walk", "tile": st["walk"], "chore": true})
			if _pending.is_empty():
				_chore_stop("You can't get there.")
			return
		if st.has("act"):
			player.plan = [st]
			player._next_step()
			return
		if st.has("cmd"):
			act(st["cmd"][0], st["cmd"].slice(1))
			return


func _chore_rep_for(job: String) -> void:
	if player.job == job:
		player.job_count += 1


## The meal the stove can be cooked for now: one starting within the hour.
func _next_meal() -> Dictionary:
	var m: float = sim.minute_of_day()
	for ev in sim.events_today:
		var key := "%d:%s" % [sim.day(), ev["id"]]
		if ev.get("kind", "") == "meal" and not sim.kitchen.served.has(key) and float(ev["start"]) > m - 5.0 and float(ev["start"]) - m <= 60.0:
			return ev
	return {}


func _do_cook(choice: Dictionary = {}) -> void:
	var next: Dictionary = _next_meal()
	if next.is_empty():
		_toast("Nothing to cook for yet: come back within the hour before a meal.")
		return
	player.face_tile = sim.map.COOK_SPOT + Vector2i(1, 1)
	if not choice.is_empty():
		sim.kitchen.choose_dish(player, next, choice)
	var stop := minf(float(next["end"]), float(next["start"]) + sim.kitchen.SERVING_GRACE + 1.0)
	player._start_until("cook", stop, "Preparing %s" % next["name"].to_lower(), sim.kitchen.on_cook_done.bind(player, next["id"]))
	if sim.kitchen.cook() != null and sim.kitchen.cook() != player:
		sim.log_event("%s takes over the stove to cook %s." % [sim.link(player), next["name"].to_lower()], true)


## Take control of anyone: their body, history, role and duties become yours. The person you
## were carries on under their own mind. Works by turning the person into a PlayerCharacter in
## place (set_script keeps every reference other systems hold to them).
func take_over(d) -> void:
	if not escort_route.is_empty():
		return
	if d == null or d == player or d.get("dead") or d.get("gone"):
		return
	var keep := {}
	for prop in d.get_property_list():
		if prop["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE:
			keep[prop["name"]] = d.get(prop["name"])
	var pos: Vector2 = d.position
	var vis: bool = d.visible
	var old = player
	d.set_script(PlayerCharacter)
	for k in keep.keys():
		d.set(k, keep[k])
	d.position = pos
	d.visible = vis
	d.controlled = false
	if old != null:
		old.set_controlled(false)
		old.selected = false
	player = d
	if sim.get("crime") != null:
		sim.crime.register(d)
	if sim.get("law") != null:
		sim.law.register(d)
	d.set_controlled(not watch)
	if escort_needs_replacement:
		escort_needs_replacement = false
		_set_watch(false)
	sim.log_event("[b]You are now %s[/b] (%s, %s)." % [sim.link(d), d.rank, d.role], true)
	sim.select(d)
	if sim.ui != null:
		sim.ui.rebuild_feed()
		sim.ui.refresh()


func is_player(d) -> bool:
	return d != null and d == player


# ---------------------------------------------------------------- modes and speed

func begin_escort_travel(road: String) -> void:
	escort_route = road
	escort_was_watching = watch
	_walk_path.clear()
	_pending = {}
	_chore_stop("")
	_set_watch(true, true)
	if not escort_was_watching and not replaying:
		sim.pause_at_step()
		_toast("You left for %s. Use the escort button or P to fast-forward the journey." % road)


func finish_escort_travel() -> void:
	escort_route = ""
	skipping = false
	escort_needs_replacement = player.dead or player.gone
	if not escort_was_watching and not escort_needs_replacement:
		_set_watch(false, true)
	if replaying:
		return
	if not escort_was_watching:
		sim.pause_at_step()
	if escort_needs_replacement:
		_toast("Your escort has ended. Right-click another character to take control of them.")
	else:
		_toast("You are back at the Mountain Gate. The escort report is on the notice board.")


func set_watch(on: bool) -> void:
	if not escort_route.is_empty():
		skip_to_next_event()
	elif escort_needs_replacement:
		_toast("Right-click another character to take control of them.")
	else:
		act("watch", [on])


func _set_watch(on: bool, temporary := false) -> void:
	if not on and (not escort_route.is_empty() or escort_needs_replacement):
		return
	if on and not sim.conversations.active.is_empty():
		_end_conversation()
	watch = on
	if not temporary:
		start_watch = on
	player.set_controlled(not on)
	skipping = false
	if not on:
		director.auto = false
		if sim.all_seeing:
			sim.set_all_seeing(false)
		if sim.speed_index > PLAY_MAX_SPEED:
			sim.set_speed(PLAY_MAX_SPEED)
		detached = false
		if not temporary:
			sim.log_event("You take up your own life again: %s." % sim.link(player), true)
	elif not temporary:
		sim.log_event("You step back and watch. %s carries on without you." % sim.link(player), true)
	if sim.ui != null:
		sim.ui.rebuild_feed()
		sim.ui.refresh()


func allows_all_seeing() -> bool:
	return watch


func max_speed_index() -> int:
	return 6 if watch else PLAY_MAX_SPEED


func speed_override() -> float:
	return SKIP_SPEED if skipping else -1.0


## Watch mode "skip to next event" (§24b): run fast until the next thing on the schedule
## starts, or until the director spots something worth stopping for.
func skip_to_next_event() -> void:
	if not watch:
		_toast("Skipping is for watch mode (P).")
		return
	if skipping:
		skipping = false
		if not escort_route.is_empty():
			sim.set_speed(0)
		return
	if not escort_route.is_empty():
		skip_until = INF
		skipping = true
		_toast("Fast-forwarding the escort on %s." % escort_route)
		return
	var m: float = sim.minute_of_day()
	var best := INF
	var best_name := ""
	for ev in sim.events_today:
		var s := float(ev["start"])
		if s > m + 1.0 and s < best:
			best = s
			best_name = ev["name"]
	var base: float = float(sim.day() - 1) * 1440.0
	if best == INF:
		best = 1440.0 + 300.0
		best_name = "the morning bell"
	skip_until = base + best - 2.0
	skip_reason = best_name
	skipping = true
	if sim.speed_index == 0:
		sim.set_speed(sim.speed_before_pause)
	_toast("Skipping ahead to %s..." % best_name)


# ---------------------------------------------------------------- per frame

func _process(delta: float) -> void:
	if replaying or not sim.conversations.active.is_empty():
		return
	var paused: bool = sim.speed_index == 0 and not skipping
	if skipping and sim.total_minutes >= skip_until:
		skipping = false
		_toast("Now: %s" % skip_reason)
	# The player walks in real time, a bit quicker when the sim runs faster.
	if not watch and not paused and player.rescuer == null:
		var dir: Vector2 = _held_direction()
		if dir != Vector2.ZERO:
			if not player.is_dragging():
				_interrupt_rescue()
			_interrupt_inspection()
			_walk_path.clear()
			_pending = {}
			if _chore != "":
				_chore_stop("")
		else:
			dir = _auto_direction()   # an offset in pixels: drive() walks up to it, never past
			if _chore != "" and _pending.is_empty() and _walk_path.is_empty() and player.activity == "" \
					and not player.is_stepping() and not player.is_down():
				if _chore.begins_with("garden"):
					_chore_step()   # Walks and timed garden actions are journaled separately.
				else:
					act("chore_step", [])
		var rate: float = 3.5 * sqrt(maxf(1.0, float(sim.speed()))) * player.burden_mult()
		var b_tile: Vector2i = player.tile
		var b_face: Vector2i = player.facing
		var b_moving: bool = player.moving
		var b_act: String = player.activity
		player.drive(dir, delta, rate)
		if player.tile != b_tile or player.facing != b_face or player.moving != b_moving or player.activity != b_act:
			# Walking happens in real time; the journal keeps where it left the sim (for loading):
			# the tile, and the spot in pixels that the NPCs steer round.
			_journal_player_pose(b_act != "" and player.activity == "")
		if dir != Vector2.ZERO:
			detached = false
			sim.follow = false
	if not watch and not paused:
		knowledge.update(delta * float(sim.speed()))
	director.update(delta)
	_check_reminders()


## Movement state is part of the journaled action precondition. A command
## dispatched at arrival must replay after the stop, not while still walking.
func _journal_player_pose(aborted: bool) -> void:
	var at := Vector2i(roundi(player.pos.x),roundi(player.pos.y))
	player.pos = Vector2(at)
	player.journal_pos = player.pos
	_record("mv",[player.tile.x,player.tile.y,player.facing.x,player.facing.y,
		PlayerCharacter.NO_STEP.x,PlayerCharacter.NO_STEP.y,aborted,at.x,at.y,player.moving,player.interaction_heading != Vector2i.ZERO])


func _held_direction() -> Vector2:
	# Free movement: any of eight ways (two keys at once walk diagonally), in pixels.
	var v := Vector2.ZERO
	if sim.get_viewport().gui_get_focus_owner() is LineEdit:
		return v      # they are typing a name, not walking
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		v.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		v.y += 1.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		v.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		v.x += 1.0
	if v == Vector2.ZERO:
		return v
	# Turned with the diorama's camera, so "up" is always up the screen.
	var g: Vector2 = sim.view_dir(v) if sim.has_method("view_dir") else v
	return g.normalized()


## Called by main._move_camera every frame, paused or not (§24a: the camera never freezes).
func update_camera(delta: float) -> void:
	var cam: Camera2D = sim.camera
	if sim.combat_view != null and sim.combat_view.drive_camera(delta):
		return
	var keys_pan: bool = watch or sim.speed_index == 0
	if keys_pan:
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
			detached = true
			sim.follow = false
			director.user_hold = 8.0
			cam.position += sim.view_dir(dir) * PAN_SPEED * delta / cam.zoom
			return
	var target = director.camera_target()
	if target == null and sim.follow and sim.selected != null:
		target = sim.selected
	if target == null and not watch and not detached:
		target = player
	if target != null:
		cam.position = cam.position.lerp(target.position, minf(1.0, delta * 5.0))


func jump_camera_to(tile: Vector2i) -> void:
	detached = true
	sim.follow = false
	director.user_hold = 8.0
	sim.camera.position = sim.map.tile_center(tile)


## Walks to somebody in sight, or to the room where you last saw them.
func go_to_person(id: int) -> void:
	var d = sim.by_id.get(id)
	if d == null:
		return
	if knowledge.can_see_person(d):
		_order({"kind": "walk", "tile": d.tile, "near": true})
		return
	var room: String = knowledge.record(id).last_room
	var spots: Array = []
	if room == "courtyard":
		spots = [sim.map.BOARD_FRONT]
	elif sim.map.rooms.has(room):
		var rect: Rect2i = sim.map.rooms[room]["rect"]
		for y in range(rect.position.y, rect.end.y):
			for x in range(rect.position.x, rect.end.x):
				if sim.map.walkable(Vector2i(x, y)):
					spots.append(Vector2i(x, y))
		var middle := Vector2(rect.get_center())
		spots.sort_custom(func(a, b): return Vector2(a).distance_squared_to(middle) < Vector2(b).distance_squared_to(middle))
	if spots.is_empty():
		_toast("You do not know where to look for them.")
		return
	_order({"kind": "walk", "tile": spots[0]})
	_toast("You last saw %s in the %s." % [d.short_name(), sim.map.room_name(room)])


## From the people page during a talk: starts a question about somebody.
func ask_in_talk(id: int) -> void:
	if _conversation_panel != null:
		_conversation_panel.ask_about(id)


func recentre() -> void:
	detached = false
	sim.follow = false
	director.user_hold = 0.0
	if not watch:
		sim.select(null)


# ---------------------------------------------------------------- input

var _leave_until := 0          # a second click before this (ms) really does leave a lesson


## Left-click on open ground walks you there. A person, beast, object or anything with a label
## under the cursor is left to main's click (inspect), so labels still work.
func _left_click_walk(world: Vector2) -> bool:
	var map = sim.map
	var t: Vector2i = map.world_to_tile(world)
	if player.is_dragging() and sim.outdoors.is_bed(t):
		_order({"kind": "call", "tile": t, "cmd": ["place_dragged_in_bed", t.x, t.y]})
		return true
	if not map.walkable(t) or (map.objects.has(t) and not sim.outdoors.is_garden_bed(t)):
		return false
	for d in sim.cast:
		if d.position.distance_to(world) < 22.0:
			return false
	if sim.combat != null and sim.combat.beast != null and is_instance_valid(sim.combat.beast) \
			and sim.combat.beast.position.distance_to(world) < 40.0:
		return false
	if t == map.BOARD_FRONT:
		return false
	# One stray click doesn't end a lesson or an hour's work. A second one means it.
	var now := Time.get_ticks_msec()
	if player.goal_key.begins_with("kungfu:") and player.activity == "train" and now > _leave_until:
		_leave_until = now + 4000
		_toast("You are busy: %s. Click again to stop and walk there, or press X to look at yourself." % player.goal_text)
		return true
	_leave_until = 0
	_order({"kind": "walk", "tile": t})
	return true


## Returns true when the event was handled here and main should ignore it.
func handle_input(event: InputEvent) -> bool:
	if replaying:
		return true   # the Season is being restored: hands off until it is done
	if not sim.conversations.active.is_empty():
		if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
			if not sim.ui.close_popups():
				act("conversation_leave")
		return true
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed and not watch:
		if _left_click_walk(sim.mouse_world()):
			return true
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		if event.pressed:
			_rc_pos = event.position
			_rc_dragged = false
		elif not _rc_dragged:
			_open_context_menu(sim.mouse_world(), event.position)
			return true
	if event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_RIGHT) != 0 and event.position.distance_to(_rc_pos) > 6.0:
		_rc_dragged = true
	if event is InputEventMouseMotion and ((event.button_mask & MOUSE_BUTTON_MASK_RIGHT) != 0 \
			or ((event.button_mask & MOUSE_BUTTON_MASK_MIDDLE) != 0 and not sim._diorama_shown())):
		# (In the diorama, middle-drag turns the camera round the same spot: that doesn't
		# let go of the person it's following.)
		detached = true
		director.user_hold = 8.0
		return false
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return false
	match event.keycode:
		KEY_ENTER, KEY_KP_ENTER:
			if not watch:
				_interact()
				return true
		KEY_H:
			if not watch and player.hostile_drag and player.rescuer != null:
				act("call_during_drag")
				return true
		KEY_E:
			if not watch:
				sim.ui.toggle_inventory()
			return true
		KEY_U:
			if not watch:
				sim.ui.toggle_kungfu()
			return true
		KEY_X:
			if not watch:
				sim.select(player)
			return true
		KEY_M:
			if not watch:
				sim.ui.people.toggle()
			return true
		KEY_X:
			if not watch:
				sim.select(player)
			return true
		KEY_P:
			set_watch(not watch)
			return true
		KEY_G:
			toggle_director()
			return true
		KEY_PERIOD:
			skip_to_next_event()
			return true
		KEY_J:
			sim.ui.toggle_journal()
			return true
		KEY_C:
			recentre()
			return true
		KEY_TAB:
			if not watch:
				_toast("All-seeing is for watch mode (P). In your own life you only know what you have seen.")
				return true
		KEY_ESCAPE:
			if sim.ui.close_popups():
				return true
	return false


func toggle_director() -> void:
	if not watch:
		_toast("The auto-director is for watch mode (P).")
		return
	director.auto = not director.auto
	director.user_hold = 0.0
	director.quiet = 999.0
	_toast("Auto-director %s." % ("on: the camera will cut to whatever is interesting" if director.auto else "off"))
	sim.ui.refresh()


func _resume_for_action() -> void:
	if not watch and not replaying and sim.speed_index == 0:
		sim.set_speed(sim.speed_before_pause)


func can_open_conversation(outgoing: bool) -> bool:
	return not watch and _elder_dialog == null and escort_route.is_empty() \
		and not escort_needs_replacement and (not player.is_stepping() or (sim.live_confrontations and not outgoing)) \
		and (outgoing or _chore == "") \
		and (sim.combat_view == null or not sim.combat_view.active)


func start_conversation(other) -> void:
	if not sim.conversations.begin(player, other) and not replaying:
		_toast("They’re unavailable to talk right now. Try again later.")


func open_discipline_conversation(session: Dictionary) -> void:
	_chore_stop("")
	_walk_path.clear()
	_pending = {}
	sim.conversations.active = session
	show_conversation()


func show_conversation() -> void:
	if replaying or sim.replaying:
		return
	if not sim.conversations.is_current():
		_end_conversation()
		return
	if _conversation_panel == null:
		_conversation_speed = sim.speed_index
		skipping = false
		sim.pause_at_step()
		_conversation_panel = ConversationPanel.new()
		_conversation_panel.mode = self
		sim.ui.add_child(_conversation_panel)
	_conversation_panel.refresh()


## The player says a line they built. It takes a minute, so the answer comes with the next step.
func say_line(line: Dictionary) -> bool:
	var said = act("talk_say", [line.duplicate(true)])
	if not said:
		return false
	if not sim.conversations.is_discipline():
		sim.pass_minute()
	if not sim.conversations.active.is_empty():
		show_conversation()
	return true


func _end_conversation() -> void:
	sim.conversations.finish()
	sim.ui.people.visible = false
	if _conversation_panel != null:
		_conversation_panel.hide()
		_conversation_panel.queue_free()
		_conversation_panel = null
		if not replaying and not sim.replaying:
			sim.set_speed(_conversation_speed)


func check_conversation() -> void:
	if not sim.conversations.active.is_empty() and not sim.conversations.is_current():
		_end_conversation()


func _interact(wanted: Array = []) -> void:
	if watch:
		_toast("You are watching. Press P to take control of %s." % player.short_name())
		return
	var dragging: bool = player.is_dragging()
	var args := [player.facing.x, player.facing.y]
	if not wanted.is_empty():
		args.append(wanted)
	var kind: String = act("interact", args)
	if dragging and (kind == "stop" or kind == "place_dragged"):
		_pending = {}
		_walk_path.clear()
	if kind == "board":
		sim.ui.open_board()


func interact_hint() -> String:
	if watch or player == null:
		return ""
	var action: Dictionary = player.available_action()
	if not action.is_empty():
		var call_hint := "   H · Call for help" if sim.outdoors.can_call_during_drag(player) else ""
		return "Enter · " + str(action["label"]) + call_hint
	return "Paused: click anyone to inspect" if sim.speed_index == 0 else ""


# ---------------------------------------------------------------- right-click context menu

## Right-click menu. Everything under the cursor is a "subject" (each person, the object or
## spot on the tile, the temple fabric, the ground). One subject lists its actions directly;
## several subjects list their names, and hovering a name opens its actions to the right.
func _open_context_menu(world: Vector2, screen: Vector2) -> void:
	var map = sim.map
	var groups: Array = []   # {title, items: [[label, Callable, disabled]]}
	var gi := {}
	var add := func(title: String, label: String, fn: Callable, disabled := false) -> void:
		if not gi.has(title):
			gi[title] = groups.size()
			groups.append({"title": title, "items": []})
		groups[gi[title]]["items"].append([label, fn, disabled])
	var t: Vector2i = map.world_to_tile(world)
	if sim.tile_at(world) == map.BOARD:
		t = map.BOARD
	# --- people under the cursor (nearest first)
	var near_people: Array = []
	for d in sim.cast:
		var dist: float = d.position.distance_to(world)
		if dist < 22.0 and not d.get("gone"):
			near_people.append([dist, d])
	near_people.sort_custom(func(a, b): return a[0] < b[0])
	for pr in near_people:
		var who = pr[1]
		var title: String = "You (%s)" % who.short_name() if who == player else who.short_name()
		if sim.combat_view != null and sim.combat_view.can_watch(who):
			add.call(title, "Watch the fight", func(): sim.combat_view.watch(who))
		if who == player:
			add.call(title, "Inspect yourself", func(): sim.select(who))
			if not watch and sim.lineage != null:
				add.call(title, "Your kung fu", func(): sim.ui.toggle_kungfu())
				add.call(title, "People you know", func(): sim.ui.people.toggle())
				add.call(title, "Meditate here", func(): _toast(sim.lineage.player_meditate(player, false)))
				add.call(title, "Force your qi (fast, risky)", func(): _toast(sim.lineage.player_meditate(player, true)))
				var held: Dictionary = sim.lineage.manual_held_by(player)
				if not held.is_empty() and not player.techniques.has(held["tech"]):
					add.call(title, "Study the %s in secret" % held["name"], func(): _do_study_manual(held))
			if not watch and player.is_dragging():
				add.call(title, "Let go", func(): act("stop_rescue"))
			var cj: String = chore_label()
			if cj != "":
				add.call(title, cj, func(): act("chore", [""]))
			var enc_y = sim.combat._get_encounter() if sim.combat != null else null
			if enc_y != null:
				for v in enc_y.vessels_for(player):
					var vv: Dictionary = v
					add.call(title, "Try to unseal the %s from %s" % [vv["beast"], vv["name"]], func(): act("unseal", [enc_y.vessels.find(vv)]))
			if not watch:
				_self_gear_menu(add, title)
				if sim.elders.can_inspect_now(player):
					add.call(title, "Walk your inspection round", func(): act("elder_inspect"))
				for report in sim.word.reported_cases(player):
					var case_id: int = report["id"]
					var target = report["target"]
					var charge: String = report["offence"]
					add.call("Reports to you", "Confront %s about %s" % [target.short_name(), charge],
						func(): _order({"kind": "call", "who": target, "cmd": ["report_confrontation", case_id]}))
				var escorts = sim.elders.escorts
				if escorts != null and escorts.can_discuss(player):
					var label := "Decide on the escort request" if escorts.report.is_empty() else "Review the escort report"
					add.call("Elders' meeting", label, _open_escort_agenda)
				for e in _my_events():
					var ev: Dictionary = e[1]
					add.call(title, e[0], func(): _go_to_event(ev))
				if favours != null:
					for f in favours.active:
						var fd: Dictionary = f
						add.call("Your favours", "Go: " + str(fd["short"]), func(): _go_to_favour(fd))
				for key in decisions:
					var k: String = key
					var dd: Dictionary = decisions[k]
					for i in dd["options"].size():
						var ii: int = i
						add.call("Decide: " + str(dd["title"]), str(dd["options"][i][0]), func(): act("decide", [k, ii]))
			continue
		if not who.get("dead") and escort_route.is_empty():
			add.call(title, "Take control of %s" % who.short_name(), func(): act("take_over", [who.id]))
		if not watch:
			add.call(title, "Talk to %s" % who.short_name(), func(): _order({"kind": "talk", "who": who}))
			var snack: Dictionary = sim.kitchen.snack_slot(player)
			if not snack.is_empty():
				var snack_uid: int = snack.item.uid
				add.call(title,"Share your packed snack",func(): _order({"kind":"call","who":who,"cmd":["share_snack",who.id,snack_uid]}))
			if sim.outdoors.can_drag(player, who):
				add.call(title, "Drag", func(): _order({"kind": "call", "who": who,
					"cmd": ["drag_person", who.id]}))
				if sim.outdoors.has_drag_cloth(player):
					add.call(title, "Drag and muffle (use wet rag)", func(): _order({"kind": "call", "who": who,
						"cmd": ["drag_person", who.id, true]}))
			elif not sim.drag_rules_enabled and sim.outdoors.can_rescue(player, who):
				add.call(title, "Carry to Medicine Hall", func(): _order({"kind": "call", "who": who,
					"cmd": ["rescue_patient", who.id]}))
			if sim.outdoors.can_treat(player, who):
				add.call(title, "Examine and treat", func(): _order({"kind": "call", "who": who, "cmd": ["treat_patient", who.id]}))
			var au = sim.get("authority")
			if au != null:
				var why: String = "slacking" if who.activity in ["nap", "slack"] else ""
				add.call(title, "Scold %s" % who.short_name(), func(): _order({"kind": "call", "who": who, "cmd": ["scold", who.id, why]}))
				add.call(title, "Order them to kneel", func(): _order({"kind": "call", "who": who, "cmd": ["punish", who.id, "kneel", why]}))
				add.call(title, "Order them to scrub the flagstones", func(): _order({"kind": "call", "who": who, "cmd": ["punish", who.id, "scrub", why]}))
				add.call(title, "Send them to bed without supper", func(): _order({"kind": "call", "who": who, "cmd": ["punish", who.id, "no_supper", why]}))
			add.call(title, "Challenge to a duel", func(): _order({"kind": "challenge", "who": who}))
			add.call(title, "Pickpocket", func(): _order({"kind": "call", "who": who, "cmd": ["pickpocket", who.id]}))
			_add_misdeeds(add, title, who)
			if who.activity == "train" or (favours != null and favours.wants_spar(who)):
				add.call(title, "Spar", func(): _order({"kind": "call", "who": who, "cmd": ["spar", who.id]}))
			if sim.lineage != null and sim.lineage._masters().has(who) and not sim.lineage.master_of.has(player.id):
				add.call(title, "Ask to become their personal disciple", func(): _order({"kind": "call", "who": who, "fn": func(): _toast(sim.lineage.player_ask(who, player), 8.0)}))
			if sim.cultivation.is_teacher(who) and not _lessons_from(who).is_empty():
				add.call(title, "Ask for a lesson", func(): _order({"kind": "call", "who": who, "cmd": ["lesson", who.id]}))
			for it in player.items:
				if it["missed"] and it["location"] != "chest":
					add.call(title, "Confront about your %s" % it["name"], func(): _order({"kind": "call", "who": who, "cmd": ["confront", who.id, player.items.find(it)]}))
			if who.carrying != null and who.carrying["owner"] == player.id:
				add.call(title, "Snatch back your %s" % who.carrying["name"], func(): _order({"kind": "call", "who": who, "cmd": ["snatch", who.id]}))
		add.call(title, "Inspect", func(): sim.select(who))
	# --- a great beast under the cursor
	var bst = sim.combat.beast if sim.combat != null else null
	if bst != null and is_instance_valid(bst) and not watch and sim.combat.beast_active() \
			and (bst.position.distance_to(world) < 40.0 or map.world_to_tile(bst.position) == t or bst.tile == t):
		var bt: String = "The %s" % bst.beast_name
		add.call(bt, "Attack it", func(): act("engage", ["fight"]))
		add.call(bt, "Try to tame it", func(): act("engage", ["tame"]))
		var held: int = sim.rituals.talismans_of(player) if sim.rituals != null else 0
		if held > 0:
			add.call(bt, "Seal it with a talisman (%d carried)" % held, func(): act("engage", ["seal"]))
		else:
			add.call(bt, "Seal it (you need a talisman from the box by the altar)", Callable(), true)
		if bst.intelligence == "speaking":
			add.call(bt, "Speak with it", func(): act("engage", ["bargain"]))
	# --- what stands on the tile
	var obj: String = map.objects.get(t, "")
	if map.is_indoor_floor(t):
		add.call("Ground", "Inspect floor", sim.inspect_tile.bind(t))
	if not watch:
		var guide: Dictionary = sim.kin.ghosts.guide_for(player)
		if not guide.is_empty() and guide.site.tile == t:
			add.call("Ground","Search where %s pointed" % guide.name,func():
				_order({"kind":"call","tile":t,"cmd":["guided_search",guide.id]}))
		if obj == "statue":
			var ft: String = sim.focus["short"]
			add.call(ft, "Kneel and pray before it", func(): _order({"kind": "pray_focus"}))
			add.call(ft, "Read about it", func(): sim.show_focus_info())
			add.call(ft, "Deface it (desecration)", func(): _order({"kind": "call", "tile": t, "near": true, "cmd": ["deface"]}))
		elif obj == "cushion":
			add.call("Prayer cushion", "Kneel and pray here", func(): _order({"kind": "pray", "tile": t}))
			add.call("Prayer cushion", "Meditate here", func(): _order({"kind": "call", "tile": t, "cmd": ["meditate", t.x, t.y]}))
		elif obj == "seat" or obj == "table":
			var seat_t: Vector2i = t
			if obj == "table":
				seat_t = Vector2i(-1, -1)
				for dv in [Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0)]:
					var n: Vector2i = t + dv
					if map.objects.get(n, "") == "seat" and not sim.seat_occ.has(n):
						seat_t = n
						break
			var ttl: String = "Table" if obj == "table" else "Bench"
			if obj == "table" and sim.kitchen.has_tray(player) and sim.kitchen.table_needs_service(t):
				add.call(ttl, "Serve this table", func():
					_order({"kind": "call", "tile": t, "near": true, "cmd": ["serve_meal_tray", t.x, t.y]}))
			if seat_t.x >= 0:
				var ev: Dictionary = sim.current_event()
				var dish: String = sim.kitchen.dish_for(ev) if not ev.is_empty() else ""
				if not ev.is_empty() and ev["kind"] == "meal" and not player.done_events.has(ev["id"]):
					var table_tile: Vector2i = sim.kitchen._table_tile(seat_t)
					var served_here: bool = dish != "" and not sim.kitchen.table_needs_service(table_tile)
					var sit_text := "Sit and eat " + dish if served_here else "Sit and wait for food"
					add.call(ttl, sit_text, func(): _order({"kind": "eat", "tile": seat_t}))
				elif obj == "seat":
					add.call(ttl, "Sit here", func(): _order({"kind": "sit", "tile": seat_t}))
		if obj == "stove" or t == sim.kitchen.SHELF_SPOT or t in sim.kitchen.SHELF:
			if sim.kitchen.snack_stock() and sim.kitchen.snack_slot(player).is_empty():
				add.call("Serving shelf","Pack a pickle snack",func(): _order({"kind":"call","tile":sim.kitchen.SHELF_SPOT,"cmd":["pack_snack"]}))
			if sim.kitchen.tray_available() and not sim.kitchen.has_tray(player):
				add.call("Serving shelf", "Take a meal tray", func():
					_order({"kind": "call", "tile": sim.kitchen.SHELF_SPOT, "cmd": ["take_meal_tray"]}))
			if sim.kitchen.ration_available(player):
				add.call("Serving shelf", "Eat a bowl of " + sim.kitchen.meal.dish if sim.kitchen.hot_bowls() else "Take an emergency ration", func():
					_order({"kind": "call", "tile": sim.kitchen.SHELF_SPOT, "cmd": ["take_ration"]}))
			elif sim.kitchen.pantry_available(player):
				add.call("Serving shelf", "Eat a portion from the pantry", func():
					_order({"kind":"call","tile":sim.kitchen.SHELF_SPOT,"cmd":["eat_pantry"]}))
		if obj == "stove":
			var next_meal: Dictionary = _next_meal()
			if next_meal.is_empty():
				add.call("Stove", "Cook the next meal (come back within the hour before a meal)", Callable(), true)
			else:
				var mname: String = next_meal["name"].to_lower()
				if player.activity == "cook" and player.tile == map.COOK_SPOT:
					add.call("Stove", "Inspect bowls before serving", func(): act("inspect_bowls", [next_meal["id"]]))
				add.call("Stove", "Cook %s: whatever you usually make" % mname, func(): _order({"kind": "call", "tile": map.COOK_SPOT, "cmd": ["cook"]}))
				for opt in sim.kitchen.menu_options(next_meal):
					var o: Dictionary = opt
					add.call("Stove", "Cook %s: %s" % [mname, o["label"]], func(): _order({"kind": "call", "tile": map.COOK_SPOT, "cmd": ["cook", o]}))
		if sim.lineage != null:
			var mn: Dictionary = sim.lineage.manual_at(t)
			if not mn.is_empty() and mn["holder"] < 0:
				add.call("Shelf of scrolls", "Browse the shelves", func(): _order({"kind": "call", "tile": mn["stand"], "face": t, "fn": func(): _do_browse(mn)}))
				add.call("Shelf of scrolls", "Steal the hidden scroll", func(): _order({"kind": "call", "tile": mn["stand"], "face": t, "fn": func(): _do_take_manual(mn, false)}))
				add.call("Shelf of scrolls", "Copy it in secret (an hour)", func(): _order({"kind": "call", "tile": mn["stand"], "face": t, "fn": func(): _do_take_manual(mn, true)}))
		if t == map.BOARD or t == map.BOARD_FRONT:
			add.call("Notice board", "Read the notice board", func(): _order({"kind": "board", "tile": map.BOARD_FRONT}))
			if sim.elders.is_elder(player):
				add.call("Notice board", "Make today's duty rota", func(): _order({"kind": "call",
					"tile": map.BOARD_FRONT, "fn": _open_rota_editor}))
				if sim.elders.can_hear_summons(player):
					add.call("Notice board", "Hear chore summons", func(): _order({"kind": "call",
						"tile": sim.elders._court_tile(0), "cmd": ["hear_chore_summons"]}))
		if sim.carried_poison_rules:
			var source: Dictionary = sim.kitchen.bane_source()
			if t == source["tile"] or t == source["spot"]:
				add.call("Rat bane jar", "Take one dose" if sim.kitchen.rat_bane > 0 else "The jar is empty",
					func(): _order({"kind": "call", "tile": source["spot"], "cmd": ["take_bane"]}), sim.kitchen.rat_bane <= 0)
		if player.is_dragging() and sim.outdoors.is_bed(t):
			add.call("Bed", "Place in bed", func(): _order({"kind": "call", "tile": t,
				"cmd": ["place_dragged_in_bed", t.x, t.y]}))
		if t in sim.outdoors.cots:
			add.call("Medicine Hall cot", "Lie down for care", func(): _order({"kind": "call", "tile": t,
				"cmd": ["rest_for_care", t.x, t.y]}), sim.outdoors.cot_occ.get(t, player.id) != player.id)
		var ward_room: String = map.room_at(t)
		if map.walkable(t) and sim.outdoors.can_ward_room(player, ward_room):
			add.call(map.room_name(ward_room), "Ward the room with mugwort", func(): _order({"kind": "call",
				"tile": t, "cmd": ["ward_room", ward_room]}))
		if t == sim.outdoors.cabinet or t == sim.outdoors.furnace:
			var job := "brew" if t == sim.outdoors.cabinet else "refine"
			var label: String = sim.outdoors.medicine_job_label(player, job)
			if not label.is_empty():
				var station: Vector2i = sim.outdoors.brew_spot if job == "brew" else sim.outdoors.furnace_spot
				add.call("Medicine Hall", label, func(): _order({"kind": "call", "tile": station, "cmd": ["medicine_job", job]}))
		if sim.temple_resilience_enabled:
			var brazier: Dictionary = sim.env.source_near(t, "brazier", 0)
			if not brazier.is_empty() and not brazier["lit"]:
				var stand: Vector2i = sim.env.stand_tile_for(t)
				if stand.x >= 0:
					add.call("Brazier", "Light with split firewood", func():
						_order({"kind": "call", "tile": stand, "cmd": ["light_brazier", t.x, t.y]}))
		if t in [sim.map.WELL,sim.map.WELL_SIDE] and sim.gear.holding(player,"robe"):
			var robe_uid: int = sim.gear.hand_of(player).uid
			add.call("Laundry", "Wash held robe", func(): _order({"kind":"call","tile":sim.map.WELL_SIDE,"cmd":["wash_robe",robe_uid]}))
		if t == player.bed_tile:
			add.call("Your bed", "Lie down and sleep", func(): _order({"kind": "sleep", "tile": t}))
		for owner in sim.cast:
			if owner.bed_tile != t:
				continue
			if sim.conversations.restitution.can_check(player,owner):
				add.call("Chest", "Check the promised return", func(): _order({"kind":"call","tile":t,"cmd":["check_return",owner.id]}))
			if owner == player:
				add.call("Your chest", "Open", order_own_chest)
			else:
				var ct: String = "%s's chest" % owner.short_name()
				add.call(ct, "Search it", func(): _order({"kind": "call", "tile": t, "cmd": ["search_chest", owner.id]}))
				add.call(ct, "Steal from it", func(): _order({"kind": "call", "tile": t, "cmd": ["steal", owner.id]}))
				if player.carrying != null and player.carrying["owner"] == owner.id:
					add.call(ct, "Slip the %s back" % player.carrying["name"], func(): _order({"kind": "call", "tile": t, "cmd": ["return", owner.id]}))
		if sim.rituals != null and t.distance_to(sim.rituals.STICKS_SPOT) <= 1.5:
			add.call("Cup of fortune sticks", "Draw a fortune stick", func(): _order({"kind": "call", "tile": sim.rituals.STICKS_SPOT, "cmd": ["stick"]}))
		var enc_t = sim.combat._get_encounter() if sim.combat != null else null
		if enc_t != null:
			for v in enc_t.vessels_for(player, t):
				var vt: Dictionary = v
				add.call(vt["name"].capitalize(), "Try to unseal the %s" % vt["beast"], func(): _order({"kind": "call", "tile": t, "near": true, "cmd": ["unseal", enc_t.vessels.find(vt)]}))
		if sim.rituals != null and t.distance_to(sim.rituals.TALISMAN_SPOT) <= 1.5:
			var rr = sim.rituals
			var tb: String = "Talisman box (%d inside)" % rr.talisman_box
			if rr.talisman_box > 0:
				add.call(tb, "Take a talisman", func(): _order({"kind": "call", "tile": rr.TALISMAN_SPOT, "cmd": ["take_talisman"]}))
			else:
				add.call(tb, "Take a talisman (the box is empty)", Callable(), true)
			add.call(tb, "Paint a new talisman (half an hour)", func(): _order({"kind": "call", "tile": rr.TALISMAN_SPOT, "cmd": ["paint_talisman"]}))
			var box = sim.gear.container_at(rr.TALISMAN_SPOT)
			if box != null:
				_put_menu(add, tb, box)
		if (not sim.elder_duties_enabled or sim.elders.is_elder(player)) and t.distance_to(sim.rituals.DRUM_SPOT) <= 1.5:
			add.call("Drum and bell", "Strike the drum and ring the bell", func(): _order({"kind": "call", "tile": sim.rituals.DRUM_SPOT, "cmd": ["drum"]}))
		# --- containers (broom cabinets, the tool chest...) and things lying on the ground
		var ctr = sim.gear.container_at(sim.owner_of_filler(t))
		if ctr != null and (sim.rituals == null or ctr["tile"] != sim.rituals.TALISMAN_SPOT):
			_container_menu(add, ctr)
		for it in sim.gear.ground_at(t):
			var gi_t: String = "%s (on the ground)" % str(it["name"]).capitalize()
			var uid: int = it["uid"]
			if it.get("heavy", false) and sim.get("music") != null:
				_big_instrument_menu(add, t, it)
				continue
			add.call(gi_t, "Pick it up", func(): _order({"kind": "call", "tile": t, "cmd": ["pick_up", t.x, t.y, uid]}))
		if obj == "log":
			for st in sim.crime.stashes:
				if st.id != "log" or st.get("prop_tile", Vector2i(-1, -1)) != t:
					continue
				var log_access: Vector2i = st.tile
				if player.carrying != null:
					add.call("Hollow log", "Hide the %s inside" % player.carrying["name"], func(): _order({"kind": "call", "tile": log_access, "face": t, "cmd": ["hide"]}))
				add.call("Hollow log", "Search it", func(): _order({"kind": "call", "tile": log_access, "face": t, "cmd": ["search_log"]}))
				break
		if obj == "well" or t == map.WELL_SIDE:
			add.call("Well", "Sit by the well", func(): _order({"kind": "act", "tile": map.WELL_SIDE, "want": ["well"]}))
			add.call("Well", "Do breathing exercises", func(): _order({"kind": "call", "tile": map.WELL_SIDE, "cmd": ["breathe"]}))
		if t == map.INCENSE_SPOT or obj == "burner":
			add.call("Incense burner", "Light incense", func(): _order({"kind": "act", "tile": map.INCENSE_SPOT, "want": ["incense"]}))
		# --- the temple fabric (Hall of Works)
		var st = sim.get("structures")
		if st != null:
			var broken: bool = st.parts.has(t) and st.hp_frac(t) < 1.0
			var rid: String = map.room_at(t)
			var roof_bad: bool = st.roofs.has(rid) and st.roof_frac(rid) < 1.0 and not st.parts.has(t)
			var rub: bool = st.debris.has(t)
			var ni: int = st.array.node_index_at(t)
			if broken or roof_bad or rub or ni >= 0:
				var ft2: String = st.parts[t]["name"].capitalize() if st.parts.has(t) else ("Guardian Array stone" if ni >= 0 else ("Rubble" if rub else "Roof of the %s" % map.room_name(rid)))
				add.call(ft2, "Lend a hand (repair or tend)", func(): _order({"kind": "call", "tile": t, "near": not map.walkable(t), "cmd": ["repair", t.x, t.y]}))
				if broken or roof_bad:
					add.call(ft2, "Post a work order", func(): act("work_order", [t.x, t.y]))
			if st.parts.has(t) and not bool(st.parts[t]["broken"]):
				var pn: String = st.parts[t]["name"].capitalize()
				add.call(pn, "Smash it", func(): _order({"kind": "call", "tile": t, "near": true, "cmd": ["smash", t.x, t.y]}))
				var ni2: int = st.array.node_index_at(t)
				if ni2 >= 0:
					add.call(pn, "Chip its inscription (sabotage)", func(): _order({"kind": "call", "tile": t, "near": not map.walkable(t), "cmd": ["sabotage", ni2]}))
		# --- the ground itself
		if map.is_indoor_floor(t) and sim.env != null and sim.env.fuel[map.idx(t)] > 0.0:
			add.call("Floor", "Set a fire here (arson)", func(): _order({"kind": "call", "tile": t, "cmd": ["arson", t.x, t.y]}))
		if t in map.training_spots:
			for stance: String in sim.elders.STANCES:
				var label: String = sim.elders.STANCES[stance]
				add.call("Training ground", "Practise " + label, func(): _order({"kind": "call", "tile": t, "cmd": ["stance", stance]}))
				if sim.elders.is_elder(player):
					add.call("Training ground", "Call " + label, func(): _order({"kind": "call", "tile": t, "cmd": ["call_drill", stance]}))
			add.call("Training ground", "Do breathing exercises", func(): _order({"kind": "call", "tile": t, "cmd": ["breathe"]}))
		var station: Dictionary = TrainingStations.station_at(map, t)
		if not station.is_empty():
			var skind: String = station["kind"]
			var sname: String = TrainingStations.KINDS[skind]["short"]
			var sspot: Vector2i = t if t in station["spots"] else TrainingStations.free_spot(sim, skind, player.tile, player)
			if sspot.x >= 0:
				var today: bool = sim.elders.today_kind() == skind and not sim.elders.today_drill.is_empty()
				add.call(sname, "Train here%s" % (" (today's drill)" if today else ""), func(): _order({"kind": "call", "tile": sspot, "cmd": ["station", skind]}))
				if sim.elders.is_elder(player):
					add.call(sname, "Call a drill here", func(): _order({"kind": "call", "tile": sspot, "cmd": ["call_drill", skind]}))
		if map.is_indoor_floor(t) and map.dust[map.idx(t)] > 0.12:
			if player.has_tool("broom"):
				add.call("Floor", "Dust here", func(): _order({"kind": "dust", "tile": t}))
				var room_here: String = map.room_at(t)
				add.call("Floor", "Dust the whole %s" % map.room_name(room_here), func(): act("chore", ["dust:" + room_here]))
			else:
				add.call("Floor", "Dust here (you need a broom from the woodshed cabinets)", func(): _toast("Fetch a broom from a cabinet in the woodshed first."), true)
		if sim.env.is_burning(t) and sim.gear.holding(player,"bucket"):
			var bucket = sim.gear.hand_of(player)
			var stand: Vector2i = sim.env.throw_spot(player.tile,t)
			if bucket.get("garden_water",0)>0 and stand.x>=0:
				var uid: int = bucket.uid
				add.call("Fire","Throw water",func(): _order({"kind":"call","tile":stand,"cmd":["pour_bucket",t.x,t.y,uid]}))
			elif bucket.get("garden_water",0)<=0:
				add.call("Fire","Fill your bucket at the well",_begin_garden_chore.bind("fill"))
		if t == map.WELL_SIDE or obj == "well":
			add.call("Well", "Haul water to the kitchen vat", func(): act("chore", ["water"]))
			if sim.gear.holding(player, "bucket"):
				add.call("Well", "Fill your bucket", _begin_garden_chore.bind("fill"))
		if sim.outdoors.is_garden_bed(t):
			for job in sim.outdoors.garden_jobs_at(t):
				var need: String = sim.outdoors.garden_tool_message(player, job)
				var action: String = sim.outdoors.GARDEN_LABELS[job]
				if need.is_empty():
					add.call("Garden bed", action, _begin_garden_chore.bind(job, t))
				else:
					var source: Dictionary = sim.outdoors.garden_tool_source(player, job)
					if source.is_empty():
						add.call("Garden bed", "%s — %s" % [action, need], Callable(), true)
					else:
						add.call("Garden bed", "Fetch %s and %s" % [source["name"], action.to_lower()], _begin_garden_chore.bind(job, t))
			add.call("Garden bed", "Tend the garden", _begin_garden_chore)
		if obj == "woodpile" or t.distance_to(sim.kitchen.CHOP_SPOT) <= 1.5:
			add.call("Woodpile", "Chop firewood", func(): act("chore", ["wood"]))
		if map.walkable(t) and map.room_at(t) == "courtyard":
			add.call("Ground", "Sweep the courtyard", func(): act("chore", ["sweep"]))
		if map.walkable(t):
			add.call("Ground", "Walk here", func(): _order({"kind": "walk", "tile": t}))
	if groups.is_empty():
		return
	if _menu == null:
		_menu = PopupMenu.new()
		_menu.id_pressed.connect(func(i: int): _menu_actions[i].call())
		sim.ui.add_child(_menu)
	for c in _menu.get_children():
		c.queue_free()
	_menu.clear()
	_menu_actions = []
	if groups.size() == 1:
		_fill_menu(_menu, groups[0]["items"])
	else:
		var n := 0
		var direct: Array = []
		for g in groups:
			if g["title"] == "Ground":   # Ground actions stay at the top level.
				direct = g["items"]
				continue
			var sub := PopupMenu.new()
			sub.name = "sub%d" % n
			n += 1
			sub.id_pressed.connect(func(i: int): _menu_actions[i].call())
			_menu.add_child(sub)
			_fill_menu(sub, g["items"])
			_menu.add_submenu_node_item(g["title"], sub)
		if not direct.is_empty():
			if _menu.item_count > 0:
				_menu.add_separator()
			_fill_menu(_menu, direct)
	var pos := Vector2i(screen)
	if not sim.get_viewport().is_embedding_subwindows():
		pos += sim.get_window().position
	_menu.popup(Rect2i(pos, Vector2i.ZERO))


func _fill_menu(m: PopupMenu, items: Array) -> void:
	for it in items:
		m.add_item(it[0], _menu_actions.size())
		if it.size() > 2 and it[2]:
			m.set_item_disabled(m.item_count - 1, true)
		_menu_actions.append(it[1])


func _do_unseal(v: Dictionary) -> void:
	var res: String = sim.combat._get_encounter().try_unseal(player, v)
	match res:
		"unavailable":
			_toast("That vessel is no longer within reach.")
		"no_talisman":
			_toast("Breaking a seal takes a talisman. There is a box of them by the altar.")
		"busy":
			_toast("Not while another beast is loose in the temple.")
		"failed":
			_toast("The seal holds. Your talisman burns to ash and something inside laughs at you.")


func _do_take_talisman() -> void:
	if sim.rituals.take_talisman(player):
		_toast("You take a yellow talisman and tuck it in your sleeve. (%d carried, %d left in the box)" % [sim.rituals.talismans_of(player), sim.rituals.talisman_box])
	else:
		_toast("The talisman box is empty. Someone will have to paint more.")


func _do_paint_talisman() -> void:
	player.face_tile = sim.rituals.TALISMAN_SPOT + Vector2i(-1, 0)
	player._start("paint_talisman", 30.0, "Painting a talisman in cinnabar", func(): sim.rituals.painted_talisman(player))


func _do_drum() -> void:
	var r = sim.rituals
	if not r.can_ring_morning_bell(player):
		_toast("The morning bell is unavailable.")
		return
	if sim.elder_duties_enabled and sim.minute_of_day() < r.BELL_TIME:
		player._start_until("drum", r.BELL_TIME, "Waiting to ring the morning bell", r._drum_done.bind(player))
	else:
		r._drum_done(player)


func _order(o: Dictionary) -> void:
	if watch or player.rescuer != null or _discipline_holds_player():
		return
	if not sim.conversations.active.is_empty():
		act("conversation_leave")
	if not o.get("chore", false) and _chore != "":
		_chore_stop("")   # anything you order yourself interrupts a running chore
	_resume_for_action()
	var cmd: Array = o.get("cmd", [])
	if not player.is_dragging() or (o["kind"] != "walk" and (cmd.is_empty() or cmd.front() != "place_dragged_in_bed")):
		_interrupt_rescue()
	_interrupt_inspection()
	_walk_path.clear()
	player._stuck_s = 0.0
	_pending = o
	if o["kind"] == "pray_focus":
		var best := Vector2i(-1, -1)
		var best_len := 1 << 30
		for c in sim.map.cushions:
			if sim.cushion_occ.has(c) and sim.cushion_occ[c] != player.id:
				continue
			var p: Array = sim.map.find_path(player.tile, c) if c != player.tile else []
			if (p.is_empty() and c != player.tile) or p.size() >= best_len:
				continue
			best_len = p.size()
			best = c
		if best == Vector2i(-1, -1):
			_toast("Every cushion before %s is taken." % sim.focus["short"])
			_pending = {}
			return
		_pending = {"kind": "pray", "tile": best}
	_plan_path()


func _interrupt_rescue() -> void:
	if player.rescue_patient != null:
		act("stop_rescue")


func _interrupt_inspection() -> void:
	if player.goal_key == "elders:round" and (player.activity != "" or not player.path.is_empty() or not player.plan.is_empty()):
		act("stop_inspection")


func _plan_path() -> void:
	var goal: Vector2i = player.tile
	if _pending.get("near", false) and _pending.has("tile"):
		var best := -1
		_pending.erase("goal")
		for dv in [Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0)]:
			var n: Vector2i = _pending["tile"] + dv
			if not sim.map.walkable(n):
				continue
			var l: int = 0 if n == player.tile else sim.map.find_path(player.tile, n).size()
			if (l > 0 or n == player.tile) and (best < 0 or l < best):
				best = l
				_pending["goal"] = n
		if best >= 0:
			goal = _pending["goal"]
	elif _pending.has("who"):
		goal = _pending["who"].tile
		_pending["seen"] = goal   # Track the target tile used for this route, including the first one.
	elif _pending.has("tile"):
		goal = _pending["tile"]
	if _pending.get("near", false) and not _pending.has("goal"):
		_toast("You can't get there.")
		_pending = {}
		return
	_walk_path = player.route_around_people(goal)
	if _walk_path.is_empty() and goal != player.tile and not _pending.has("who"):
		_toast("You can't get there.")
		_pending = {}
	elif _pending.has("who") and not _walk_path.is_empty():
		_walk_path.pop_back()   # stop next to them, not on them


## Where to head this frame while following a clicked destination: the offset in pixels to the
## next waypoint (the middle of the next tile on the path), or zero.
func _auto_direction() -> Vector2:
	if _pending.is_empty():
		return Vector2.ZERO
	if player._stuck_s >= 0.75:
		player._stuck_s = 0.0
		_plan_path()
		if _pending.is_empty():
			return Vector2.ZERO
	if _pending.has("who"):
		var o = _pending["who"]
		if absi(o.tile.x - player.tile.x) + absi(o.tile.y - player.tile.y) <= 1:
			_walk_path.clear()
		elif _walk_path.is_empty() or _pending.get("seen") != o.tile:
			_plan_path()
	# A tile on the way counts as reached once we are on it (corners get cut); the last one once we
	# are at its middle.
	while not _walk_path.is_empty() and _walk_path[0] == player.tile \
			and (_walk_path.size() > 1 or player.pos.distance_to(sim.map.tile_center(_walk_path[0])) < 1.5):
		_walk_path.pop_front()
	if _pending.has("who") and _walk_path.is_empty():
		var w = _pending["who"]
		if absi(w.tile.x - player.tile.x) + absi(w.tile.y - player.tile.y) > 1:
			_plan_path()   # stale path ran out but they have moved on
			return Vector2.ZERO
	if not _walk_path.is_empty():
		var d: Vector2i = _walk_path[0] - player.tile
		if absi(d.x) + absi(d.y) <= 1:
			return sim.map.tile_center(_walk_path[0]) - player.pos
		_plan_path()   # knocked off course
		return Vector2.ZERO
	var o := _pending
	_pending = {}
	var was_moving: bool = player.moving
	player.moving = false   # arrived: standing, not walking
	if was_moving:
		_journal_player_pose(false)  # before journaling the action itself
	_arrive(o)
	return Vector2.ZERO


func _arrive(o: Dictionary) -> void:
	if o.has("tile"):
		var distance: int = sim.crime.dist(player.tile,o.tile)
		if distance > (1 if o.get("near",false) else 0):
			_toast("You have not reached that spot.")
			return
	if o.has("who") and sim.crime.dist(player.tile, o.who.tile) > 1:
		return
	if o.kind != "walk":
		var before: Vector2i = player.interaction_heading
		if o.has("who"):
			player.turn_toward(o.who.tile)
		elif o.get("near", false):
			player.turn_toward(o.tile)
		elif o.has("face"):
			player.turn_toward(o.face)
		else:
			var cmd: Array = o.get("cmd", [])
			var action: String = cmd[0] if not cmd.is_empty() else o.kind
			if action == "act" and not o.get("want", []).is_empty():
				action = o.want[0]
			if action in ["board", "well", "wash_robe", "eat_pantry", "take_ration", "take_meal_tray", "pack_snack"]:
				player.turn_toward(player._auto_face(action))
		if player.interaction_heading != before:
			_journal_player_pose(false)
	match o["kind"]:
		"walk":
			return
		"talk", "challenge":
			var who = o["who"]
			if o["kind"] == "challenge":
				post_challenge(who)
			elif sim.conversations_enabled:
				act("talk_to", [who.id])
			else:
				act("interact", [player.facing.x, player.facing.y])
		"call":
			if o.has("cmd"):
				act(o["cmd"][0], o["cmd"].slice(1))
			elif o.has("fn"):
				o["fn"].call()   # pure UI (opens a menu): nothing to journal
		_:
			if o.kind == "dust" and player.can_dust_here():
				act("dust_here")
				return
			var wanted: Array = o.get("want", {"eat":["eat"], "pray":["pray"], "sit":["sit","eat"], "dust":["dust"], "sleep":["sleep"], "board":["board"]}.get(o.kind, []))
			var action: Dictionary = player.available_action(wanted)
			if action.get("kind","") in wanted:
				_interact(wanted)
			elif "pray" in wanted and sim.cushion_occ.get(player.tile,player.id) != player.id:
				_toast("Someone else is kneeling on this cushion.")
			elif "eat" in wanted and sim.seat_occ.get(player.tile,player.id) != player.id:
				_toast("Someone else has taken this seat.")
			elif o.kind == "eat" and action.get("kind","") == "sit":
				_toast("There is no meal for you here right now.")
			else:
				_toast("You can't do that here right now.")


# ---------------------------------------------------------------- context actions

## Secret manuals (lineage.gd).
func _do_browse(mn: Dictionary) -> void:
	sim.lineage.known_by[player.id] = true
	_toast("Behind the sutras, wrapped in oilcloth: the %s. %s." % [mn["name"], sim.cultivation.by_id[mn["tech"]]["desc"].capitalize()], 8.0)


func _do_take_manual(mn: Dictionary, copy: bool) -> void:
	if copy:
		player._start("copy_manual", 60.0, "Copying a scroll very fast", func(): _toast(sim.lineage.copy_manual(player, mn), 8.0))
		_toast("You unroll the scroll on the desk and start copying. If anyone asks, you are reading.")
	else:
		player._start("steal_manual", 4.0, "Feeling along the shelves", func(): _toast(sim.lineage.take_manual(player, mn), 8.0))


func _do_study_manual(mn: Dictionary) -> void:
	player._start("study_manual", 45.0, "Reading %s in secret" % mn["name"], func(): _toast(sim.lineage.study_manual(player, mn), 9.0))


func _do_stick() -> void:
	var r = sim.rituals
	if r.sticks.has(player.id):
		var old: Dictionary = r.sticks[player.id]
		_toast("You already drew stick %d today: \"%s\"" % [old["num"], old["poem"]])
		return
	r._draw_stick(player)
	var res: Dictionary = r.sticks.get(player.id, {})
	if not res.is_empty():
		_toast("Stick %d, %s: \"%s\"" % [res["num"], r.RATINGS[res["rating"]]["name"], res["poem"]], 10.0)


# ---------------------------------------------------------------- hands, scabbard, sleeves, containers

## Open a container: take any kind of thing inside, or put in anything you carry.
func _container_menu(add: Callable, c: Dictionary) -> void:
	var title: String = "%s (%d of %d)" % [c["name"], c["items"].size(), c["capacity"]]
	var t: Vector2i = c["tile"]
	var near: bool = not sim.map.walkable(t)
	var seen := {}
	for it in c["items"]:
		if seen.has(it["kind"]):
			continue
		seen[it["kind"]] = true
		var k: String = it["kind"]
		add.call(title, "Take %s (%d inside)" % [sim.gear.a_name(it), sim.gear.count_in(c, k)],
			func(): _order({"kind": "call", "tile": t, "near": near, "cmd": ["gear", "take", t.x, t.y, k]}))
	if c["items"].is_empty():
		add.call(title, "It's empty", Callable(), true)
	_put_menu(add, title, c)


## "Put your broom in", one line for each thing you carry.
func _put_menu(add: Callable, title: String, c: Dictionary) -> void:
	var t: Vector2i = c["tile"]
	var near: bool = not sim.map.walkable(t)
	var g = sim.gear
	var full: bool = g.room_in(c) <= 0
	var put := func(which: String, label: String) -> void:
		add.call(title, label + (" (full)" if full else ""),
			func(): _order({"kind": "call", "tile": t, "near": near, "cmd": ["gear", "put", t.x, t.y, which]}), full)
	var h = g.hand_of(player)
	if g.offhand_of(player) != null:
		put.call("offhand", "Put your %s in (other hand)" % g.offhand_of(player).name)
	if h != null:
		put.call("hand", "Put your %s in" % h["name"])
	for it in g.sleeve_of(player):
		put.call("sleeve:%d" % it["uid"], "Put the %s from your sleeve in" % it["name"])
	var sc = g.scabbard_of(player)
	if sc != null:
		put.call("scabbard", "Put your scabbard in" + (" (sword and all)" if sc["sword"] != null else ""))


## Right-click yourself: drop, draw, sheathe, tuck away.
## Gear moves, journaled so a saved Season replays them.
func _gear_cmd(a: Array) -> void:
	var g = sim.gear
	match str(a[0]):
		"swap":
			_toast(g.swap_hands(player).text)
		"take":
			_toast(g.take(player, Vector2i(int(a[1]), int(a[2])), str(a[3]))["text"])
		"put":
			_toast(g.put(player, Vector2i(int(a[1]), int(a[2])), str(a[3]))["text"])
		"drop":
			_toast(g.drop(player, str(a[1]))["text"])
		"to_sleeve":
			_toast(g.to_sleeve(player)["text"])
		"from_sleeve":
			_toast(g.from_sleeve(player, int(a[1]))["text"])
		"sheathe":
			_toast(g.sheathe(player)["text"])
		"draw":
			_do_draw()


func _self_gear_menu(add: Callable, title: String) -> void:
	var snack: Dictionary = sim.kitchen.snack_slot(player)
	if not snack.is_empty():
		var uid: int = snack.item.uid
		add.call(title,"Eat packed snack",func(): act("eat_snack",[uid]))
	var g = sim.gear
	if g.offhand_of(player) != null:
		add.call(title, "Ready the %s" % g.offhand_of(player).name, func(): act("gear", ["swap"]))
		add.call(title, "Drop the %s (other hand)" % g.offhand_of(player).name, func(): act("gear", ["drop", "offhand"]))
	var h = g.hand_of(player)
	var sc = g.scabbard_of(player)
	if h != null:
		add.call(title, "Drop the %s" % h["name"], func(): act("gear", ["drop", "hand"]))
		if g.is_small(h) and g.sleeve_space(player):
			add.call(title, "Tuck the %s into your sleeve" % h["name"], func(): act("gear", ["to_sleeve"]))
		if g.holds_sword(player) and sc != null and sc["sword"] == null:
			add.call(title, "Sheathe your sword", func(): act("gear", ["sheathe"]))
	if sc != null:
		if sc["sword"] != null and not g.holds_sword(player):
			add.call(title, "Draw your sword" + ((" (drops the %s)" % h["name"]) if h != null else ""), func(): act("gear", ["draw"]))
		add.call(title, "Drop your scabbard" + (" (sword and all)" if sc["sword"] != null else ""), func(): act("gear", ["drop", "scabbard"]))
	for it in g.sleeve_of(player):
		var uid: int = it["uid"]
		if h == null:
			add.call(title, "Take the %s out of your sleeve" % it["name"], func(): act("gear", ["from_sleeve", uid]))
		add.call(title, "Drop the %s from your sleeve" % it["name"], func(): act("gear", ["drop", "sleeve:%d" % uid]))
	_music_menu(add, title)


## Instruments (scripts/music/music_system.gd): play a MIDI file or a tune by ear on what you hold,
## join music nearby, let go of something you were dragging.
func _music_menu(add: Callable, title: String) -> void:
	var mu = sim.get("music")
	if mu == null:
		return
	var h = sim.gear.hand_of(player)
	if mu.is_playing(player):
		add.call(title, "Stop playing", func(): act("music", ["stop"]))
	if mu.is_instrument(h):
		add.call(title, "Play a MIDI song on the %s..." % h["name"], func(): mu.pick_midi([]))
		add.call(title, "Play a tune by ear on the %s" % h["name"], func(): act("music", ["tune", ""]))
		for e in mu.joinable(player):
			var eid: int = e["id"]
			add.call(title, "Join %s's music on the %s" % [e["leader"].short_name(), h["name"]], func(): act("music", ["join", eid]))
	var dr = mu.dragging(player)
	if dr != null:
		add.call(title, "Let go of the %s" % dr["name"], func(): act("music", ["let_go"]))


## A big instrument (zither, bells, hall drum, gong): too heavy to pick up, so drag it or play it here.
func _big_instrument_menu(add: Callable, t: Vector2i, it: Dictionary) -> void:
	var mu = sim.music
	var title: String = "%s (%s)" % [str(it["name"]).capitalize(), mu.Instruments.info(it["inst"])["han"]]
	var uid: int = it["uid"]
	if mu.dragging(player) == it:
		add.call(title, "Let go of it", func(): act("music", ["let_go"]))
	else:
		add.call(title, "Drag it", func(): _order({"kind": "call", "tile": t, "near": true, "cmd": ["music", "drag", t.x, t.y, uid]}))
	add.call(title, "Play a MIDI song on it...", func(): _order({"kind": "call", "tile": t, "near": true, "fn": func(): mu.pick_midi([t.x, t.y, uid])}))
	add.call(title, "Play a tune by ear on it", func(): _order({"kind": "call", "tile": t, "near": true, "cmd": ["music", "tune", "", t.x, t.y, uid]}))
	for e in mu.ensembles:
		if Vector2(e["leader"].tile - t).length() <= mu.JOIN_RANGE and not e["members"].has(player.id):
			var eid: int = e["id"]
			add.call(title, "Join %s's music on it" % e["leader"].short_name(), func(): _order({"kind": "call", "tile": t, "near": true, "cmd": ["music", "join", eid, t.x, t.y, uid]}))


## Drawing takes a moment.
func _do_draw() -> void:
	if player.is_busy():
		player._abort()
	player._start("draw_sword", sim.gear.DRAW_MINUTES, "Drawing your sword", func(): _toast(sim.gear.draw_sword(player)["text"]))


func _do_pickpocket(who) -> void:
	if who == null or who == player or who.dead or who.gone or not _can_move_items() or sim.crime.dist(who.tile,player.tile) > 2 or not sim.map.in_view(who.tile,player.tile):
		return
	var may_take: bool = who.carrying != null and who.carrying.owner != player.id and player.carrying == null and sim.item_world.contains(who.carrying.item_id,sim.item_world.pouch_of(who.id)) and sim.item_world.fits(sim.item_world.get_item(who.carrying.item_id),sim.item_world.pouch_of(player.id))
	if who.coins <= 0 and not may_take:
		_toast("There’s nothing you can lift.")
		return
	var chance: float = 0.4 + 0.25 * (1.0 - who.tv("curiosity")) + (0.3 if who.asleep else 0.0) - 0.15 * player.tv("honesty")
	if sim.roll(player, clampf(chance, 0.1, 0.9)):
		var take: int = mini(sim.rng.randi_range(1, 3), maxi(0, who.coins))
		who.coins = maxi(0, who.coins - take)
		player.coins += take
		var line := "You lift %d coin%s from %s." % [take, "" if take == 1 else "s", who.short_name()] if take>0 else ""
		if may_take and sim.item_world.move_from(who.carrying.item_id,sim.item_world.pouch_of(who.id),sim.item_world.pouch_of(player.id),player.id,"pickpocket"):
			player.carrying = who.carrying
			player.carrying["location"] = "carried by " + player.short_name()
			who.carrying = null
			line += (" And the %s, too." if take>0 else "You lift the %s.") % player.carrying.name
		_toast(line)
		if sim.get("word") != null:
			sim.word.saw_deed(player, "theft", "picking %s's pocket" % who.short_name(), who, {}, 5, [who])
	else:
		who.add_grudge(player, 0.25, "caught my sleeve")
		player.face -= 0.1
		who.say("Hey! Hands to yourself, %s!" % player.given_name)
		sim.log_event("%s catches %s trying to pick their pocket." % [sim.link(who), sim.link(player)], true)
		if sim.get("word") != null:
			sim.word.witness(who, player, "theft", "trying to pick their pocket", who)
		_toast("%s caught you! That will not be forgotten." % who.short_name())


func _do_spar(who) -> void:
	if favours != null and favours.wants_spar(who) and who.fight == null and not who.is_down() and player.fight == null \
			and who.activity in ["", "train", "look", "sit", "wander", "read"]:
		who._abort()
		sim.combat.start_fight("spar", player, who, {})
		return
	if not sim.combat.start_spar(player, who):
		_toast("%s isn't up for sparring right now." % who.short_name())


## Meditation (cultivation.gd _meditate): the only way to feel qi for the first time and,
## after that, to fill each layer toward a breakthrough.
func _do_meditate(t: Vector2i) -> void:
	if player.tile != t or player.is_busy():
		return
	var occ: int = sim.cushion_occ.get(t, -1)
	if occ >= 0 and occ != player.id:
		_toast("Someone is already sitting on that cushion.")
		return
	player._abort()
	sim.cushion_occ[t] = player.id
	player.cushion = t
	var cult = sim.cultivation
	player.plan = [{"act": "meditate", "mins": 40.0, "text": "Meditating (%s)" % cult.realm_name(player),
		"done": Callable(cult, "_finish_sit").bind(player)}]
	player._next_step()
	player.say(cult._pick("meditate"))
	_cultivation_hint()


## Breathing exercises: Breathing skill, and the same first chance to feel qi, anywhere quiet.
func _do_breathe() -> void:
	if player.is_busy():
		return
	player._abort()
	player.plan = [{"act": "breathe", "mins": 30.0, "text": "Doing breathing exercises"}]
	player._next_step()
	player.say(sim.cultivation._pick("breathe"))
	_cultivation_hint()


func _cultivation_hint() -> void:
	var cult = sim.cultivation
	var tip := ""
	if player.realm == 0:
		if float(player.skills.get("breathing", 0.0)) < 0.28:
			tip = "Your breath is not steady enough to feel qi yet. Keep practising."
		else:
			tip = "Breathe slowly. Qi may stir any moment now."
	else:
		tip = "%s. Qi %d%% toward the next layer." % [cult.realm_name(player), int(player.qi * 100.0)]
	if cult.teacher_near(player) != null:
		tip += " An Elder nearby makes it go faster."
	_toast(tip)


# ---------------------------------------------------------------- decisions put to the player

## A system asks the player to choose instead of deciding for their character.
## Returns false in watch mode (or for anyone but the player): the caller then decides as it would
## for anyone else. options: [[label, Callable]]. default: index taken if time runs out (until, in
## sim.total_minutes), or -1 for "nothing happens".
func offer_decision(who, key: String, title: String, text: String, options: Array, until: float, default := -1) -> bool:
	if watch or who == null or who != player or options.is_empty():
		return false
	if text == "":
		text = title
	decisions[key] = {"title": title, "text": text, "options": options, "until": until, "default": default}
	sim.log_event("[color=#e0c070][b]Your choice:[/b][/color] %s [i](Right-click yourself to decide.)[/i]" % text, true)
	if not replaying:
		_show_decision(key)
	return true


func _go_to_favour(f: Dictionary) -> void:
	var who = sim.by_id.get(f["who"])
	match f["kind"]:
		"incense":
			_order({"kind": "act", "tile": sim.map.INCENSE_SPOT, "want": ["incense"]})
		"talisman":
			_order({"kind": "call", "tile": sim.rituals.TALISMAN_SPOT, "cmd": ["paint_talisman"]})
		"dust":
			var t: Vector2i = sim.map.dustiest_tile(f["room"], player.id)
			if t.x >= 0:
				_order({"kind": "dust", "tile": t})
		"supper":
			var best := Vector2i(-1, -1)
			if who != null:
				for t in sim.map.objects:
					if sim.map.objects[t] == "seat" and not sim.seat_occ.has(t) \
							and (best.x < 0 or t.distance_to(who.tile) < best.distance_to(who.tile)):
						best = t
			if best.x >= 0:
				_order({"kind": "eat", "tile": best})
		"spar":
			if who != null:
				_order({"kind": "call", "who": who, "cmd": ["spar", who.id]})
		"practice":
			var spots: Array = sim.map.training_spots.filter(func(t): return not sim.cast.any(func(o): return o.tile == t))
			if who != null:
				spots.sort_custom(func(a, b): return a.distance_to(who.tile) < b.distance_to(who.tile))
			if not spots.is_empty():
				_order({"kind": "act", "tile": spots[0], "want": ["train"]})
		_:
			if who != null:
				_order({"kind": "walk", "tile": who.tile})


func favour_line() -> String:
	var line: String = favours.line() if favours != null else ""
	if sim != null and sim.conversations != null and player != null:
		var pending: String = sim.conversations.obligations.summary(player)
		if pending != "":
			return line + (" · " if line != "" else "") + pending
	return line


func has_decision(key: String) -> bool:
	return decisions.has(key)


func _decide(key: String, i: int) -> void:
	var d: Dictionary = decisions.get(key, {})
	if d.is_empty() or i < 0 or i >= d["options"].size():
		return
	decisions.erase(key)
	var fn: Callable = d["options"][i][1]
	if fn.is_valid():
		fn.call()


func _expire_decisions() -> void:
	for key in decisions.keys():
		var d: Dictionary = decisions[key]
		if sim.total_minutes >= float(d["until"]):
			decisions.erase(key)
			var i: int = int(d["default"])
			if i >= 0 and i < d["options"].size() and Callable(d["options"][i][1]).is_valid():
				Callable(d["options"][i][1]).call()


func _show_decision(key: String) -> void:
	if sim.ui == null or _decision_dialog != null or not decisions.has(key):
		return
	var d: Dictionary = decisions[key]
	_decision_dialog = AcceptDialog.new()
	_decision_dialog.title = d["title"]
	_decision_dialog.dialog_text = d["text"]
	_decision_dialog.dialog_autowrap = true
	_decision_dialog.min_size = Vector2i(460, 0)
	_decision_dialog.ok_button_text = "Decide later"
	for i in d["options"].size():
		_decision_dialog.add_button(str(d["options"][i][0]), true, str(i))
	var speed: int = sim.speed_index
	sim.set_speed(0)
	_decision_dialog.custom_action.connect(func(action: StringName):
		act("decide", [key, int(str(action))])
		_decision_dialog.hide())
	_decision_dialog.visibility_changed.connect(func():
		if _decision_dialog != null and not _decision_dialog.visible:
			sim.set_speed(speed)
			_decision_dialog.queue_free()
			_decision_dialog = null)
	sim.ui.add_child(_decision_dialog)
	_decision_dialog.popup_centered()


## Today's lectures, exams, ordinations and duels the player can still go to (self menu).
func _my_events() -> Array:
	var out: Array = []
	if sim.social_threads_enabled:
		var plan: Dictionary = sim.conversations.threads.next_meeting(player)
		if not plan.is_empty():
			var other = sim.by_id[plan["ids"][1] if plan["ids"][0] == player.id else plan["ids"][0]]
			var verb := "Go practise with" if plan.topic == "practice" else "Go meet"
			out.append(["%s %s at the %s" % [verb, other.short_name(), sim.conversations.threads.place_name(plan.place)], {"kind": "social_meeting"}])
	var escorts = sim.elders.escorts
	if escorts != null and escorts.assigned(player):
		out.append([escorts.assignment_text(), {"kind": "escort_muster"}])
	var m: float = sim.minute_of_day()
	for ev in sim.events_today:
		if ev.get("resolved", false) or (ev["kind"] == "duel" and ev.get("started", false)) or player.done_events.has(ev["id"]):
			continue
		var when: String = sim.fmt_time(float(ev["start"]))
		match ev["kind"]:
			"lecture":
				if m < float(ev["end"]) - 4.0:
					out.append(["Go to the lecture: %s (%s)" % [ev["topic"]["title"], when], ev])
				if sim.elders.is_elder(player) and not ev.has("composed") and m < float(ev["end"]) - 12.0:
					out.append(["Compose a lecture (%s)" % when, {"kind": "compose_lecture", "event": ev}])
			"elder_meeting":
				if sim.elders.is_elder(player) and m < float(ev["end"]) - 4.0:
					out.append(["Go to the Elders' meeting (%s)" % when, ev])
			"hearing":
				if m < float(ev["end"]):
					out.append(["Go to the hearing (%s)" % when, ev])
			"exam":
				if m < float(ev["end"]) - 4.0:
					var mine: bool = ev["candidates"].has(player.id) or ev["examiner"] == player.id
					out.append([("Go to your rank examination (%s)" if mine else "Go watch the rank examination (%s)") % when, ev])
			"ordination":
				if m < float(ev["end"]) - 4.0:
					var cand = sim.by_id[ev["candidate"]]
					out.append([("Go to your ordination (%s)" % when) if cand == player else ("Go witness %s's ordination (%s)" % [cand.short_name(), when]), ev])
			"duel":
				if (ev["a"] == player.id or ev["b"] == player.id) and m < float(ev["start"]) + 30.0:
					var foe = sim.by_id[ev["b"] if ev["a"] == player.id else ev["a"]]
					out.append(["Go to your duel with %s (%s)" % [foe.short_name(), when], ev])
	return out


func _go_to_event(ev: Dictionary) -> void:
	if ev["kind"] == "social_meeting":
		var threads = sim.conversations.threads
		var plan: Dictionary = threads.next_meeting(player)
		if plan.is_empty():
			return
		var target: Vector2i = threads.destination(plan, player)
		if plan.topic == "practice":
			_order({"kind":"act", "tile":target, "want":["train"]})
		else:
			_order({"kind":"walk", "tile":target})
		return
	if ev["kind"] == "escort_muster":
		_order({"kind": "walk", "tile": sim.map.GATE_INSIDE})
		return
	if ev["kind"] == "compose_lecture":
		_order({"kind": "call", "tile": sim.map.PRIOR_SPOT, "fn": _open_lecture_composer.bind(ev["event"])})
		return
	if ev["kind"] == "elder_meeting":
		var steps: Array = sim.elders.meeting_plan(player)
		if not steps.is_empty():
			_order({"kind": "call", "tile": steps[0]["walk"], "cmd": ["elder_meeting"]})
		return
	if ev["kind"] == "hearing":
		var steps: Array = sim.law.make_plan(player, "law_hearing:%d" % int(ev["case"]))
		if not steps.is_empty():
			_order({"kind": "call", "tile": steps[0]["walk"], "cmd": ["attend_hearing", ev["id"]]})
		return
	if ev["kind"] == "duel":
		var mark: Vector2i = sim.map.DUEL_SPOT_A if ev["a"] == player.id else sim.map.DUEL_SPOT_B
		_order({"kind": "walk", "tile": mark})
		_toast("Stand on your mark in the Training Yard by %s." % sim.fmt_time(float(ev["start"])))
		return
	# Ask the event where we would go, the way an NPC plans it, but hold no cushion while walking.
	var had: Vector2i = player.cushion
	var steps: Array = sim.progression.plan_event(player, ev)
	if player.cushion != had:
		sim.release_cushion(player)
	if steps.size() < 2 or not steps[0].has("walk"):
		_toast("You can't go to that.")
		return
	var spot: Vector2i = steps[0]["walk"]
	var act: Dictionary = steps[1]
	_order({"kind": "call", "tile": spot, "cmd": ["attend", str(ev["id"])]})


## Journal replay of arriving at an event: plan it again the way _go_to_event did, then take part.
func _attend_by_id(id: String) -> void:
	var ev: Dictionary = {}
	for e in sim.events_today:
		if str(e.get("id", "")) == id:
			ev = e
	if ev.is_empty():
		return
	var had: Vector2i = player.cushion
	var steps: Array = sim.progression.plan_event(player, ev)
	if player.cushion != had:
		sim.release_cushion(player)
	if steps.size() < 2 or not steps[0].has("walk"):
		return
	_begin_attend(ev, steps[1], steps[0]["walk"])


## Arrived: take part exactly like an NPC attendee (progression.gd _present checks goal_key).
func _begin_attend(ev: Dictionary, act: Dictionary, spot: Vector2i) -> void:
	if ev.get("resolved", false) or sim.minute_of_day() >= float(ev["end"]) - 4.0:
		_toast("Too late: it is over.")
		return
	if player.tile != spot or player.fight != null or player.down:
		return
	player._abort()
	if spot in sim.map.cushions:
		var occ: int = sim.cushion_occ.get(spot, -1)
		if occ >= 0 and occ != player.id:
			_toast("Someone took that cushion. Sit on a free one.")
			return
		sim.cushion_occ[spot] = player.id
		player.cushion = spot
	player.attending[ev["id"]] = true
	player.goal_key = "attend:" + ev["id"]
	player.plan = [act.duplicate()]
	player._next_step()
	if sim.minute_of_day() < float(ev["start"]):
		_toast("You are early. Wait here until %s." % sim.fmt_time(float(ev["start"])))


var _elder_dialog: AcceptDialog


func _elder_form(title: String, submit: String) -> VBoxContainer:
	_elder_dialog = AcceptDialog.new()
	_elder_dialog.title = title
	_elder_dialog.ok_button_text = submit
	_elder_dialog.add_cancel_button("Cancel")
	var form := VBoxContainer.new()
	form.custom_minimum_size.x = 470.0
	_elder_dialog.add_child(form)
	sim.ui.add_child(_elder_dialog)
	var speed: int = sim.speed_index
	sim.speed_index = 0
	_elder_dialog.visibility_changed.connect(func():
		if not _elder_dialog.visible:
			sim.speed_index = speed
			_elder_dialog.queue_free()
			_elder_dialog = null)
	return form


func _choice(form: VBoxContainer, title: String, values: Array) -> OptionButton:
	var label := Label.new()
	label.text = title
	form.add_child(label)
	var choice := OptionButton.new()
	for value in values:
		choice.add_item(str(value))
	form.add_child(choice)
	return choice


func _open_escort_agenda() -> void:
	if _elder_dialog != null:
		return
	var escorts = sim.elders.escorts
	if escorts == null or not escorts.can_discuss(player):
		return
	var id: int = escorts.agenda_id()
	var reviewing: bool = not escorts.report.is_empty()
	var form := _elder_form("Escort report" if reviewing else "Escort request", "Record decision")
	var detail := Label.new()
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail.text = str(escorts.report["text"]) if reviewing else escorts.request_text()
	form.add_child(detail)
	if reviewing:
		var response := _choice(form, "How should the Elders respond?", escorts.REVIEWS)
		_elder_dialog.confirmed.connect(func(): act("escort_review", [id, response.selected]))
	else:
		var people: Array = escorts.candidates()
		var route_options: Array = ["Decline the request"]
		var route_ids := [-1]
		if people.size() >= 2 and sim.cast.size() >= 5:
			for id_option in escorts.allowed_approaches():
				route_ids.append(id_option)
				route_options.append(escorts.APPROACHES[id_option])
		var approach := _choice(form, "Instructions", route_options)
		var names: Array = people.map(func(d): return escorts.candidate_label(d))
		var party_form := VBoxContainer.new()
		form.add_child(party_form)
		var lead := _choice(party_form, "Lead disciple", names)
		var partner := _choice(party_form, "Second disciple", names)
		if people.size() >= 2:
			partner.select(1)
		var submit := _elder_dialog.get_ok_button()
		var refresh := func(_index: int):
			var sending := approach.selected > 0
			party_form.visible = sending
			submit.disabled = sending and lead.selected == partner.selected
		approach.item_selected.connect(refresh)
		lead.item_selected.connect(refresh)
		partner.item_selected.connect(refresh)
		refresh.call(0)
		_elder_dialog.confirmed.connect(func():
			var lead_id := -1
			var partner_id := -1
			if approach.selected > 0:
				lead_id = people[lead.selected].id
				partner_id = people[partner.selected].id
			act("escort_decision", [id, lead_id, partner_id, route_ids[approach.selected]]))
	_elder_dialog.popup_centered()


func _open_rota_editor() -> void:
	if _elder_dialog != null:
		return
	if not sim.progression.can_post_rota(player):
		_toast("You can post the rota at the notice board before chores start.")
		return
	var members: Array = sim.progression.rota_members()
	if members.is_empty():
		_toast("There are no outer disciples to assign.")
		return
	var form := _elder_form("Daily duty rota", "Post rota")
	var options: Dictionary = sim.progression.rota_options()
	var keys: Array = options.keys()
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size.y = minf(380.0, members.size() * 40.0)
	form.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(grid)
	var choices: Array[OptionButton] = []
	for d in members:
		var name_label := Label.new()
		name_label.text = d.short_name()
		grid.add_child(name_label)
		var choice := OptionButton.new()
		choice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for key in keys:
			choice.add_item(options[key])
		var current := keys.find(sim.progression.duty_key(d))
		choice.select(current if current >= 0 else keys.find("sweep"))
		grid.add_child(choice)
		choices.append(choice)
	_elder_dialog.confirmed.connect(func():
		var assignments: Array = []
		for i in members.size():
			assignments.append([members[i].id, keys[choices[i].selected]])
		act("post_rota_assignments", [assignments]))
	_elder_dialog.popup_centered()


func _open_lecture_composer(ev: Dictionary) -> void:
	if _elder_dialog != null:
		return
	var progress = sim.progression
	if not progress.can_compose_lecture(player, ev):
		_toast("Compose the lecture in the Buddha Hall once lecture time begins.")
		return
	var form := _elder_form("Compose a lecture", "Deliver lecture")
	var effects: Array = progress.lecture_effects(player)
	var effect := _choice(form, "What should listeners gain?", effects.map(func(id):
		return progress.lecture_effect(player, id)["label"]))
	effect.select(-1)

	var draft_form := VBoxContainer.new()
	form.add_child(draft_form)
	var description := Label.new()
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	draft_form.add_child(description)
	var prompts: Array = progress.lecture_images()
	var image := _choice(draft_form, "Opening image", prompts.map(func(i): return progress.LECTURE_IMAGES[i][0]))
	image.select(-1)
	var point := _choice(draft_form, "Main idea", [])
	var closing := _choice(draft_form, "Closing words", [])
	var preview := Label.new()
	preview.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	draft_form.add_child(preview)
	preview.hide()
	draft_form.hide()

	var deliver := _elder_dialog.get_ok_button()
	var refresh := func(_index: int):
		deliver.disabled = true
		preview.hide()
		if effect.selected < 0 or image.selected < 0 or point.selected < 0 or closing.selected < 0:
			return
		var draft: Dictionary = progress.draft_lecture(player, effects[effect.selected],
			prompts[image.selected], point.selected, closing.selected)
		if draft.is_empty():
			return
		preview.text = "%s\n\n%s" % [draft["topic"]["title"], "\n\n".join(PackedStringArray(draft["lines"]))]
		preview.show()
		deliver.disabled = false
	effect.item_selected.connect(func(index: int):
		var data: Dictionary = progress.lecture_effect(player, effects[index])
		description.text = data["description"]
		point.clear()
		closing.clear()
		for fragment in data["points"]:
			point.add_item(fragment[0])
		for fragment in data["closings"]:
			closing.add_item(fragment[0])
		point.select(-1)
		closing.select(-1)
		draft_form.show()
		refresh.call(index))
	for choice in [image, point, closing]:
		choice.item_selected.connect(refresh)
	deliver.disabled = true
	_elder_dialog.confirmed.connect(func():
		if not deliver.disabled:
			act("compose_lecture_effect", [ev["id"], effects[effect.selected], prompts[image.selected],
				point.selected, closing.selected]))
	_elder_dialog.popup_centered()


func _lessons_from(t) -> Array:
	return t.techniques.filter(func(id): return not player.techniques.has(id) and sim.cultivation.meets(player, sim.cultivation.by_id[id], 0.0))


## An hour in the yard over a technique of your own (scripts/kungfu/learning.gd).
func _make_technique(pieces: Dictionary, title: String) -> void:
	var wrong := Learning.problem(sim, player, pieces)
	if wrong != "" or player.is_down() or player.fight != null:
		_toast(wrong if wrong != "" else "Not now.")
		return
	player._abort()
	player.goal_key = "kungfu:make"
	player._start("train", Learning.MAKE_MINS, "Working out a technique of your own", func(): Learning.invent(sim, player, pieces, title))


func _do_lesson(t) -> void:
	var ls := _lessons_from(t)
	if ls.is_empty():
		_toast("%s has nothing to teach you yet." % t.short_name())
		return
	var id: String = ls[0]
	player.say("Teacher, would you show me?")
	var learned: bool = sim.cultivation.study(player, id, 0.4, t)
	player.add_affection(t, 0.05, "gave me a lesson")
	_toast("%s shows you the %s%s" % [t.short_name(), sim.cultivation.by_id[id]["name"], " and you have it!" if learned else ". You are getting there."])


func _reclaim(who,it: Dictionary) -> bool:
	if it.owner != player.id or who.carrying != it or player.carrying != null:
		_toast("You need a free keepsake pouch to take it back.")
		return false
	if not sim.crime.keepsake_at(it, sim.item_world.pouch_of(who.id)) or not sim.item_world.move(it.item_id, sim.item_world.pouch_of(player.id), player.id, "recover"):
		return false
	who.carrying = null
	who.scheme = {}
	player.carrying = it
	it.location = "carried by " + player.short_name()
	it.stash = ""
	it.missed = false
	var rec: Dictionary = sim.crime.record_for(it)
	if not rec.is_empty():
		rec.resolved = true
		sim.crime.stats.returned += 1
	player.suspects.erase(it.id)
	return true


func _do_confront(who, it: Dictionary) -> void:
	player.say("%s, where is my %s?" % [who.given_name, it["name"]])
	if who.carrying == it:
		if not _reclaim(who,it):
			return
		who.face -= 0.1
		who.add_grudge(player, 0.2, "caught me with the %s" % it["name"])
		player.mood = minf(1.0, player.mood + 0.2)
		sim.log_event("%s confronts %s and gets the %s back." % [sim.link(player), sim.link(who), it["name"]], true)
	else:
		player.face -= 0.1
		who.add_grudge(player, 0.2, "accused me of theft")
		sim.log_event("%s accuses %s of taking the %s. %s is offended." % [sim.link(player), sim.link(who), it["name"], who.short_name()], true)


func _do_snatch(who) -> void:
	var it = who.carrying
	if it == null:
		return
	if who.asleep or sim.rng.randf() < 0.5:
		if not _reclaim(who,it):
			return
		player.mood = minf(1.0, player.mood + 0.2)
		sim.log_event("%s snatches the %s back from %s." % [sim.link(player), it["name"], sim.link(who)], true)
	else:
		who.add_grudge(player, 0.15, "grabbed at me")
		sim.log_event("%s grabs for the %s but %s twists away." % [sim.link(player), it["name"], sim.link(who)], true)


func order_own_chest() -> void:
	if not watch and not player.gone:
		_order({"kind": "call", "tile": player.bed_tile, "cmd": ["open_own_chest"]})


func chest_contents(owner) -> Array:
	if owner == null:
		return []
	var container: String = sim.item_world.chest_of(owner.id)
	return sim.items.filter(func(item): return sim.crime.keepsake_at(item, container))


func _can_move_items() -> bool:
	return not (watch or player.gone or player.is_down() or player.pinned() or player.fight != null or player.is_stepping())


func _put_in_own_chest(item_id: int) -> void:
	if not _can_move_items() or player.tile != player.bed_tile:
		return
	var item = player.carrying
	if item == null or int(item["id"]) != item_id:
		return
	if sim.wardrobe.used(player) >= sim.wardrobe.CAPACITY:
		_toast("Your chest is full.")
		return
	if not sim.crime.keepsake_at(item, sim.item_world.pouch_of(player.id)) or not sim.item_world.move(item.item_id, sim.item_world.chest_of(player.id), player.id, "store"):
		_toast("The item cannot be stored.")
		return
	if item["owner"] == player.id:
		if item.get("trophy",false):
			item.stored_once=true
		item["location"] = "chest"
		item["stash"] = ""
		item["missed"] = false
	else:
		item["location"] = "stored in %s's chest" % player.short_name()
		item["stash"] = "chest:%d" % player.id
	player.carrying = null
	player.scheme = {}


func _take_from_chest(owner, item_id: int) -> void:
	if owner == null or not _can_move_items() or player.tile != owner.bed_tile or player.carrying != null:
		return
	var item = sim.crime._item_by_id(item_id)
	if item == null or not chest_contents(owner).has(item):
		return
	if owner == player:
		if not sim.crime.collect_keepsake(player, item, sim.item_world.chest_of(owner.id)):
			return
		item["stash"] = ""
		item["location"] = "carried by " + player.short_name()
	elif item["owner"] == owner.id:
		player._start("look", 2.0, "Fumbling with %s's chest" % owner.short_name(), _steal_selected.bind(owner, item_id))


func _steal_selected(owner, item_id: int) -> void:
	if player.tile != owner.bed_tile or player.carrying != null:
		return
	player.scheme = {"type": "steal", "target": owner.id, "stage": "start"}
	sim.crime.do_theft(player, owner, item_id)
	if sim.ui.inventory.visible:
		sim.ui.inventory.refresh()


func _do_own_chest() -> void:
	var missing := false
	for it in player.items:
		if it["location"] != "chest":
			missing = true
	if missing:
		sim.check_chest(player)
		_toast("Something is missing from your chest!")
	else:
		var names: Array = player.items.map(func(i): return "%s (%s)" % [i["name"], i["mark"]])
		_toast("Your chest: %s. All there." % ", ".join(PackedStringArray(names)))


func _do_search_chest(owner) -> void:
	if owner == null or player.tile != owner.bed_tile or not _can_move_items():
		return
	player._start("look", 3.0, "Searching %s's chest" % owner.short_name(), _search_done.bind(owner))


func _search_done(owner) -> void:
	if owner == null or player.tile != owner.bed_tile or not _can_move_items():
		return
	var names: Array = []
	for it in chest_contents(owner):
		names.append("%s (%s)" % [it["name"], it["mark"]])
	if names.is_empty():
		_toast("%s's chest is empty." % owner.short_name())
	else:
		_toast("In %s's chest: %s." % [owner.short_name(), ", ".join(PackedStringArray(names))])
	for d in sim.cast:
		if d != player and not d.dead and not d.gone and not d.asleep and not d.is_down() and sim.crime.dist(d.tile, player.tile) <= 5 and sim.map.in_view(d.tile, player.tile) and sim.rng.randf() < 0.4:
			d.add_grudge(player, 0.1, "was rummaging in %s's chest" % owner.short_name())
			d.bark("suspect")
			break
	if not replaying and player.tile == owner.bed_tile:
		sim.ui.inventory.open_chest(owner)


func _do_steal(owner) -> void:
	if owner == null or player.tile != owner.bed_tile or not _can_move_items():
		return
	if player.carrying != null:
		_toast("Your hands are full already.")
		return
	if not owner.items.any(func(i): return i["location"] == "chest"):
		_toast("Nothing left in %s's chest." % owner.short_name())
		return
	player._start("look", 2.0, "Fumbling with %s's chest" % owner.short_name(), _steal_done.bind(owner))


func _steal_done(owner) -> void:
	if player.tile != owner.bed_tile or player.carrying != null:
		return
	player.scheme = {"type": "steal", "target": owner.id, "stage": "start"}
	sim.do_theft(player, owner)
	if player.carrying != null:
		_toast("You pocket the %s. Hide it, or put it back." % player.carrying["name"])


func _do_return(owner) -> void:
	var it = player.carrying
	if it == null or owner == null or owner.id != it.owner or player.tile != owner.bed_tile or not _can_move_items():
		return
	if sim.wardrobe.used(owner) >= sim.wardrobe.CAPACITY:
		_toast("The chest is full.")
		return
	sim.conversations.restitution.at_chest(player,owner,it.id)
	if player.carrying != null:
		return
	player.scheme = {}
	player.mood = minf(1.0, player.mood + 0.1)
	_toast("You slip the %s back. Anyone who saw you may still report it." % it["name"])


func _do_hide() -> void:
	if player.carrying == null or not _can_move_items():
		return
	for st in sim.crime.stashes:
		if st.id == "log" and player.tile == st.tile:
			if not player.scheme.has("target"):
				player.scheme = {"type": "steal", "target": player.carrying.owner, "stage": "carrying"}
			player.scheme.stash = st
			sim.hide_loot(player)
			if player.carrying == null:
				_toast("The loot is in the hollow log.")
			return


func _do_search_log() -> void:
	if not _can_move_items():
		return
	for st in sim.crime.stashes:
		if st.id != "log" or player.tile != st.tile:
			continue
		for it in sim.items:
			if not sim.crime.keepsake_at(it, "stash:log"):
				continue
			if sim.crime.collect_keepsake(player, it, "stash:log"):
				_toast("You take the %s (%s) from the log." % [it.name, it.mark])
			else:
				_toast("You found a keepsake but cannot carry it.")
			return
		_toast("Only beetles in the hollow log.")
		return


# ---------------------------------------------------------------- misdeeds (word.gd: anyone who sees can run to an Elder)

func _add_misdeeds(add: Callable, title: String, who) -> void:
	var word = sim.get("word")
	if word == null:
		return
	var o := func(cmd: Array) -> Dictionary: return {"kind": "call", "who": who, "cmd": cmd}
	if word.is_authority(who):
		add.call(title, "Report someone...", func(): _order({"kind": "call", "who": who, "fn": func(): open_report_menu(who)}))
	if who.is_down():
		if who.get("dead") != true:
			add.call(title, "Finish them (murder)", func(): _order(o.call(["kill", who.id])))
		return
	add.call(title, "Strike them (assault)", func(): _order(o.call(["strike", who.id, false])))
	if player.blade != null:
		add.call(title, "Cut them down with your blade", func(): _order(o.call(["strike", who.id, true])))
	if not word.reports_about(who, player).is_empty() or word.exposed.get(player.id, {}).has(who.id):
		if sim.conversations.encounters.has_event(who):
			add.call(title, "Talk about the theft", func(): _order({"kind":"talk","who":who}))
		else:
			add.call(title, "Talk them into keeping quiet", func(): _order({"kind":"talk","who":who}))
		add.call(title, "Hold them back", func(): _order(o.call(["silence", who.id, "hold"])))
	if sim.kitchen != null:
		var k = sim.kitchen
		if sim.carried_poison_rules:
			if k.carries_bane(player):
				add.call(title, "Poison their bowl (use carried dose)", func(): _order({"kind": "call",
					"tile": k.SHELF_SPOT, "cmd": ["poison", who.id]}))
			else:
				add.call(title, "Poison their bowl (requires a dose from the %s)" % k.bane_source()["name"], Callable(), true)
		elif k.rat_bane > 0:
			add.call(title, "Poison their bowl (rat bane)", func(): _order({"kind": "call", "tile": sim.map.COOK_SPOT, "cmd": ["poison", who.id]}))


## Tattling (word.gd player_tattle): the game pauses, you pick a person, then one thing you saw them do.
var _report_menu: PopupMenu
var _report_speed := -1
var _report_rows: Array = []


func open_report_menu(elder) -> void:
	if _report_speed < 0:
		_report_speed = sim.speed_index
	sim.set_speed(0)
	var people: Array = sim.cast.filter(func(d): return d != player and d != elder and not d.get("gone") and d.get("dead") != true)
	people.sort_custom(func(a, b): return sim.word.player_seen_of(a).size() > sim.word.player_seen_of(b).size())
	_report_rows = []
	var m := _fresh_report_menu()
	m.add_item("Report whom to %s?" % elder.short_name())
	m.set_item_disabled(0, true)
	m.add_separator()
	for d in people:
		var n: int = sim.word.player_seen_of(d).size()
		m.add_item("%s%s" % [d.short_name(), "   (%d seen)" % n if n > 0 else ""], _report_rows.size())
		_report_rows.append(func(): _open_seen_menu(elder, d))
	_popup_report(m)


func _open_seen_menu(elder, who) -> void:
	var seen: Array = sim.word.player_seen_of(who)
	_report_rows = []
	var m := _fresh_report_menu()
	m.add_item("What did you see %s do?" % who.short_name())
	m.set_item_disabled(0, true)
	m.add_separator()
	if seen.is_empty():
		m.add_item("(You haven't seen them do anything lately.)")
		m.set_item_disabled(m.item_count - 1, true)
	for r in seen:
		var ago: int = int((sim.total_minutes - float(r["t"])) / 60.0)
		m.add_item("%s  (%s)" % [r["line"], "just now" if ago < 1 else "%dh ago" % ago], _report_rows.size())
		_report_rows.append(func(): act("tattle", [elder.id, who.id, sim.word.player_saw.find(r)]))
	m.add_item("Back", _report_rows.size())
	_report_rows.append(func(): open_report_menu(elder))
	_popup_report(m)


func _tattle(elder, who, r: Dictionary) -> void:
	_end_report()
	var res: String = sim.word.player_tattle(player, elder, who, r)
	_toast({"taken": "%s nods. They will see to %s when they can." % [elder.short_name(), who.short_name()],
		"not_an_offence": "%s doesn't think that is worth punishing." % elder.short_name(),
		"already": "That has already been dealt with.", "refused": "That went nowhere."}.get(res, ""), 5.0)


func _fresh_report_menu() -> PopupMenu:
	if _report_menu != null and is_instance_valid(_report_menu):
		_report_menu.queue_free()
	_report_menu = PopupMenu.new()
	_report_menu.max_size = Vector2i(900, 600)
	_report_menu.id_pressed.connect(func(i: int): _report_rows[i].call_deferred())
	_report_menu.popup_hide.connect(func(): _check_report_closed.call_deferred())
	sim.ui.add_child(_report_menu)
	return _report_menu


func _popup_report(m: PopupMenu) -> void:
	var vp: Vector2 = sim.get_viewport().get_visible_rect().size
	m.popup(Rect2i(Vector2i(int(vp.x * 0.3), int(vp.y * 0.2)), Vector2i.ZERO))


func _check_report_closed() -> void:
	await sim.get_tree().process_frame
	if _report_menu == null or not is_instance_valid(_report_menu) or not _report_menu.visible:
		if _report_menu == null or not is_instance_valid(_report_menu) or not _report_menu.visible:
			_end_report()


func _end_report() -> void:
	if _report_speed >= 0 and (_report_menu == null or not is_instance_valid(_report_menu) or not _report_menu.visible):
		if sim.speed_index == 0:
			sim.set_speed(_report_speed)
		_report_speed = -1


func _do_strike(who, blade: bool) -> void:
	if who.is_down():
		return
	var word = sim.word
	player.say("Take this!" if not blade else "(the blade flashes)")
	who.take_hit("cut" if blade else "bruise", (0.55 if blade else 0.3) * (0.6 + player.combat_skill()))
	who.add_grudge(player, 0.5, "attacked me")
	var silenced: bool = not word.reports_about(who, player).is_empty()
	if who.is_down():
		who.on_downed(player)
		word.forget_witness(who)
		sim.log_event("[b]%s strikes %s down.[/b]" % [sim.link(player), sim.link(who)], true)
		_toast("%s is down.%s" % [who.short_name(), " Whatever they saw, they will not say it today." if silenced else ""])
	else:
		sim.log_event("%s hits %s!" % [sim.link(player), sim.link(who)], true)
		who.say("Ow! Help! %s attacks me!" % player.given_name)
		word.witness(who, player, "armed_assault" if blade else "assault", "attacking them", who)
	word.saw_deed(player, "armed_assault" if blade else "assault", "attacking %s" % who.short_name(), who, {}, -1, [who])


func _do_kill(who) -> void:
	if who.get("dead") == true:
		return
	sim.word.kill(player, who, "murder")
	_toast("%s is dead. Pray nobody saw." % who.short_name(), 6.0)


func _do_silence(who, method: String) -> void:
	var r: String = sim.word.silence(player, who, method)
	var msg := {"bribed": "%s pockets the coins. Their memory is suddenly short.", "refused": "%s refuses your coins, and now they have more to tell.",
		"scared": "%s goes pale and swears they saw nothing.", "stood_firm": "%s will not be scared. Now they run faster.",
		"held": "You hold %s back. They struggle, but for now they are going nowhere.", "knocked_out": "%s drops.", "killed": "%s is dead."}
	_toast((msg[r] % who.short_name()) if msg.has(r) else "That did nothing.")
	if r == "held":
		player._start("held", 25.0, "Holding %s back" % who.short_name(), Callable())


func _do_take_bane() -> void:
	var k = sim.kitchen
	if watch or not sim.carried_poison_rules or player.tile != k.bane_source()["spot"] or player.is_down() or player.fight != null:
		return
	if k.rat_bane <= 0 or not k._can_carry_bane(player):
		_toast("You need a dose in the jar and room to carry it.")
		return
	player._abort()
	player._start("fetch_bane", 3.0, "Taking a dose from the rat bane jar", func():
		if k.take_bane(player):
			_toast("You take one dose of rat bane.")
		else:
			_toast("You couldn't take a dose."))


func _poison_spot() -> Vector2i:
	return sim.kitchen.SHELF_SPOT if sim.carried_poison_rules else sim.map.COOK_SPOT


func _do_poison(who) -> void:
	if who == null or who == player or who.gone or who.dead or player.tile != _poison_spot():
		return
	if sim.carried_poison_rules and (watch or player.is_down() or player.fight != null):
		return
	if sim.carried_poison_rules and not sim.kitchen.carries_bane(player):
		_toast("You need to carry a dose of rat bane first.")
		return
	if sim.current_event().get("kind", "") == "meal":
		_toast("The bowls are being served.")
		return
	if sim.kitchen.tainted.has(who.id):
		_toast("That bowl has already been disturbed.")
		return
	if sim.carried_poison_rules:
		player._abort()
	player._start("taint", 2.0, "Tampering with a bowl", _finish_poison.bind(who))


func _finish_poison(who) -> void:
	var k = sim.kitchen
	if who.gone or who.dead or player.tile != _poison_spot() or k.tainted.has(who.id):
		return
	if sim.current_event().get("kind", "") == "meal":
		return
	if sim.carried_poison_rules:
		if not sim.gear.consume_carried(player, "rat_bane"):
			_toast("You no longer have a dose of rat bane.")
			return
	else:
		if k.rat_bane <= 0:
			_toast("The rat bane jar is empty.")
			return
		k.rat_bane -= 1
	var plot: int = k._create_poison_plot(player, who.id)
	k._mark_bowl(player, who, plot)
	_toast("You tampered with %s's bowl." % who.short_name())


func _do_sabotage_node(i: int) -> void:
	sim.season.sabotage_node(i, 0.45, player)
	sim.word.saw_deed(player, "array_sabotage", "chipping the inscription off a Guardian Array stone")
	_toast("You chip at the inscription. The Array hums, uneasy.")


func _do_deface() -> void:
	sim.season.add_favour(-0.1, "the altar defaced")
	sim.log_event("%s smears ash across %s." % [sim.link(player), sim.focus["short"]], false)
	sim.word.saw_deed(player, "desecration", "defacing %s" % sim.focus["short"])
	_toast("You smear ash over %s. Heaven noticed. Did anyone else?" % sim.focus["short"])


func _do_arson(t: Vector2i) -> void:
	if not sim.start_fire(t, player, "a fire set by hand"):
		_toast("Nothing here will catch.")
		return
	_toast("The flames take. Walk away slowly.")


# ---------------------------------------------------------------- feed hooks

## Every feed entry passes through here as it is logged.
func on_event(entry: Dictionary) -> void:
	var ids: Array = []
	for m in _url_re.search_all(entry["text"]):
		var i := int(m.get_string(1))
		if not ids.has(i):
			ids.append(i)
	entry["ids"] = ids
	entry["where"] = Vector2i(-1, -1)
	if not ids.is_empty() and sim.by_id.has(ids[0]):
		entry["where"] = sim.by_id[ids[0]].tile
	elif sim.combat != null and sim.combat.beast != null and is_instance_valid(sim.combat.beast) and entry["text"].contains(sim.combat.beast.beast_name):
		entry["where"] = sim.combat.beast.tile
	if watch:
		entry["known"] = entry["public"]
	else:
		knowledge.judge(entry)
		_note_seen(entry, ids)
	if sim.witness_conversations_enabled and sim.get("word") != null and entry["public"] and not ids.is_empty() and sim.by_id.has(ids[0]):
		sim.word.note_public_deed(sim.by_id[ids[0]], entry["text"])
	if entry_visible(entry):
		if sim.ui != null and sim.ui.alerts != null:
			sim.ui.alerts.on_entry(entry)
		if not replaying:
			director.on_entry(entry)
		if skipping and escort_route.is_empty() and float(entry.get("interest", 0.0)) >= 0.8:
			skipping = false
			_toast("Stopped skipping: something is happening.")


## What the player's own eyes caught goes in the tattle list (word.gd): the first person named in
## the line is who did it. A secret the player watched happen is no secret to them.
func _note_seen(entry: Dictionary, ids: Array) -> void:
	if sim.get("word") == null or player == null or ids.is_empty() or ids[0] == player.id or not sim.by_id.has(ids[0]):
		return
	var who = sim.by_id[ids[0]]
	if who.get("fight") != null:
		return   # blow-by-blow of a duel or a spar is not a misdeed
	if not knowledge.can_see_person(who) or absi(who.tile.x - player.tile.x) + absi(who.tile.y - player.tile.y) > 10 or player.asleep:
		return
	var re := RegEx.new()
	re.compile("\\[[^\\]]*\\]")
	var line: String = re.sub(entry["text"], "", true).strip_edges()
	var stamp := RegEx.new()
	stamp.compile("^(\\([a-z]+\\)\\s*)?Day \\d+ [\\d:]+ [ap]\\.m\\.\\s*")
	line = stamp.sub(line, "").strip_edges()
	# Thoughts, plans and feelings are not something anyone can see.
	for w in [" plans ", " decides ", " thinking ", "grudge", "ambition", " feels ", " wonders ", " hopes ", " wants "]:
		if line.contains(w):
			return
	if not entry["public"]:
		if sim.word.classify(line.trim_prefix(who.short_name())) == "":
			return   # a quiet moment, not worth remembering
		entry["known"] = true   # a misdeed done in front of you is no secret to you
	if line.length() > 140:
		line = line.substr(0, 137) + "..."
	var rest: String = line.trim_prefix(who.short_name()).strip_edges()
	sim.word.note_player_saw(who, rest, "", -1, line)


func entry_visible(entry: Dictionary) -> bool:
	if entry.has("talk"):
		return Settings.talk_results == 2 or (Settings.talk_results == 1 and player != null and player.id in entry.talk)
	if watch:
		return entry["public"] or sim.all_seeing
	return bool(entry.get("known", entry["public"]))


# ---------------------------------------------------------------- reminders and journal (§25b)

## Every event the player can read about: today's schedule plus duels set for later days.
func upcoming_events() -> Array:
	var out: Array = []
	if sim.social_threads_enabled:
		out.append_array(sim.conversations.restitution.deadlines(player))
		for plan in sim.conversations.threads.upcoming(player):
			out.append(sim.conversations.threads.journal_entry(plan, player))
		out.append_array(sim.conversations.errands.entries(player))
	var m: float = sim.minute_of_day()
	for ev in sim.events_today:
		if float(ev["end"]) > m:
			out.append({"key": "%d:%s" % [sim.day(), ev["id"]], "name": ev["name"], "day": sim.day(),
				"start": float(ev["start"]), "where": sim.map.room_name(ev["room"]) if ev["room"] != "" else ""})
	if sim.combat != null:
		for ev in sim.combat.pending_duels:
			out.append({"key": "%d:%s" % [ev["day"], ev["id"]], "name": ev["name"], "day": int(ev["day"]),
				"start": float(ev["start"]), "where": "Training Yard"})
	return out


func note_read(events: Array) -> void:
	for e in events:
		journal[e["key"]] = e


func has_reminder(key: String) -> bool:
	for r in reminders:
		if r["key"] == key:
			return true
	return false


func toggle_reminder(e: Dictionary) -> void:
	for r in reminders:
		if r["key"] == e["key"]:
			reminders.erase(r)
			return
	var r := e.duplicate()
	r["fired"] = false
	reminders.append(r)
	journal[e["key"]] = e


func _check_reminders() -> void:
	var now: float = sim.total_minutes
	for r in reminders:
		if r["fired"]:
			continue
		var at: float = float(int(r["day"]) - 1) * 1440.0 + float(r["start"])
		if now >= at - 60.0:
			r["fired"] = true
			var left := int(maxf(0.0, at - now))
			_toast("[b]Reminder:[/b] %s %s." % [r["name"], "in %d minutes" % left if left > 0 else "is starting now"])
			_chime.play()


# ---------------------------------------------------------------- posting notices (§25b)

func can_post_here() -> bool:
	if watch:
		return true
	return absi(player.tile.x - sim.map.BOARD_FRONT.x) + absi(player.tile.y - sim.map.BOARD_FRONT.y) <= 2


func _pin(title: String, text: String, kind: String) -> void:
	sim.notices.append({"kind": kind, "title": title, "by": player.full_title(), "text": text})
	sim.notices_version += 1
	player.notices_read = sim.notices_version


func post_free(title: String, text: String) -> void:
	act("post_free", [title, text])


func _post_free(title: String, text: String) -> void:
	_pin(title.to_upper() if title != "" else "NOTICE", text, "player")
	sim.log_event("%s pins a notice on the board: \"%s\"" % [sim.link(player), title if title != "" else text.left(40)], true)


func post_lost(item: Dictionary, reward: int) -> void:
	act("post_lost", [player.items.find(item), reward])


func _post_lost(item: Dictionary, reward: int) -> void:
	var text := "LOST: %s, marked with %s. Is very precious to %s. If you find, please return. Reward: %d coin and big thank." % [item["name"], item["mark"], player.full_title(), reward]
	_pin("LOST", text, "lost")
	sim.log_event("%s pins a LOST notice for their %s on the board." % [sim.link(player), item["name"]], true)


func post_challenge(target) -> void:
	if target == null or target == player:
		return
	act("challenge", [target.id])


func _post_challenge(target) -> void:
	sim.combat.issue_challenge(player, target)


## Tea at a time today. NPCs who read the board (or hear about it) decide whether to come,
## using the same signals as any gathering (§25d): liking for the host, sociability, grudges.
func post_tea(start_minute: float, place_index: int) -> bool:
	if start_minute <= sim.minute_of_day() + 20.0:
		return false
	return act("post_tea", [start_minute, place_index])


func _post_tea(start_minute: float, place_index: int) -> bool:
	if start_minute <= sim.minute_of_day() + 20.0:
		return false
	var place: Dictionary = TEA_PLACES[clampi(place_index, 0, TEA_PLACES.size() - 1)]
	_tea_count += 1
	var ev := {"id": "tea%d" % _tea_count, "name": "Tea with %s" % player.short_name(), "kind": "gathering",
		"start": start_minute, "end": start_minute + 45.0, "room": place["room"], "spot": place["spot"],
		"host": player.id}
	sim.events_today.append(ev)
	var text := "INVITE. %s is make tea at %s, %s. Everybody welcome. Bring cup. Do not bring trouble." % [player.full_title(), place["name"], sim.fmt_time(start_minute)]
	_pin("TEA", text, "invite")
	gatherings.append({"ev": ev, "day": sim.day(), "version": sim.notices_version, "decided": false, "done": false})
	player.attending[ev["id"]] = true
	sim.log_event("%s pins an invitation: tea at %s, %s." % [sim.link(player), place["name"], sim.fmt_time(start_minute)], true)
	return true


func _run_gatherings() -> void:
	var m: float = sim.minute_of_day()
	for g in gatherings:
		var ev: Dictionary = g["ev"]
		if int(g["day"]) != sim.day():
			continue
		if not g["decided"] and m >= float(ev["start"]) - 60.0:
			g["decided"] = true
			for d in sim.cast:
				if d == player or d.role == "prior" and sim.rng.randf() < 0.7:
					continue
				var heard: bool = d.notices_read >= int(g["version"]) or sim.rng.randf() < 0.2
				if not heard:
					continue
				var r: Dictionary = d.rel_to(player.id)
				var chance: float = 0.1 + 0.35 * d.tv("sociability") + 0.15 * d.tv("curiosity") + 0.8 * float(r["affection"]) - 1.2 * float(r["grudge"])
				if d.role == "cook" and m < 1095.0:
					chance *= 0.3
				d.attending[ev["id"]] = sim.rng.randf() < chance
		if not g["done"] and m >= float(ev["end"]):
			g["done"] = true
			_finish_tea(ev)


func _finish_tea(ev: Dictionary) -> void:
	var spot: Vector2i = ev["spot"]
	var came: Array = []
	for d in sim.cast:
		if d == player:
			continue
		if absi(d.tile.x - spot.x) + absi(d.tile.y - spot.y) <= 3 or d.done_events.has(ev["id"]):
			came.append(d)
	var host_there: bool = absi(player.tile.x - spot.x) + absi(player.tile.y - spot.y) <= 3
	if came.is_empty():
		sim.log_event("Nobody comes to %s. The tea goes cold." % ev["name"].to_lower(), true)
		player.mood = maxf(-1.0, player.mood - 0.15)
		return
	var names: Array = []
	for d in came:
		names.append(sim.link(d))
		if host_there:
			d.add_affection(player, 0.12, "we shared tea")
			player.add_affection(d, 0.12, "we shared tea")
			d.add_memory("Drank tea with %s by %s." % [player.short_name(), sim.map.room_name(ev["room"])], 0.4)
			sim.share_gossip(d, player)
			sim.share_gossip(player, d)
		else:
			d.add_grudge(player, 0.05, "invited me to tea and never came")
	for a in came:
		for b in came:
			if a != b:
				a.add_affection(b, 0.04, "we shared tea")
	if host_there:
		player.mood = minf(1.0, player.mood + 0.1 * came.size())
		sim.log_event("%s: %s came. Tea, gossip, one cup broken." % [ev["name"], ", ".join(PackedStringArray(names))], true)
	else:
		sim.log_event("%s came to %s, but the host never showed up." % [", ".join(PackedStringArray(names)), ev["name"].to_lower()], true)


# ---------------------------------------------------------------- small helpers

func _toast(text: String, secs := 5.0) -> void:
	if sim.ui != null and not replaying:
		sim.ui.toast(text, secs)


## A small two-note temple chime for reminders, built in code (no audio files yet).
func _make_chime() -> AudioStreamWAV:
	var rate := 22050
	var secs := 1.1
	var n := int(rate * secs)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var t := float(i) / rate
		var f := 880.0 if t < 0.35 else 659.25
		var t0 := t if t < 0.35 else t - 0.35
		var env := exp(-t0 * 5.0)
		var v := sin(TAU * f * t) * 0.6 + sin(TAU * f * 2.01 * t) * 0.15
		var s := int(clampf(v * env, -1.0, 1.0) * 26000.0)
		data.encode_s16(i * 2, s)
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.stereo = false
	w.data = data
	return w


# ---------------------------------------------------------------- the input journal (Season saves)
#
# A saved Season is its seed plus every choice the player made (scripts/save/season_save.gd).
# Everything the player does that touches the simulation goes through act(), which writes it
# down with the minute it happened in, then does it. Loading rebuilds the temple from the seed
# and replays the journal minute by minute, so the Season comes back exactly as it was.

var inputs: Array = []        # {s: sim step, c: command, a: args}
var replaying := false
var _replay_i := 0


func _discipline_holds_player() -> bool:
	return sim.live_confrontations and sim.word != null and (sim.conversations.is_discipline() \
		or sim.word.confronting(player) or sim.law.serving_sentence(player))


func _can_act_during_discipline(command: String) -> bool:
	if player != null and player.pinned() and command != "decide":
		return false
	if command == "decide" or not _discipline_holds_player():
		return true
	if not sim.conversations.is_discipline():
		return false
	return command == "talk_say" \
		or (command == "conversation_leave" and sim.conversations.active.get("discipline_answered", false))


## Do something the player chose, and write it in the journal.
func act(c: String, a: Array = []):
	if not _can_act_during_discipline(c):
		return
	if player.rescuer != null and player.rescuer.is_dragging() and c not in ["interact", "watch", "take_over", "nudge", "call_during_drag"]:
		return
	if not watch and not replaying and sim.speed_index == 0:
		match c:
			"watch", "take_over", "read_board", "open_own_chest", "nudge", "chore", "talk_say", "conversation_leave", "decide":
				pass
			"interact":
				var action: Dictionary = player.available_action()
				if not action.is_empty() and action["kind"] != "board":
					_resume_for_action()
			_:
				_resume_for_action()
	_record(c, a)
	return _exec(c, a)


func _record(c: String, a: Array) -> void:
	if not replaying:
		inputs.append({"s": sim.steps, "c": c, "a": a})


## Called by main._sim_step at the start of every game minute.
func before_step(step: int) -> void:
	if replaying:
		apply_inputs_through(step)
	if _last_day != sim.day():
		_last_day = sim.day()
		gatherings = gatherings.filter(func(g): return int(g["day"]) == sim.day())
	_run_gatherings()
	_expire_decisions()
	if favours != null:
		favours.step()


## Replays the journal's entries up to (and including) the given step.
func apply_inputs_through(step: int) -> void:
	while _replay_i < inputs.size() and int(inputs[_replay_i]["s"]) <= step:
		var e: Dictionary = inputs[_replay_i]
		_replay_i += 1
		_exec(str(e["c"]), Array(e["a"]))


## Whether the journal still holds the result of a fight of this kind played in the battle view.
func has_coming_bout(kind: String) -> bool:
	for i in range(_replay_i, inputs.size()):
		if str(inputs[i]["c"]) == "bout" and str(inputs[i]["a"][0]["kind"]) == kind:
			return true
	return false


## A disciple takes their place in a replayed hunt, as battle_sim_screen.gd _engage does.
func _replay_engage(id: int) -> void:
	var d = _who(id)
	var b = sim.combat.beast
	if d != null and b != null:
		d.enter_fight({"kind": "hunt", "viewed": true}, b)
		b.attackers[d.id] = true


func begin_replay(journal: Array) -> void:
	inputs = journal.duplicate(true)
	_replay_i = 0
	replaying = true


func end_replay() -> void:
	apply_inputs_through(sim.steps)
	replaying = false
	_walk_path.clear()
	_pending = {}


func _who(id) :
	return sim.by_id.get(int(id), null)


func _exec(c: String, a: Array):
	# A fight's results are not choices, so nothing that stops the player acting stops them.
	if not c.begins_with("bout") and not _can_act_during_discipline(c):
		return
	match c:
		"bout_open":
			sim.combat.reset_beast_battle()
			sim.combat.replayed_hunt = sim.combat.beast
			for id in a[0]:
				_replay_engage(int(id))
		"bout_join":
			_replay_engage(int(a[0]))
		"bout_tick":
			BoutRecord.apply_tick(sim, a[0], str(a[1]) == "spar")
		"bout":
			sim.combat.replayed_hunt = null
			BoutRecord.apply(sim, a[0], true)
		"mv":
			var at := Vector2(float(a[7]), float(a[8])) if a.size() >= 9 else Vector2(INF, INF)
			player.apply_move(Vector2i(int(a[0]), int(a[1])), Vector2i(int(a[2]), int(a[3])), Vector2i(int(a[4]), int(a[5])), bool(a[6]),
				at, a.size() >= 10 and bool(a[9]), a.size() >= 11 and bool(a[10]))
		"interact":
			player.facing = Vector2i(int(a[0]), int(a[1]))
			return player.interact(a[2] if a.size() > 2 else [])
		"talk_to":
			var other = _who(a[0])
			if is_instance_valid(other) and player.tile.distance_to(other.tile) == 1.0:
				player.turn_toward(other.tile)
			start_conversation(other)
		"talk_say":
			return sim.conversations.speak(TalkData.from_save(a[0]))
		"conversation_leave":
			_end_conversation()
		"decide":
			_decide(str(a[0]), int(a[1]))
		"dust_here":
			player.dust_here()
		"watch":
			_set_watch(bool(a[0]))
		"pickpocket":
			_do_pickpocket(_who(a[0]))
		"spar":
			_do_spar(_who(a[0]))
		"kungfu_carry":
			player.kungfu_carry = Array(a[0]).map(func(id): return str(id))
		"kungfu_equip":
			Learning.equip(sim, player, str(a[0]), str(a[1]))
		"kungfu_unequip":
			Learning.unequip(sim, player, str(a[0]))
		"kungfu_make":
			_make_technique(Dictionary(a[0]), str(a[1]))
		"lesson":
			_do_lesson(_who(a[0]))
		"confront":
			var i := int(a[1])
			if i >= 0 and i < player.items.size():
				_do_confront(_who(a[0]), player.items[i])
		"snatch":
			_do_snatch(_who(a[0]))
		"own_chest":
			_do_own_chest()
		"open_own_chest":
			if player.tile == player.bed_tile:
				sim.check_chest(player)
				if not replaying:
					sim.ui.inventory.open_chest(player)
		"chest_put":
			_put_in_own_chest(int(a[0]))
		"chest_take":
			_take_from_chest(_who(a[0]), int(a[1]))
		"valuables_drop":
			if _can_move_items() and sim.map.walkable(player.tile):
				_toast(sim.gear.drop_valuable(player, int(a[0]))["text"])
		"check_return":
			var owner = _who(a[0])
			if owner != null and _can_move_items() and sim.conversations.restitution.can_check(player,owner):
				sim.conversations.restitution.at_chest(player,owner,-1)
		"search_chest":
			_do_search_chest(_who(a[0]))
		"steal":
			_do_steal(_who(a[0]))
		"return":
			_do_return(_who(a[0]))
		"stick":
			_do_stick()
		"drum":
			_do_drum()
		"hide":
			_do_hide()
		"search_log":
			_do_search_log()
		"repair":
			sim.structures.player_repair(Vector2i(int(a[0]), int(a[1])))
		"work_order":
			sim.structures.post_work_order(Vector2i(int(a[0]), int(a[1])))
		"read_board":
			sim.read_board(player)
		"challenge":
			_post_challenge(_who(a[0]))
		"post_free":
			_post_free(str(a[0]), str(a[1]))
		"post_lost":
			var j := int(a[0])
			if j >= 0 and j < player.items.size():
				_post_lost(player.items[j], int(a[1]))
		"post_tea":
			return _post_tea(float(a[0]), int(a[1]))
		"nudge":
			sim.nudge(str(a[0]), a.slice(1))
		"pick_up":
			var tile := Vector2i(int(a[0]), int(a[1]))
			if player.tile == tile and _can_move_items():
				_toast(sim.gear.pick_up(player, tile, int(a[2]))["text"])
		"gear":
			_gear_cmd(a)
		"meditate":
			_do_meditate(Vector2i(int(a[0]), int(a[1])))
		"breathe":
			_do_breathe()
		"stance":
			player.practise_stance(str(a[0]))
		"station":
			player.practise_station(str(a[0]))
		"call_drill":
			if not sim.elders.call_drill(player, str(a[0])):
				_toast("You need to be at the training station, with no drill already underway.")
		"post_rota":
			if not sim.progression.post_rota(player, a[0]):
				_toast("The rota can be posted at the notice board before chores start.")
		"post_rota_assignments":
			if not sim.progression.post_rota_assignments(player, a[0]):
				_toast("Post a current assignment for each disciple before chores start.")
		"compose_lecture", "compose_lecture_effect":
			var ev: Dictionary = sim.event_by_id(str(a[0]))
			var composed: bool
			if c == "compose_lecture_effect":
				composed = not watch and sim.progression.compose_lecture_effect(player, ev, str(a[1]), int(a[2]), int(a[3]), int(a[4]))
			else:
				composed = sim.progression.compose_lecture(player, ev, int(a[1]), int(a[2]), int(a[3]))
			if composed:
				player._start_until("lecture", float(ev["end"]), ev["name"], Callable())
			else:
				_toast("The lecture is unavailable.")
		"escort_decision":
			if not watch and sim.elders.escorts != null:
				return sim.elders.escorts.decide(player, int(a[0]), int(a[1]), int(a[2]), int(a[3]))
		"escort_review":
			if not watch and sim.elders.escorts != null:
				return sim.elders.escorts.review(player, int(a[0]), int(a[1]))
		"elder_meeting":
			if sim.elder_duties_enabled and sim.elders.is_elder(player) and sim.elders.available(player) and sim.map.room_at(player.tile) == "elders_court" \
				and sim.minute_of_day() < sim.elders.MEETING_END:
				player._start_until("elder_meeting", sim.elders.MEETING_END, "Attending the Elders' meeting", Callable())
				if not replaying and sim.elders.escorts != null and sim.elders.escorts.agenda_id() >= 0:
					_toast("When the meeting opens, right-click yourself to discuss the escort.")
		"attend":
			_attend_by_id(str(a[0]))
		"deface":
			_do_deface()
		"arson":
			_do_arson(Vector2i(int(a[0]), int(a[1])))
		"sabotage":
			_do_sabotage_node(int(a[0]))
		"kill":
			_do_kill(_who(a[0]))
		"strike":
			_do_strike(_who(a[0]), bool(a[1]))
		"silence":
			_do_silence(_who(a[0]), str(a[1]))
		"take_bane":
			_do_take_bane()
		"poison":
			_do_poison(_who(a[0]))
		"inspect_bowls":
			if not watch and sim.kitchen.request_bowl_inspection(player, sim.event_by_id(str(a[0]))):
				_toast("You'll check the bowls before serving.")
		"take_meal_tray":
			if not watch and not sim.kitchen.take_meal_tray(player):
				_toast("There's no tray you can take here.")
		"pack_snack":
			if _can_move_items() and player.tile==sim.kitchen.SHELF_SPOT:
				player._start("pack_snack",2.0,"Packing a snack",func():
					if not sim.kitchen.pack_snack(player):
						_toast("No fresh snack or no room to carry it."))
		"eat_snack":
			if _can_move_items():
				player._start("eat_snack",2.0,"Eating a snack",sim.kitchen.eat_snack.bind(player,int(a[0])))
		"share_snack":
			var target = _who(a[0])
			if _can_move_items() and target!=null:
				player._start("share_snack",2.0,"Sharing a snack",func():
					if sim.kitchen.share_snack(player,target,int(a[1])):
						target.add_affection(player,0.1, "shared a snack with me"))
		"guided_search":
			var guide: Dictionary = sim.kin.ghosts.guide_for(player)
			if _can_move_items() and not guide.is_empty() and guide.id == int(a[0]) and player.tile == guide.site.tile:
				player._start("search",3.0,"Searching %s" % guide.site.name,sim.kin.ghosts.recover.bind(player,guide.id))
		"eat_pantry":
			if not watch and not sim.kitchen.eat_from_pantry(player):
				_toast("No pantry portion is available for you here.")
		"take_ration":
			if not watch and not sim.kitchen.take_ration(player):
				_toast("No ration is available for you here.")
		"wardrobe":
			if _can_move_items() and not sim.wardrobe.transfer(player,str(a[0]),int(a[1])):
				_toast("Check your chest space, hands and distance from your bed.")
		"wash_robe":
			var h = sim.gear.hand_of(player)
			if _can_move_items() and h != null and h.kind == "robe" and h.uid == int(a[0]) and player.tile == sim.map.WELL_SIDE:
				player._start("wash",8.0,"Washing a robe",sim.wardrobe.wash.bind(player,h.uid))
		"change_robe":
			if not watch and player.change_robe(bool(a[0])):
				_toast("You put on a padded robe." if bool(a[0]) else "You change into a lighter robe.")
		"light_brazier":
			var t := Vector2i(int(a[0]), int(a[1]))
			if not watch and not sim.env.tend_brazier(player, sim.env.source_near(t, "brazier", 0)):
				_toast("The brazier needs split firewood and clear air.")
		"serve_meal_tray":
			if not watch and not sim.kitchen.serve_meal_table(player, Vector2i(int(a[0]), int(a[1]))):
				_toast("You need a tray and a table that's still waiting.")
		"tattle":
			var ws: Array = sim.word.player_saw
			var wi := int(a[2])
			if wi >= 0 and wi < ws.size():
				var who = _who(a[1])
				if not sim.witness_conversations_enabled or (is_instance_valid(who) and sim.word.player_seen_of(who).has(ws[wi])):
					_tattle(_who(a[0]), who, ws[wi])
		"beast_bout":
			_beast_bout(str(a[0]))
		"engage":
			engage_beast(str(a[0]))
		"chore":
			start_chore(str(a[0]))
		"chore_step":
			_chore_step()
		"elder_inspect":
			if not watch and sim.elders.can_inspect_now(player):
				_chore_stop("")
				_pending = {}
				_walk_path.clear()
				player.switch_goal("elders:round")
		"stop_inspection":
			if player.goal_key == "elders:round":
				player._abort()
				player.goal_key = ""
				player.goal_text = "Standing"
		"hear_chore_summons":
			if not watch and sim.elders.can_hear_summons(player) and player.tile == sim.elders._court_tile(0):
				player.switch_goal("elders:court")
		"report_confrontation":
			if not watch and not sim.word.start_report_confrontation(player, int(a[0])):
				_toast("You can't act on that report right now.")
		"rest_for_care":
			if not watch and not sim.outdoors.start_cot_rest(player, Vector2i(int(a[0]), int(a[1]))):
				_toast("That cot is unavailable.")
		"call_during_drag":
			if not watch and not sim.outdoors.call_during_drag(player):
				_toast("You cannot call for help right now.")
		"drag_person":
			var muffle := a.size() > 1 and bool(a[1])
			if not watch and not sim.outdoors.start_drag(player, _who(a[0]), true, muffle):
				_toast("You could not get a grip on them.")
		"place_dragged_in_bed":
			if not watch and not sim.outdoors.place_dragged_in_bed(player, Vector2i(int(a[0]), int(a[1]))):
				_toast("That bed is unavailable.")
		"rescue_patient":
			if not watch and not sim.outdoors.start_rescue(player, _who(a[0])):
				_toast("You need to be beside a downed person and have a reachable, empty cot.")
		"stop_rescue":
			if player.rescue_patient != null:
				player._abort()
				player.goal_text = "Standing"
				_pending = {}
				_walk_path.clear()
		"treat_patient":
			if not watch and not sim.outdoors.start_treatment(player, _who(a[0])):
				_toast("You can't treat this patient right now.")
		"medicine_job":
			if not watch and not sim.outdoors.start_medicine_job(player, str(a[0])):
				_toast("That medicine work is unavailable.")
		"ward_room":
			if not watch and not sim.outdoors.start_room_ward(player, str(a[0])):
				_toast("You can't ward that room right now.")
		"attend_hearing":
			var hearing: Dictionary = sim.event_by_id(str(a[0]))
			if not watch and hearing.get("kind") == "hearing":
				var steps: Array = sim.law.make_plan(player, "law_hearing:%d" % int(hearing["case"]))
				if not steps.is_empty() and player.tile == steps[0]["walk"]:
					_begin_attend(hearing, steps[1], steps[0]["walk"])
		"work_garden_plot":
			if not watch and not sim.outdoors.start_player_garden_work(player, str(a[0]), Vector2i(int(a[1]), int(a[2]))):
				_chore_stop("That bed no longer needs this work, or you're missing a tool.")
		"pour_bucket":
			var t := Vector2i(int(a[0]),int(a[1]))
			var uid := int(a[2])
			var h = sim.gear.hand_of(player)
			if not watch and _can_move_items() and h!=null and h.uid==uid and h.kind=="bucket" and h.get("garden_water",0)>0 and player.tile.distance_to(t)<=4 and sim.map.in_view(player.tile,t) and sim.env.is_burning(t):
				player._start("douse",1.0,"Throwing water on the fire",func():
					if not sim.env.pour_bucket(player,t,uid):
						_toast("The throw was interrupted."))
		"fill_garden_bucket":
			if not watch and not sim.outdoors.start_garden_bucket_fill(player):
				_chore_stop("You need to be at the well holding a bucket.")
		"take_over":
			take_over(_who(a[0]))
		"scold":
			sim.authority.scold(player, _who(a[0]), str(a[1]))
		"punish":
			sim.authority.punish(player, _who(a[0]), str(a[1]), str(a[2]))
		"cook":
			_do_cook(a[0] if a.size() > 0 else {})
		"take_talisman":
			_do_take_talisman()
		"paint_talisman":
			_do_paint_talisman()
		"smash":
			sim.structures.player_smash(player, Vector2i(int(a[0]), int(a[1])))
		"music":
			if sim.get("music") != null:
				var msg: String = sim.music.player_cmd(player, a)
				if msg != "":
					_toast(msg)
				return msg
		"unseal":
			var vs: Array = sim.combat._get_encounter().vessels
			var vi := int(a[0])
			if vi >= 0 and vi < vs.size():
				_do_unseal(vs[vi])
		_:
			push_warning("Unknown journal command: %s" % c)
	return null

extends "res://scripts/disciple.gd"
## The player's own disciple (systems-map.md §1, §24a).
##
## A normal Disciple in every way the simulation cares about: they sit in the cast, get hungry,
## get a duty on the rota, earn Fortune at prayer, make friends at breakfast, can be stolen
## from or challenged. The difference is who decides what they do:
##   controlled = true   the player walks them freely (8 ways, in pixels) and acts with Interact.
##   controlled = false  "autopilot": the ordinary utility-AI mind drives them (watch mode).
##
## Interactions reuse the Disciple's own step callbacks (_finish_prayer, _finish_meal,
## _dusted ...) so the player follows exactly the same rules as everyone else.

const NO_STEP := Vector2i(-9999, -9999)

var controlled := true
var facing := Vector2i(0, 1)
# Idle normally retains the last actual movement vector, including diagonals.
var interaction_heading := Vector2i.ZERO
var you_pulse := 0.0


func _ready() -> void:
	goal_text = "Asleep"
	coins = 5


# ---------------------------------------------------------------- mind on / off

func set_controlled(on: bool) -> void:
	if on == controlled:
		return
	if controlled and not on:
		pos = block_pos()   # carry on from the journaled spot, which is all a loaded game knows
	controlled = on
	interaction_heading = Vector2i.ZERO
	if rescuer != null and rescuer.is_dragging():
		return
	_abort()
	moving = false
	goal_key = ""
	if on:
		goal_text = "Standing, deciding what to do"
	else:
		goal_text = "Looking around"
		think_timer = 0.0
		# The journal knows which tile you stood on, not where on it: start from the middle, so a
		# replayed Season walks off exactly as this one does.
		move_progress = 0.0
		if map != null:
			pos = map.tile_center(tile)


## While the player is in control, the utility-AI never picks goals for this disciple.
func reconsider() -> void:
	if controlled:
		return
	super.reconsider()


# ---------------------------------------------------------------- walking (real time, 4-way)

func _abort() -> void:
	super._abort()
	moving = false


func is_busy() -> bool:
	return down or fight != null or activity != "" or (sim != null and sim.law != null and sim.law.serving_sentence(self))


func is_stepping() -> bool:
	return moving


const BODY_R := 7.0   # half the player's footprint, for walls (people use BODY_GAP)
var moving := false   # walked this frame
var _stuck_s := 0.0   # real seconds the walk has been blocked
## Where the others see the player standing: the spot last written to the journal, so a loaded
## Season steers its NPCs round the player exactly as they did when it was played.
var journal_pos := Vector2(INF, INF)


func block_pos() -> Vector2:
	if controlled and journal_pos.is_finite() and journal_pos.distance_to(map.tile_center(tile)) <= LEASH_PX + 1.0:
		return journal_pos
	sync_pos()
	return pos


func _can_be_nudged() -> bool:
	return not controlled and super._can_be_nudged()


func turn_toward(target: Vector2i) -> void:
	var offset := target - tile
	if target.x < 0 or target.y < 0 or offset == Vector2i.ZERO:
		return
	facing = Vector2i(signi(offset.x), 0) if absi(offset.x) > absi(offset.y) else Vector2i(0, signi(offset.y))
	interaction_heading = facing


func _next_step() -> void:
	super._next_step()
	if controlled and activity != "" and fight == null:
		if is_instance_valid(face_who):
			turn_toward(face_who.tile)
		elif activity in ["train", "eat", "sit", "cook", "lift_tray", "eat_ration", "serve_tray"]:
			turn_toward(face_tile)


## Called every frame by the play mode with the held direction (a unit vector, any of 8 ways), or
## with an offset in pixels to a click-walk waypoint (longer than 1): then they walk up to it and
## never past. tiles_per_sec is real time, so walking feels the same at every sim speed. The
## player moves in pixels, slides along walls, is eased into doorways, and can't walk through people.
func drive(dir: Vector2, delta: float, tiles_per_sec: float) -> void:
	moving = false
	if not controlled or down or pinned() or fight != null or (rescue_patient != null and not is_dragging()) or rescuer != null:
		return
	if sim.mode._discipline_holds_player():
		return
	sync_pos()
	if not dir.is_finite() or dir.length() < 0.01:
		return
	var max_px: float = dir.length() if dir.length() > 1.0001 else INF
	dir = dir.normalized()
	interaction_heading = Vector2i.ZERO
	facing = Vector2i(int(signf(dir.x)), 0) if absf(dir.x) > absf(dir.y) + 0.01 else Vector2i(0, int(signf(dir.y)))
	if activity != "":
		if activity == "fight":
			return
		_abort()
		goal_text = "Walking"
	var step: Vector2 = dir * minf(tiles_per_sec * float(map.TILE) * delta, max_px)
	var n: int = maxi(1, int(ceil(step.length() / 4.0)))
	var start: Vector2 = pos
	for k in n:
		var s: Vector2 = step / float(n)
		var mx := _try_move(Vector2(s.x, 0.0))
		var my := _try_move(Vector2(0.0, s.y))
		if not mx and absf(s.x) > absf(s.y):
			_ease_to_lane(false, absf(s.x))   # blocked going sideways: line up with the row
		if not my and absf(s.y) >= absf(s.x):
			_ease_to_lane(true, absf(s.y))    # blocked going up/down: line up with the column
	moving = pos.distance_to(start) > 0.01
	_stuck_s = 0.0 if moving else _stuck_s + delta
	var nt: Vector2i = map.world_to_tile(pos)
	if nt != tile and map.walkable(nt):
		tile = nt
		_arrived_on_foot()
	if moving and not is_dragging():
		goal_text = "Walking"


## The player's footprint fits at p: its four corners all on walkable ground.
func _body_fits(p: Vector2) -> bool:
	for c in [Vector2(-BODY_R, -BODY_R), Vector2(BODY_R, -BODY_R), Vector2(-BODY_R, BODY_R), Vector2(BODY_R, BODY_R)]:
		if not map.walkable(map.world_to_tile(p + c)):
			return false
	return true


func _try_move(v: Vector2) -> bool:
	if v.length() < 0.0001:
		return false
	var c: Vector2 = pos + v
	if not _body_fits(c) or _crowded(pos, c):
		return false
	pos = c
	return true


## Walking into a wall a little off a doorway: slide across toward the middle of the tile lane
## so the door is easy to hit (the old one-tile steps never missed a door).
func _ease_to_lane(vertical: bool, amount: float) -> void:
	var c: Vector2 = map.tile_center(map.world_to_tile(pos))
	if vertical:
		var dx: float = c.x - pos.x
		if absf(dx) > 0.5:
			_try_move(Vector2(clampf(dx, -amount, amount), 0.0))
	else:
		var dy: float = c.y - pos.y
		if absf(dy) > 0.5:
			_try_move(Vector2(0.0, clampf(dy, -amount, amount)))


func _arrived_on_foot() -> void:
	if is_dragging():
		rescue_patient.tile = tile
	sim.on_step(self, tile)


## Replays one recorded drive() result (Season loading): the same changes, in the same order.
## `target` is the old one-tile step (older saves); `p` the spot in pixels (newer ones).
func apply_move(t: Vector2i, f: Vector2i, target: Vector2i, aborted: bool, p := Vector2(INF, INF), walking := false, turned := false) -> void:
	if t != tile:
		tile = t
		_arrived_on_foot()
	if aborted and activity != "":
		_abort()
		goal_text = "Walking"
	interaction_heading = f if turned else Vector2i.ZERO
	facing = f
	if p.is_finite():
		pos = p
	sync_pos()
	journal_pos = pos
	moving = walking or target != NO_STEP
	if moving and not is_dragging():
		goal_text = "Walking"


const ActionBeats := preload("res://scripts/player/action_beats.gd")
var beats := ActionBeats.new()   # the 一 二 三 counter and "+3 Fed" pop-ups over your head


func _process(delta: float) -> void:
	super._process(delta)
	you_pulse = fmod(you_pulse + delta, 1.2)
	var counting: bool = activity != "" and activity != "sleep" and not down
	beats.update(self, delta, counting, controlled and sim != null and not sim.replaying)
	queue_redraw()
	if controlled and (rescue_patient == null or is_dragging()) and rescuer == null:
		if path.is_empty():
			sync_pos()   # frames never touch a walk the sim is making for them: a replay has no frames
		position = pos


func _draw() -> void:
	super._draw()
	# A small gold marker so you can always find yourself in a crowd.
	var bob := sin(you_pulse / 1.2 * TAU) * 2.0
	var top := Vector2(0, -66 + bob)
	draw_colored_polygon(PackedVector2Array([top + Vector2(-5, -6), top + Vector2(5, -6), top]), Color(1, 0.82, 0.3))
	beats.draw(self, Vector2(0, -80))   # 一 二 三 over your head while you act (action_beats.gd)
	if controlled and not down:
		var f := Vector2(facing) * 13.0
		draw_line(f * 0.6, f, Color(1, 0.82, 0.3, 0.8), 2.0)


# ---------------------------------------------------------------- interacting

## What Interact would do right now. Returns {} when there is nothing to do here.
## {label, kind, ...extra}
func available_action(wanted: Array = []) -> Dictionary:
	if not controlled or down or fight != null:
		return {}
	if rescuer != null:
		return {"label": "Break free", "kind": "break_drag"} if rescuer.is_dragging() and not (hostile_drag and asleep) else {}
	if is_dragging():
		var bed: Vector2i = sim.outdoors.nearby_bed_for_drag(self)
		if bed.x >= 0:
			return {"label": "Place in bed", "kind": "place_dragged", "tile": bed}
		return {"label": "Let go", "kind": "stop"}
	if rescue_patient != null:
		return {"label": "Set patient down", "kind": "stop"}
	if goal_key == "elders:round" and (activity != "" or not path.is_empty() or not plan.is_empty()):
		return {"label": "Stop your inspection round", "kind": "stop"}
	if activity != "":
		return {"label": "Stop %s" % _activity_word(), "kind": "stop"}
	var front: Vector2i = tile + facing
	var m: float = sim.minute_of_day()
	# Only generic Interact can select an incidental person or garden job.
	if wanted.is_empty():
		if sim.outdoors.is_garden_bed(tile):
			var job: String = sim.outdoors.garden_job_for(self, tile)
			if not job.is_empty() and (job != "water" or int(sim.gear.hand_of(self).get("garden_water", 0)) > 0):
				return {"label": "%s this bed" % sim.outdoors.GARDEN_LABELS[job], "kind": "garden", "job": job}

		# People first: someone in front of you, or right beside you.
		var person = _person_near(front)
		if person == null:
			person = _person_near(tile)
		if person != null:
			return {"label": "Talk to %s" % person.short_name(), "kind": "talk", "who": person}

	if (wanted.is_empty() or "board" in wanted) and (front == sim.map.BOARD or tile == sim.map.BOARD_FRONT):
		return {"label": "Read the notice board", "kind": "board"}

	var obj: String = map.objects.get(tile, "")
	var ev: Dictionary = sim.current_event()
	if obj == "cushion":
		var other: int = sim.cushion_occ.get(tile, -1)
		if other >= 0 and other != id:
			return {}
		if not ev.is_empty() and ev["kind"] == "prayer" and not done_events.has(ev["id"]):
			return {"label": "Kneel for morning prayer", "kind": "pray", "event": ev}
		return {"label": "Kneel and pray a little", "kind": "pray", "event": {}}
	if obj == "seat":
		var who: int = sim.seat_occ.get(tile, -1)
		if who >= 0 and who != id:
			return {}
		if not ev.is_empty() and ev["kind"] == "meal":
			if done_events.has(ev["id"]):
				return {"label": "Sit (you already ate)", "kind": "sit", "event": {}}
			var dish: String = sim.kitchen.dish_for(ev)
			return {"label": "Sit down for %s%s" % [ev["name"].to_lower(), (": " + dish) if dish != "" else ""], "kind": "eat", "event": ev}
		return {"label": "Sit on the bench", "kind": "sit", "event": {}}
	if (wanted.is_empty() or "incense" in wanted) and (tile == sim.map.INCENSE_SPOT and not sim.incense_lit and m >= 240.0 and m < 720.0):
		return {"label": "Light fresh incense", "kind": "incense"}
	if (wanted.is_empty() or "sleep" in wanted) and (tile == bed_tile):
		return {"label": "Lie down and sleep", "kind": "sleep"}
	if (wanted.is_empty() or "well" in wanted) and (front == sim.map.WELL or tile == sim.map.WELL_SIDE):
		return {"label": "Sit by the well", "kind": "well"}
	if tile in map.training_spots:
		return {"label": "Practise horse stance", "kind": "train"}
	var station_kind: String = TrainingStations.kind_at(map, tile)
	if station_kind != "":
		var today: bool = sim.elders.drill_active() and sim.elders.drill_kind() == station_kind
		return {"label": "Train: %s%s" % [TrainingStations.KINDS[station_kind]["text"].to_lower(), " (the Elder's drill)" if today else ""],
			"kind": "station", "station": station_kind}
	if map.is_indoor_floor(tile) and map.dust[map.idx(tile)] > 0.12 and has_tool("broom"):
		var duty: bool = map.room_at(tile) == duty_room and _in_chores()
		return {"label": "Dust here" + (" (your duty)" if duty else ""), "kind": "dust"}
	return {}


func interact(wanted: Array = []) -> String:
	var a := available_action(wanted)
	if a.is_empty() or (not wanted.is_empty() and a.kind not in wanted):
		return ""
	match a["kind"]:
		"place_dragged":
			sim.outdoors.place_dragged_in_bed(self, a["tile"])
		"break_drag":
			var result: String = sim.outdoors.try_break_drag(self)
			if not sim.mode.replaying and result != "free":
				sim.ui.toast("You struggle, but the grip holds." if result == "held" else "You need a moment before trying again.")
		"stop":
			_abort()
			goal_text = "Standing"
		"talk":
			_talk(a["who"])
		"board":
			sim.read_board(self)
		"pray":
			_pray(a["event"])
		"eat":
			_eat(a["event"])
		"sit":
			_start("sit", 10.0, "Sitting on the bench", _rested)
		"incense":
			_start("incense", 4.0, "Lighting incense at the altar", Callable(sim, "light_incense").bind(self))
		"sleep":
			sim.check_chest(self)
			_start("sleep", 600.0, "Sleeping", _on_wake)
		"well":
			_start("sit", 20.0, "Sitting by the well", _rested)
		"train":
			practise_stance("horse")
		"station":
			practise_station(a["station"])
		"garden":
			sim.outdoors.start_player_garden_work(self, a["job"], tile)
		"dust":
			dust_here()
	return a["kind"]


## Dust the tile you stand on. Used by Interact and by the dusting chore, which must not be
## sidetracked by a cushion, a bench or a person in front of you on a dusty tile.
func can_dust_here() -> bool:
	return controlled and not down and fight == null and activity == "" and map.is_indoor_floor(tile) \
		and map.dust[map.idx(tile)] > 0.12 and has_tool("broom")


func dust_here() -> bool:
	if not can_dust_here():
		return false
	var t := tile
	_start("dust", 6.0 - 3.0 * tv("diligence"), "Dusting the %s" % map.room_name(map.room_at(t)), _player_dusted.bind(t))
	return true


func practise_stance(stance: String) -> void:
	if not controlled or down or fight != null or not tile in map.training_spots or not sim.elders.STANCES.has(stance):
		return
	var step: Dictionary = sim.elders.stance_step(self, stance)
	_abort()
	plan = [step]
	_next_step()


## A set at the station you stand on: the wooden dummy, the plum-blossom posts, the stone weights.
func practise_station(kind: String) -> void:
	if not controlled or down or fight != null or TrainingStations.kind_at(map, tile) != kind:
		return
	var step: Dictionary = sim.elders.station_step(self, kind)
	_abort()
	plan = [step]
	_next_step()


func _start(act: String, mins: float, text: String, done: Callable) -> void:
	plan = [{"act": act, "mins": mins, "text": text, "done": done}]
	_next_step()


func _start_until(act: String, until: float, text: String, done: Callable) -> void:
	plan = [{"act": act, "until": until, "text": text, "done": done}]
	_next_step()


func _person_near(t: Vector2i):
	for o in sim.cast:
		if o == self or o.is_down():
			continue
		if o.tile == t:
			return o
	return null


func _talk(o) -> void:
	if sim.conversations_enabled:
		sim.mode.start_conversation(o)
		return
	if o.asleep:
		say("(%s is asleep. Better not.)" % o.given_name)
		return
	say("%s %s! Have you eaten?" % [o.honorific, o.given_name])
	if o.activity in ["", "look", "sit", "read", "wander", "train"]:
		o.bark("chat")
	_start("chat", 10.0, "Chatting with %s" % o.short_name(), Callable(sim, "chat_finished").bind(self, o))
	if sim.get("mode") != null:
		sim.mode.knowledge.on_chat(o)


func _pray(ev: Dictionary) -> void:
	sim.cushion_occ[tile] = id
	cushion = tile
	prayed_minutes = 0.0
	if not ev.is_empty():
		_start_until("pray", float(ev["end"]), "Praying at dawn", _finish_prayer.bind(ev))
	else:
		_start("pray", 15.0, "Praying quietly", _private_prayer)


func _private_prayer() -> void:
	sim.release_cushion(self)
	mood = minf(1.0, mood + 0.1)


func _eat(ev: Dictionary) -> void:
	sim._take_seat(self, tile)
	var eat_for := minf(20.0, float(ev["end"]) - sim.minute_of_day())
	var dish: String = sim.kitchen.dish_for(ev)
	var what: String = ev["name"].to_lower() if dish == "" else dish
	_start("eat", maxf(eat_for, 3.0), "Eating %s" % what, _finish_meal.bind(ev))
	if dish != "":
		say("Mm. %s." % dish.capitalize())


func _player_dusted(t: Vector2i) -> void:
	_dusted(t)
	if map.room_at(t) == duty_room and not chores_done and map.room_avg_dust(duty_room) < 0.08:
		chores_done = true
		sim.log_event("%s finishes dusting the %s." % [sim.link(self), map.room_name(duty_room)], true)


func _in_chores() -> bool:
	var ev: Dictionary = sim.current_event()
	return not ev.is_empty() and ev["kind"] == "chores"


func _activity_word() -> String:
	match activity:
		"pray":
			return "praying"
		"eat":
			return "eating"
		"sleep":
			return "sleeping"
		"dust":
			return "dusting"
		"garden":
			return "working the garden"
		"draw_water":
			return "filling the bucket"
		"brew", "refine":
			return "making medicine"
		"treat":
			return "tending the patient"
		"chat":
			return "chatting"
		"train":
			return "training"
		"incense":
			return "lighting incense"
		"meditate":
			return "meditating"
		"breathe":
			return "doing breathing exercises"
		"listen":
			return "listening to the lecture"
		"exam":
			return "being examined"
	return "sitting"


# ---------------------------------------------------------------- what you got out of it

var _gain_act := ""          # the activity being tracked
var _gain_from := {}         # snapshot taken when it started
var _gain_full := false      # trained on a full stomach at some point
var _gain_uncomfortable := false


func _gain_snapshot() -> Dictionary:
	var before := {"skills": skills.duplicate(), "fighting": fighting, "realm": realm, "layer": layer, "qi": qi,
		"techniques": techniques.duplicate()}
	if sim != null and sim.player_needs_effects and controlled and mind != null:
		before["needs"] = mind.needs.duplicate()
	return before


## When you finish an action, the feed tells you what it did for you:
## "Breathing 214 -> 229", qi progress, a new layer, a technique learned.
func tick(m: float) -> void:
	var uncomfortable: bool = activity == "meditate" and mind != null and mind.comfort_limits_meditation()
	super.tick(m)
	if not controlled or dead:
		return
	var cu = sim.get("cultivation") if sim != null else null
	if _sum_act != "" and activity != _sum_act and _gain_act == activity and sim.total_minutes - _sum_last > SUMMARY_GAP:
		_flush_gain()   # the session is over: report it
	if activity == _gain_act:
		_gain_uncomfortable = _gain_uncomfortable or uncomfortable
		if cu != null and cu.TRAIN_HUNGER.has(activity) and hunger < cu.FULL_STOMACH:
			_gain_full = true
		return
	if _gain_act != "" and not _gain_from.is_empty():
		_queue_gain(_gain_act, _gain_from, _gain_full, _gain_uncomfortable or uncomfortable)
	_gain_act = activity
	_gain_from = _gain_snapshot() if activity != "" else {}
	_gain_full = false
	_gain_uncomfortable = activity == "meditate" and mind != null and mind.comfort_limits_meditation()


# One line per session, not per repetition: twelve logs chopped are one "chop (12 times)" line.
const SUMMARY_GAP := 6.0
const REPEATED := ["chop", "job", "dust", "sweep", "draw_water", "garden", "carry", "work"]
var _sum_act := ""
var _sum_from := {}
var _sum_n := 0
var _sum_full := false
var _sum_unc := false
var _sum_last := 0.0


func _queue_gain(act: String, from: Dictionary, full: bool, unc: bool) -> void:
	if act == _sum_act and sim.total_minutes - _sum_last <= SUMMARY_GAP:
		_sum_n += 1
		_sum_full = _sum_full or full
		_sum_unc = _sum_unc or unc
		_sum_last = sim.total_minutes
		return
	_flush_gain()
	_sum_act = act
	_sum_from = from
	_sum_n = 1
	_sum_full = full
	_sum_unc = unc
	_sum_last = sim.total_minutes
	if not act in REPEATED:
		_flush_gain()   # one-off sessions report at once


func _flush_gain() -> void:
	if _sum_act == "":
		return
	var line := gain_report(_sum_from, _sum_full, _sum_unc)
	if line != "":
		var times := " (%d times)" % _sum_n if _sum_n > 1 else ""
		sim.log_event("[color=#e0c070]You[/color] finish %s%s: %s" % [_act_phrase(_sum_act), times, line], true)
	_sum_act = ""
	_sum_from = {}


func gain_report(from: Dictionary, full_stomach := false, uncomfortable := false) -> String:
	var bits: Array = []
	var names: Dictionary = {"stance": "Stance", "strength": "Strength", "striking": "Striking",
		"footwork": "Footwork", "breathing": "Breathing", "scripture": "Scripture"}
	for k in names.keys():
		var a := Cultivation.skill_points(float(from["skills"].get(k, 0.0)))
		var b := Cultivation.skill_points(float(skills.get(k, 0.0)))
		if b > a:
			bits.append("%s %d → [b]%d[/b]" % [names[k], a, b])
	if int(realm) != int(from["realm"]) or int(layer) != int(from["layer"]):
		var cu = sim.get("cultivation")
		bits.append("broke through to [b]%s[/b]" % (cu.realm_name(self) if cu != null else "a new layer"))
	elif qi - float(from["qi"]) >= 0.005:
		bits.append("qi %d%% → [b]%d%%[/b]" % [int(float(from["qi"]) * 100.0), int(qi * 100.0)])
	for t in techniques:
		if not from["techniques"].has(t):
			var cu2 = sim.get("cultivation")
			var tn: String = cu2.by_id[t]["name"] if cu2 != null and cu2.by_id.has(t) else str(t)
			bits.append("learned [b]%s[/b]" % tn)
	if mind != null:
		for need in from.get("needs", {}):
			var previous := 1.0 - float(from["needs"][need])
			var current := 1.0 - float(mind.needs.get(need, 0.0))
			if current - previous >= 0.03:
				bits.append("%s %d%% → %d%% satisfied" % [str(need).capitalize(), roundi(previous * 100.0), roundi(current * 100.0)])
	if uncomfortable:
		bits.append("low Comfort slowed meditation")
	var cu3 = sim.get("cultivation")
	if _gain_act == "train" and cu3 != null and cu3.training_partner(self) != null:
		bits.append("trained beside %s (+25%%)" % cu3.training_partner(self).short_name())
	if bits.is_empty():
		return ""
	var s := ", ".join(PackedStringArray(bits))
	if full_stomach:
		s += " (full-stomach bonus)"
	return s + "."


func _act_phrase(act: String) -> String:
	var p := {"train": "training", "fight": "the fight", "meditate": "meditating", "breathe": "breathing practice",
		"pray": "praying", "listen": "the lecture", "dust": "dusting", "job": "your work", "read": "reading",
		"chop": "chopping wood", "eat": "your meal", "chat": "chatting", "sweep": "sweeping", "draw_water": "drawing water"}
	return p.get(act, act)



# ---------------------------------------------------------------- why you feel the way you do

const NEED_FIX := {
	"comfort": "sleep in your bed, sit by the well, or put on a padded robe in the cold",
	"social": "talk with someone, or eat beside friends",
	"spirit": "pray at a cushion or meditate",
	"esteem": "train, finish your chore, or keep a favour",
	"fun": "fly a kite, spar, or join what the others are up to",
	"novelty": "try something new: a lecture, a fortune stick, the garden",
}
const EMOTION_WORD := {"fear": "afraid", "anger": "angry", "shame": "ashamed", "envy": "envious",
	"disgust": "disgusted", "grief": "grieving", "suspicion": "suspicious"}


## The biggest reasons your mood is low, each with something you can do about it.
func mood_reasons(limit := 3) -> Array:
	var out: Array = []   # [weight, text]
	if hunger > 0.7:
		out.append([hunger, "Hungry: eat at the next meal, or take an emergency ration from the kitchen shelf"])
	if energy < 0.2:
		out.append([1.0 - energy, "Exhausted: sleep in your bed"])
	if health() < 0.7:
		out.append([1.0 - health(), "Hurt or sick: lie on a Medicine Hall cot for care"])
	if mind != null:
		for e in mind.emo:
			if EMOTION_WORD.has(e) and float(mind.emo[e]) > 0.25:
				var why := ""
				for i in range(memories.size() - 1, maxi(-1, memories.size() - 6), -1):
					why = str(memories[i].get("text", ""))
					if why != "":
						break
				out.append([float(mind.emo[e]), "Feeling %s%s (it fades with time)" % [EMOTION_WORD[e], (": " + why) if why != "" else ""]])
		for n in mind.needs:
			if float(mind.needs[n]) > 0.7 and NEED_FIX.has(n):
				out.append([float(mind.needs[n]) * 0.9, "%s is low: %s" % [str(n).capitalize(), NEED_FIX[n]]])
	out.sort_custom(func(a, b): return a[0] > b[0])
	var texts: Array = []
	for o in out.slice(0, limit):
		texts.append(o[1])
	return texts

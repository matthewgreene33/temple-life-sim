extends Node2D
## One disciple: traits, needs, relationships, memories, and a small utility-AI mind.
##
## How the mind works (npc-minds.md §7, cut down for the first slice):
##   1. Every few game minutes, candidates() lists goals that make sense right now,
##      each with a score from needs, duty, the clock and personality.
##   2. The best goal wins (the current goal gets a small bonus, so people don't flip-flop).
##   3. make_plan() turns the goal into steps: walk somewhere, do something for a while,
##      or call a function that decides the next steps on arrival (e.g. picking a seat).

const TempleMap = preload("res://scripts/temple_map.gd")
const Lines = preload("res://scripts/lines.gd")

const WALK_TILES_PER_MIN := 3.0
const THINK_EVERY := 5.0
const STICKINESS := 0.08
const THEFT_GRUDGE := 0.5

var sim
var map
var rng: RandomNumberGenerator

# ---- who they are
var id := 0
var surname := ""
var given_name := ""
var honorific := "Brother"
var role := "outer"            # outer, prior, cook, incense
var rank := "Outer disciple"
var hall := "No hall"
var age := 16
var home := ""
var traits := {}
var quirks: Array = []
var coping := ""
var catchphrase := ""
var backstory: Array = []
var sandal := ""
var foot_size := ""
var robe := Color.GRAY
var skin := Color(0.9, 0.75, 0.6)
var bed_tile := Vector2i.ZERO
var dorm := ""
var items: Array = []          # things they own (each a Dictionary shared with sim.items)
var fav_seat := Vector2i(-1, -1)

# ---- inner state
var rel := {}                  # other id -> {affection, respect, grudge}
var memories: Array = []       # {day, time, text, salience}
var beliefs := {}              # "theft:<item id>" -> {thief, victim, item, source}
var suspects := {}             # item id -> suspected thief id
var hunger := 0.2
var energy := 0.8
var mood := 0.0
var face := 0.0
var fortune := 0.0             # hidden; widens the favourable range of every roll today
var prayed_minutes := 0.0
var attending := {}            # event id -> bool, decided each morning
var done_events := {}
var chores_done := false
var wake_minute := 300.0
var lead_minutes := 10.0
var duty_room := ""
var scheme := {}               # {type: "steal", target, stage}
var carrying = null
var pending_notice = null
var notices_read := -1

# ---- what they're doing
var tile := Vector2i.ZERO
var path: Array = []
var move_progress := 0.0
var plan: Array = []
var goal_key := ""
var goal_text := "Asleep"
var cover_text := ""           # what onlookers think they're doing
var activity := ""
var activity_left := 0.0
var activity_done := Callable()
var think_timer := 0.0
var asleep := false
var seat := Vector2i(-1, -1)
var cushion := Vector2i(-1, -1)
var blocked := {}
var bark_text := ""
var bark_left := 0.0
var selected := false


func tv(trait_name: String) -> float:
	return float(traits.get(trait_name, 0.5))


func short_name() -> String:
	return "%s %s" % [surname, given_name]


func full_title() -> String:
	return "%s %s" % [honorific, short_name()]


func rel_to(other_id: int) -> Dictionary:
	if not rel.has(other_id):
		rel[other_id] = {"affection": 0.0, "respect": 0.0, "grudge": 0.0}
	return rel[other_id]


func add_memory(text: String, salience: float) -> void:
	var t := 0.0
	var dnum := 1
	if sim != null:
		t = sim.minute_of_day()
		dnum = sim.day()
	memories.append({"day": dnum, "time": t, "text": text, "salience": salience})
	if memories.size() > 30:
		memories.remove_at(0)


func add_affection(other, amount: float) -> void:
	var r := rel_to(other.id)
	var before: float = r["affection"]
	r["affection"] = clampf(before + amount, -1.0, 1.0)
	if before < 0.3 and r["affection"] >= 0.3:
		sim.log_event("%s and %s are become friends." % [sim.link(self), sim.link(other)], true)
		add_memory("Became friends with %s." % other.short_name(), 0.5)


func add_grudge(other, amount: float, reason: String) -> void:
	var r := rel_to(other.id)
	r["grudge"] = clampf(float(r["grudge"]) + amount, 0.0, 1.0)
	add_memory("%s: %s" % [other.short_name(), reason], 0.4 + amount)
	mood = maxf(-1.0, mood - amount * 0.5)
	sim.log_event("%s holds a grudge against %s (%s). Grudge now %.2f." % [sim.link(self), sim.link(other), reason, r["grudge"]], false)
	_consider_scheme(other)


## Grudges climb a ladder (systems-map.md §13). In this slice the top rung is theft.
func _consider_scheme(other) -> void:
	if not scheme.is_empty():
		return
	var g: float = rel_to(other.id)["grudge"]
	if g < THEFT_GRUDGE:
		return
	var pettiness := tv("pride") * 0.4 + tv("greed") * 0.3 + (1.0 - tv("honesty")) * 0.3
	if pettiness < 0.55:
		sim.log_event("%s is giving %s the cold shoulder." % [sim.link(self), sim.link(other)], true)
		return
	scheme = {"type": "steal", "target": other.id, "stage": "waiting"}
	add_memory("Decided %s must lose something precious." % other.short_name(), 0.9)
	sim.log_event("%s decides %s must lose something precious. (Waiting for an empty dormitory.)" % [sim.link(self), sim.link(other)], false)
	say("(thinking dark thoughts about %s)" % other.given_name)


func say(text: String) -> void:
	bark_text = text
	bark_left = 4.0


func bark(kind: String, subs: Dictionary = {}) -> void:
	if rng.randf() < 0.15:
		say(catchphrase)
	else:
		say(Lines.pick(rng, kind, subs))


func new_day() -> void:
	fortune = 0.0
	prayed_minutes = 0.0
	done_events.clear()
	chores_done = false
	blocked.clear()
	var pious := role == "prior" or role == "incense" or rng.randf() < 0.25 + 0.75 * tv("piety")
	attending = {"prayer": pious, "breakfast": role != "cook", "lunch": role != "cook", "supper": role != "cook"}
	if pious or role == "cook":
		wake_minute = 285.0
	else:
		wake_minute = 300.0 + (1.0 - tv("diligence")) * 50.0
	lead_minutes = 3.0 + 15.0 * tv("diligence")
	for k in rel.keys():
		var g: float = rel[k]["grudge"]
		if g > 0.2 and tv("pride") > 0.7 and scheme.is_empty():
			# The proud chew on old wounds at night instead of letting them fade.
			add_grudge(sim.by_id[k], 0.08, "still think about it every night")
		else:
			rel[k]["grudge"] = maxf(0.0, g - 0.03)


# ---------------------------------------------------------------- simulation tick

func tick(m: float) -> void:
	hunger = minf(1.0, hunger + 0.0011 * m)
	if asleep:
		energy = minf(1.0, energy + m / 400.0)
	else:
		energy = maxf(0.0, energy - m / 1100.0)
	mood = move_toward(mood, 0.0, m * 0.0004)
	if hunger > 0.7:
		mood = maxf(-1.0, mood - m * 0.0005)

	if not path.is_empty():
		_walk(m)
	elif activity != "":
		_do_activity(m)
	elif not plan.is_empty():
		_next_step()

	think_timer -= m
	if think_timer <= 0.0 or (path.is_empty() and activity == "" and plan.is_empty()):
		think_timer = THINK_EVERY
		reconsider()


func _walk(m: float) -> void:
	move_progress += m * WALK_TILES_PER_MIN * (0.8 + 0.4 * tv("diligence"))
	while move_progress >= 1.0 and not path.is_empty():
		move_progress -= 1.0
		tile = path.pop_front()
		sim.on_step(self, tile)
	if path.is_empty():
		move_progress = 0.0


func _do_activity(m: float) -> void:
	activity_left -= m
	if activity == "pray":
		prayed_minutes += m
	elif activity == "sleep" and not sim.is_night_for(self) and energy > 0.6:
		activity_left = 0.0
	if activity_left <= 0.0:
		var cb := activity_done
		activity = ""
		asleep = false
		activity_done = Callable()
		cover_text = ""
		if cb.is_valid():
			cb.call()


func _next_step() -> void:
	var step: Dictionary = plan.pop_front()
	if step.has("walk"):
		path = map.find_path(tile, step["walk"])
		if step.has("text"):
			goal_text = step["text"]
	elif step.has("act"):
		activity = step["act"]
		var mins: float = step.get("mins", 0.0)
		if step.has("until"):
			mins = float(step["until"]) - sim.minute_of_day()
		activity_left = maxf(mins, 0.5)
		if step.has("text"):
			goal_text = step["text"]
		cover_text = step.get("cover", "")
		activity_done = step.get("done", Callable())
		asleep = activity == "sleep" or activity == "nap"
		if step.has("bark"):
			if rng.randf() < 0.5:
				bark(step["bark"])
	elif step.has("call"):
		var c: Callable = step["call"]
		var more = c.call()
		if more is Array:
			plan = more + plan


# ---------------------------------------------------------------- choosing goals

func _jitter(key: String) -> float:
	var h := float(sim.day() * 24 + int(sim.minute_of_day() / 60.0))
	return fposmod(sin(float(id) * 12.9898 + h * 78.233 + float(key.hash() % 1000) * 0.137) * 43758.5453, 1.0) * 0.15


func candidates() -> Array:
	var c: Array = []
	var m: float = sim.minute_of_day()
	var night: bool = sim.is_night_for(self)

	if night:
		c.append({"key": "sleep", "score": 1.0})
	elif energy < 0.1:
		c.append({"key": "sleep", "score": 0.9})

	# The plot. A waiting thief watches for an empty dormitory; a carrying thief hides the loot.
	if not scheme.is_empty() and not night:
		if scheme["stage"] == "waiting" and sim.theft_window(self, sim.by_id[scheme["target"]]):
			c.append({"key": "steal", "score": 1.2})
		elif scheme["stage"] == "carrying":
			c.append({"key": "hide_loot", "score": 1.2})

	# Role duties.
	if role == "prior" and not sim.daily_posted and m >= 270.0 and m < 315.0:
		c.append({"key": "post_notices", "score": 0.98})
	if role == "incense" and not sim.incense_lit and m >= 280.0 and m < 330.0:
		c.append({"key": "light_incense", "score": 0.98})
	if pending_notice != null and not night:
		c.append({"key": "post_lost", "score": 0.96})

	var in_chores := false
	for ev in sim.events_today:
		var kind: String = ev["kind"]
		var ev_id: String = ev["id"]
		if kind == "meal" and role == "cook" and m >= float(ev["start"]) - 45.0 and m < float(ev["end"]) and not done_events.has("cook:" + ev_id):
			c.append({"key": "cook:" + ev_id, "score": 0.97})
		if (kind == "prayer" or kind == "meal") and attending.get(ev_id, false) and not done_events.has(ev_id):
			var lead := lead_minutes + _travel_minutes(ev["room"])
			if m >= float(ev["start"]) - lead and m < float(ev["end"]) - 5.0:
				c.append({"key": "attend:" + ev_id, "score": 0.95})
		if kind == "chores" and m >= float(ev["start"]) and m < float(ev["end"]):
			in_chores = true
			if (role == "outer" or role == "incense") and not chores_done and duty_room != "":
				c.append({"key": "chores", "score": 0.45 + 0.45 * tv("diligence")})
				c.append({"key": "slack", "score": (1.0 - tv("diligence")) * 0.75 + (0.1 if mood < -0.2 else 0.0) + _jitter("slack")})

	if not night:
		var free_mult := 0.6 if in_chores else 1.0
		var afternoon := m >= 780.0 and m < 1020.0
		if afternoon:
			c.append({"key": "train", "score": (0.3 + 0.4 * tv("diligence") + _jitter("train")) * free_mult})
		c.append({"key": "chat", "score": (0.25 + 0.4 * tv("sociability") + _jitter("chat")) * free_mult})
		var unread := 0.2 if notices_read < sim.notices_version else -0.1
		c.append({"key": "board", "score": (0.15 + 0.3 * tv("curiosity") + unread + _jitter("board")) * free_mult})
		c.append({"key": "well", "score": (0.15 + (0.2 if mood < 0.0 else 0.0) + _jitter("well")) * free_mult})
		c.append({"key": "wander", "score": (0.2 + _jitter("wander")) * free_mult})

	var now: float = sim.total_minutes
	return c.filter(func(x): return float(blocked.get(x["key"], -1.0)) < now)


func reconsider() -> void:
	var cands := candidates()
	var best = null
	var best_score := -1.0
	for cd in cands:
		var s: float = cd["score"] + (STICKINESS if cd["key"] == goal_key else 0.0)
		if s > best_score:
			best_score = s
			best = cd
	if best == null:
		return
	if best["key"] != goal_key:
		switch_goal(best["key"])
	elif plan.is_empty() and path.is_empty() and activity == "":
		plan = make_plan(goal_key)
		if plan.is_empty():
			_block(goal_key)


func switch_goal(key: String) -> void:
	var was_attending := goal_key.begins_with("attend:") and activity != ""
	_abort()
	goal_key = key
	if key == "steal" and was_attending:
		bark("excuse")
	plan = make_plan(key)
	if plan.is_empty():
		_block(key)


func _block(key: String) -> void:
	blocked[key] = sim.total_minutes + 20.0
	goal_key = ""
	goal_text = "Looking around"


func _abort() -> void:
	path.clear()
	move_progress = 0.0
	plan.clear()
	activity = ""
	activity_done = Callable()
	cover_text = ""
	asleep = false
	_release_spots()


func _release_spots() -> void:
	if seat.x >= 0:
		sim.release_seat(self)
	if cushion.x >= 0:
		sim.release_cushion(self)


func _travel_minutes(room_id: String) -> float:
	var target := TempleMap.BOARD_FRONT
	if map.rooms.has(room_id):
		var r: Rect2i = map.rooms[room_id]["rect"]
		target = r.get_center()
	var dist := absi(target.x - tile.x) + absi(target.y - tile.y)
	return float(dist) / WALK_TILES_PER_MIN * 1.3


# ---------------------------------------------------------------- plans

func make_plan(key: String) -> Array:
	if key.begins_with("attend:"):
		return _plan_event(sim.event_by_id(key.substr(7)))
	if key.begins_with("cook:"):
		var ev: Dictionary = sim.event_by_id(key.substr(5))
		return [{"walk": TempleMap.COOK_SPOT, "text": "Hurrying to the stove"},
			{"act": "cook", "until": ev["end"], "text": "Cooking and serving %s" % ev["name"].to_lower(), "bark": "cook",
				"done": _finish_cooking.bind(key)}]
	match key:
		"sleep":
			return [{"walk": bed_tile, "text": "Going to bed"}, {"call": _arrive_bed},
				{"act": "sleep", "mins": 600.0, "text": "Sleeping", "done": _on_wake}]
		"chores":
			return _plan_dust()
		"slack":
			var spot: Vector2i = TempleMap.NAP_SPOT if rng.randf() < 0.6 else map.random_courtyard_tile(rng)
			return [{"walk": spot, "text": "Wandering away from chores"},
				{"act": "nap", "mins": 40.0, "text": "Napping instead of dusting", "bark": "slack", "done": _slacked}]
		"post_notices":
			return [{"walk": TempleMap.BOARD_FRONT, "text": "Carrying today's notices"},
				{"act": "post", "mins": 5.0, "text": "Pinning today's notices", "bark": "post",
					"done": Callable(sim, "post_daily_notices").bind(self)}]
		"light_incense":
			return [{"walk": TempleMap.INCENSE_SPOT, "text": "Fetching fresh incense"},
				{"act": "incense", "mins": 4.0, "text": "Lighting incense at the altar", "bark": "incense",
					"done": Callable(sim, "light_incense").bind(self)}]
		"post_lost":
			return [{"walk": TempleMap.BOARD_FRONT, "text": "Taking a notice to the board"},
				{"act": "post", "mins": 4.0, "text": "Pinning up a LOST notice",
					"done": Callable(sim, "post_lost_notice").bind(self)}]
		"steal":
			var victim = sim.by_id[scheme["target"]]
			return [{"walk": victim.bed_tile, "text": "Sneaking to %s's chest" % victim.short_name()},
				{"act": "steal", "mins": 3.0, "text": "Opening %s's chest" % victim.short_name(), "cover": "Rummaging near a bed",
					"done": Callable(sim, "do_theft").bind(self, victim)}]
		"hide_loot":
			return [{"walk": TempleMap.HIDE_SPOT, "text": "Carrying something hidden in a sleeve"},
				{"act": "hide", "mins": 2.0, "text": "Hiding the loot in a hollow log", "cover": "Poking around the woodshed",
					"done": Callable(sim, "hide_loot").bind(self)}]
		"train":
			var spot: Vector2i = map.training_spots[(id * 7 + sim.day()) % map.training_spots.size()]
			return [{"walk": spot, "text": "Heading to the training yard"},
				{"act": "train", "mins": 30.0, "text": "Practising horse stance", "bark": "train", "done": _trained}]
		"chat":
			var friend = sim.pick_chat_partner(self)
			if friend == null:
				return []
			var near: Vector2i = friend.tile + Vector2i(1, 0)
			if not map.walkable(near):
				near = friend.tile
			return [{"walk": near, "text": "Looking for %s to chat" % friend.short_name()},
				{"act": "chat", "mins": 10.0, "text": "Chatting with %s" % friend.short_name(),
					"done": Callable(sim, "chat_finished").bind(self, friend)}]
		"board":
			var spot: Vector2i = TempleMap.BOARD_FRONT + Vector2i(rng.randi_range(-2, 2), rng.randi_range(0, 1))
			if not map.walkable(spot):
				spot = TempleMap.BOARD_FRONT
			return [{"walk": spot, "text": "Going to read the notice board"},
				{"act": "read", "mins": 5.0, "text": "Reading the notice board", "bark": "board",
					"done": Callable(sim, "read_board").bind(self)}]
		"well":
			return [{"walk": TempleMap.WELL_SIDE, "text": "Walking to the well"},
				{"act": "sit", "mins": 20.0, "text": "Sitting by the well", "bark": "well", "done": _rested}]
		"wander":
			return [{"walk": map.random_courtyard_tile(rng), "text": "Strolling the courtyard"},
				{"act": "look", "mins": 5.0, "text": "Looking at the clouds"}]
	return []


func _plan_event(ev: Dictionary) -> Array:
	if ev.is_empty():
		return []
	if ev["kind"] == "prayer":
		if role == "prior":
			return [{"walk": TempleMap.PRIOR_SPOT, "text": "Walking to lead prayer"},
				{"act": "lead_prayer", "until": ev["end"], "text": "Leading morning prayer", "done": _finish_prayer.bind(ev)}]
		var c: Vector2i = sim.claim_cushion(self)
		if c.x < 0:
			return []
		prayed_minutes = 0.0
		return [{"walk": c, "text": "Walking to morning prayer"},
			{"act": "pray", "until": ev["end"], "text": "Praying at dawn", "bark": "pray", "done": _finish_prayer.bind(ev)}]
	# Meals: walk to the door, then pick a seat based on who is already sitting where.
	return [{"walk": TempleMap.REFECTORY_ENTRY, "text": "Walking to %s" % ev["name"].to_lower()},
		{"call": _choose_seat.bind(ev)}]


func _choose_seat(ev: Dictionary) -> Array:
	var eat_for := minf(18.0 + 10.0 * rng.randf(), float(ev["end"]) - sim.minute_of_day())
	var s: Vector2i = sim.choose_seat(self)
	if s.x < 0:
		return [{"act": "eat", "mins": eat_for, "text": "Eating standing up (no seats left)", "done": _finish_meal.bind(ev)}]
	return [{"walk": s, "text": "Taking a seat"},
		{"act": "eat", "mins": eat_for, "text": "Eating %s" % ev["name"].to_lower(), "done": _finish_meal.bind(ev)}]


func _plan_dust() -> Array:
	if map.room_avg_dust(duty_room) < 0.08:
		chores_done = true
		bark("dust_done")
		sim.log_event("%s finishes dusting the %s." % [sim.link(self), map.room_name(duty_room)], true)
		return []
	var t: Vector2i = map.dustiest_tile(duty_room, id)
	if t.x < 0:
		return []
	return [{"walk": t, "text": "Off to dust the %s" % map.room_name(duty_room)},
		{"act": "dust", "mins": 6.0 - 3.0 * tv("diligence"), "text": "Dusting the %s" % map.room_name(duty_room),
			"bark": "dust", "done": _dusted.bind(t)}]


# ---------------------------------------------------------------- step callbacks

func _arrive_bed() -> Array:
	sim.check_chest(self)
	return []


func _on_wake() -> void:
	if rng.randf() < 0.4:
		bark("wake")


func _finish_prayer(ev: Dictionary) -> void:
	done_events[ev["id"]] = true
	_release_spots()
	if role != "prior":
		sim.grant_fortune(self, prayed_minutes)


func _finish_meal(ev: Dictionary) -> void:
	done_events[ev["id"]] = true
	hunger = 0.0
	mood = minf(1.0, mood + 0.05)
	sim.meal_finished(self)
	_release_spots()


func _finish_cooking(key: String) -> void:
	done_events[key] = true
	hunger = 0.0


func _dusted(t: Vector2i) -> void:
	sim.note_prints_while_dusting(self, t)
	var removed: float = map.dust_area(t, 0.85)
	sim.add_dust_credit(self, removed)


func _slacked() -> void:
	mood = minf(1.0, mood + 0.1)
	energy = minf(1.0, energy + 0.1)
	sim.log_event("%s napped instead of dusting the %s." % [sim.link(self), map.room_name(duty_room)], true)


func _trained() -> void:
	energy = maxf(0.0, energy - 0.05)
	mood = minf(1.0, mood + 0.05)


func _rested() -> void:
	mood = minf(1.0, mood + 0.15)


# ---------------------------------------------------------------- drawing (placeholder art)

func _process(delta: float) -> void:
	var p: Vector2 = map.tile_center(tile)
	if not path.is_empty():
		p = p.lerp(map.tile_center(path[0]), clampf(move_progress, 0.0, 1.0))
	# Spread people on the same tile a little so they don't stack perfectly.
	position = p + Vector2((id % 3) - 1, (id % 2)) * 3.0
	if bark_left > 0.0:
		bark_left -= delta
	queue_redraw()


func _draw() -> void:
	var font := ThemeDB.fallback_font
	if selected:
		draw_arc(Vector2.ZERO, 16, 0, TAU, 24, Color(1, 0.9, 0.2), 2.5)
	draw_circle(Vector2(0, 4), 10, robe)
	draw_circle(Vector2(0, -8), 6.5, skin)
	if role == "prior":
		draw_circle(Vector2(0, -14), 3, Color(0.4, 0.2, 0.1))
	if asleep:
		draw_string(font, Vector2(8, -14), "z z", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.9, 0.9, 1))
	if carrying != null and sim.all_seeing:
		draw_circle(Vector2(9, 6), 3, Color(0.3, 1, 0.5))
	draw_string(font, Vector2(-30, 26), given_name, HORIZONTAL_ALIGNMENT_CENTER, 60, 11, Color(1, 1, 1, 0.9))
	if bark_left > 0.0 and bark_text != "":
		var w := font.get_string_size(bark_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 10
		var r := Rect2(Vector2(-w * 0.5, -40), Vector2(w, 18))
		draw_rect(r, Color(1, 0.98, 0.92, 0.92))
		draw_string(font, r.position + Vector2(5, 13), bark_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.1, 0.08, 0.06))

extends RefCounted
## The Elders: how many a temple has, who they are, and how they police the chores.
##
## Every temple has a different number of Elders (1 to 4, the Prior included). Each extra Elder is a
## cast member (role "elder") who holds a hall and has a STRICTNESS, worked out from their own
## traits: a kind, forgetful Elder lets things slide; a proud, diligent, unforgiving one does not.
##
## Each afternoon, once chores are over, every inspecting Elder walks an inspection round: a few
## stops chosen from today's chore rota (dusted rooms, swept courtyard, water, firewood, the
## refectory supplies, hall jobs). At each stop they look at what was actually done and note who
## owned the job. Then they summon whoever skipped their duty to the board in the courtyard, and
## once there the Elder sentences them. How hard depends on the Elder's strictness, how many times
## the culprit has been caught before, and whether they ignored the summons.
##
## The player is in the cast like anyone else: skip your chore and you can be summoned and punished.

const TITLES := ["Discipline", "Works", "Scripture", "Healing"]
const HALL_FOR := {
	"Discipline": "Hall of Discipline",
	"Works": "Hall of Works",
	"Scripture": "Scripture Pavilion",
	"Healing": "Hall of Healing",
}
const STANCES := {"horse": "Horse Stance", "bow": "Bow Stance", "empty": "Empty Stance"}
const HOLD_MINUTES := 10.0
const DRILL_MINUTES := 35.0
const DRILL_START := 850.0
const MEETING_START := 920.0
const MEETING_END := 955.0
const ROUND_START := 760.0       # after the midday meal
const ROUND_END := 1000.0        # before supper
const SUMMONS_WAIT := 90.0       # minutes a summoned person has before it counts as defiance
const COURT_RANGE := 4           # tiles from the board that count as "standing before the Elder"

const EscortAgendas = preload("res://scripts/elders/escorts.gd")
const Stations = preload("res://scripts/training_stations.gd")
const TRAINING_START := 780.0    # the afternoon training block opens (main.gd ROUTINE): the Elder picks today's drill

var sim
var rng: RandomNumberGenerator
var escorts = null

var elders: Array = []           # every Elder, the Prior first
var info := {}                   # elder id -> {title, strictness, inspects}
var records := {}                # any person id -> {offences, last_day}
var summons := {}                # culprit id -> case Dictionary (see _issue_summons)
var round_state := {}            # elder id -> {start, done, started}
var checked_today := {}          # group key -> true
var inspected_today := 0
var caught_today := 0
var drill := {}
var drill_number := 0
var npc_drill_started := false
var today_drill := {}            # {kind, stance, teacher, why}: what the Elder picked at training time
var drill_history: Array = []    # the kinds drilled on earlier days, oldest first
var drill_rng: RandomNumberGenerator
var meeting := {}
var meeting_opened := false


# ---------------------------------------------------------------- generation

## How many extra Elders (beyond the Prior) a temple has: 0 to 3. A separate RNG keeps the main
## sequence the same for a given seed.
static func extra_count(rng_in: RandomNumberGenerator) -> int:
	var g := RandomNumberGenerator.new()
	g.seed = int(rng_in.seed) ^ 0x0E1DE5
	var r := g.randf()
	if r < 0.25:
		return 0
	if r < 0.6:
		return 1
	if r < 0.88:
		return 2
	return 3


func setup() -> void:
	rng = RandomNumberGenerator.new()
	rng.seed = int(sim.season_seed) ^ 0x57A1C7
	elders.clear()
	info.clear()
	for d in sim.cast:
		if d.role == "prior":
			elders.append(d)
	for d in sim.cast:
		if d.role == "elder":
			elders.append(d)
	var n_extra := elders.size() - 1
	var extra_i := 0
	for d in elders:
		var is_prior: bool = d.role == "prior"
		var title: String = "Prior" if is_prior else TITLES[extra_i % TITLES.size()]
		_set_office(d, title, not is_prior or n_extra == 0)
		if not is_prior:
			extra_i += 1
	if sim.escort_meetings_enabled:
		escorts = EscortAgendas.new()
		escorts.setup(sim)
	_shape_strictness()
	for d in elders:
		info[d.id]["strictness"] = _strictness_of(d)


## The hand-made player joins after the NPC offices have been assigned.
func register_player_elder(d) -> void:
	var title: String = TITLES[(elders.size() - 1) % TITLES.size()]
	elders.append(d)
	_set_office(d, title, true)
	info[d.id]["strictness"] = _strictness_of(d)


func _set_office(d, title: String, inspects: bool) -> void:
	d.rank = "Elder"
	if d.role == "elder":
		d.hall = "%s (Elder of %s)" % [HALL_FOR[title], title]
		d.honorific = "Elder"
	info[d.id] = {"title": title, "strictness": 0.0, "inspects": inspects}


## Make sure a temple with several Elders has a spread: not all strict, not all soft.
func _shape_strictness() -> void:
	var order: Array = elders.duplicate()
	Seeded.shuffle(order, sim.rng)
	var kinds := ["strict", "gentle", "fair", "harsh"]
	for i in order.size():
		var d = order[i]
		if d.role == "prior":
			continue   # the Prior is whoever they were generated as
		if not d.custom.is_empty():
			continue   # a hand-made Elder is exactly as made (game_setup.gd)
		match kinds[i % kinds.size()]:
			"strict":
				d.traits["diligence"] = maxf(d.traits["diligence"], 0.65)
				d.traits["kindness"] = minf(d.traits["kindness"], 0.4)
			"gentle":
				d.traits["kindness"] = maxf(d.traits["kindness"], 0.7)
				d.traits["temper"] = minf(d.traits["temper"], 0.4)
			"harsh":
				d.traits["kindness"] = minf(d.traits["kindness"], 0.2)
				d.traits["temper"] = maxf(d.traits["temper"], 0.65)
				d.traits["pride"] = maxf(d.traits["pride"], 0.6)
			_:
				pass


## 0 (lets everything slide) to 1 (cannot bear a dirty shelf).
func _strictness_of(d) -> float:
	var s: float = 0.30 * (1.0 - d.tv("kindness")) + 0.22 * d.tv("diligence") + 0.18 * d.tv("honesty") \
		+ 0.15 * d.tv("temper") + 0.15 * d.tv("pride")
	return clampf((s - 0.15) / 0.65, 0.0, 1.0)


func strictness(d) -> float:
	return float(info[d.id]["strictness"]) if info.has(d.id) else 0.0


func strictness_word(d) -> String:
	var s: float = strictness(d)
	if s < 0.3:
		return "lenient"
	if s < 0.55:
		return "even-handed"
	if s < 0.78:
		return "strict"
	return "harsh"


func is_elder(d) -> bool:
	return info.has(d.id)


func title_of(d) -> String:
	if not info.has(d.id):
		return ""
	var t: String = info[d.id]["title"]
	return "Prior" if t == "Prior" else "Elder of %s" % t


## The line that goes in a person's inspect panel.
func describe_line(d) -> String:
	if is_elder(d):
		return "[b]Office:[/b] %s, %s%s\n" % [title_of(d), strictness_word(d), "; walks inspection rounds" if bool(info[d.id]["inspects"]) else ""]
	var r: Dictionary = records.get(d.id, {})
	var n: int = int(r.get("offences", 0))
	if n > 0:
		return "[b]Caught skipping duty:[/b] %d time%s\n" % [n, "" if n == 1 else "s"]
	return ""


## For the temple overview page.
func roster_text() -> String:
	var s := "\n[b]The Elders (%d)[/b]\n" % elders.size()
	for d in elders:
		s += "  %s, %s: %s%s\n" % [d.full_title(), title_of(d), strictness_word(d), "" if bool(info[d.id]["inspects"]) else " (leads the temple, does not walk rounds)"]
	s += "Elders inspect the chores each afternoon. Whoever skipped their duty is summoned and disciplined; stricter Elders punish harder.\n"
	return s


func announce() -> void:
	var names: Array = []
	for d in elders:
		names.append("%s (%s, %s)" % [sim.link(d), title_of(d), strictness_word(d)])
	var word := "One Elder governs" if elders.size() == 1 else "%d Elders govern" % elders.size()
	sim.log_event("%s this temple: %s. They inspect the chores each afternoon." % [word, ", ".join(PackedStringArray(names))], true)


# ---------------------------------------------------------------- daily rhythm

func new_day() -> void:
	drill.clear()
	today_drill = {}
	npc_drill_started = false
	meeting_opened = false
	if escorts != null:
		escorts.new_day()
	meeting = {"id": "elder_meeting", "kind": "elder_meeting", "name": "Elders' meeting",
		"start": MEETING_START, "end": MEETING_END, "room": "elders_court"}
	if sim.elder_duties_enabled:
		sim.events_today.append(meeting)
	checked_today.clear()
	round_state.clear()
	inspected_today = 0
	caught_today = 0
	var slot := 0
	for d in elders:
		if not bool(info[d.id]["inspects"]):
			continue
		round_state[d.id] = {"start": ROUND_START + 18.0 * slot + rng.randf_range(0.0, 10.0), "done": false}
		slot += 1
	# Anyone still unjudged from yesterday is dropped; the record of the offence stays.
	summons.clear()


func step(_m: float) -> void:
	if not drill.is_empty() and not drill_active():
		drill.clear()
	if today_drill.is_empty() and stations_on() and sim.elder_duties_enabled and sim.season.state == "living" \
			and sim.minute_of_day() >= TRAINING_START and sim.minute_of_day() < DRILL_START + 22.0:
		decide_today()
	if sim.elder_duties_enabled and not meeting_opened and sim.minute_of_day() >= MEETING_START and sim.minute_of_day() < MEETING_END:
		for elder in elders:
			if available(elder) and sim.map.room_at(elder.tile) == "elders_court":
				meeting_opened = true
				elder.say("Elders, let us hear the temple's business.")
				sim.log_event("The Elders' meeting opens in the Elders' Court.", true)
				break
	if escorts != null:
		escorts.step()
	# Defiance: a summons nobody answered by the deadline is judged in absentia.
	var late: Array = []
	for cid in summons.keys():
		var c: Dictionary = summons[cid]
		if sim.total_minutes >= float(c["deadline"]) and not bool(c["judged"]):
			late.append(c)
	for c in late:
		var culprit = sim.by_id[c["culprit"]]
		var elder = sim.by_id[c["elder"]]
		if excused(culprit):
			c["judged"] = true   # could not come: Down, sick or away. Let it go.
			continue
		_sentence(elder, culprit, c, true)


# ---------------------------------------------------------------- the AI hooks (disciple.gd)

func candidates_for(d, m: float, night: bool) -> Array:
	var c: Array = []
	if night or d.asleep or d.is_down():
		return c
	if escorts != null and escorts.should_muster(d):
		c.append({"key": "elders:escort_gate", "score": 1.23})
	if sim.elder_duties_enabled and is_elder(d) and m >= MEETING_START - 25.0 and m < MEETING_END - 4.0:
		c.append({"key": "elders:meeting", "score": 1.07})
	if drill_active() and d.id == drill["teacher"]:
		c.append({"key": "elders:call_drill", "score": 1.03})
	if sim.elder_duties_enabled and not npc_drill_started and m >= DRILL_START - 18.0 and m < DRILL_START + 22.0 and d == drill_teacher():
		c.append({"key": "elders:call_drill", "score": 1.03})
	if not is_elder(d) and drill_active() and not drill["completed"].has(d.id):
		var holding: bool = d.goal_key == "elders:join_drill" and d.activity == "train"
		if holding or can_join_drill(d):
			c.append({"key": "elders:join_drill", "score": 0.95 + 0.18 * d.tv("diligence")})
	if round_state.has(d.id):
		var st: Dictionary = round_state[d.id]
		if not bool(st["done"]) and m >= float(st["start"]) and m < ROUND_END:
			c.append({"key": "elders:round", "score": 1.0})
	if is_elder(d) and not _open_cases_of(d).is_empty():
		c.append({"key": "elders:court", "score": 1.06})
	if summons.has(d.id) and not bool(summons[d.id]["judged"]):
		c.append({"key": "elders:summoned", "score": 1.12})
	return c


func make_plan(d, key: String) -> Array:
	match key:
		"elders:meeting":
			return meeting_plan(d)
		"elders:escort_gate":
			return escorts.muster_plan(d)
		"elders:call_drill":
			if drill_active() and d.id == drill["teacher"]:
				return [{"act": "lead_drill", "mins": float(drill["end"]) - sim.total_minutes,
					"text": "Leading the yard drill"}]
			var kind := today_kind()
			var spot := drill_spot(d, kind)
			if spot.x < 0:
				return []
			return [{"walk": spot, "text": "Walking to lead the drill at %s" % Stations.name_of(kind)},
				{"act": "wait_drill", "until": DRILL_START, "text": "Waiting for the yard drill",
					"done": _npc_call_drill.bind(d)}]
		"elders:join_drill":
			var spot := drill_spot(d, drill_kind())
			if spot.x < 0:
				return []
			return [{"walk": spot, "text": "Going to join the yard drill"}, {"call": _begin_drill_hold.bind(d)}]
		"elders:round":
			return _plan_round(d)
		"elders:court":
			return [{"walk": _court_tile(0), "text": "Taking a seat at the board to hear cases"},
				{"act": "court", "mins": 12.0, "text": "Sitting in judgement", "done": _hold_court.bind(d)}]
		"elders:summoned":
			var idx: int = int(summons[d.id]["slot"])
			return [{"walk": _court_tile(idx + 1), "text": "Summoned by %s" % sim.by_id[summons[d.id]["elder"]].full_title()},
				{"call": _await_judgement.bind(d)}]
	return []


func available(d) -> bool:
	return d != null and not d.dead and not d.gone and not d.is_down() and d.fight == null


func meeting_plan(d) -> Array:
	if not sim.elder_duties_enabled or not is_elder(d) or not available(d):
		return []
	var spot := _room_spot("elders_court")
	return [{"walk": spot, "text": "Going to the Elders' meeting"},
		{"act": "elder_meeting", "until": MEETING_END, "text": "Attending the Elders' meeting"}]


## Where to stand for the drill: a free tile of today's station (the Elder: beside it).
func drill_spot(d, kind: String) -> Vector2i:
	if not stations_on():
		return yard_spot(d)
	if is_elder(d):
		return Stations.lead_spot(sim, kind, d)
	return Stations.free_spot(sim, kind, d.tile, d)


func yard_spot(d) -> Vector2i:
	var best := Vector2i(-1, -1)
	var distance := INF
	for spot in sim.map.training_spots:
		var cost: float = d.tile.distance_squared_to(spot)
		if cost < distance and (spot == d.tile or not sim.map.find_path(d.tile, spot).is_empty()):
			best = spot
			distance = cost
	return best


func drill_teacher():
	for d in elders:
		if available(d) and d.get("controlled") != true and not d.asleep:
			return d
	return null


func drill_active() -> bool:
	if drill.is_empty() or sim.total_minutes >= float(drill["end"]) or sim.combat.beast_active():
		return false
	var teacher = sim.by_id.get(drill["teacher"])
	return available(teacher) and not teacher.asleep and Stations.is_at(sim.map, teacher.tile, drill_kind())


func can_join_drill(d) -> bool:
	return drill_active() and available(d) and not d.asleep and sim.total_minutes + HOLD_MINUTES < float(drill["end"])


## Training stations round the grounds (training_stations.gd); off on saves made before them.
func stations_on() -> bool:
	return sim.get("training_stations_enabled") == true


## Training time: the Elder who will lead the drill decides what everyone trains at today, says
## so, and pins it on the board. Whoever trains there while the Elder leads the drill gets the bonus.
func decide_today() -> void:
	var teacher = drill_teacher()
	if teacher == null:
		return
	if drill_rng == null:
		drill_rng = RandomNumberGenerator.new()
		drill_rng.seed = hash([int(sim.season_seed), "elder drills"])
	var pick: Dictionary = Stations.choose_drill(sim, teacher, drill_history, drill_rng)
	if pick.is_empty():
		return
	today_drill = pick
	today_drill["teacher"] = teacher.id
	drill_history.append(pick["kind"])
	var what := drill_label(pick["kind"], pick["stance"])
	teacher.say(str(Stations.KINDS[pick["kind"]]["call"]))
	sim.log_event("[b]Today's training:[/b] %s chooses %s, because %s. Train there while the Elder leads the drill (from %s) for a bonus." \
		% [sim.link(teacher), what, pick["why"], _clock(DRILL_START)], true)
	if sim.get("notices") != null:
		sim.notices.append({"kind": "progress", "title": "TODAY'S TRAINING", "by": teacher.full_title(),
			"text": "Today all disciples train at %s. %s leads the drill from %s.\nWho trains there under the Elder's eye learns faster and earns merit." \
				% [what, teacher.short_name(), _clock(DRILL_START)], "expires": sim.day() + 1})
		sim.notices_version += 1


func _clock(minute: float) -> String:
	return "%d:%02d" % [int(minute) / 60, int(minute) % 60]


## "the wooden dummies", or "Bow Stance on the stance ground".
func drill_label(kind: String, stance: String) -> String:
	if kind == "stances" and STANCES.has(stance):
		return "%s on the stance ground" % STANCES[stance]
	return Stations.name_of(kind)


## The kind of station the day's drill is at ("stances" until an Elder picks otherwise).
func today_kind() -> String:
	return str(today_drill.get("kind", "stances"))


func _npc_call_drill(d) -> void:
	if d != drill_teacher() or npc_drill_started:
		return
	if not today_drill.is_empty():
		call_drill(d, today_drill["stance"] if today_drill["kind"] == "stances" else today_drill["kind"])
		return
	var ids := STANCES.keys()
	call_drill(d, ids[(sim.day() - 1) % ids.size()])


## Call a drill: a stance ("horse", "bow", "empty") on the stance ground, or a station kind
## ("dummy", "posts", "stones"). The Elder has to be standing at it.
func call_drill(d, what: String) -> bool:
	var kind := "stances" if STANCES.has(what) else what
	var stance: String = what if STANCES.has(what) else str(Stations.KINDS.get(kind, {}).get("pose", ""))
	if not sim.elder_duties_enabled or not is_elder(d) or not available(d) or d.asleep \
		or not Stations.KINDS.has(kind) or not Stations.is_at(sim.map, d.tile, kind) \
		or drill_active() or sim.combat.beast_active() or sim.season.state != "living":
		return false
	drill_number += 1
	npc_drill_started = true
	drill = {"id": drill_number, "teacher": d.id, "stance": stance, "kind": kind,
		"end": sim.total_minutes + DRILL_MINUTES, "completed": {}}
	if kind == "stances":
		d.say("%s. Hold it steady!" % STANCES[stance])
		sim.log_event("%s calls %s in the Training Yard." % [sim.link(d), STANCES[stance]], true)
	else:
		d.say(str(Stations.KINDS[kind]["call"]))
		sim.log_event("%s leads a drill at %s." % [sim.link(d), Stations.name_of(kind)], true)
	if d.get("controlled") != true:
		d.plan = [{"act": "lead_drill", "mins": DRILL_MINUTES, "text": "Leading the drill at %s" % Stations.name_of(kind)}]
	return true


func drill_kind() -> String:
	return str(drill.get("kind", "stances"))


## Training at the drill's station, in its stance, while the Elder leads it: the bonus applies.
func under_drill(d) -> bool:
	if not drill_active() or d.id == drill["teacher"] or d.activity != "train":
		return false
	var kind := drill_kind()
	if str(d.train_kind) != kind:
		return false
	if kind == "stances" and d.held_stance != drill["stance"]:
		return false
	return Stations.kind_at(sim.map, d.tile) == kind


func _begin_drill_hold(d) -> Array:
	if not can_join_drill(d) or Stations.kind_at(sim.map, d.tile) != drill_kind():
		return []
	return [station_step(d, drill_kind(), drill["stance"])]


func stance_step(d, stance: String) -> Dictionary:
	return station_step(d, "stances", stance)


## One set at a station: a held stance, a round on the dummy, a turn on the posts, a set of lifts.
## A set that matches the Elder's drill is a short one that counts for the drill reward.
func station_step(d, kind: String, stance: String = "") -> Dictionary:
	var info_k: Dictionary = Stations.KINDS.get(kind, Stations.KINDS["stances"])
	if stance == "":
		stance = str(info_k["pose"])
	var call_id := -1
	if can_join_drill(d) and d.id != drill["teacher"] and kind == drill_kind() \
		and (kind != "stances" or stance == drill["stance"]) and not drill["completed"].has(d.id):
		call_id = int(drill["id"])
	var text: String = "Practising %s" % STANCES[stance] if kind == "stances" and STANCES.has(stance) else str(info_k["text"])
	var step := {"act": "train", "mins": HOLD_MINUTES if call_id >= 0 else 30.0, "stance": stance, "station": kind,
		"text": text, "done": _finish_stance.bind(d, stance, call_id, kind)}
	var face: Vector2i = Stations.face_of(sim.map, d.tile)
	if face.x >= 0:
		step["face"] = face
	elif call_id >= 0:
		var teacher = sim.by_id.get(drill.teacher)
		if teacher != null and sim.map.in_view(d.tile, teacher.tile):
			step["face_who"] = teacher
	return step


func _finish_stance(d, stance: String, call_id: int, kind: String = "stances") -> void:
	d._trained()
	if call_id < 0 or not drill_active() or call_id != drill["id"] or kind != drill_kind() \
		or (kind == "stances" and stance != drill["stance"]) \
		or not available(d) or Stations.kind_at(sim.map, d.tile) != kind or drill["completed"].has(d.id):
		return
	drill["completed"][d.id] = true
	d.merit += 1.0
	sim.cultivation.practise(d, str(Stations.KINDS[kind]["primary"]), 0.035)
	if kind == "stances":
		sim.log_event("%s completes the %s drill." % [sim.link(d), STANCES[stance]], true)
	else:
		sim.log_event("%s completes the drill at %s." % [sim.link(d), Stations.name_of(kind)], true)


func _court_tile(slot: int) -> Vector2i:
	var base: Vector2i = sim.map.BOARD_FRONT
	var t: Vector2i = base + Vector2i((slot % 3) - 1, 1 + slot / 3)
	return t if sim.map.walkable(t) else base


func _await_judgement(d) -> Array:
	if not summons.has(d.id):
		return []
	var c: Dictionary = summons[d.id]
	if bool(c["judged"]):
		return []
	return [{"act": "wait", "mins": 5.0, "text": "Standing before the Elder, eyes down"}, {"call": _await_judgement.bind(d)}]


func _open_cases_of(elder) -> Array:
	var out: Array = []
	for cid in summons.keys():
		var c: Dictionary = summons[cid]
		if c["elder"] == elder.id and not bool(c["judged"]):
			out.append(c)
	return out


# ---------------------------------------------------------------- inspection round

## Every chore group that exists today: who owns it, where it is, how to tell it was done.
func _groups() -> Array:
	var gs: Array = []
	var dust_rooms := {}
	var jobs := {}
	for d in sim.cast:
		if is_elder(d) or d.job == "":
			continue
		if d.job == "dust":
			if d.duty_room != "":
				if not dust_rooms.has(d.duty_room):
					dust_rooms[d.duty_room] = []
				dust_rooms[d.duty_room].append(d)
		else:
			if not jobs.has(d.job):
				jobs[d.job] = []
			jobs[d.job].append(d)
	for room in dust_rooms.keys():
		gs.append({"key": "dust:" + room, "kind": "dust", "room": room, "members": dust_rooms[room],
			"tile": _room_spot(room), "label": sim.map.room_name(room)})
	for job in jobs.keys():
		gs.append({"key": "job:" + job, "kind": "job", "job": job, "members": jobs[job],
			"tile": _job_spot(job), "label": sim.progression.JOBS[job]["name"].to_lower()})
	# The refectory's water and firewood rota (kitchen.gd).
	var rota: Dictionary = sim.kitchen.rota
	var holders: Array = []
	for chore in ["water", "wood"]:
		if rota.has(chore) and sim.by_id.has(rota[chore]):
			holders.append({"chore": chore, "who": sim.by_id[rota[chore]]})
	if not holders.is_empty():
		gs.append({"key": "supply", "kind": "supply", "holders": holders, "members": [],
			"tile": _room_spot("refectory"), "label": "the refectory stores"})
	return gs


func _room_spot(room: String) -> Vector2i:
	if not sim.map.rooms.has(room):
		return sim.map.BOARD_FRONT
	var r: Rect2i = sim.map.rooms[room]["rect"]
	var c: Vector2i = r.get_center()
	if sim.map.walkable(c):
		return c
	for _i in 30:
		var t := Vector2i(rng.randi_range(r.position.x + 1, r.end.x - 2), rng.randi_range(r.position.y + 1, r.end.y - 2))
		if sim.map.walkable(t):
			return t
	return sim.map.BOARD_FRONT


func _job_spot(job: String) -> Vector2i:
	match job:
		"sweep":
			return sim.map.BOARD_FRONT
		"water":
			return sim.map.WELL_SIDE
		"wood":
			return _room_spot("woodshed")
		"kitchen":
			return _room_spot("refectory")
	return sim.map.BOARD_FRONT


func can_inspect_now(elder) -> bool:
	var round: Dictionary = round_state.get(elder.id, {})
	var m: float = sim.minute_of_day()
	return available(elder) and not round.is_empty() and not round["done"] \
		and m >= float(round["start"]) and m < ROUND_END


func can_hear_summons(elder) -> bool:
	return available(elder) and is_elder(elder) and not _open_cases_of(elder).is_empty()


func _plan_round(elder) -> Array:
	var st: Dictionary = round_state.get(elder.id, {})
	if st.is_empty() or bool(st["done"]):
		return []
	st["done"] = true
	var groups: Array = _groups()
	groups = groups.filter(func(g): return not checked_today.has(g["key"]))
	Seeded.shuffle(groups, sim.rng)
	var n_stops: int = clampi(2 + int(round(strictness(elder) * 3.0)), 2, 5)
	var plan: Array = [{"call": _begin_round.bind(elder)}]
	var findings: Array = []
	for i in mini(n_stops, groups.size()):
		var g: Dictionary = groups[i]
		checked_today[g["key"]] = true
		plan.append({"walk": g["tile"], "text": "Inspecting %s" % g["label"]})
		plan.append({"act": "inspect", "mins": 4.0, "text": "Inspecting %s, running a finger along the shelf" % g["label"],
			"done": _inspect_stop.bind(elder, g, findings)})
	plan.append({"call": _finish_round.bind(elder, findings)})
	return plan


func _begin_round(elder) -> Array:
	sim.log_event("%s sets out on an inspection round of the chores." % sim.link(elder), true)
	elder.say("Chores are not finished because the broom is tired. We will see.")
	return []


func _inspect_stop(elder, g: Dictionary, findings: Array) -> void:
	inspected_today += 1
	var guilty: Array = []   # {who, why}
	match g["kind"]:
		"dust":
			for d in g["members"]:
				if not d.chores_done and not excused(d):
					guilty.append({"who": d, "why": "did not dust the %s" % g["label"]})
		"job":
			for d in g["members"]:
				if not d.chores_done and not excused(d):
					guilty.append({"who": d, "why": "left %s unfinished" % g["label"]})
		"supply":
			for h in g["holders"]:
				if not sim.kitchen.supply_done.get(h["chore"], false) and not excused(h["who"]):
					var what: String = "the firewood was not chopped" if h["chore"] == "wood" else "the water vat was not filled"
					guilty.append({"who": h["who"], "why": what})
	if guilty.is_empty():
		sim.log_event("%s inspects %s and finds it in good order." % [sim.link(elder), g["label"]], true)
		return
	var first = guilty[0]
	sim.log_event("%s inspects %s: [b]%s[/b]. That was %s's duty." % [sim.link(elder), g["label"], _complaint(g, first["why"]), sim.link(first["who"])], true)
	for gu in guilty:
		findings.append({"who": gu["who"], "why": gu["why"]})


## Nobody is punished for a chore they could not do: away in the Reflection Cave, Down, sick, or
## out of the temple. The Elder notes it and moves on.
func excused(d) -> bool:
	if d == null:
		return true
	if bool(d.get("gone")) or bool(d.get("dead")) or d.is_down() or not sim.cast.has(d):
		return true
	var od = sim.get("outdoors")
	if od != null and od.get("medicine") != null and od.medicine.is_sick(d):
		return true
	return false


func _complaint(g: Dictionary, why: String) -> String:
	match g["kind"]:
		"dust":
			return "dust lies thick, the room was not dusted"
		"supply":
			return why
	return "the work is plainly unfinished"


func _finish_round(elder, findings: Array) -> Array:
	var seen := {}
	var cases: Array = []
	for f in findings:
		var who = f["who"]
		if seen.has(who.id) or summons.has(who.id):
			continue
		seen[who.id] = true
		cases.append(f)
	if cases.is_empty():
		sim.log_event("%s finishes the round with nothing to punish." % sim.link(elder), true)
		return []
	var slot := 0
	for f in cases:
		_issue_summons(elder, f["who"], f["why"], slot)
		slot += 1
	caught_today += cases.size()
	var names: Array = []
	for f in cases:
		names.append(sim.link(f["who"]))
	sim.log_event("%s summons %s to the courtyard board." % [sim.link(elder), ", ".join(PackedStringArray(names))], true)
	elder.say("Whoever did not do their duty: to the board. Now.")
	return []


## Someone died. An Elder leaves the roster; if it was the Prior, the senior Elder takes the seat.
func on_death(d) -> void:
	summons.erase(d.id)
	if not elders.has(d):
		return
	elders.erase(d)
	if d.role == "prior":
		var next = null
		for e in elders:
			if not e.dead and (next == null or e.age > next.age):
				next = e
		if next != null:
			next.role = "prior"
			next.hall = "Abbot's Pavilion (the Prior)"
			elders.erase(next)
			elders.insert(0, next)
			sim.log_event("[b]%s is now Prior of the temple.[/b] The bell is rung nine times." % sim.link(next), true)


## Public: summon someone for an offence seen outside the chore round (e.g. smashing the temple).
## extra raises the severity of the sentence. Returns false if nobody can judge or they're excused.
func summon(culprit, why: String, extra := 0.0) -> bool:
	if culprit == null or summons.has(culprit.id) or excused(culprit) or culprit.role in ["elder", "prior"]:
		return false
	var pool: Array = elders.filter(func(e): return not e.gone and not e.dead and not e.is_down() and e != culprit)
	if pool.is_empty():
		return false
	var elder = pool[0]
	_issue_summons(elder, culprit, why, summons.size())
	summons[culprit.id]["extra"] = extra
	sim.log_event("%s summons %s to the courtyard board: they %s." % [sim.link(elder), sim.link(culprit), why], true)
	return true


func _issue_summons(elder, culprit, why: String, slot: int) -> void:
	summons[culprit.id] = {"culprit": culprit.id, "elder": elder.id, "why": why, "slot": slot,
		"issued": sim.total_minutes, "deadline": sim.total_minutes + SUMMONS_WAIT, "judged": false}
	culprit.add_memory("%s summoned me because I %s." % [elder.short_name(), why], 0.7)
	if culprit.mind != null:
		culprit.say("Aiya. The Elder is looking for me.")
	if _is_controlled_player(culprit):
		sim.log_event("[b]%s summons you[/b] for failing your duty (you %s). Stand before the board in the courtyard within %d minutes, or it will be worse." % [sim.link(elder), why, int(SUMMONS_WAIT)], true)


func _is_controlled_player(d) -> bool:
	return d.get("controlled") == true


# ---------------------------------------------------------------- judgement

func _hold_court(elder) -> void:
	for c in _open_cases_of(elder):
		var culprit = sim.by_id[c["culprit"]]
		var d: int = absi(culprit.tile.x - sim.map.BOARD_FRONT.x) + absi(culprit.tile.y - sim.map.BOARD_FRONT.y)
		if d <= COURT_RANGE and not culprit.is_down():
			_sentence(elder, culprit, c, false)


## Pick and apply the punishment. Severity runs from a warning to a caning.
func _sentence(elder, culprit, c: Dictionary, defied: bool) -> void:
	if bool(c["judged"]):
		return
	c["judged"] = true
	var rec: Dictionary = records.get(culprit.id, {"offences": 0, "last_day": 0})
	var prior_offences: int = int(rec["offences"])
	var s: float = strictness(elder)
	var sev: float = 0.7 * s + 0.12 * float(prior_offences) + (0.2 if defied else 0.0) + float(c.get("extra", 0.0)) + rng.randf_range(-0.08, 0.08)
	rec["offences"] = prior_offences + 1
	rec["last_day"] = sim.day()
	records[culprit.id] = rec

	var verdict := ""
	var is_player: bool = _is_controlled_player(culprit)
	var steps: Array = []
	if sev < 0.3:
		verdict = "a stern warning"
		culprit.merit = maxf(0.0, culprit.merit - 0.5)
	elif sev < 0.5:
		verdict = "kneeling in the courtyard for half an hour"
		culprit.merit = maxf(0.0, culprit.merit - 1.0)
		steps.append({"act": "kneel", "mins": 30.0, "text": "Kneeling in penance before the board"})
	elif sev < 0.7:
		verdict = "an hour of scrubbing the courtyard flagstones"
		culprit.merit = maxf(0.0, culprit.merit - 2.0)
		steps.append({"act": "job", "mins": 60.0, "text": "Scrubbing the flagstones as penance"})
	elif sev < 0.9:
		verdict = "no supper, and kneeling until the lamps are lit"
		culprit.merit = maxf(0.0, culprit.merit - 3.0)
		culprit.attending["supper"] = false
		steps.append({"act": "kneel", "mins": 45.0, "text": "Kneeling in penance, stomach complaining"})
	else:
		verdict = "the bamboo rod, then no supper"
		culprit.merit = maxf(0.0, culprit.merit - 4.0)
		culprit.attending["supper"] = false
		culprit.take_hit("bruise", rng.randf_range(0.10, 0.22))
		steps.append({"act": "sit", "mins": 30.0, "text": "Sitting very carefully after the rod"})

	var tail := " (ignored the summons)" if defied else (" (not the first time)" if prior_offences > 0 else "")
	var offence: String = "because they %s" % c["why"] if c.has("extra") else "for failing duty"
	sim.log_event("%s sentences %s %s: [b]%s[/b]%s." % [sim.link(elder), sim.link(culprit), offence, verdict, tail], true)
	elder.say(_elder_line(s))
	culprit.mood = clampf(culprit.mood - 0.15 - 0.3 * minf(sev, 1.0), -1.0, 1.0)
	culprit.face = culprit.face - 0.1 - 0.2 * minf(sev, 1.0)
	culprit.add_memory("%s punished me: %s." % [elder.short_name(), verdict], 0.6 + 0.3 * minf(sev, 1.0))
	if sev >= 0.5:
		culprit.add_grudge(elder, 0.1 + 0.2 * minf(sev, 1.0), "punished me harshly")
	if culprit.tv("diligence") > 0.6 and sev < 0.5:
		culprit.say("Fair. Is my fault.")
	if is_player:
		# The player keeps control of their feet; the punishment is a timed action if they are free.
		if not steps.is_empty() and not culprit.is_busy():
			var st: Dictionary = steps[0]
			culprit._start(st["act"], float(st["mins"]), st["text"], Callable())
	elif not steps.is_empty():
		culprit.plan = steps + culprit.plan


func _elder_line(s: float) -> String:
	if s < 0.3:
		return "Next time, please. I am too old for this."
	if s < 0.55:
		return "Duty is duty. Remember it."
	if s < 0.78:
		return "A clean temple is a clean mind. Yours is not."
	return "Idle hands break first. Mine will not."

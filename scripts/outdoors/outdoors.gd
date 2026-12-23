extends Node2D
## The world outside and the Hall of Healing: owns the weather, the garden and medicine,
## adds the Medicine Hall and the garden beds to the map, gives disciples their outdoor and
## healing goals, and draws the garden, the hall's furniture and lying snow and puddles.
##
## main.gd creates one of these as `outdoors` (and exposes `weather`). disciple.gd asks it
## for extra goal candidates (keys starting "w:") and their plans.

const Weather = preload("res://scripts/outdoors/weather.gd")
const Garden = preload("res://scripts/outdoors/garden.gd")
const Medicine = preload("res://scripts/outdoors/medicine.gd")
const WeatherFx = preload("res://scripts/outdoors/weather_fx.gd")
const TempleMap = preload("res://scripts/temple_map.gd")
const Tiles = preload("res://scripts/render/vectoraith_tiles.gd")

const HALL_SIZE := Vector2i(9, 7)
const HALL_FLOOR := Color(0.44, 0.38, 0.30)
const SOIL := Color(0.36, 0.26, 0.17)
const SOIL_DRY := Color(0.50, 0.40, 0.28)

var sim
var map
var weather
var garden
var medicine
var fx
var rng := RandomNumberGenerator.new()

var hall_rect := Rect2i()
var hall_door := Vector2i(-1, -1)
var cots: Array = []
var cot_occ := {}                 # Vector2i -> disciple id
var social_care := {}              # patient id -> {speaker, doctor, state, until}
var care_requests := {}           # disciple id -> Medicine Hall cot
var cabinet := Vector2i(-1, -1)
var furnace := Vector2i(-1, -1)
var brew_spot := Vector2i(-1, -1)
var furnace_spot := Vector2i(-1, -1)
var doc_spot := Vector2i(-1, -1)
var garden_rect := Rect2i()
var plot_tiles: Array = []
var physician_id := -1
var gardener_id := -1
var refined_day := -1
var _redraw := 0.0


func setup(s) -> void:
	sim = s
	map = s.map
	rng.seed = int(s.season_seed) * 7919 + 17
	weather = Weather.new()
	weather.setup(s, rng.randi())
	var hall: Dictionary = map.rooms.get("medicine_hall", {})
	if hall.has("medicine"):
		_use_medicine_hall(hall)
	else:
		_carve_hall()
	_lay_garden()
	garden = Garden.new()
	garden.setup(s, rng, plot_tiles, garden_rect)
	medicine = Medicine.new()
	medicine.setup(s, rng)
	_pick_staff()
	var env = s.get("env")
	if env != null and env.has_method("rebuild_rooms"):
		env.rebuild_rooms()
	fx = WeatherFx.new()
	fx.outdoors = self
	s.add_child(fx)
	weather.new_day()


func _use_medicine_hall(hall: Dictionary) -> void:
	hall_rect = hall["rect"]
	hall_door = hall["doors"][0]
	var fixtures: Dictionary = hall["medicine"]
	cots = fixtures["cots"].duplicate()
	cabinet = fixtures["cabinet"]
	furnace = fixtures["furnace"]
	brew_spot = fixtures["brew"]
	furnace_spot = fixtures["refine"]
	doc_spot = fixtures["physician"]


func has_hall() -> bool:
	return hall_rect.size.x > 0


# ---------------------------------------------------------------- building the hall and the garden

func _fixed_spots() -> Array:
	return [map.BOARD_FRONT, map.WELL_SIDE, map.COOK_SPOT, map.REFECTORY_ENTRY,
		map.HIDE_SPOT, map.NAP_SPOT, map.PRIOR_SPOT, map.INCENSE_SPOT]


func _free_tile(t: Vector2i, allow_trees: bool) -> bool:
	if not map.in_bounds(t):
		return false
	if map.room_at(t) != "courtyard":
		return false
	var obj: String = map.objects.get(t, "")
	if obj != "" and not (allow_trees and obj == "tree"):
		return false
	if map.kind[map.idx(t)] != TempleMap.GROUND and obj != "tree":
		return false
	if t in map.training_spots or t in _fixed_spots():
		return false
	return true


func _is_border(t: Vector2i) -> bool:
	return t.x == 0 or t.y == 0 or t.x == TempleMap.W - 1 or t.y == TempleMap.H - 1


## A rectangle of free courtyard with a walkable ring around it (the map border also counts).
func _rect_fits(r: Rect2i, allow_trees: bool) -> bool:
	var g := r.grow(1)
	for y in range(g.position.y, g.end.y):
		for x in range(g.position.x, g.end.x):
			var t := Vector2i(x, y)
			var inside := r.has_point(t)
			if inside:
				if _is_border(t) or not _free_tile(t, allow_trees):
					return false
			elif not _is_border(t) and not _free_tile(t, allow_trees):
				return false
	# Keep clear of the mountain gate.
	return r.end.y < TempleMap.H - 2


func _carve_hall() -> void:
	var cands: Array = []
	# The temple layout may have kept a plot open for it.
	var plot: Rect2i = map.layout.get("spare_plot", Rect2i())
	if plot.size == HALL_SIZE and _rect_fits(plot, true):
		cands.append([-1000, plot])
	for allow_trees in [false, true]:
		for y in range(1, TempleMap.H - HALL_SIZE.y):
			for x in range(1, TempleMap.W - HALL_SIZE.x):
				var r := Rect2i(Vector2i(x, y), HALL_SIZE)
				if _rect_fits(r, allow_trees):
					# Prefer the edges of the grounds, out of the way of the courtyard.
					var edge := mini(x, TempleMap.W - 1 - r.end.x)
					cands.append([edge * 2 + absi(r.get_center().y - TempleMap.H / 2), r])
		if not cands.is_empty():
			break
	cands.sort_custom(func(a, b): return a[0] < b[0])
	for c in cands.slice(0, 12):
		var r: Rect2i = c[1]
		var saved := _snapshot(r)
		_build_hall(r)
		if _connected():
			hall_rect = r
			return
		_restore(saved)
	push_warning("No room for the Medicine Hall on this map; patients will rest in their beds.")


func _snapshot(r: Rect2i) -> Array:
	var out: Array = []
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var t := Vector2i(x, y)
			out.append([t, map.kind[map.idx(t)], map.room_ids[map.idx(t)], map.objects.get(t, "")])
	return out


func _restore(saved: Array) -> void:
	for e in saved:
		var t: Vector2i = e[0]
		map.kind[map.idx(t)] = e[1]
		map.room_ids[map.idx(t)] = e[2]
		if e[3] != "":
			map.objects[t] = e[3]
		else:
			map.objects.erase(t)
		map.astar.set_point_solid(t, not map.walkable(t))
	map.rooms.erase("medicine_hall")
	cots.clear()


func _build_hall(r: Rect2i) -> void:
	var center := Vector2i(TempleMap.W / 2, TempleMap.H / 2)
	var mid := r.get_center()
	var door: Vector2i
	var dx := center.x - mid.x
	var dy := center.y - mid.y
	if absi(dx) >= absi(dy):
		door = Vector2i(r.position.x if dx < 0 else r.end.x - 1, r.position.y + r.size.y / 2)
	else:
		door = Vector2i(r.position.x + r.size.x / 2, r.position.y if dy < 0 else r.end.y - 1)
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var t := Vector2i(x, y)
			var edge := x == r.position.x or y == r.position.y or x == r.end.x - 1 or y == r.end.y - 1
			map.kind[map.idx(t)] = TempleMap.WALL if edge and t != door else TempleMap.FLOOR
			map.room_ids[map.idx(t)] = "medicine_hall"
			map.objects.erase(t)
	hall_door = door
	map.rooms["medicine_hall"] = {"id": "medicine_hall", "name": "Medicine Hall", "rect": r, "doors": [door], "floor": HALL_FLOOR}
	var inner := r.grow(-1)
	var inside_door := door + Vector2i(signi(mid.x - door.x) if door.x != mid.x and (door.x == r.position.x or door.x == r.end.x - 1) else 0,
		signi(mid.y - door.y) if door.y == r.position.y or door.y == r.end.y - 1 else 0)
	# Cots along the row farthest from the door (or the top row), herb cabinet and furnace on the other.
	var cot_row := inner.position.y if door.y != r.position.y else inner.end.y - 1
	var work_row := inner.end.y - 1 if cot_row == inner.position.y else inner.position.y
	for x in range(inner.position.x, inner.end.x):
		var t := Vector2i(x, cot_row)
		if t != inside_door and cots.size() < 6:
			cots.append(t)
			map.objects[t] = "cot"
	var far_x := inner.end.x - 1 if door.x <= mid.x else inner.position.x
	var step := -1 if far_x == inner.end.x - 1 else 1
	cabinet = Vector2i(far_x, work_row)
	furnace = Vector2i(far_x + step * 2, work_row)
	for t in [cabinet, furnace]:
		if t == inside_door:
			continue
		map.kind[map.idx(t)] = TempleMap.SOLID
		map.objects[t] = "herb_cabinet" if t == cabinet else "pill_furnace"
	var toward := 1 if work_row == inner.position.y else -1
	brew_spot = cabinet + Vector2i(0, toward)
	furnace_spot = furnace + Vector2i(0, toward)
	doc_spot = Vector2i(far_x + step, work_row)
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var t := Vector2i(x, y)
			map.astar.set_point_solid(t, not map.walkable(t))


## Everyone must still be able to reach every door, bed, seat, cushion and fixed spot.
func _connected() -> bool:
	var start: Vector2i = map.BOARD_FRONT
	var seen := {start: true}
	var queue: Array = [start]
	while not queue.is_empty():
		var t: Vector2i = queue.pop_back()
		for off in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = t + off
			if not seen.has(n) and map.walkable(n):
				seen[n] = true
				queue.append(n)
	var need: Array = _fixed_spots() + map.seats + map.cushions + map.training_spots
	for st in map.training_stations:
		need.append_array(st["spots"])
	for b in map.beds:
		need.append(b["tile"])
	for id in map.rooms.keys():
		need.append_array(map.rooms[id]["doors"])
	need.append_array(cots)
	for t in [brew_spot, furnace_spot, doc_spot]:
		if t.x >= 0:
			need.append(t)
	for t in need:
		if map.walkable(t) and not seen.has(t):
			return false
	return true


func _lay_garden() -> void:
	var best = null
	var best_score := INF
	for size in [Vector2i(8, 3), Vector2i(6, 3), Vector2i(4, 3), Vector2i(4, 2)]:
		for y in range(1, TempleMap.H - size.y):
			for x in range(1, TempleMap.W - size.x):
				var r := Rect2i(Vector2i(x, y), size)
				if not _garden_fits(r):
					continue
				var score := Vector2(r.get_center()).distance_to(Vector2(map.WELL)) - float(size.x * size.y) * 0.3
				if score < best_score:
					best_score = score
					best = r
		if best != null:
			break
	if best == null:
		var fixtures: Dictionary = map.rooms.get("medicine_hall", {}).get("medicine", {})
		if not fixtures.has("garden"):
			return
		best = fixtures["garden"]
	garden_rect = best
	for y in range(garden_rect.position.y, garden_rect.end.y):
		for x in range(garden_rect.position.x, garden_rect.end.x):
			plot_tiles.append(Vector2i(x, y))
			map.objects[Vector2i(x, y)] = "plot"


func _garden_fits(r: Rect2i) -> bool:
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var t := Vector2i(x, y)
			if _is_border(t) or not _free_tile(t, false):
				return false
	# Don't plant right outside a door or the gate.
	for id in map.rooms.keys():
		for dr in map.rooms[id]["doors"]:
			if r.grow(1).has_point(dr):
				return false
	return r.end.y < TempleMap.H - 3 and not r.grow(1).has_point(map.BOARD)


func _pick_staff() -> void:
	var outers: Array = sim.cast.filter(func(d): return d.role == "outer")
	if outers.size() < (2 if sim.required_medicine_hall else 4):
		return
	outers.sort_custom(func(a, b): return a.tv("curiosity") + a.tv("diligence") > b.tv("curiosity") + b.tv("diligence"))
	var doc = outers[0]
	physician_id = doc.id
	doc.hall = "Hall of Healing"
	medicine.skill[doc.id] = 0.35
	var rest: Array = outers.slice(1)
	rest.sort_custom(func(a, b): return a.tv("diligence") - 0.4 * a.tv("sociability") > b.tv("diligence") - 0.4 * b.tv("sociability"))
	if not plot_tiles.is_empty():
		gardener_id = rest[0].id
		rest[0].hall = "Refectory and Gardens"


func staff_title(d) -> String:
	if d.id == physician_id:
		return "Physician of the Medicine Hall"
	if d.id == gardener_id:
		return "Keeper of the Garden"
	return ""


# ---------------------------------------------------------------- daily and per-minute

func new_day() -> void:
	weather.new_day()
	medicine.daily_check(sim.day())
	for d in sim.cast:
		if d.id == physician_id or d.id == gardener_id:
			d.duty_room = ""
	_post_almanac()


func _post_almanac() -> void:
	sim.notices = sim.notices.filter(func(n): return n["kind"] != "almanac")
	var text := "ALMANAC. %s, day %d of %d.\n" % [weather.season_name(), weather.day_of_season(), Weather.DAYS_PER_SEASON]
	text += "Now: %s, %d°C.\n" % [weather.kind_name(), int(round(weather.outdoor_temp_c()))]
	text += weather.forecast() + "\n"
	if not plot_tiles.is_empty():
		text += "Garden store: %s.\n" % garden.store_text()
	text += "Medicine Hall shelves: %s." % medicine.stock_text()
	sim.notices.append({"kind": "almanac", "title": "Almanac", "by": "the Garden and the Hall of Healing", "text": text})
	sim.notices_version += 1


func step(m: float) -> void:
	weather.step(m)
	if not plot_tiles.is_empty():
		garden.step(m)
	medicine.step(m)
	_step_social_care()
	for t in cot_occ.keys():
		var d = sim.by_id.get(cot_occ[t])
		if d != null and sim.rescue_transport_enabled:
			if d.dead or d.gone:
				cot_occ.erase(t)
				continue
			if d.rescuer != null or (d.down and d.tile == t):
				continue
		if d == null or (d.tile != t and d.path.is_empty() and d.goal_key != "w:care") \
			or (d.get("controlled") == true and d.activity != "nap"):
			cot_occ.erase(t)

	for id in care_requests.keys():
		var cot: Vector2i = care_requests[id]
		if cot_occ.get(cot) != id or sim.by_id[id].tile != cot:
			care_requests.erase(id)


func can_promise_care(speaker, patient) -> bool:
	var doc = sim.by_id.get(physician_id)
	return speaker != patient and doc != null and doc != patient and doc != speaker \
		and not doc.dead and not doc.gone and not patient.dead and not patient.gone \
		and medicine.needs_care(patient) and not social_care.get(patient.id, {}).get("state","") in ["promised","notified"]


func promise_care(speaker, patient) -> bool:
	if not can_promise_care(speaker, patient):
		return false
	social_care[patient.id] = {"speaker":speaker.id,"doctor":physician_id,"state":"promised","until":sim.total_minutes + 1440.0}
	speaker.add_memory("Promised to tell the physician about %s." % patient.short_name(),0.7)
	sim.log_event("%s promises to tell the physician about %s." % [sim.link(speaker),sim.link(patient)],true)
	return true


func care_to_report(speaker, doc) -> Array:
	var out := []
	if doc.id != physician_id or doc.dead or doc.gone:
		return out
	for id in social_care:
		var entry: Dictionary = social_care[id]
		var patient = sim.by_id.get(id)
		if entry.state == "promised" and entry.speaker == speaker.id and patient != null and not patient.dead and not patient.gone and medicine.needs_care(patient) and sim.total_minutes < entry.until:
			out.append(id)
	return out


func notify_care(speaker, doc, id: int) -> bool:
	if id not in care_to_report(speaker,doc):
		return false
	var entry: Dictionary = social_care[id]
	entry.state = "notified"
	entry.doctor = doc.id
	doc.think_timer = 0.0
	doc.add_memory("%s asked me to examine %s." % [speaker.short_name(),sim.by_id[id].short_name()],0.7)
	sim.log_event("%s informed the physician about %s; treatment is still pending." % [sim.link(speaker),sim.link(sim.by_id[id])],true)
	return true


func notified_care(id: int) -> bool:
	return social_care.get(id, {}).get("state","") == "notified"


func social_care_summary(speaker) -> Array:
	var lines := []
	for id in social_care:
		var entry: Dictionary = social_care[id]
		if entry.speaker != speaker.id or not sim.by_id.has(id):
			continue
		if entry.state == "promised":
			lines.append("Tell the physician about %s" % sim.by_id[id].short_name())
		elif entry.state == "notified":
			lines.append("Physician notified about %s; awaiting examination" % sim.by_id[id].short_name())
	return lines


func _step_social_care() -> void:
	for id in social_care:
		var entry: Dictionary = social_care[id]
		if entry.state not in ["promised","notified"]:
			continue
		var patient = sim.by_id.get(id)
		if patient == null or patient.dead or patient.gone or not medicine.needs_care(patient):
			entry.state = "no_longer_needed"
		elif sim.total_minutes >= entry.until:
			entry.state = "expired"
		else:
			continue
		if sim.by_id.has(id):
			sim.log_event("Care promise for %s: %s." % [sim.link(patient), "expired" if entry.state == "expired" else "no longer needed"], true)


func _process(delta: float) -> void:
	_redraw -= delta
	if _redraw <= 0.0:
		_redraw = 0.25
		queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	match event.keycode:
		KEY_F7:
			sim.mode.act("nudge", ["outdoors:weather"])
		KEY_F8:
			sim.mode.act("nudge", ["outdoors:outbreak"])
		KEY_F9:
			sim.mode.act("nudge", ["outdoors:almanac"])


## Debug nudges (F7-F9), through sim.nudge() so saved Seasons replay them.
func nudge(what: String, _a: Array) -> void:
	match what:
		"weather":
			var kinds: Array = Weather.KINDS.keys()
			weather.force(kinds[(kinds.find(weather.kind) + 1) % kinds.size()])
		"outbreak":
			medicine.start_outbreak()
		"almanac":
			weather.start_season = (weather.start_season + 1) % Weather.SEASONS.size()
			weather.new_day()
			_post_almanac()


# ---------------------------------------------------------------- goals for disciples

func _outside(d) -> bool:
	return map.room_at(d.tile) == "courtyard"


func free_cot(d) -> Vector2i:
	for t in cot_occ.keys():
		if cot_occ[t] == d.id:
			return t
	for t in cots:
		if not cot_occ.has(t):
			return t
	return Vector2i(-1, -1)


func wants_care(d) -> float:
	if d.down or d.fight != null:
		return 0.0
	var i: Dictionary = medicine.ill(d)
	if not i.is_empty() and i["kind"] == "plague" and i["known"] and medicine.quarantine:
		return 1.15
	var need := 0.0
	if d.health() < 0.6:
		need = 0.9 + (0.6 - d.health()) * 0.5
	if not i.is_empty() and i["known"] and float(i["sev"]) > 0.25:
		need = maxf(need, 0.88 + float(i["sev"]) * 0.2)
	return need


## Extra goals from the weather, the garden and the Medicine Hall (all keys start with "w:").
func candidates(d, night: bool, in_chores: bool) -> Array:
	var c: Array = []
	var free_mult := 0.6 if in_chores else 1.0
	var m: float = sim.minute_of_day()
	# Rain and snow send people under the eaves (the diligent grumble and keep training).
	if not night and weather.precip() >= 0.3 and d.id != gardener_id:
		c.append({"key": "w:shelter", "score": (0.55 + 0.4 * weather.precip() - 0.25 * d.tv("diligence")) * free_mult})
	var care := wants_care(d)
	if care > 0.0 and has_hall() and free_cot(d).x >= 0:
		c.append({"key": "w:care", "score": care})
	if sim.rescue_transport_enabled or sim.emergency_rescue_enabled:
		for patient in sim.cast:
			if not patient.is_down() or patient == d or patient.dead or patient.gone or patient.rescuer != null:
				continue
			var distance: int = _distance(d.tile, patient.tile)
			if distance > 8:
				continue
			if sim.emergency_rescue_enabled and _evacuation_danger(patient.tile):
				if _can_evacuate(d, patient):
					c.append({"key": "w:evacuate:%d" % patient.id, "score": 1.46 - 0.02 * distance})
			elif has_hall() and can_rescue(d, patient):
				c.append({"key": "w:rescue:%d" % patient.id, "score": 1.24 - 0.01 * distance})
	if d.id == physician_id:
		_doctor_candidates(d, c, night, in_chores)
	if d.id == gardener_id and not night and not plot_tiles.is_empty():
		var job: Dictionary = garden.next_job()
		if not job.is_empty():
			var bad_weather: bool = weather.is_storm() or (weather.precip() > 0.5 and job["job"] != "harvest")
			if not bad_weather:
				if in_chores:
					c.append({"key": "w:garden", "score": 0.5 + 0.45 * d.tv("diligence")})
				elif m >= 780.0 and m < 1020.0:
					c.append({"key": "w:garden", "score": 0.35 + 0.3 * d.tv("diligence")})
	return c


func _doctor_candidates(d, c: Array, night: bool, in_chores: bool) -> void:
	var patient = _next_patient(d, night)
	if patient != null:
		var urgent: bool = patient.down or care_requests.has(patient.id) or notified_care(patient.id)
		c.append({"key": "w:treat:%d" % patient.id, "score": 1.05 if urgent else (0.9 if night else 1.0)})
	if night:
		return
	# Stock the empty medicine shelf during chores, below patient care and scheduled duties.
	var work_mult := 0.7
	if in_chores:
		work_mult = 1.5 if sim.required_medicine_hall else 1.0
	if has_hall():
		var rid: String = medicine.brew_choice(false)
		if rid != "":
			c.append({"key": "w:brew", "score": 0.6 * work_mult})
		if refined_day != sim.day() and medicine.brew_choice(true) != "":
			c.append({"key": "w:refine", "score": 0.55 * work_mult})
		if in_chores:
			c.append({"key": "w:tend", "score": 0.4})
	if medicine.plague_count(true) > 0 and garden.has("mugwort"):
		for id in medicine.illness.keys():
			var i: Dictionary = medicine.illness[id]
			if i["kind"] != "plague" or not i["known"]:
				continue
			var room: String = sim.by_id[id].dorm
			if float(medicine.ward_until.get(room, 0.0)) < sim.total_minutes:
				c.append({"key": "w:ward:" + room, "score": 0.75})
				break


func _next_patient(doc, night: bool):
	var best = null
	var best_score := -1.0
	for d in sim.cast:
		if sim.drag_rules_enabled:
			if not can_treat(doc, d):
				continue
		elif d == doc or d.rescuer != null or not medicine.needs_care(d):
			continue
		if night and not d.down and not care_requests.has(d.id) and not notified_care(d.id):
			continue
		var score: float = (2.0 if d.down else 0.0) + (1.0 - d.health())
		if care_requests.has(d.id) or notified_care(d.id):
			score += 1.0
		if has_hall() and map.room_at(d.tile) == "medicine_hall":
			score += 0.5
		elif not d.down and d.health() > 0.4 and medicine.ill(d).is_empty() and not notified_care(d.id):
			continue   # walking wounded come to the hall themselves
		if score > best_score:
			best_score = score
			best = d
	return best


func make_plan(d, key: String) -> Array:
	if key.begins_with("w:evacuate:"):
		var patient = sim.by_id.get(int(key.substr(11)))
		if not _can_evacuate(d, patient):
			return []
		var pickup := pickup_tile(d, patient, true)
		if pickup.x < 0:
			return []
		return [{"walk": pickup, "text": "Going to pull %s out of danger" % patient.short_name()},
			{"call": _start_evacuation.bind(d, patient)}]
	if key.begins_with("w:rescue:"):
		var patient = sim.by_id.get(int(key.substr(9)))
		if not can_rescue(d, patient):
			return []
		var pickup: Vector2i = pickup_tile(d, patient)
		if pickup.x < 0:
			return []
		return [{"walk": pickup, "text": "Going to help %s" % patient.short_name()},
			{"call": start_rescue.bind(d, patient)}]
	if key.begins_with("w:treat:"):
		var p = sim.by_id.get(int(key.substr(8)))
		if p == null:
			return []
		var spot: Vector2i = _beside(p.tile)
		return [{"walk": spot, "text": "Hurrying to %s with the medicine box" % p.short_name()}, _treatment_step(d, p)]
	if key.begins_with("w:ward:"):
		var room: String = key.substr(7)
		var spot2: Vector2i = map.rooms[room]["rect"].get_center() if map.rooms.has(room) else d.tile
		if not map.walkable(spot2):
			spot2 = _beside(spot2)
		return [{"walk": spot2, "text": "Carrying smoking mugwort to the %s" % map.room_name(room)},
			{"act": "ward", "mins": 10.0, "text": "Wafting mugwort smoke into every corner", "done": _warded.bind(d, room)}]
	match key:
		"w:shelter":
			if not _outside(d):
				return [{"act": "rest", "mins": 30.0, "text": "Watching the %s from under the eaves" % ("snow" if weather.is_snowing() else "rain")}]
			var t := _nearest_indoor(d.tile)
			if t.x < 0:
				return []
			return [{"walk": t, "text": "Running in out of the %s" % ("snow" if weather.is_snowing() else "rain")},
				{"act": "rest", "mins": 20.0, "text": "Wringing out a wet sleeve"}]
		"w:care":
			var cot := free_cot(d)
			if cot.x < 0:
				return []
			cot_occ[cot] = d.id
			return [{"walk": cot, "text": "Going to the Medicine Hall to lie down"}, _rest_step(d)]
		"w:brew":
			var rid: String = medicine.brew_choice(false)
			if rid == "":
				return []
			return [{"walk": brew_spot, "text": "Fetching herbs from the cabinet"},
				{"act": "brew", "mins": 30.0, "text": "Brewing %s" % medicine.remedy_name(rid), "done": _brewed.bind(d, rid)}]
		"w:refine":
			var pid: String = medicine.brew_choice(true)
			if pid == "":
				return []
			refined_day = sim.day()
			return [{"walk": furnace_spot, "text": "Stoking the pill furnace"},
				{"act": "refine", "mins": 45.0, "text": "Refining %s, watching the fire" % medicine.remedy_name(pid), "done": _refined.bind(d, pid)}]
		"w:tend":
			return [{"walk": doc_spot, "text": "Going to the Medicine Hall"},
				{"act": "tend", "mins": 30.0, "text": "Sorting dried herbs and sharpening needles"}]
		"w:garden":
			return _garden_plan(d)
	return []


const GARDEN_LABELS := {"harvest": "Harvest", "plant": "Plant", "water": "Water", "pests": "Remove pests", "weed": "Weed"}
const GARDEN_VERBS := {"harvest": "Harvesting", "plant": "Planting", "water": "Watering", "weed": "Weeding", "pests": "Picking caterpillars off"}
const GARDEN_MINUTES := {"harvest": 5.0, "plant": 6.0, "water": 2.5, "weed": 6.0, "pests": 4.0}


func is_garden_bed(tile: Vector2i) -> bool:
	return garden != null and tile in plot_tiles and map.walkable(tile)


func garden_jobs_at(tile: Vector2i) -> Array:
	if not is_garden_bed(tile):
		return []
	var plot: Dictionary = garden.plot_at(tile)
	return GARDEN_LABELS.keys().filter(func(job): return _garden_job_applies(job, plot))


func garden_job_for(d, tile: Vector2i) -> String:
	for job in garden_jobs_at(tile):
		if garden_tool_message(d, job).is_empty():
			return job
	return ""


func _garden_job_applies(job: String, plot: Dictionary) -> bool:
	if plot.is_empty():
		return false
	match job:
		"harvest":
			return plot["crop"] != "" and float(plot["growth"]) >= 1.0
		"plant":
			return plot["crop"] == "" and garden.can_plant_now()
		"water":
			return plot["crop"] != "" and float(plot["water"]) < 0.65
		"weed":
			return float(plot["weeds"]) > 0.15
		"pests":
			return plot["crop"] != "" and plot["pests"]
	return false


func _has_garden_tool(d, kind: String) -> bool:
	return sim.gear.holding(d, kind) or sim.gear.count_sleeve(d, kind) > 0


func garden_tool_message(d, job: String) -> String:
	match job:
		"plant":
			if not _has_garden_tool(d, "trowel") and not _has_garden_tool(d, "hoe"):
				return "Get a trowel or hand hoe from the woodshed tool chest."
		"weed":
			if not sim.gear.holding(d, "rake") and not _has_garden_tool(d, "hoe"):
				return "Get a hand hoe or hold the bamboo rake from the woodshed."
		"water":
			if not sim.gear.holding(d, "bucket"):
				return "Hold a bucket from the woodshed tool chest."
	return ""


const GARDEN_TOOLS := {"plant": ["trowel", "hoe"], "weed": ["hoe", "rake"], "water": ["bucket"]}


func garden_tool_source(d, job: String) -> Dictionary:
	var gear = sim.gear
	for kind in GARDEN_TOOLS.get(job, []):
		var small: bool = gear.is_small({"kind": kind})
		if gear.hand_of(d) != null and (not small or not gear.sleeve_space(d)):
			continue
		for container in gear.containers.values():
			if gear.count_in(container, kind) == 0:
				continue
			var tile: Vector2i = container["tile"]
			var access: Vector2i = gear.access_tile(tile, d.tile)
			if access.x >= 0 and (access == d.tile or not map.find_path(d.tile, access).is_empty()):
				return {"kind": kind, "tile": tile, "access": access, "name": gear.KINDS[kind]["name"]}
	return {}


func player_garden_steps(d, job: String, tile: Vector2i) -> Array:
	if not is_garden_bed(tile) or not _garden_job_applies(job, garden.plot_at(tile)):
		return []
	var plan: Array = []
	var tool = sim.gear.hand_of(d)
	if not garden_tool_message(d, job).is_empty():
		var source := garden_tool_source(d, job)
		if source.is_empty():
			return []
		var chest: Vector2i = source["tile"]
		plan.append({"walk": source["access"], "text": "Fetching the " + str(source["name"])})
		plan.append({"cmd": ["gear", "take", chest.x, chest.y, source["kind"]]})
		tool = null
	if job == "water" and (tool == null or int(tool.get("garden_water", 0)) <= 0):
		plan.append_array(garden_water_steps())
	plan.append({"walk": tile, "text": "Walking to the garden bed"})
	plan.append({"cmd": ["work_garden_plot", job, tile.x, tile.y]})
	return plan


func start_player_garden_work(d, job: String, tile: Vector2i) -> bool:
	var step := _garden_activity(d, job, tile)
	if step.is_empty():
		return false
	d._abort()
	d.plan = [step]
	d._next_step()
	return true


func _garden_activity(d, job: String, tile: Vector2i) -> Dictionary:
	if d.tile != tile or d.is_down() or d.fight != null or not is_garden_bed(tile) \
		or not _garden_job_applies(job, garden.plot_at(tile)) or garden_tool_message(d, job) != "":
		return {}
	if job == "water" and int(sim.gear.hand_of(d).get("garden_water", 0)) <= 0:
		return {}
	var minutes: float = GARDEN_MINUTES[job]
	if job == "weed" and sim.gear.holding(d, "rake"):
		minutes = 3.0
	if job == "harvest" and _has_garden_tool(d, "pruners"):
		minutes = 3.0
	return {"act": "garden", "mins": minutes, "text": GARDEN_VERBS[job] + " the garden bed",
		"done": _finish_garden_work.bind(d, job, tile)}


func garden_water_steps() -> Array:
	return [{"walk": map.WELL_SIDE, "text": "Taking the garden bucket to the well"},
		{"cmd": ["fill_garden_bucket"]}]


func start_garden_bucket_fill(d) -> bool:
	var step := _garden_fill_activity(d)
	if step.is_empty():
		return false
	d._abort()
	d.plan = [step]
	d._next_step()
	return true


func _garden_fill_activity(d) -> Dictionary:
	if d.tile != map.WELL_SIDE or d.is_down() or d.fight != null or not sim.gear.holding(d, "bucket"):
		return {}
	return {"act": "draw_water", "mins": 4.0, "text": "Filling the bucket", "done": _fill_garden_bucket.bind(d,sim.gear.hand_of(d).uid)}


func _fill_garden_bucket(d, uid := -1) -> void:
	if uid>=0 and (not sim.gear.holding(d,"bucket") or sim.gear.hand_of(d).uid!=uid):
		return
	if d.tile != map.WELL_SIDE or not sim.gear.holding(d, "bucket"):
		return
	sim.gear.hand_of(d)["garden_water"] = 3
	sim.log_event("%s fills a bucket at the well." % sim.link(d), true)


func _finish_garden_work(d, job: String, tile: Vector2i) -> void:
	var plot: Dictionary = garden.plot_at(tile)
	if d.tile != tile or d.is_down() or d.fight != null or not is_garden_bed(tile) \
		or not _garden_job_applies(job, plot) or garden_tool_message(d, job) != "":
		return
	if job == "water":
		var bucket: Dictionary = sim.gear.hand_of(d)
		var water: int = bucket.get("garden_water", 0)
		if water <= 0:
			return
		bucket["garden_water"] = water - 1
	_gardened(d, job, [plot])
	if job == "water" or job == "weed":
		sim.log_event("%s tends the garden bed." % sim.link(d), true)


func next_player_garden_steps(d) -> Array:
	if garden == null:
		return []
	for job in GARDEN_LABELS:
		if job == "water" and (weather.is_raining() or weather.is_snowing()):
			continue
		if garden_tool_message(d, job) != "":
			continue
		for plot in garden.plots:
			var tile: Vector2i = plot["tile"]
			if _garden_job_applies(job, plot) and (tile == d.tile or not map.find_path(d.tile, tile).is_empty()):
				return player_garden_steps(d, job, tile)
	return []


func _garden_plan(d) -> Array:
	var job: Dictionary = garden.next_job()
	if job.is_empty():
		return []
	if sim.fullplay_rules:
		return _shared_garden_plan(d, job)
	var plan: Array = []
	if job["job"] == "water":
		plan.append({"walk": map.WELL_SIDE, "text": "Fetching water for the garden"})
		plan.append({"act": "draw_water", "mins": 4.0, "text": "Hauling up a bucket at the well"})
	for p in job["plots"]:
		var what: String = garden.crop_name(p["crop"]) if p["crop"] != "" else "a bare bed"
		plan.append({"walk": p["tile"], "text": "Walking out to the garden"})
		plan.append({"act": "garden", "mins": GARDEN_MINUTES[job["job"]], "text": "%s the %s" % [GARDEN_VERBS[job["job"]], what],
			"done": _gardened.bind(d, job["job"], [p])})
	return plan


func _shared_garden_plan(d, job: Dictionary) -> Array:
	var kind: String = job["job"]
	var plan: Array = []
	if not garden_tool_message(d, kind).is_empty():
		var source := garden_tool_source(d, kind)
		if source.is_empty():
			return sim.gear.plan_stow(d)
		plan.append({"walk": source["access"], "text": "Fetching the " + str(source["name"])})
		plan.append({"call": _borrow_garden_tool.bind(d, source)})
	if kind == "water":
		if not sim.gear.holding(d, "bucket") or int(sim.gear.hand_of(d).get("garden_water", 0)) <= 0:
			plan.append({"walk": map.WELL_SIDE, "text": "Fetching water for the garden"})
			plan.append({"call": _garden_fill_steps.bind(d)})
	for plot in job["plots"]:
		var tile: Vector2i = plot["tile"]
		plan.append({"walk": tile, "text": "Walking out to the garden"})
		plan.append({"call": _garden_action_steps.bind(d, kind, tile)})
	return plan


func _borrow_garden_tool(d, source: Dictionary) -> Array:
	if d.tile == source["access"]:
		sim.gear.take(d, source["tile"], source["kind"])
	return []


func _garden_fill_steps(d) -> Array:
	var step := _garden_fill_activity(d)
	return [step] if not step.is_empty() else []


func _garden_action_steps(d, job: String, tile: Vector2i) -> Array:
	var step := _garden_activity(d, job, tile)
	return [step] if not step.is_empty() else []


func _beside(t: Vector2i) -> Vector2i:
	for off in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		if map.walkable(t + off):
			return t + off
	return t


func _nearest_indoor(from: Vector2i) -> Vector2i:
	var seen := {from: true}
	var queue: Array = [from]
	var i := 0
	while i < queue.size() and i < 600:
		var t: Vector2i = queue[i]
		i += 1
		if map.is_indoor_floor(t) and not (t in cots):
			# Step a little way in from the door.
			return t
		for off in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = t + off
			if not seen.has(n) and map.walkable(n):
				seen[n] = true
				queue.append(n)
	return Vector2i(-1, -1)


# ---------------------------------------------------------------- step callbacks

func _distance(a: Vector2i, b: Vector2i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)


func _can_take_hold(carrier, patient) -> bool:
	return patient != null and patient != carrier and not carrier.dead and not carrier.gone \
		and not carrier.is_down() and carrier.fight == null and carrier.rescuer == null \
		and carrier.rescue_patient == null and not patient.dead and not patient.gone \
		and patient.fight == null and patient.rescuer == null


func can_drag(carrier, patient) -> bool:
	return sim.drag_rules_enabled and _can_take_hold(carrier, patient)


func _take_hold(carrier, patient, burden: String) -> void:
	carrier._abort()
	patient._abort()
	_rested(patient)
	carrier.rescue_patient = patient
	patient.rescuer = carrier
	patient.tile = carrier.tile
	carrier.burden = burden


func has_drag_cloth(carrier) -> bool:
	return sim.drag_distress_enabled and (sim.gear.holding(carrier, "wet_rag") or sim.gear.count_sleeve(carrier, "wet_rag") > 0)


func start_drag(carrier, patient, hostile := true, muffle := false) -> bool:
	if not can_drag(carrier, patient) or _distance(carrier.tile, patient.tile) > 1:
		return false
	if muffle and not has_drag_cloth(carrier):
		return false
	var covert: bool = sim.drag_distress_enabled and hostile and (not patient.is_down() or muffle)
	var sleeping: bool = covert and patient.asleep and not patient.is_down()
	if sim.contested_drag_enabled:
		var chance := _drag_chance(carrier, patient)
		if patient.is_down():
			# A downed person is dead weight and plays no part in the contest.
			chance = clampf(0.9 + 0.08 * float(carrier.skills.get("strength", 0.0)), 0.9, 0.98)
		elif sleeping:
			chance = clampf(chance + 0.55, 0.8, 0.98)
		if carrier.rng.randf() >= chance:
			sim.log_event("%s tries to drag %s, but cannot get a grip." % [sim.link(carrier), sim.link(patient)], true)
			return false
	_take_hold(carrier, patient, "drag")
	carrier.drag_tiles = 0
	carrier.drag_moved_at = sim.total_minutes
	patient.drag_resist_at = sim.total_minutes
	patient.goal_text = "Being dragged by %s" % carrier.short_name()
	carrier.goal_text = "Dragging %s" % patient.short_name()
	if covert:
		patient.hostile_drag = true
		patient.muffled_drag = muffle and sim.gear.consume_carried(carrier, "wet_rag")
		patient.asleep = sleeping
		patient.drag_wake_at = sim.total_minutes + 6.0
		patient.drag_sleep_tiles = 4 if sleeping else 0
		patient.drag_call_at = sim.total_minutes
		sim.word.observe_hostile_drag(carrier, patient)
		sim.log_event("%s starts dragging %s." % [sim.link(carrier), sim.link(patient)], false)
	else:
		sim.log_event("%s starts dragging %s." % [sim.link(carrier), sim.link(patient)], true)
	return true


func can_call_during_drag(patient) -> bool:
	return patient.hostile_drag and patient.rescuer != null and not patient.muffled_drag \
		and not patient.asleep and not patient.is_down() and not patient.dead and not patient.gone


func call_during_drag(patient) -> bool:
	if not can_call_during_drag(patient) or sim.total_minutes < patient.drag_call_at:
		return false
	patient.drag_call_at = sim.total_minutes + 6.0
	patient.say("Help! Let me go!")
	sim.word.hear_drag_distress(patient)
	return true


func update_drag_distress(patient) -> void:
	if patient.asleep and sim.total_minutes >= patient.drag_wake_at:
		patient.asleep = false
	if not patient.get("controlled"):
		call_during_drag(patient)


func _drag_chance(actor, opponent) -> float:
	var difference: float = float(actor.skills.get("strength", 0.0)) - float(opponent.skills.get("strength", 0.0))
	return clampf(0.5 + difference * 0.6, 0.15, 0.85)


func check_drag_step(carrier) -> void:
	carrier.drag_moved_at = sim.total_minutes
	var patient = carrier.rescue_patient
	var was_sleeping: bool = patient.hostile_drag and patient.asleep
	if was_sleeping:
		patient.drag_sleep_tiles -= 1
		if patient.drag_sleep_tiles <= 0:
			patient.asleep = false
	carrier.drag_tiles += 1
	if carrier.drag_tiles >= 2:
		carrier.drag_tiles = 0
		if patient.hostile_drag:
			sim.word.observe_hostile_drag(carrier, patient)
		if not was_sleeping:
			try_break_drag(patient, true)


func try_break_drag(patient, on_step := false) -> String:
	var carrier = patient.rescuer
	if carrier == null or not carrier.is_dragging() or patient.is_down() or patient.dead or patient.gone \
		or (patient.hostile_drag and patient.asleep):
		return "unavailable"
	if not on_step:
		if sim.total_minutes < patient.drag_resist_at:
			return "waiting"
		patient.drag_resist_at = sim.total_minutes + 3.0
	if patient.rng.randf() >= _drag_chance(patient, carrier):
		return "held"
	carrier._abort()
	carrier.goal_text = "Standing"
	patient.think_timer = 0.0
	sim.log_event("%s breaks free of %s's grip." % [sim.link(patient), sim.link(carrier)], true)
	if sim.contested_drag_enabled:
		sim.authority.judge_drag_resistance(carrier, patient)
	return "free"


func is_bed(tile: Vector2i) -> bool:
	return tile in cots or map.objects.get(tile) == "bed"


func _bed_available(tile: Vector2i, patient) -> bool:
	if not is_bed(tile) or not map.walkable(tile) or cot_occ.get(tile, patient.id) != patient.id:
		return false
	for occupant in sim.cast:
		if occupant != patient and occupant.tile == tile and (occupant.asleep or occupant.is_down()):
			return false
	return true


func nearby_bed_for_drag(carrier) -> Vector2i:
	for offset in [Vector2i.ZERO, carrier.facing, Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
		var tile: Vector2i = carrier.tile + offset
		if _bed_available(tile, carrier.rescue_patient):
			return tile
	return Vector2i(-1, -1)


func place_dragged_in_bed(carrier, tile: Vector2i) -> bool:
	var patient = carrier.rescue_patient
	if not carrier.is_dragging() or carrier.is_down() or carrier.fight != null \
		or _distance(carrier.tile, tile) > 1 or not _bed_available(tile, patient):
		return false
	carrier._abort()
	carrier.goal_text = "Standing"
	_lay_in_bed(carrier, patient, tile)
	return true


func _lay_in_bed(carrier, patient, tile: Vector2i) -> void:
	patient.tile = tile
	if tile in cots:
		cot_occ[tile] = patient.id
		patient.goal_key = "w:care"
		if sim.drag_rules_enabled:
			care_requests[patient.id] = tile
		patient.plan = [_rest_step(patient)]
		patient._next_step()
		if sim.drag_rules_enabled:
			patient.goal_text = "Awaiting treatment in the Medicine Hall"
			sim.log_event("%s lays %s on a Medicine Hall cot. %s needs treatment." % [
				sim.link(carrier), sim.link(patient), patient.short_name()], true)
		else:
			sim.log_event("%s carries %s to a cot in the Medicine Hall." % [sim.link(carrier), sim.link(patient)], true)
	else:
		patient.goal_key = ""
		patient.plan = [{"act": "nap", "mins": 90.0, "text": "Resting in bed"}]
		patient._next_step()
		sim.log_event("%s lays %s in bed." % [sim.link(carrier), sim.link(patient)], true)


func _beast_within(tile: Vector2i, distance: int) -> bool:
	return sim.combat.beast_active() and _distance(tile, sim.combat.beast.tile) <= distance


func _evacuation_danger(tile: Vector2i, buffer := false) -> bool:
	return sim.env.is_burning(tile) or sim.env._fire_within(tile, 3 if buffer else 1) \
		or sim.env.smoke_at(tile) >= sim.env.SMOKE_THICK or _beast_within(tile, 5 if buffer else 2)


func evacuation_passable(tile: Vector2i) -> bool:
	return map.walkable(tile) and not sim.env.is_burning(tile) \
		and sim.env.smoke_at(tile) < sim.env.SMOKE_CHOKING and not _beast_within(tile, 0)


func _can_evacuate(carrier, patient) -> bool:
	return sim.emergency_rescue_enabled and can_drag(carrier, patient) and patient.is_down() \
		and carrier.health() > 0.5 and carrier.tv("courage") >= 0.45 and _evacuation_danger(patient.tile)


## The nearest helpless person d would drag out of danger, as a goal key, or "".
func evacuation_goal(d) -> String:
	var best := ""
	var near := 9
	if not sim.emergency_rescue_enabled:
		return best
	for patient in sim.cast:
		if patient == d or not patient.is_down() or patient.dead or patient.gone or patient.rescuer != null:
			continue
		var key := "w:evacuate:%d" % patient.id
		var distance: int = _distance(d.tile, patient.tile)
		if distance < near and float(d.blocked.get(key, -1.0)) < sim.total_minutes and _can_evacuate(d, patient) and pickup_tile(d, patient, true).x >= 0:
			near = distance
			best = key
	return best


func _evacuation_route(start: Vector2i) -> Dictionary:
	var parents := {start: start}
	var distance := {start: 0}
	var queue: Array[Vector2i] = [start]
	var fallback := Vector2i(-1, -1)
	var cursor := 0
	while cursor < queue.size():
		var tile: Vector2i = queue[cursor]
		cursor += 1
		if not _evacuation_danger(tile):
			if fallback.x < 0:
				fallback = tile
			if not _evacuation_danger(tile, true):
				fallback = tile
				break
		if distance[tile] >= 12:
			continue
		for offset in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			var next: Vector2i = tile + offset
			if parents.has(next) or not evacuation_passable(next):
				continue
			# An escape route can leave the beast's reach, but cannot head deeper into it.
			if _beast_within(next, 2) and _distance(next, sim.combat.beast.tile) < _distance(tile, sim.combat.beast.tile):
				continue
			distance[next] = distance[tile] + 1
			parents[next] = tile
			queue.append(next)
	if fallback.x < 0:
		return {}
	var path: Array = []
	var tile := fallback
	while tile != start:
		path.push_front(tile)
		tile = parents[tile]
	return {"tile": fallback, "path": path}


func _start_evacuation(carrier, patient) -> void:
	if not _can_evacuate(carrier, patient) or _distance(carrier.tile, patient.tile) > 1:
		return
	var route := _evacuation_route(carrier.tile)
	if route.is_empty() or not start_drag(carrier, patient, false):
		return
	_set_evacuation_route(carrier, route)


func _set_evacuation_route(carrier, route: Dictionary) -> void:
	carrier.goal_text = "Dragging %s out of danger" % carrier.rescue_patient.short_name()
	carrier.path = route["path"]
	carrier.move_progress = 0.0
	carrier.plan = [{"call": _finish_evacuation.bind(carrier)}]


func route_evacuation(carrier) -> void:
	var route := _evacuation_route(carrier.tile)
	if route.is_empty():
		carrier._abort()
	else:
		_set_evacuation_route(carrier, route)


func _finish_evacuation(carrier) -> void:
	var patient = carrier.rescue_patient
	if patient == null:
		return
	if _evacuation_danger(carrier.tile):
		route_evacuation(carrier)
		return
	carrier._abort()
	carrier.goal_key = ""
	carrier.goal_text = "Standing"
	sim.log_event("%s drags %s out of danger and sets them down." % [sim.link(carrier), sim.link(patient)], true)


func can_rescue(carrier, patient) -> bool:
	return sim.rescue_transport_enabled and _can_take_hold(carrier, patient) and patient.is_down() \
		and not patient.tile in cots and free_cot(patient).x >= 0 \
		and (not sim.emergency_rescue_enabled or not _evacuation_danger(patient.tile))


func pickup_tile(carrier, patient, avoid_hazards := false) -> Vector2i:
	if _distance(carrier.tile, patient.tile) <= 1:
		return carrier.tile
	var best := Vector2i(-1, -1)
	var best_distance := 1 << 30
	for offset in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.ZERO]:
		var tile: Vector2i = patient.tile + offset
		var route: Array = map.find_path(carrier.tile, tile)
		if avoid_hazards and route.any(func(t): return not evacuation_passable(t)):
			continue
		if not route.is_empty() and route.size() < best_distance:
			best = tile
			best_distance = route.size()
	return best


func start_rescue(carrier, patient) -> bool:
	if not can_rescue(carrier, patient) or _distance(carrier.tile, patient.tile) > 1:
		return false
	var cot := Vector2i(-1, -1)
	var best_distance := 1 << 30
	for tile in cots:
		if cot_occ.get(tile, patient.id) != patient.id or not map.walkable(tile):
			continue
		var route: Array = map.find_path(carrier.tile, tile)
		if sim.emergency_rescue_enabled and route.any(func(t): return _evacuation_danger(t)):
			continue
		if (carrier.tile == tile or not route.is_empty()) and route.size() < best_distance:
			cot = tile
			best_distance = route.size()
	if cot.x < 0:
		return false
	_take_hold(carrier, patient, "patient")
	cot_occ[cot] = patient.id
	patient.goal_text = "Being taken to the Medicine Hall"
	carrier.plan = [{"walk": cot, "text": "Carrying %s to the Medicine Hall" % patient.short_name()},
		{"call": _finish_rescue.bind(carrier, cot)}]
	carrier._next_step()
	return true


func drop_rescue_patient(carrier) -> void:
	var patient = carrier.rescue_patient
	carrier.rescue_patient = null
	carrier.burden = ""
	patient.rescuer = null
	patient.tile = carrier.tile
	if patient.hostile_drag:
		patient.hostile_drag = false
		patient.muffled_drag = false
		patient.asleep = false
	_rested(patient)
	patient.goal_text = "Down, groaning on the ground" if patient.down else "Resting"


func _finish_rescue(carrier, cot: Vector2i) -> void:
	var patient = carrier.rescue_patient
	if patient == null:
		return
	drop_rescue_patient(carrier)
	if carrier.tile != cot or not map.walkable(cot) or patient.dead or patient.gone:
		return
	if sim.drag_rules_enabled and not _bed_available(cot, patient):
		return
	_lay_in_bed(carrier, patient, cot)
	carrier.goal_text = "Standing"


func _rest_step(d) -> Dictionary:
	return {"act": "nap", "mins": 90.0, "text": "Lying on a cot in the Medicine Hall", "done": _rested.bind(d)}


func start_cot_rest(d, cot: Vector2i) -> bool:
	if d.tile != cot or not cot in cots or cot_occ.get(cot, d.id) != d.id or d.is_down() or d.fight != null:
		return false
	var step := _rest_step(d)
	d._abort()
	cot_occ[cot] = d.id
	d.plan = [step]
	d._next_step()
	return true


func can_treat(doc, patient) -> bool:
	return doc.id == physician_id and patient != null and patient != doc and not patient.dead and patient.rescuer == null \
		and not patient.gone and patient.fight == null and (care_requests.has(patient.id) or medicine.needs_care(patient))


func _treatment_step(doc, patient) -> Dictionary:
	return {"act": "treat", "mins": 12.0, "text": "Treating %s" % patient.short_name(),
		"done": _treated.bind(doc, patient)}


func start_treatment(doc, patient) -> bool:
	if not can_treat(doc, patient) or doc.is_down() or doc.fight != null \
		or absi(doc.tile.x - patient.tile.x) + absi(doc.tile.y - patient.tile.y) > 2:
		return false
	doc._abort()
	doc.plan = [_treatment_step(doc, patient)]
	doc._next_step()
	return true


func medicine_job_label(doc, job: String) -> String:
	if doc.id != physician_id or not has_hall():
		return ""
	var refining := job == "refine"
	if refining and refined_day == sim.day():
		return ""
	var recipe: String = medicine.brew_choice(refining)
	if recipe == "":
		return ""
	return ("Refine " if refining else "Brew ") + medicine.remedy_name(recipe)


func start_medicine_job(doc, job: String) -> bool:
	if (job != "brew" and job != "refine") or doc.is_down() or doc.fight != null:
		return false
	if doc.tile != (furnace_spot if job == "refine" else brew_spot) or medicine_job_label(doc, job) == "":
		return false
	var steps := make_plan(doc, "w:" + job)
	if steps.size() < 2:
		return false
	doc._abort()
	doc.plan = [steps[1]]
	doc._next_step()
	return true


func can_ward_room(doc, room: String) -> bool:
	if doc.id != physician_id or not map.rooms.has(room) or not garden.has("mugwort") \
		or float(medicine.ward_until.get(room, 0.0)) > sim.total_minutes:
		return false
	for id in medicine.illness:
		var patient = sim.by_id.get(id)
		var illness: Dictionary = medicine.illness[id]
		if patient != null and patient.dorm == room and illness["known"] and illness["kind"] == "plague":
			return true
	return false


func start_room_ward(doc, room: String) -> bool:
	if doc.is_down() or doc.fight != null or map.room_at(doc.tile) != room or not can_ward_room(doc, room):
		return false
	var steps := make_plan(doc, "w:ward:" + room)
	doc._abort()
	doc.plan = [steps[1]]
	doc._next_step()
	return true


func _treated(doc, p) -> void:
	if p.dead or p.gone or absi(doc.tile.x - p.tile.x) + absi(doc.tile.y - p.tile.y) > 2:
		return
	if sim.fullplay_rules and not can_treat(doc, p):
		return
	care_requests.erase(p.id)
	sim.log_event(medicine.treat(doc, p), true)
	if notified_care(p.id):
		social_care[p.id].state = "examined"
		sim.log_event("The physician has examined %s. See the treatment report for the outcome." % sim.link(p),true)


func _rested(d) -> void:
	care_requests.erase(d.id)
	for t in cot_occ.keys():
		if cot_occ[t] == d.id:
			cot_occ.erase(t)


func _brewed(doc, rid: String) -> void:
	var line: String = medicine.brew(doc, rid)
	if line != "":
		sim.log_event(line, true)


func _refined(doc, rid: String) -> void:
	var line: String = medicine.refine(doc, rid)
	if line != "":
		sim.log_event(line, true)


func _warded(doc, room: String) -> void:
	var line: String = medicine.ward_room(doc, room)
	if line != "":
		sim.log_event(line, true)


func _gardened(d, job: String, ps: Array) -> void:
	var line: String = garden.do_job(d, job, ps)
	d.energy = maxf(0.0, d.energy - 0.01)
	if line != "":
		sim.log_event(line, true)


# ---------------------------------------------------------------- inspect text

func describe_extra(d) -> String:
	var s := ""
	var title := staff_title(d)
	if title != "":
		s += "[b]Duty:[/b] %s" % title
		if d.id == physician_id:
			s += " (healing skill %d%%)" % int(float(medicine.skill.get(d.id, 0.0)) * 100.0)
		s += "\n"
	var i: Dictionary = medicine.ill(d)
	if not i.is_empty() and (i["known"] or sim.all_seeing):
		var word := "mild"
		if float(i["sev"]) > 0.6:
			word = "grave"
		elif float(i["sev"]) > 0.3:
			word = "bad"
		var name: String = Medicine.ILLNESS[i["kind"]]["name"]
		if i["kind"] == "plague" and float(i["age"]) < Medicine.PLAGUE_INCUBATE:
			s += "[color=#ff9080][b]Sick:[/b] %s, not showing yet (caught %s)[/color]\n" % [name, i["source"]]
		else:
			s += "[color=#ff9080][b]Sick:[/b] %s, %s%s[/color]\n" % [name, word, ", treated" if float(i["treated_until"]) > sim.total_minutes else ""]
	if medicine.immune.has(d.id):
		s += "[b]Survived:[/b] the Weeping Cough\n"
	var w: float = medicine.wet.get(d.id, 0.0)
	if w > 0.3:
		s += "[b]Soaked:[/b] %s\n" % ("dripping wet" if w > 0.7 else "damp")
	return s


func describe_tile(t: Vector2i) -> String:
	var s := "\n[b]Outdoors:[/b] %s\n" % weather.summary()
	if weather.snow_depth > 0.05:
		s += "Snow lying %d%% deep. " % int(weather.snow_depth * 100.0)
	if weather.wetness > 0.2:
		s += "The ground is %s." % ("soaked" if weather.wetness > 0.6 else "wet")
	var p: Dictionary = garden.plot_at(t) if garden != null else {}
	if not p.is_empty():
		s += "\n[b]Garden bed[/b]: " + garden.describe_plot(p) + "\n[b]Garden store:[/b] " + garden.store_text()
	if has_hall() and map.room_at(t) == "medicine_hall":
		s += "\n[b]Medicine shelves:[/b] %s\n[b]Dried herbs:[/b] %s" % [medicine.stock_text(), garden.store_text()]
		if cot_occ.has(t):
			var id: int = cot_occ[t]
			s += "\nOn this cot: %s" % sim.by_id[id].short_name()
			if care_requests.has(id):
				s += " · Awaiting treatment"
		if medicine.quarantine:
			s += "\n[color=#ff9080]Under quarantine.[/color]"
	return s


# ---------------------------------------------------------------- drawing (placeholder art)

func _draw() -> void:
	var T := TempleMap.TILE
	# Puddles and lying snow on the open courtyard.
	var wet: float = weather.wetness
	var snow: float = weather.snow_depth
	if wet > 0.15 or snow > 0.03:
		for y in TempleMap.H:
			for x in TempleMap.W:
				var t := Vector2i(x, y)
				if map.room_at(t) != "courtyard" or map.kind[map.idx(t)] != TempleMap.GROUND:
					continue
				var r := Rect2(Vector2(x * T, y * T), Vector2(T, T))
				if snow > 0.03:
					draw_rect(r, Color(0.95, 0.96, 1.0, minf(0.85, snow * 0.9)))
				elif (x * 7 + y * 13) % 5 == 0:
					draw_circle(r.get_center(), 6.0 + wet * 6.0, Color(0.35, 0.45, 0.55, wet * 0.35))
	# Trees by season.
	var season: String = weather.season_id()
	for t in map.objects.keys():
		if map.objects[t] != "tree":
			continue
		var c: Vector2 = map.tile_center(t)
		match season:
			"spring":
				for k in 5:
					draw_circle(c + Vector2(cos(k * 1.3) * 9, sin(k * 1.7) * 9), 3, Color(1.0, 0.75, 0.85))
			"autumn":
				draw_circle(c, 15, Color(0.80, 0.42, 0.15, 0.75))
				for k in 3:
					draw_circle(c + Vector2(14 + k * 5, 10 - k * 4), 2.5, Color(0.85, 0.45, 0.12))
			"winter":
				draw_circle(c + Vector2(-3, -5), 9, Color(0.97, 0.97, 1.0, 0.85))
	# Garden beds.
	for p in (garden.plots if garden != null else []):
		var t: Vector2i = p["tile"]
		var r := Rect2(Vector2(t.x * T + 1, t.y * T + 1), Vector2(T - 2, T - 2))
		draw_rect(r, SOIL.lerp(SOIL_DRY, 1.0 - float(p["water"])))
		if float(p["weeds"]) > 0.25:
			for k in int(float(p["weeds"]) * 5.0):
				draw_circle(r.position + Vector2(4 + (k * 11) % 24, 5 + (k * 7) % 22), 2, Color(0.45, 0.55, 0.25))
		if p["crop"] != "":
			var crop: Dictionary = Garden.CROPS[p["crop"]]
			var col: Color = Color.WHITE.lerp(crop["color"], 0.32)
			var wilt: float = clampf(1.0 - float(p["health"]), 0.0, 1.0)
			col = col.lerp(Color(0.64, 0.51, 0.33), wilt * 0.75)
			var g: float = p["growth"]
			var rad: float = 3.0 + 8.0 * g
			if not Tiles.draw_garden_crop(self, r.get_center(), g, p["crop"] in ["cabbage", "greens"], col):
				draw_circle(r.get_center(), rad, Color(0.25, 0.50, 0.22).lerp(col, 0.4))
			if g >= 1.0:
				draw_arc(r.get_center(), rad + 2, 0, TAU, 16, Color(1, 1, 0.6, 0.6), 1.5)
			if p["pests"]:
				draw_circle(r.get_center() + Vector2(6, -5), 2.5, Color(1.0, 0.6, 0.2))
	if not plot_tiles.is_empty():
		draw_string(ThemeDB.fallback_font, Vector2(garden_rect.position.x * T + 2, garden_rect.position.y * T - 3), "Herb and Vegetable Garden",
			HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.95, 1.0, 0.85))
	# The furniture itself is rendered by TempleMap. This glow follows actual furnace use.
	if furnace.x >= 0 and has_hall() and medicine.furnace_heat > 0.0:
		var cf: Vector2 = map.tile_center(furnace) + Vector2(0, -5)
		draw_circle(cf, 6, Color(0.95, 0.5, 0.15, medicine.furnace_heat * 0.7))
	if has_hall() and medicine.quarantine:
		var pd := Vector2(hall_door.x * T, hall_door.y * T)
		draw_rect(Rect2(pd + Vector2(4, 4), Vector2(24, 24)), Color(0.9, 0.85, 0.3, 0.85))
		draw_string(ThemeDB.fallback_font, pd + Vector2(9, 22), "疫", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.6, 0.1, 0.1))

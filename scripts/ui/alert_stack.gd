extends VBoxContainer
## The alerts stack (systems-map.md §24): serious things stack up in the bottom corner of the
## world view, beside the feed, like Dwarf Fortress's announcements. Fires, a failing Guardian
## Array node, someone Down, deaths, raids, beasts, poison, plague, qi deviation, expulsions.
##
## Click an alert to jump the camera there (and select the person, if it is about one).
## Click the x to dismiss it. The same alert repeating within an hour stacks as "x3"
## instead of filling the corner. Alerts fade after half a game day.

const Style = preload("res://scripts/ui/ui_style.gd")

const MAX_SHOWN := 6
const MERGE_MINUTES := 60.0
const EXPIRE_MINUTES := 720.0

## [text contains, kind, title, colour]. First match wins: specific phrases first.
const RULES := [
	["Fire!", "fire", "Fire", Color(1.0, 0.55, 0.2)],
	["catch fire", "fire", "Fire", Color(1.0, 0.55, 0.2)],
	["burns to ash", "fire", "Something burned", Color(1.0, 0.55, 0.2)],
	["has gone dark and cold", "array", "An Array node has failed", Color(0.75, 0.55, 1.0)],
	["Node cracks apart", "array", "An Array node is broken", Color(0.75, 0.55, 1.0)],
	["Guardian Array is failing", "array", "The Guardian Array is failing", Color(0.75, 0.55, 1.0)],
	["Array is weak", "array", "The Guardian Array is weak", Color(0.75, 0.55, 1.0)],
	[" dies", "death", "A death", Color(0.85, 0.85, 0.85)],
	["is dead", "death", "A death", Color(0.85, 0.85, 0.85)],
	["rose from the dead", "dead", "The dead walk", Color(0.6, 1.0, 0.6)],
	["RAID!", "raid", "Raid!", Color(1.0, 0.3, 0.3)],
	["black banners", "raid", "Black Banners sighted", Color(1.0, 0.45, 0.35)],
	["comes through the Mountain Gate", "beast", "A beast at the gate", Color(1.0, 0.35, 0.5)],
	["is overcome by", "down", "Someone is down", Color(1.0, 0.5, 0.5)],
	["goes Down", "down", "Someone is down", Color(1.0, 0.5, 0.5)],
	["is Down", "down", "Someone is down", Color(1.0, 0.5, 0.5)],
	["collapses", "down", "Someone collapsed", Color(1.0, 0.5, 0.5)],
	["QI DEVIATION", "deviation", "Qi deviation!", Color(1.0, 0.45, 0.35)],
	["QUARANTINE", "plague", "Quarantine", Color(0.7, 1.0, 0.5)],
	["caught the Weeping Cough", "plague", "Sickness", Color(0.7, 1.0, 0.5)],
	["EXPOSED!", "exposed", "A hidden heart exposed", Color(1.0, 0.8, 0.4)],
	["is expelled", "expelled", "An expulsion", Color(1.0, 0.8, 0.4)],
	["is damaged", "fabric", "The temple is damaged", Color(1.0, 0.7, 0.4)],
	["roof of the", "fabric", "A roof falls", Color(1.0, 0.7, 0.4)],
	["The Great Bell rings", "bell", "The Great Bell rings", Color(1.0, 0.85, 0.4)],
]

var sim
var alerts: Array = []      # {kind, title, text, where, who, count, t, col}
var _room_tiles := {}
var _issues := {}
var _dismissed_issues := {}
var _last_issue_step := -5
var _strip := RegEx.new()
var _dirty := true


func _ready() -> void:
	_strip.compile("\\[[^\\]]*\\]")
	set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	offset_right = -456     # just left of the feed panel
	offset_bottom = -72     # above the key hints and the Array status line
	offset_left = offset_right - 380
	offset_top = offset_bottom - 10
	alignment = BoxContainer.ALIGNMENT_END
	add_theme_constant_override("separation", 4)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Classifies a feed entry. Returns the alert it raised, or {} if it is not alert-worthy.
static func classify(text: String) -> Array:
	for r in RULES:
		if text.contains(r[0]):
			return r
	return []


## Called for every feed entry the viewer is allowed to see.
func on_entry(entry: Dictionary) -> void:
	var r := classify(entry["text"])
	if r.is_empty():
		return
	var where: Vector2i = entry.get("where", Vector2i(-1, -1))
	if where.x < 0:
		where = locate(entry["text"])
		entry["where"] = where   # the feed's ">> look" link can use it too
	var ids: Array = entry.get("ids", [])
	var plain: String = _strip.sub(entry["text"], "", true)
	var cut := plain.find("  ")   # drop the "Day 2 1:15 p.m." stamp
	if cut >= 0 and cut < 30:
		plain = plain.substr(cut + 2)
	var now: float = sim.total_minutes
	for a in alerts:
		if a["kind"] == r[1] and a["title"] == r[2] and now - float(a["t"]) <= MERGE_MINUTES:
			a["count"] += 1
			a["t"] = now
			a["text"] = plain
			if where.x >= 0:
				a["where"] = where
			if not ids.is_empty():
				a["who"] = int(ids[0])
			alerts.erase(a)
			alerts.append(a)
			_dirty = true
			return
	alerts.append({"kind": r[1], "title": r[2], "col": r[3], "text": plain, "where": where,
		"who": int(ids[0]) if not ids.is_empty() else -1, "count": 1, "t": now})
	while alerts.size() > MAX_SHOWN:
		alerts.remove_at(0)
	_dirty = true


## Best guess at where something happened when no person is named: an Array node, the beast,
## or a room named in the text.
func locate(text: String) -> Vector2i:
	var st = sim.get("structures")
	if st != null and st.get("array") != null:
		var weakest: Dictionary = {}
		for nd in st.array.nodes:
			if text.contains(str(nd["name"])) or text.contains(str(nd["name"]).split(",")[0]):
				return nd["tile"]
			if weakest.is_empty() or float(nd.get("charge", 1.0)) < float(weakest.get("charge", 1.0)):
				weakest = nd
		if text.contains("Array") and not weakest.is_empty():
			return weakest["tile"]   # "the Array is failing": look at its weakest node
	var b = sim.combat.beast if sim.combat != null else null
	if b != null and is_instance_valid(b) and text.contains(str(b.beast_name)):
		return b.tile
	var best := ""
	for id in sim.map.rooms.keys():
		var nm: String = sim.map.room_name(id)
		if nm != "" and text.contains(nm) and nm.length() > best.length():
			best = id
	if best != "":
		return _room_tile(best)
	return Vector2i(-1, -1)


func _room_tile(id: String) -> Vector2i:
	if _room_tiles.has(id):
		return _room_tiles[id]
	var sum := Vector2.ZERO
	var tiles: Array = []
	var m = sim.map
	for y in m.H:
		for x in m.W:
			var t := Vector2i(x, y)
			if m.room_at(t) == id:
				sum += Vector2(t)
				tiles.append(t)
	var out := Vector2i(-1, -1)
	if not tiles.is_empty():
		var c: Vector2 = sum / float(tiles.size())
		var bd := INF
		for t in tiles:   # the room tile nearest its middle (L-shaped rooms stay inside)
			var dd: float = Vector2(t).distance_squared_to(c)
			if dd < bd:
				bd = dd
				out = t
	_room_tiles[id] = out
	return out


func jump_to(a: Dictionary) -> void:
	if a["who"] >= 0 and sim.by_id.has(a["who"]):
		var d = sim.by_id[a["who"]]
		sim.select(d)
		sim.mode.jump_camera_to(d.tile)
	elif a["where"].x >= 0:
		sim.mode.jump_camera_to(a["where"])


func dismiss(a: Dictionary) -> void:
	if a.has("key"):
		_dismissed_issues[a["key"]] = true
	else:
		alerts.erase(a)
	_dirty = true


func clear_all() -> void:
	alerts.clear()
	for key in _issues:
		_dismissed_issues[key] = true
	_dirty = true


func has_alerts() -> bool:
	return not alerts.is_empty() or _issues.keys().any(func(key): return not _dismissed_issues.has(key))


func _issue(key: String, title: String, text: String, where: Vector2i, who := -1) -> Dictionary:
	var previous: Dictionary = _issues.get(key, {})
	return {"key": key, "title": title, "text": text, "where": where, "who": who, "count": 1,
		"t": previous.get("t", sim.total_minutes), "col": Color(0.95, 0.78, 0.43)}


## Track outstanding work by its cause. A dismissal lasts until the issue actually clears.
func refresh_issues() -> void:
	var current := {}
	if sim.replaying or sim.season == null or sim.season.ended:
		return
	var kitchen = sim.kitchen
	var meal: Dictionary = kitchen.meal
	if meal.has("ready_at") and sim.total_minutes - float(meal["ready_at"]) >= 5.0:
		var waiting: int = meal["tables"].size() - meal["plated"].size()
		if waiting > 0:
			var key := "meal:" + str(meal["key"])
			var target: Vector2i = kitchen.SHELF_SPOT
			var advice := "Take a tray from the serving shelf."
			if kitchen.has_tray(sim.mode.player):
				advice = "Carry your tray to an unserved table."
				for table in meal["tables"]:
					if not meal["plated"].has(table):
						target = table
						break
			elif not kitchen.tray_available():
				advice = "The remaining trays are already being carried."
			current[key] = _issue(key, "Meal waiting for trays",
				"%d %s still waiting. %s" % [waiting, "table is" if waiting == 1 else "tables are", advice], target)
	var coldest = null
	var worst_cold := 5.0
	var patient = null
	var patient_urgency := 0.0
	for d in sim.cast:
		if d.dead or d.gone:
			continue
		if not d.down and (d.asleep or (sim.is_night_for(d) and d.energy < 0.4)) and sim.map.walkable(d.bed_tile):
			var deficit: float = sim.env.comfort_range(d)[0] - sim.env.temp_at(d.bed_tile)
			if deficit > worst_cold:
				worst_cold = deficit
				coldest = d
		if d.rescuer == null and sim.outdoors.medicine.needs_care(d):
			var urgency: float = 2.0 - d.health() + (2.0 if d.down else 0.0)
			if urgency > patient_urgency:
				patient = d
				patient_urgency = urgency
	if coldest != null:
		var room: String = sim.map.room_at(coldest.bed_tile)
		var key := "cold:" + room
		current[key] = _issue(key, "%s is too cold" % sim.map.room_name(room),
			"Rest is difficult here. Put on a padded robe or light the nearest brazier.", coldest.bed_tile)
	if patient != null:
		var key := "care:%d" % patient.id
		var advice := "Examine them for treatment."
		if patient.down and sim.outdoors.has_hall() and sim.map.room_at(patient.tile) != "medicine_hall":
			advice = "Carry them to a cot in the Medicine Hall."
		current[key] = _issue(key, "Disciple needs treatment", "%s needs help. %s" % [patient.short_name(), advice],
			patient.tile, patient.id)
	for key in _dismissed_issues.keys():
		if not current.has(key):
			_dismissed_issues.erase(key)
	if _issues != current:
		_issues = current
		_dirty = true


func _process(_delta: float) -> void:
	if sim == null:
		return
	if sim.steps >= _last_issue_step + 5:
		_last_issue_step = sim.steps
		refresh_issues()
	var now: float = sim.total_minutes
	for a in alerts.duplicate():
		if now - float(a["t"]) > EXPIRE_MINUTES:
			alerts.erase(a)
			_dirty = true
	if _dirty:
		_dirty = false
		_rebuild()


func _rebuild() -> void:
	for c in get_children():
		c.queue_free()
	var active: Array = _issues.values().filter(func(a): return not _dismissed_issues.has(a["key"]))
	var start := maxi(0, alerts.size() - MAX_SHOWN + active.size())
	for a in alerts.slice(start) + active:
		add_child(_card(a))


func _card(a: Dictionary) -> Control:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.09, 0.05, 0.04, 0.92)
	sb.border_color = a["col"]
	sb.border_width_left = 5
	sb.border_width_top = 1
	sb.border_width_right = 1
	sb.border_width_bottom = 1
	sb.set_corner_radius_all(4)
	sb.set_content_margin_all(6)
	sb.content_margin_left = 10
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	p.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	p.tooltip_text = "Click to look. Right-click to dismiss."
	p.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.pressed:
			if ev.button_index == MOUSE_BUTTON_LEFT:
				jump_to(a)
			elif ev.button_index == MOUSE_BUTTON_RIGHT:
				dismiss(a)
			p.accept_event())
	var h := HBoxContainer.new()
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(h)
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 0)
	h.add_child(v)
	var title := Style.label("%s%s" % [a["title"], ("  x%d" % a["count"]) if a["count"] > 1 else ""], 15, a["col"])
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(title)
	var txt: String = a["text"]
	if txt.length() > 110:
		txt = txt.left(107) + "..."
	var body := Style.label(txt, 12, Color(1, 1, 1, 0.8))
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.custom_minimum_size = Vector2(320, 0)
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(body)
	var stamp := Style.label("Day %d %s%s" % [int(float(a["t"]) / 1440.0) + 1, sim.fmt_time(fmod(float(a["t"]), 1440.0)),
		"   >> look" if (a["who"] >= 0 or a["where"].x >= 0) else ""], 11, Color(0.85, 0.75, 0.55, 0.8))
	stamp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(stamp)
	var x := Style.button("x", false)
	x.flat = true
	x.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	x.pressed.connect(func(): dismiss(a))
	h.add_child(x)
	return p

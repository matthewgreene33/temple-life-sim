extends CanvasLayer
## Bug reports and notes: press F2 during a Season to write one.
##
## F2 takes a screenshot of the game as it was the moment you pressed it, pauses the Season and
## opens a small window to type in. Save (Ctrl+Enter) writes a folder under user://bug_reports/
## with everything a developer needs to understand what was going on:
##   report.md          your note, plus where and when (temple, day, hour, seed, who you play,
##                      who is selected, speed, camera, screen, Godot version)
##   screenshot.png     the game at the moment F2 was pressed (without this window)
##   recent_events.txt  the last events of the feed, secret ones included and marked
##   recent_inputs.txt  the last things you did (the play journal)
##   people.txt         everyone in the temple: where they are, what they are doing, mood, health
##   selected.txt       the selected person's whole mind, all-seeing (if someone is selected)
##   season.json        a save of this exact moment, to load and replay the Season up to here
##   simulation_state.json  current inventory, dialogue, beast and foreground battle facts
##   godot_log.txt      the end of Godot's own log (script errors land here)
## Esc or F2 closes it without saving. The Season resumes at the speed it had.

const Style = preload("res://scripts/ui/ui_style.gd")
const SeasonSave = preload("res://scripts/save/season_save.gd")

const KEY := KEY_F2
const DIR := "user://bug_reports"
const KINDS := ["Bug", "Idea", "Comment"]
const EVENT_LINES := 200
const INPUT_LINES := 60
const LOG_LINES := 300

var sim
var last_folder := ""            # the folder the last report went to (res-style user:// path)
var _shot: Image = null          # taken when F2 was pressed, before this window showed
var _speed_before := -1
var _root: Control
var _text: TextEdit
var _kind: OptionButton
var _status: Label
var _open_btn: Button


func _ready() -> void:
	layer = 49                 # over F6 battle (45) and F1, under the Esc menu (50)
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.35)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(center)
	var panel := Style.panel(Color(0.06, 0.05, 0.08, 0.96))
	panel.custom_minimum_size = Vector2(620, 0)
	center.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	panel.add_child(v)
	var head := HBoxContainer.new()
	v.add_child(head)
	var t := Style.label("Bug report or note", 20, Style.GOLD)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(t)
	_kind = OptionButton.new()
	for k in KINDS:
		_kind.add_item(k)
	_kind.focus_mode = Control.FOCUS_NONE
	head.add_child(_kind)
	v.add_child(Style.label("What happened, or what you think? A screenshot, the recent events and the state of the temple are saved with it.", 13, Style.PAPER))
	_text = TextEdit.new()
	_text.custom_minimum_size = Vector2(600, 220)
	_text.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_text.placeholder_text = "e.g. Brother Li walked through the refectory wall after breakfast."
	v.add_child(_text)
	_status = Style.label("", 13, Color(0.75, 0.85, 0.75))
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_status)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	v.add_child(row)
	_open_btn = Style.button("Open reports folder", false)
	_open_btn.pressed.connect(open_folder)
	row.add_child(_open_btn)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(gap)
	var cancel := Style.button("Cancel (Esc)", false)
	cancel.pressed.connect(close)
	row.add_child(cancel)
	var save := Style.button("Save (Ctrl+Enter)", false)
	save.pressed.connect(func(): save_and_close())
	row.add_child(save)
	_root.visible = false


func is_open() -> bool:
	return _root.visible


## Takes the screenshot first, then pauses and shows the window.
func open() -> void:
	if is_open():
		return
	_shot = _grab_screen()
	_speed_before = -1
	if sim != null and sim.get("speed_index") != null:
		_speed_before = sim.speed_index
		sim.set_speed(0)
	_text.text = ""
	_kind.select(0)
	_status.text = "Reports go to: " + ProjectSettings.globalize_path(DIR)
	_root.visible = true
	_text.grab_focus()


func close() -> void:
	if not is_open():
		return
	_root.visible = false
	_text.release_focus()
	if sim != null and _speed_before >= 0:
		sim.set_speed(_speed_before)
	_speed_before = -1


func save_and_close() -> String:
	var folder := save_report(_text.text, KINDS[_kind.selected])
	close()
	if folder == "":
		_toast("Could not save the report (see the Godot log).")
	else:
		_toast("Report saved to %s" % ProjectSettings.globalize_path(folder))
	return folder


func open_folder() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	OS.shell_open(ProjectSettings.globalize_path(last_folder if last_folder != "" else DIR))


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if event.keycode == KEY:
		if is_open():
			close()
		elif _can_open():
			open()
		else:
			return
		get_viewport().set_input_as_handled()
	elif is_open() and event.keycode == KEY_ESCAPE:
		close()
		get_viewport().set_input_as_handled()
	elif is_open() and (event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER) and event.is_command_or_control_pressed():
		save_and_close()
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if is_open():
		get_viewport().set_input_as_handled()   # typing never reaches the Season behind


func _can_open() -> bool:
	if sim == null:
		return true
	if sim.get("replaying") == true:
		return false
	return sim.get("game_menu") == null or not sim.game_menu.is_open()


func _grab_screen() -> Image:
	if DisplayServer.get_name() == "headless":
		return null   # nothing is drawn, and asking for the texture only prints an engine error
	var tex := get_viewport().get_texture()
	if tex == null:
		return null
	var img := tex.get_image()
	if img == null or img.is_empty():
		return null
	return img


# ---------------------------------------------------------------- the report

## Writes a report folder and returns its user:// path ("" if it could not be made).
## Can be called without the window (tests, or other systems that want to file a note).
func save_report(note: String, kind := "Bug") -> String:
	var stamp := Time.get_datetime_string_from_system(false, false).replace("T", "_").replace(":", "-")
	var base := stamp
	if sim != null and sim.has_method("day"):
		base += "_day%d" % sim.day()
	var slug := _slug(note)
	if slug != "":
		base += "_" + slug
	var folder := DIR.path_join(base)
	var n := 2
	while DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(folder)):
		folder = DIR.path_join("%s_%d" % [base, n])
		n += 1
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder)) != OK:
		push_warning("Bug report: could not make %s" % folder)
		return ""
	var files: Array = []
	if _shot == null:
		_shot = _grab_screen()
	if _shot != null and _shot.save_png(folder.path_join("screenshot.png")) == OK:
		files.append("screenshot.png")
	_shot = null
	if sim != null:
		if _write(folder, "recent_events.txt", recent_events()):
			files.append("recent_events.txt")
		if _write(folder, "recent_inputs.txt", recent_inputs()):
			files.append("recent_inputs.txt")
		if _write(folder, "people.txt", people()):
			files.append("people.txt")
		var sel := selected_mind()
		if sel != "" and _write(folder, "selected.txt", sel):
			files.append("selected.txt")
		if _can_snapshot() and _write(folder, "season.json", JSON.stringify(SeasonSave.snapshot(sim))):
			files.append("season.json")
		if _write(folder,"simulation_state.json",JSON.stringify(simulation_state(),"  ")):
			files.append("simulation_state.json")
	var glog := godot_log()
	if glog != "" and _write(folder, "godot_log.txt", glog):
		files.append("godot_log.txt")
	var report := "# %s\n\n%s\n\n## Where and when\n\n%s\n## Files\n\n" % [kind, note.strip_edges() if note.strip_edges() != "" else "(no text)", context()]
	for f in files:
		report += "- %s\n" % f
	if files.has("season.json"):
		report += "\nTo replay the recorded Season journal, back up your current save before replacing user://saves/season.json. F6 practice battles are not recorded in the Season journal; see simulation_state.json for their actual state.\n"
	if not _write(folder, "report.md", report):
		return ""
	last_folder = folder
	return folder


## A block of "- key: value" lines saying where the Season is.
func context() -> String:
	var lines: Array = []
	lines.append(["Written", Time.get_datetime_string_from_system(false, true)])
	lines.append(["Godot", Engine.get_version_info().get("string", "?")])
	var build_path := OS.get_executable_path().get_base_dir().path_join("BUILD.txt")
	if FileAccess.file_exists(build_path):
		lines.append(["Build", FileAccess.get_file_as_string(build_path).strip_edges().replace("\n", "; ")])
	lines.append(["OS", "%s %s" % [OS.get_name(), OS.get_version()]])
	lines.append(["Window", str(get_viewport().get_visible_rect().size)])
	if sim != null:
		if sim.get("temple") != null:
			lines.append(["Temple", SeasonSave.label_for(sim)])
		lines.append(["Season seed", str(sim.get("season_seed"))])
		lines.append(["World seed", str(sim.get("world_seed"))])
		lines.append(["Game minutes", str(sim.get("total_minutes"))])
		lines.append(["Sim steps", str(sim.get("steps"))])
		lines.append(["Speed before pause", str(_speed_before if _speed_before >= 0 else sim.get("speed_index"))])
		lines.append(["All-seeing", str(sim.get("all_seeing"))])
		var mode = sim.get("mode")
		if mode != null:
			lines.append(["Mode", "watching" if mode.get("watch") else "playing"])
			var p = mode.get("player")
			if p != null:
				lines.append(["Player", _who(p)])
		var s = sim.get("selected")
		if s != null and s.has_method("short_name"):
			lines.append(["Selected", _who(s)])
		var st = sim.get("selected_tile")
		if st is Vector2i and st != Vector2i(-1, -1):
			lines.append(["Selected tile", "%s (%s)" % [st, sim.map.room_at(st)]])
		var bs = sim.get("battle_sim")
		if bs != null and bs.visible:
			lines.append(["ATB battle", "real encounter" if bs.is_real() else "practice simulator"])
		var cv = sim.get("combat_view")
		if cv != null and cv.get("active") == true:
			lines.append(["Combat view", "open"])
		var cam = sim.get("camera")
		if cam != null:
			lines.append(["Camera", "%s zoom %.2f" % [cam.position.round(), cam.zoom.x]])
	var out := ""
	for l in lines:
		out += "- %s: %s\n" % l
	return out


func recent_events() -> String:
	var feed: Array = sim.get("feed") if sim.get("feed") != null else []
	var out := "Last %d events, oldest first. [secret] = the player was not meant to see it.\n\n" % mini(EVENT_LINES, feed.size())
	for i in range(maxi(0, feed.size() - EVENT_LINES), feed.size()):
		var e: Dictionary = feed[i]
		out += "%s%s\n" % ["" if e.get("public", true) else "[secret] ", _plain(str(e.get("text", ""))).trim_prefix("(secret) ")]
	return out


func recent_inputs() -> String:
	var mode = sim.get("mode")
	if mode == null or mode.get("inputs") == null:
		return ""
	var inputs: Array = mode.inputs
	var out := "Last %d things the player did, oldest first (sim step: command args).\n\n" % mini(INPUT_LINES, inputs.size())
	for i in range(maxi(0, inputs.size() - INPUT_LINES), inputs.size()):
		var a: Dictionary = inputs[i]
		var step := int(a.get("s", 0))
		out += "%d (day %d %s): %s %s\n" % [step, int(step / 1440.0) + 1, sim.fmt_time(fmod(step, 1440.0)), a.get("c", "?"), JSON.stringify(a.get("a", []))]
	return out


func people() -> String:
	var out := ""
	var cast: Array = sim.get("cast") if sim.get("cast") != null else []
	for d in cast:
		out += "%s\n" % _who(d)
		out += "    activity %s, goal %s, mood %.2f, health %.2f, hunger %.2f, energy %.2f, coins %d%s\n" % [
			str(d.get("activity")), str(d.get("goal_key")), float(d.get("mood")),
			d.health() if d.has_method("health") else -1.0,
			float(d.get("hunger")) if d.get("hunger") != null else -1.0,
			float(d.get("energy")) if d.get("energy") != null else -1.0,
			int(d.get("coins")) if d.get("coins") != null else 0,
			", ASLEEP" if d.get("asleep") == true else ""]
	return out


func selected_mind() -> String:
	var d = sim.get("selected")
	if d == null or d.get("mind") == null:
		return ""
	return "%s\n\n%s\n" % [_who(d), _plain(d.mind.describe(true))]


## Actual state at the report, not inferred from narrated events. Keep battle
## fields explicit because the simulator includes live Node/RefCounted references.
func simulation_state() -> Dictionary:
	var state := {"steps":sim.steps,"minute":sim.total_minutes}
	if sim.get("gear") != null:
		state.gear = SeasonSave._gear_custody(sim.gear)
	if sim.get("item_world") != null:
		state.keepsakes = sim.item_world.to_dict()
	if sim.get("conversations") != null:
		var c = sim.conversations
		state.conversation = c.active.duplicate(true)
		state.obligations = {"jobs":c.obligations.jobs.duplicate(true),"debts":c.obligations.debts.duplicate(true)}
		state.pledges = c.deeds.pledges.duplicate(true)
		state.errands = c.errands.jobs.duplicate(true)
		state.restitution = c.restitution.cases.duplicate(true)
	if sim.get("combat") != null and is_instance_valid(sim.combat.beast):
		var b = sim.combat.beast
		state.beast = {"name":b.beast_name,"seed":b.seed_value,"art_dir":b.art_dir,"base":b.base_id,"tile":[b.tile.x,b.tile.y],"state":b.state,"parts":b.parts.duplicate(true),"movement_rate":b.movement_rate()}
	var bs = sim.get("battle_sim")
	if bs != null and bs.visible and bs.battle != null:
		var bt = bs.battle
		var fighters: Array = []
		for f in bt.fighters:
			var anatomy: Array = []
			for p in f.parts:
				anatomy.append({"key":p.key,"hp":p.hp,"max":p.max,"crippled":p.crippled,"severed":p.severed})
			fighters.append({"id":f.id,"disciple_id":f.who.id if f.who != null else -1,"kind":f.kind,"name":f.name,"hp":f.hp,"max_hp":f.max_hp,"atb":f.atb,"cap":f.cap,"weapon":f.weapon,"out":f.out,"parts":anatomy})
		state.battle = {"real":bs.is_real(),"tick":bt.tick,"minute":bt.minute,"need":bs.need.get("need",""),"turn_stage":bs._turn.get("step",""),"fighters":fighters,"recent_events":bt.events.slice(-80)}
	return state


## The end of Godot's own log file, if file logging is on (it is by default on desktop).
func godot_log() -> String:
	var path := str(ProjectSettings.get_setting("debug/file_logging/log_path", "user://logs/godot.log"))
	if not FileAccess.file_exists(path):
		return ""
	var lines := FileAccess.get_file_as_string(path).split("\n")
	return "\n".join(lines.slice(maxi(0, lines.size() - LOG_LINES)))


func _who(d) -> String:
	var where := ""
	if d.get("tile") is Vector2i and sim != null and sim.get("map") != null:
		where = " at %s (%s)" % [d.tile, sim.map.room_at(d.tile)]
	return "#%s %s, %s%s" % [str(d.get("id")), d.short_name(), str(d.get("rank")), where]


func _can_snapshot() -> bool:
	return sim.get("mode") != null and sim.mode.get("knowledge") != null and sim.get("camera") != null \
		and sim.get("replaying") != true


func _write(folder: String, file: String, text: String) -> bool:
	var f := FileAccess.open(folder.path_join(file), FileAccess.WRITE)
	if f == null:
		push_warning("Bug report: could not write %s" % file)
		return false
	f.store_string(text)
	f.close()
	return true


static func _plain(bbcode: String) -> String:
	var re := RegEx.new()
	re.compile("\\[(?!LIE\\]|BLUFF\\])[^\\]]*\\]")
	return re.sub(bbcode, "", true)


## The first few words of the note, safe for a folder name.
static func _slug(note: String) -> String:
	var re := RegEx.new()
	re.compile("[^a-z0-9]+")
	var s := re.sub(note.to_lower(), "-", true).strip_edges()
	while s.begins_with("-"):
		s = s.substr(1)
	var words := s.split("-", false)
	return "-".join(words.slice(0, 6)).left(40)


func _toast(text: String) -> void:
	if sim != null and sim.get("ui") != null:
		sim.ui.toast(text, 4.0)

extends Control
## The Talk To window (docs/talk-to.md). What was said is on top, quick answers under it, and the
## line being built below: first what you are doing, then one drop-down for each part of it.
## The panel holds only the unfinished line. Nothing reaches the temple until Say.

const Style = preload("res://scripts/ui/ui_style.gd")
const PortraitSlot = preload("res://scripts/ui/portrait_slot.gd")
const Data = preload("res://scripts/talk/talk_data.gd")
const Pieces = preload("res://scripts/talk/pieces.gd")
const LIE := Color("#ff9d6b")
const TALL := Color("#9fd3c7")
const SOFT := Color(1, 1, 1, 0.6)
const ONE_TAP := ["accept", "refuse", "gesture", "silent", "goodbye", "greet"]
const TONES := ["Polite", "Warm", "Blunt"]
## Ways into the news. Each one starts an ordinary line that could be built from the other groups too.
const NEWS := "events"
const NEWS_WAYS := [["Tell them about it", "tell"], ["Ask them about it", "ask"], ["Give your opinion of it", "opinion"]]
const NEWS_HINTS := {"tell": "Say what happened, who did it or who saw it. If they did not know, now they do.",
	"ask": "They tell you what they saw or heard, or who else to ask.", "opinion": "Say what you think of it, where you were, or whose fault it was."}
const VOLUMES := ["Whisper", "Normal voice", "Loud"]

var mode
var line := {}
var at := 0                    # which of the line's ideas is open in the builder
var group := ""                # intent group chosen, before the intent is
var facing := -1

var _portrait
var _name: Label
var _around: Label
var _transcript: RichTextLabel
var _quick: VBoxContainer
var _build: VBoxContainer
var _scroll: ScrollContainer
var _quick_scroll: ScrollContainer
var _frame: Control
var _foot: VBoxContainer
var _preview: RichTextLabel
var _why: Label
var _dice := RandomNumberGenerator.new()   # for "Surprise me". The line it makes is what gets saved
var _say: Button
var _leave: Button
var _walk: Button
var _queued := false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	z_index = 1000   # above the passing notices
	var shade := ColorRect.new()
	shade.color = Color(0.04, 0.03, 0.02, 0.45)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var frame := Style.panel(Color(0.11, 0.08, 0.06, 0.97))
	center.add_child(frame)
	_frame = frame
	var column := VBoxContainer.new()
	var view := get_viewport_rect().size
	column.custom_minimum_size.x = clampf(view.x - 48.0, 320.0, 780.0)
	column.add_theme_constant_override("separation", 8)
	frame.add_child(column)

	var heading := HBoxContainer.new()
	heading.add_theme_constant_override("separation", 12)
	column.add_child(heading)
	_portrait = PortraitSlot.new()
	_portrait.clip_contents = true
	heading.add_child(_portrait)
	var names := VBoxContainer.new()
	names.alignment = BoxContainer.ALIGNMENT_CENTER
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(names)
	_name = _wrapped("", 21, Style.GOLD)
	names.add_child(_name)
	_around = _wrapped("", 13, SOFT)
	names.add_child(_around)
	var notes := _button("What I know…", func(): mode.sim.ui.people.open(facing if facing >= 0 else _listener().id))
	notes.tooltip_text = "Look up what you know about anybody, and who told you. The talk waits."
	heading.add_child(notes)
	_walk = _button("Walk away", func(): _speak_now({"i": "walk_away"}))
	_walk.tooltip_text = "Leave without a word. They will notice."
	heading.add_child(_walk)
	_leave = _button("Say goodbye", _on_leave)
	heading.add_child(_leave)

	_transcript = Style.rich()
	_transcript.scroll_following = true
	column.add_child(_transcript)
	_quick = VBoxContainer.new()
	_quick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_quick_scroll = ScrollContainer.new()
	_quick_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_quick_scroll.follow_focus = true
	column.add_child(_quick_scroll)
	_quick_scroll.add_child(_quick)
	column.add_child(HSeparator.new())
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	column.add_child(_scroll)
	_build = VBoxContainer.new()
	_build.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_build.add_theme_constant_override("separation", 5)
	_scroll.add_child(_build)
	_foot = VBoxContainer.new()
	column.add_child(_foot)
	_preview = Style.rich()
	_preview.fit_content = true
	_preview.scroll_active = false
	_foot.add_child(_preview)
	_why = _wrapped("", 13, SOFT)
	_foot.add_child(_why)
	_say = _button("Say it", _on_say)
	_say.custom_minimum_size.y = 38
	_foot.add_child(_say)
	for part in [_quick, _build, _foot, _transcript]:
		part.minimum_size_changed.connect(_fit)
	clear()


## Shares the height between the ready answers and the builder, so "Say it" is always on the screen.
func _fit() -> void:
	var answers := _quick.get_combined_minimum_size().y
	var parts := _build.get_combined_minimum_size().y if _scroll.visible else 0.0
	var rest := _frame.get_combined_minimum_size().y - _quick_scroll.custom_minimum_size.y - (_scroll.custom_minimum_size.y if _scroll.visible else 0.0)
	var room := maxf(get_viewport_rect().size.y - 24.0 - rest, 120.0)
	if answers + parts > room:
		answers = minf(answers, maxf(room * 0.42, room - parts))
		parts = minf(parts, room - answers)
	_quick_scroll.custom_minimum_size.y = answers
	_scroll.custom_minimum_size.y = parts


func _wrapped(text: String, size: int, color: Color) -> Label:
	var l := Style.label(text, size, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


func _button(text: String, pressed: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = {"hover": Color(0.33, 0.23, 0.14), "pressed": Color(0.42, 0.29, 0.16), "disabled": Color(0.15, 0.11, 0.09)}.get(state, Color(0.23, 0.17, 0.12))
		sb.draw_center = state != "focus"
		sb.border_color = Style.BRONZE if state != "disabled" else Color(0.55, 0.38, 0.2, 0.3)
		sb.set_border_width_all(1 if state != "focus" else 2)
		sb.set_corner_radius_all(4)
		sb.set_content_margin_all(5)
		sb.content_margin_left = 10
		sb.content_margin_right = 10
		b.add_theme_stylebox_override(state, sb)
	b.pressed.connect(pressed)
	return b


func _talk():
	return mode.sim.conversations


func _listener():
	var d = mode.sim.by_id.get(facing)
	return d if d != null and d in _talk().present() else _talk().partner()


func clear() -> void:
	line = {"ideas": [], "tone": 0, "volume": 1, "all": false}
	at = 0
	group = ""


# ---------------------------------------------------------------- drawing

func refresh() -> void:
	var talk = _talk()
	var other = _listener()
	if other == null or talk.active.is_empty():
		return
	var s: Dictionary = talk.active
	var charge: bool = talk.is_discipline()
	var done: bool = s.get("over", false)
	_name.text = other.full_title()
	_portrait.set_subject(other)
	_leave.text = "Continue" if charge else ("Close" if done else "Say goodbye")
	_leave.visible = not charge or s.get("discipline_answered", false)
	_walk.visible = not charge and not done
	var near: Array = []
	for r in s.log.slice(-2):
		for who in r.get("interest", []):
			var text := {"listens": "%s is listening.", "comes closer": "%s comes closer to hear.", "joins in": "%s joins in."}.get(who.doing, "") as String
			if who.shown and text != "" and not near.any(func(t): return t.begins_with(mode.sim.by_id[who.id].short_name())):
				near.append(text % mode.sim.by_id[who.id].short_name())
	_around.text = " ".join(PackedStringArray(near))
	_around.visible = _around.text != ""
	_transcript.clear()
	if s.log.is_empty():
		_words("Nobody has spoken yet. Choose what you want to do below, then fill in the details.", SOFT)
	for r in s.log:
		var mine: bool = r.speaker == mode.player.id
		var to_other: bool = int(r.to) != (other.id if mine else mode.player.id) and int(r.to) >= 0
		_words(("You" if mine else mode.sim.by_id[r.speaker].short_name()) + (" to %s" % mode.sim.by_id[int(r.to)].short_name() if to_other and int(r.to) != mode.player.id else "") + "  ", Style.GOLD)
		if r.get("marks", []).is_empty():
			_words(r.text + "\n", Style.PAPER)
		else:
			_marked(_transcript, r.segs, r.idea_marks)
			_words("\n", Style.PAPER)
	_transcript.custom_minimum_size.y = clampf(12.0 + 23.0 * maxi(s.log.size(), 1), 40.0, clampf(get_viewport_rect().size.y * 0.24, 90.0, 230.0))
	_fill_quick(done)
	_scroll.visible = not done
	_foot.visible = not done
	_fit()
	if not done:
		_fill_builder()
	else:
		_leave.grab_focus()


## A line of the player's with only the crooked parts coloured, each under its own tag.
func _marked(box: RichTextLabel, segs: Array, marks: Array) -> void:
	for k in segs.size():
		var tag: String = marks[k][0][0] if not marks[k].is_empty() else ""
		box.push_color(Style.PAPER if tag == "" else (TALL if tag == "TALL TALE" else LIE))
		box.add_text(segs[k] if tag == "" else "%s[%s] %s" % [" " if k > 0 else "", tag, segs[k].strip_edges(true, false)])
		box.pop()


func _words(text: String, color: Color) -> void:
	_transcript.push_color(color)
	_transcript.add_text(text)
	_transcript.pop()


func _empty(box: Container) -> void:
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free()


func _fill_quick(done: bool) -> void:
	_empty(_quick)
	if done:
		return
	var row: HFlowContainer = null
	var answering = null
	var ready: Array = _talk().quick_replies()
	for i in ready.size():
		var r: Dictionary = ready[i]
		if row == null or r.re != answering:
			answering = r.re
			_quick.add_child(_wrapped("%s: %s" % [mode.sim.by_id[_talk().owner_of(_talk().active, r.re)].short_name(), r.words] if r.re != null else "Ready things to say:", 13, SOFT))
			row = HFlowContainer.new()
			_quick.add_child(row)
		var whole := {"ideas": [r.idea], "tone": r.tone, "volume": 1, "all": false}
		var b := _button(r.label, _take_shortcut.bind(r))
		b.tooltip_text = "You will say: " + _talk().preview(whole, _listener())
		var tags: Array = _talk().marks(whole, mode.player, _listener())
		if not tags.is_empty():
			b.add_theme_color_override("font_color", TALL if tags == ["TALL TALE"] else LIE)
		row.add_child(b)
		if r.re != null and (i == ready.size() - 1 or ready[i + 1].re != r.re):
			_own_words(row, r.re)


## The way into the builder with the subject already filled in. The ready answers are only a start.
func _own_words(row: HFlowContainer, re: Dictionary) -> void:
	var t: Dictionary = _talk().target_of(_talk().active, re)
	var starts := []
	var subj = _talk().small.subject_of(t)
	if t.get("topic", {}).get("on", "") == "suppose":
		var e: Dictionary = t.topic.duplicate()
		e.erase("on")
		e.erase("ask")
		starts.append(["Make your own answer…", {"i": "would", "suppose": e}])
	elif t.has("suppose"):
		starts.append(["Say what you would do…", {"i": "would", "suppose": t.suppose.duplicate(true)}])
	elif subj != null:
		var about_me: bool = _talk().small.is_person(subj) and int(subj.who) == mode.player.id
		if not about_me or t.i == "ask":
			starts.append(["Make your own answer…" if t.i == "ask" else "Say your own thing…", {"i": "chat", "subject": subj}])
		if not about_me:
			starts.append(["Ask your own question…", {"i": "ask", "topic": {"on": "person", "who": int(subj.who)} if _talk().small.is_person(subj) else {"on": "idea", "what": subj}}])
	for r in starts:
		var b := _button(r[0], _start_own.bind(r[1], re))
		b.add_theme_color_override("font_color", Style.GOLD)
		row.add_child(b)


## The people page starts a question about whoever is open there.
func ask_about(id: int) -> void:
	line = {"ideas": [{"i": "ask", "topic": {"on": "person", "who": id}}], "tone": 0, "volume": 1, "all": false}
	at = 0
	group = "find"
	redraw()


func _start_own(d: Dictionary, re: Dictionary) -> void:
	d = d.duplicate(true)
	d.re = re.duplicate()
	line = {"ideas": [d], "tone": 0, "volume": 1, "all": false}
	at = 0
	group = _group_of(d)
	redraw()


## From Teach a basic skill to the offer that teaches a named technique.
func _start_own_technique() -> void:
	var d := {"i": "offer", "give": {"a": "form"}}
	if line.ideas[at].has("re"):
		d.re = line.ideas[at].re
	line.ideas[at] = d
	group = Data.intent("offer").group
	redraw()


## A bare yes, no or nod is one tap. Everything else opens in the builder, ready to say or change.
func _take_shortcut(r: Dictionary) -> void:
	var whole := {"ideas": [r.idea.duplicate(true)], "tone": r.tone, "volume": 1, "all": false}
	if r.idea.i in ONE_TAP and r.idea.get("mean", true) and not r.idea.has("condition"):
		_finish(whole)
		return
	line = whole
	at = 0
	group = _group_of(r.idea)
	redraw()


func redraw() -> void:
	if not _queued:
		_queued = true
		_redraw.call_deferred()


func _redraw() -> void:
	_queued = false
	if is_inside_tree() and not _talk().active.is_empty() and not _talk().active.get("over", false):
		_fill_builder()


func _fill_builder() -> void:
	var talk = _talk()
	var p = mode.player
	var li = _listener()
	var pieces = talk.pieces
	_empty(_build)
	var ideas: Array = line.ideas
	if ideas.size() > 0:
		var tabs := HBoxContainer.new()
		_build.add_child(tabs)
		for k in ideas.size():
			var tab := _button(("%d. " % (k + 1) if ideas.size() > 1 else "") + _label(ideas[k]), _open_idea.bind(k))
			tab.disabled = k == at
			tabs.add_child(tab)
		if ideas.size() < 3 and at < ideas.size() and talk.problem(line, li) == "":
			tabs.add_child(_button("+ Say something more", _open_idea.bind(ideas.size())))
		if at < ideas.size():
			if ideas[at].i in ["riddle", "story", "chat", "would"] or ideas[at].i == "ask" and ideas[at].get("topic", {}).get("on", "") in ["idea", "suppose"]:
				var lucky := _button("Surprise me", _surprise)
				lucky.tooltip_text = "Make one up at random. You can change any part of it."
				tabs.add_child(lucky)
			tabs.add_child(_button("Delete this part", _remove_idea))
	var d: Dictionary = ideas[at] if at < ideas.size() else {}
	var hanging: Array = talk.hanging(p, talk.active)
	var target: Dictionary = talk.target_of(talk.active, d.get("re", {})) if not d.is_empty() else (hanging[0].idea if not hanging.is_empty() else {})
	if at > 0:
		_choice("Joining word", Pieces.JOINS, d.get("join", "and") if not d.is_empty() else "and", func(v): _set_join(v), not d.is_empty())
	# What are you doing?
	var allowed: Array = pieces.intents(p, li, target if not target.is_empty() or hanging.is_empty() else hanging[0].idea)
	var groups: Array = Data.file("intents").groups.filter(func(g): return allowed.any(func(r): return Data.intent(r[1]).group == g.id)).map(func(g): return [g.label, g.id])
	var news: Array = talk.small.events(p, li)
	if not news.is_empty() or group == NEWS:
		groups.insert(mini(1, groups.size()), ["Talk about something that happened", NEWS])
	_choice("You want to…", groups, group if group != "" else null, func(v): group = v; redraw())
	if group == NEWS:
		_news_choices(d, news)
	elif group != "":
		_choice("Which one?", allowed.filter(func(r): return Data.intent(r[1]).group == group), d.get("i"), _pick_intent, true, false, Callable(), func(id): return Data.intent(id).hint)
	if not d.is_empty():
		var note := _row("")
		note.add_child(_wrapped(NEWS_HINTS[_news_way(d)] if group == NEWS else Data.intent(d.i).hint, 13, SOFT))
		if not hanging.is_empty():
			var rows: Array = [["Nothing, this is a new subject", null]]
			for h in hanging:
				rows.append(["%s: %s" % [mode.sim.by_id[h.who].short_name(), h.words], h.re])
			_choice("In answer to", rows, d.get("re"), _set_answering, true, true)
		for f in pieces.fields(d, p, li, target):
			if group == NEWS and f.path in [["subject"], ["topic"]]:
				continue   # chosen above
			if group == NEWS and f.path == ["think", "k"]:
				f.rows = f.rows.filter(func(r): return (r[1] in talk.news.FACTS) == (_news_way(d) == "tell"))
			_choice(f.label, f.rows, f.value, _set_piece.bind(f.path), true, not f.rows.is_empty() and f.rows[0][1] == null, Callable() if f.needed or f.value == null or f.path.size() > 1 or f.path == ["mean"] else _set_piece.bind(null, f.path))
			if f.get("note", "") != "":
				_build.add_child(_wrapped(f.note, 13, SOFT))
		if d.i == "teach":
			if pieces.Learning.teachable(mode.sim, p, li).is_empty():
				_build.add_child(_wrapped("You have no technique to teach %s now. %s" % [li.short_name(), pieces.Learning.not_offered(mode.sim, p, li)], 13, SOFT))
			elif at == 0:
				_build.add_child(_button("Teach one of your techniques instead", _start_own_technique))
		var more: Array = pieces.extras(d, p, li)
		if not more.is_empty():
			var add := MenuButton.new()
			add.text = "+ Add a detail (optional)"
			add.flat = false
			for r in more:
				add.get_popup().add_item(r[0])
			add.get_popup().index_pressed.connect(func(i): _add_piece(more[i][1]))
			_row("").add_child(add)
	_build.add_child(HSeparator.new())
	var how := _row("Tone, volume, who to")
	_select(how, _pairs(TONES), int(line.tone), func(v): line.tone = v; redraw())
	var volumes := _pairs(VOLUMES)
	if talk._distance(p, li) > 1:
		volumes.pop_front()
	_select(how, volumes, int(line.volume), func(v): line.volume = v; redraw())
	var people: Array = talk.present()
	if people.size() > 1:
		var whom: Array = people.map(func(o): return ["To " + o.short_name(), o.id]) + [["To everybody here", -1]]
		_select(how, whom, -1 if line.all else li.id, _set_listener)
	_show_preview()
	_fit()


## Which event, and then whether to tell, ask or judge.
func _news_choices(d: Dictionary, news: Array) -> void:
	var small = _talk().small
	var e = small.subject_of(d) if d.get("i", "") in ["chat", "ask"] else null
	if not small.is_event(e):
		e = null
	elif not news.any(func(r): return small.key(r[1]) == small.key(e)):
		news = [[_talk().words.cap(small._name(e, mode.player, _listener())), e]] + news   # they just told you
	_choice("What happened?", news, e, func(v): _start_news(v, _news_way(d) if e != null else "tell"))
	if e != null:
		_choice("What do you do?", NEWS_WAYS, _news_way(d), func(v): _start_news(e, v))


func _label(d: Dictionary) -> String:
	if _talk().small.is_event(_talk().small.subject_of(d)) and d.i in ["chat", "ask"]:
		return NEWS_WAYS.filter(func(r): return r[1] == _news_way(d))[0][0]
	return Data.intent(d.i).label


static func _news_way(d: Dictionary) -> String:
	if d.i == "ask":
		return "ask"
	return "tell" if d.get("think", {}).get("k", "") in ["tell", "who", "witness"] else "opinion"


func _start_news(e: Dictionary, way: String) -> void:
	var old: Dictionary = line.ideas[at] if at < line.ideas.size() else {}
	var d := {"i": "chat", "subject": e.duplicate()}
	if way == "ask":
		d = {"i": "ask", "topic": {"on": "idea", "what": e.duplicate(), "ask": "tell"}}
	elif way == "tell":
		d.think = {"k": "tell", "v": "what"}
	for part in ["re", "join"]:
		if old.has(part):
			d[part] = old[part]
	if at > 0:
		d.join = old.get("join", "and")
	if at < line.ideas.size():
		line.ideas[at] = d
	else:
		line.ideas.append(d)
	redraw()


func _pairs(names: Array) -> Array:
	var out := []
	for i in names.size():
		out.append([names[i], i])
	return out


func _show_preview() -> void:
	var wrong: String = "" if line.ideas.is_empty() else _talk().problem(line, _listener())
	var text: String = "" if line.ideas.is_empty() or wrong != "" else _talk().preview(line, _listener())
	_preview.clear()
	_why.text = ""
	if text == "":
		_preview.push_color(SOFT)
		_preview.add_text(wrong if wrong != "" else "Your sentence appears here. Choose what to say, or tap a ready answer.")
		_preview.pop()
	else:
		var marks: Array = _talk().idea_marks(line, mode.player, _listener())
		_preview.push_color(Style.GOLD)
		_preview.add_text("You will say:  ")
		_preview.pop()
		_marked(_preview, _talk().words.segs, marks)
		var reasons := []
		for m in marks:
			if not m.is_empty() and not m[0][1] in reasons:
				reasons.append(m[0][1])
		_why.text = " ".join(PackedStringArray(reasons))
	_why.visible = _why.text != ""
	_say.disabled = text == ""


func _row(title: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	var l := _wrapped(title, 14, SOFT)
	l.size_flags_horizontal = Control.SIZE_FILL
	l.custom_minimum_size.x = 150
	row.add_child(l)
	_build.add_child(row)
	return row


func _choice(title: String, rows: Array, value, chosen: Callable, live := true, none_ok := false, remove := Callable(), hint := Callable()) -> void:
	if not live:
		return
	var row := _row(title)
	_select(row, rows, value, chosen, none_ok, hint)
	if remove.is_valid():
		var b := _button("✕", remove)
		b.tooltip_text = "Leave this out"
		row.add_child(b)


func _select(row: HBoxContainer, rows: Array, value, chosen: Callable, none_ok := false, hint := Callable()) -> void:
	var b := OptionButton.new()
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.clip_text = true
	b.fit_to_longest_item = false
	var now := -1
	for i in rows.size():
		b.add_item(str(rows[i][0]))
		if hint.is_valid():
			b.get_popup().set_item_tooltip(i, hint.call(rows[i][1]))
		if (value == null and none_ok and rows[i][1] == null) or (value != null and _talk().pieces._same(value, rows[i][1])):
			now = i
	b.select(now)
	if now < 0:
		b.text = "Choose…"
		b.add_theme_color_override("font_color", Style.GOLD)
	b.tooltip_text = b.text if now < 0 or not hint.is_valid() else hint.call(rows[now][1])
	b.item_selected.connect(func(i): chosen.call(rows[i][1]))
	row.add_child(b)


# ---------------------------------------------------------------- editing

func _open_idea(k: int) -> void:
	at = k
	group = _group_of(line.ideas[k]) if k < line.ideas.size() else ""
	redraw()


func _group_of(d: Dictionary) -> String:
	return NEWS if d.i in ["chat", "ask"] and _talk().small.is_event(_talk().small.subject_of(d)) else Data.intent(d.i).group


func _surprise() -> void:
	var d: Dictionary = line.ideas[at]
	line.ideas[at] = _talk().play.surprise(d, mode.player, _listener(), _dice) if d.i in ["riddle", "story"] else _talk().small.surprise(d, mode.player, _listener(), _dice)
	redraw()


func _remove_idea() -> void:
	line.ideas.remove_at(at)
	if not line.ideas.is_empty():
		line.ideas[0].erase("join")
	_open_idea(maxi(0, at - 1))


func _set_join(word: String) -> void:
	line.ideas[at].join = word
	redraw()


func _pick_intent(id: String) -> void:
	var old: Dictionary = line.ideas[at] if at < line.ideas.size() else {}
	var d := {"i": id}
	# Keep whatever still makes sense from the idea it replaces.
	for part in Data.intent(id).needs:
		if old.has(part):
			d[part] = old[part]
	if old.has("re"):
		d.re = old.re
	elif old.is_empty():
		for h in _talk().hanging(mode.player, _talk().active):
			if h.hang in ["question", "request", "offer", "claim"] and not line.ideas.any(func(o): return o.get("re") == h.re) or Data.intent(id).get("reply", false):
				d.re = h.re
				break
	if at > 0:
		d.join = old.get("join", "and")
	if at < line.ideas.size():
		line.ideas[at] = d
	else:
		line.ideas.append(d)
	redraw()


func _set_answering(re) -> void:
	if re == null:
		line.ideas[at].erase("re")
	else:
		line.ideas[at].re = re
	redraw()


func _set_piece(value, path: Array) -> void:
	_loosen(line.ideas[at], path, value)
	Pieces.put(line.ideas[at], path, value)
	redraw()


## Another kind of thought or question starts empty, and a new subject keeps only what still fits.
func _loosen(d: Dictionary, path: Array, value) -> void:
	if path == ["think", "k"]:
		d.erase("think")
	elif path == ["subject"] and d.has("think") and d.think.has("k"):
		var small = _talk().small
		if not d.think.k in small.kinds(value, mode.player) or (small.LISTS.has(d.think.k) and d.think.has("v") and not small.pieces(d.think.k, value, mode.player).any(func(r): return r[1] == d.think.v)):
			d.erase("think")
	elif path == ["topic", "ask"]:
		d.topic.erase("with")
		d.topic.erase("thing")
	elif path == ["suppose", "e"]:
		d.erase("suppose")
		d.erase("would")
	elif path == ["topic", "e"]:
		d.topic.erase("who")
	elif path == ["topic", "with"] and value == null:
		d.topic.erase("thing")


func _add_piece(slot: String) -> void:
	var v = _talk().pieces.first(line.ideas[at], slot, mode.player, _listener())
	if v != null:
		Pieces.put(line.ideas[at], [slot], v)
	redraw()


func _set_listener(id: int) -> void:
	line.all = id == -1
	if id >= 0:
		facing = id
	redraw()


# ---------------------------------------------------------------- speaking

func _speak_now(d: Dictionary) -> void:
	_finish({"ideas": [d], "tone": 0, "volume": 1, "all": false})


func _on_say() -> void:
	_finish(line)


func _finish(whole: Dictionary) -> void:
	if _listener() != _talk().partner():
		whole.to = _listener().id
	var spoken: Dictionary = whole
	clear()
	if not mode.say_line(spoken):
		refresh()


func _on_leave() -> void:
	if _talk().active.get("over", false) or _talk().is_discipline() or _talk().active.log.is_empty():
		mode.act("conversation_leave")
	else:
		_speak_now({"i": "goodbye"})

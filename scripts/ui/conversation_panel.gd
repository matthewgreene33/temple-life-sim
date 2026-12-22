extends Control

const Style = preload("res://scripts/ui/ui_style.gd")
const PortraitSlot = preload("res://scripts/ui/portrait_slot.gd")

var mode
var _portrait
var _name: Label
var _transcript: RichTextLabel
var _prompt: Label
var _choices: VBoxContainer
var _choice_scroll: ScrollContainer
var _leave: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.color = Color(0.04, 0.03, 0.02, 0.55)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := Style.panel(Color(0.11, 0.08, 0.06))
	center.add_child(panel)
	var column := VBoxContainer.new()
	var viewport := get_viewport_rect().size
	column.custom_minimum_size.x = clampf(viewport.x - 48.0, 320.0, 620.0)
	column.add_theme_constant_override("separation", 10)
	panel.add_child(column)

	var heading := HBoxContainer.new()
	heading.add_theme_constant_override("separation", 12)
	column.add_child(heading)
	_portrait = PortraitSlot.new()
	heading.add_child(_portrait)
	var name_column := VBoxContainer.new()
	name_column.alignment = BoxContainer.ALIGNMENT_CENTER
	name_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(name_column)
	_name = Style.label("", 21, Style.GOLD)
	_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name_column.add_child(_name)
	_leave = Button.new()
	_leave.text = "Leave conversation"
	_leave.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_leave.pressed.connect(func(): mode.act("conversation_leave"))
	heading.add_child(_leave)

	_transcript = Style.rich()
	_transcript.custom_minimum_size.y = clampf(viewport.y - 470.0, 90.0, 190.0)
	_transcript.scroll_following = true
	column.add_child(_transcript)
	_prompt = Style.label("",15,Style.GOLD)
	_prompt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_prompt)
	_choice_scroll = ScrollContainer.new()
	_choice_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_choice_scroll.follow_focus = true
	column.add_child(_choice_scroll)
	_choices = VBoxContainer.new()
	_choices.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_choice_scroll.add_child(_choices)


func refresh() -> void:
	var system = mode.sim.conversations
	var other = system.partner()
	if other == null:
		return
	var discipline: bool = system.is_discipline()
	_name.text = other.full_title()
	_leave.text = "Continue" if discipline else "Leave conversation"
	_leave.visible = not discipline or system.active.get("discipline_answered", false)
	_portrait.set_subject(other)
	_transcript.clear()
	var preview: String = system.Composer.preview(system)
	if system.active["lines"].is_empty() and preview == "":
		_transcript.push_color(Style.PAPER)
		_transcript.add_text("Build your line below. You’ll review it before speaking.")
		_transcript.pop()
	for line in system.active["lines"]:
		_transcript.push_color(Style.GOLD)
		_transcript.add_text(("You" if line["speaker"] == mode.player.id else other.short_name()) + "\n")
		_transcript.pop()
		_transcript.add_text(str(line.get("marker","")) + line["text"] + "\n\n")

	_prompt.text = system.Composer.prompt(system)
	if preview != "":
		_transcript.push_color(Style.GOLD)
		_transcript.add_text("Preview · " + preview + "\n")
		_transcript.pop()
	for child in _choices.get_children():
		_choices.remove_child(child)
		child.queue_free()
	var fields: Array = system.Composer.form_fields(system)
	for i in fields.size():
		_add_field(i, fields[i])
	var controls := HBoxContainer.new()
	_choices.add_child(controls)
	for choice in system.panel_choices():
		if choice[0] not in ["compose:say","compose:cancel"]:
			continue
		var response := Button.new()
		response.text = choice[1]
		response.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if response.text.begins_with("[LIE]") or response.text.begins_with("[BLUFF]"):
			response.add_theme_color_override("font_color", Color("#ffbd83"))
		var id: String = choice[0]
		response.pressed.connect(func(): mode.act("conversation_choice", [id]))
		controls.add_child(response)
	_choice_scroll.custom_minimum_size.y = minf(maxf(40.0, fields.size() * 42.0 + (36.0 if controls.get_child_count() else 0.0)), clampf(get_viewport_rect().size.y - 300.0, 140.0, 370.0))
	if fields.is_empty():
		_leave.grab_focus()


func _add_field(index: int, field: Dictionary) -> void:
	var row := HBoxContainer.new()
	_choices.add_child(row)
	var prompt := Style.label(str(field.prompt).get_slice("  ›  ", str(field.prompt).get_slice_count("  ›  ") - 1), 13)
	prompt.custom_minimum_size.x = 110
	prompt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.add_child(prompt)
	var select := OptionButton.new()
	select.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	select.clip_text = true
	select.add_item("Choose…")
	select.set_item_disabled(0, true)
	var ids: Array = [""]
	var chosen := 0
	for choice in field.rows:
		select.add_item(choice[1])
		ids.append(choice[0])
		if choice[0] == field.selected:
			chosen = ids.size() - 1
	select.select(chosen)
	select.tooltip_text = select.get_item_text(chosen)
	row.add_child(select)
	select.item_selected.connect(func(i): _edit_field.call_deferred(index, ids[i]))


func _edit_field(index: int, id: String) -> void:
	var system = mode.sim.conversations
	if system.active.is_empty() or id == "":
		return
	var history: Array = system.active.get("compose_history", [])
	if index < 0 or index > history.size():
		return
	var keep := {}
	for i in range(index+1, history.size()):
		var previous: String = history[i].get("_field",{}).get("selected","")
		if previous.begins_with("compose:tone:") or previous.begins_with("compose:volume:"):
			keep[previous.get_slice(":",1)] = previous
	while system.active.get("compose_history", []).size() > index:
		var before: int = system.active.get("compose_history", []).size()
		mode.act("conversation_choice", ["compose:back"])
		if system.active.get("compose_history", []).size() >= before:
			return
	if not system.panel_choices().any(func(r): return r[0] == id):
		return
	mode.act("conversation_choice", [id])
	# Keep independent delivery choices when they still apply. Never replay an offer,
	# recipient, evidence selection, or Say button from a replaced branch.
	for kind in ["tone","volume"]:
		if keep.has(kind) and system.panel_choices().any(func(r): return r[0] == keep[kind]):
			mode.act("conversation_choice", [keep[kind]])

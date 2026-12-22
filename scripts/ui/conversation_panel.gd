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
	_transcript.custom_minimum_size.y = clampf(viewport.y - 410.0, 106.0, 220.0)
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
	for choice in system.panel_choices():
		var response := Button.new()
		response.text = choice[1]
		response.tooltip_text = choice[1]
		if response.text.begins_with("[LIE]") or response.text.begins_with("[BLUFF]"):
			response.add_theme_color_override("font_color", Color("#ffbd83"))
		response.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		response.clip_text = true
		response.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var id: String = choice[0]
		response.pressed.connect(func(): mode.act("conversation_choice", [id]))
		_choices.add_child(response)
	_choice_scroll.custom_minimum_size.y = minf(_choices.get_child_count() * 36.0, 184.0)
	_choice_scroll.scroll_vertical = 0
	if _choices.get_child_count() == 0:
		_leave.grab_focus()
	else:
		_choices.get_child(0).grab_focus()

extends PanelContainer
## Click-to-inspect (systems-map.md §24c), with a portrait slot and knowledge-limited text.
##
##   Watch mode: main.describe() (the fair view, or everything with All-seeing on).
##   Play mode:  only what your character knows (§24d), built from knowledge.gd:
##               names you've learned, traits you've noticed, how they treat you, rumours.
##   Yourself:   you know your own heart, so your sheet is complete.

const Style = preload("res://scripts/ui/ui_style.gd")
const PortraitSlot = preload("res://scripts/ui/portrait_slot.gd")
const Knowledge = preload("res://scripts/watch/knowledge.gd")

var sim
var ui
var portrait
var name_label: Label
var sub_label: Label
var body: RichTextLabel
var follow_button: Button
var seeing_button: CheckButton


func _ready() -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Style.INK
	sb.border_color = Style.BRONZE
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(10)
	add_theme_stylebox_override("panel", sb)
	set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	offset_left = 10
	offset_right = 490
	offset_top = -540
	offset_bottom = -40
	var v := VBoxContainer.new()
	add_child(v)
	var head := HBoxContainer.new()
	v.add_child(head)
	portrait = PortraitSlot.new()
	head.add_child(portrait)
	var names := VBoxContainer.new()
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(names)
	name_label = Style.label("", 17)
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	names.add_child(name_label)
	sub_label = Style.label("", 12, Color(0.85, 0.8, 0.7))
	sub_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	names.add_child(sub_label)
	var buttons := HBoxContainer.new()
	names.add_child(buttons)
	follow_button = Style.button("Follow (F)", true)
	follow_button.toggled.connect(func(on): sim.follow = on and sim.selected != null)
	buttons.add_child(follow_button)
	seeing_button = Style.check("All-seeing")
	seeing_button.toggled.connect(func(on): sim.set_all_seeing(on))
	buttons.add_child(seeing_button)
	var close := Style.button("X", false)
	close.pressed.connect(func(): sim.select(null))
	buttons.add_child(close)
	body = Style.rich(func(meta): ui.on_meta_clicked(meta))
	v.add_child(body)
	visible = false


func refresh() -> void:
	var d = sim.selected
	if d != null and not is_instance_valid(d):
		d = null
	if d == null and sim.selected_tile.x < 0 and sim.info.is_empty():
		visible = false
		return
	visible = true
	if d == null and not sim.info.is_empty():
		portrait.visible = false
		follow_button.visible = false
		seeing_button.visible = false
		name_label.text = sim.info["title"]
		sub_label.text = sim.info["sub"]
		body.text = sim.info["body"]
		return
	follow_button.set_pressed_no_signal(sim.follow)
	seeing_button.visible = sim.mode.watch
	seeing_button.set_pressed_no_signal(sim.all_seeing)
	if d == null:
		portrait.visible = false
		follow_button.visible = false
		name_label.text = sim.tile_title(sim.selected_tile)
		sub_label.text = sim.tile_subtitle(sim.selected_tile)
		body.text = sim.describe_tile(sim.selected_tile)
		return
	portrait.visible = true
	follow_button.visible = true
	var mode = sim.mode
	if mode.watch:
		portrait.set_subject(d)
		name_label.text = d.full_title()
		sub_label.text = "%s, %d · %s" % [d.rank, d.age, d.hall]
		body.text = sim.describe(d)
	elif mode.is_player(d):
		portrait.set_subject(d)
		name_label.text = "%s (you)" % d.full_title()
		sub_label.text = "%s, %d · %s" % [d.rank, d.age, d.hall]
		# You know your own heart: the full sheet.
		var was: bool = sim.all_seeing
		sim.all_seeing = true
		body.text = sim.describe(d)
		sim.all_seeing = was
	else:
		var k = mode.knowledge
		var known: bool = k.knows_name(d)
		portrait.set_subject(d, not k.can_see_person(d) and not known)
		name_label.text = d.full_title() if known else "Someone you haven't met"
		sub_label.text = "%s · %s" % [d.rank, d.hall] if known else d.rank
		body.text = describe_known(d)
	portrait.queue_redraw()


## The inspect text in play mode: only what the player's character could know (§24c, §24d).
func describe_known(d) -> String:
	var k = sim.mode.knowledge
	var me = sim.mode.player
	var rec: Dictionary = k.record(d.id)
	var s := ""
	# Right now
	if k.can_see_person(d):
		var doing: String = d.cover_text if d.cover_text != "" else d.goal_text
		if d.goal_key in ["steal", "hide_loot"]:
			doing = "Walking somewhere, looking casual"
		s += "[b]Right now:[/b] %s\n" % doing
		s += "[b]Looks:[/b] %s" % _visible_mood(d)
		var hurt: Array = []
		for w in d.wounds.keys():
			if float(d.wounds[w]) > 0.05:
				hurt.append(w if w != "internal" else "pale, holding their side")
		if not hurt.is_empty():
			s += ", %s" % ", ".join(PackedStringArray(hurt))
		s += "\n"
	else:
		var where: String = rec["last_room"]
		if where == "":
			s += "[b]Right now:[/b] somewhere you can't see.\n"
		else:
			s += "[b]Right now:[/b] out of sight. Last seen in the %s, %s.\n" % [sim.map.room_name(where), _ago(float(rec["last_time"]))]
	if not k.knows_name(d):
		s += "\nYou'd have to get closer to learn who they are.\n"
		return s
	s += "Age about %d · from %s\n" % [d.age, d.home if int(rec["chats"]) > 0 else "???"]

	# What you know
	s += "\n[b]What you know[/b]\n"
	var shown: Array = k.revealed_traits(d)
	var words: Array = []
	for t in shown:
		words.append(Knowledge.trait_word(t, d.tv(t)))
	var unknown: int = 10 - shown.size()
	var nature := ", ".join(PackedStringArray(words))
	if unknown > 0:
		nature += ("  " if nature != "" else "") + "(??? %d more you haven't noticed yet)" % unknown
	s += "  Nature: %s\n" % nature
	var quirks: Array = k.seen_quirks(d)
	s += "  Habits you've seen: %s\n" % (", ".join(PackedStringArray(quirks)) if not quirks.is_empty() else "???")
	if float(rec["seen"]) >= 60.0:
		s += "  Feet: %s, %s\n" % [d.foot_size, d.sandal]
		s += "  Fights with: %s\n" % d.style["name"]
	if d.blade != null:
		s += "  Carries [color=#%s]%s[/color]. Everybody knows that sword.\n" % [d.blade["glow"].to_html(false), d.blade["name"]]
	if int(rec["chats"]) > 0:
		s += "  Always says: \"%s\"\n" % d.catchphrase

	# Between you
	s += "\n[b]Between you[/b]\n"
	var theirs: Dictionary = d.rel_to(me.id)
	var mine: Dictionary = me.rel_to(d.id)
	s += "  They seem %s toward you. You feel %s toward them.\n" % [Knowledge.feeling_word(theirs), Knowledge.feeling_word(mine)]
	var shared := 0
	for mm in me.memories:
		if String(mm["text"]).contains(d.short_name()) and shared < 3:
			s += "  Day %d: %s\n" % [mm["day"], mm["text"]]
			shared += 1

	# Heard about them
	var heard: Array = []
	for key in me.beliefs.keys():
		var b: Dictionary = me.beliefs[key]
		if b["thief"] == d.id:
			heard.append("Some say they opened %s's chest. (%s)" % [sim.by_id[b["victim"]].short_name(), b["source"]])
		elif b["victim"] == d.id:
			heard.append("Their %s went missing." % b["item"])
	for it in d.items:
		if it["missed"]:
			heard.append("Lost their %s (it was on the board)." % it["name"])
	if not heard.is_empty():
		s += "\n[b]Heard about them[/b]  [i](rumour)[/i]\n"
		for h in heard:
			s += "  %s\n" % h

	# Their people
	if float(rec["seen"]) >= 120.0:
		var friends: Array = []
		var rivals: Array = []
		for oid in d.rel.keys():
			var r: Dictionary = d.rel[oid]
			if not sim.by_id.has(oid) or oid == me.id:
				continue
			var o = sim.by_id[oid]
			if not k.knows_name(o):
				continue
			if float(r["affection"]) >= 0.3:
				friends.append(o.short_name())
			elif float(r["grudge"]) > 0.3 and float(rec["seen"]) >= 240.0:
				rivals.append(o.short_name())
		if not friends.is_empty() or not rivals.is_empty():
			s += "\n[b]Their people[/b]\n"
			if not friends.is_empty():
				s += "  Friends: %s\n" % ", ".join(PackedStringArray(friends))
			if not rivals.is_empty():
				s += "  Doesn't get on with: %s\n" % ", ".join(PackedStringArray(rivals))

	# Belongings: anything with your mark on it is a clue (§14).
	s += "\n[b]Belongings[/b]\n"
	var c = d.carrying
	if c != null and k.can_see_person(d) and int(c["owner"]) == me.id:
		s += "  [color=#ff8080][b]Something in their sleeve is marked with %s. That's YOUR mark.[/b][/color]\n" % c["mark"]
	elif d.blade != null:
		s += "  %s\n" % d.blade["name"]
	else:
		s += "  Nothing you've seen.\n"
	return s


func _visible_mood(d) -> String:
	if d.is_down():
		return "down on the ground"
	if d.asleep:
		return "asleep"
	if d.mood > 0.4:
		return "cheerful"
	if d.mood > 0.1:
		return "content"
	if d.mood > -0.1:
		return "calm"
	if d.mood > -0.4:
		return "a bit low"
	return "miserable"


func _ago(t: float) -> String:
	if t < 0.0:
		return "a while ago"
	var mins := int(sim.total_minutes - t)
	if mins < 5:
		return "just now"
	if mins < 60:
		return "%d minutes ago" % mins
	return "%d hours ago" % (mins / 60)

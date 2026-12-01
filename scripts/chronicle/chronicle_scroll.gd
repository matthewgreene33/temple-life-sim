extends CanvasLayer
## The Chronicle screen: unrolls the scroll, lets you pan along it, export it as a PNG and
## browse the archive of old scrolls.
##   Mouse wheel / drag / arrows / Home / End: move along the scroll
##   E: save as picture   A: archive   Esc: close

const Paper = preload("res://scripts/chronicle/scroll_paper.gd")
const Archive = preload("res://scripts/chronicle/chronicle_archive.gd")
const Voice = preload("res://scripts/voice/voice.gd")

const UNROLL_SECONDS := 2.2

var chronicle                 # chronicle.gd, optional
var data: Dictionary = {}
var root: Control
var clip: Control
var paper
var toast: Label
var hint: Label
var archive_panel: PanelContainer
var archive_list: ItemList
var archive_rows: Array = []
var offset := 0.0
var target_offset := 0.0
var unroll := 0.0
var dragging := false
var last_export := ""


func _ready() -> void:
	layer = 60
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	root.gui_input.connect(_on_root_input)
	add_child(root)
	var bg := ColorRect.new()
	bg.color = Color(0.06, 0.05, 0.045, 0.94)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bg)

	clip = Control.new()
	clip.clip_contents = true
	clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(clip)
	paper = Paper.new()
	paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip.add_child(paper)

	hint = Label.new()
	hint.text = Voice.ui("chronicle_screen.hint")
	hint.add_theme_color_override("font_color", Color(0.8, 0.72, 0.6))
	hint.position = Vector2(20, 14)
	root.add_child(hint)

	var buttons := HBoxContainer.new()
	buttons.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	buttons.position = Vector2(-520, 8)
	buttons.custom_minimum_size = Vector2(500, 0)
	buttons.alignment = BoxContainer.ALIGNMENT_END
	root.add_child(buttons)
	for spec in [["buttons.export", export_png], ["buttons.archive", toggle_archive], ["buttons.close", close]]:
		var b := Button.new()
		b.text = Voice.ui(spec[0])
		b.pressed.connect(spec[1])
		buttons.add_child(b)

	toast = Label.new()
	toast.add_theme_color_override("font_color", Color(0.95, 0.85, 0.6))
	toast.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	toast.position = Vector2(20, -40)
	toast.autowrap_mode = TextServer.AUTOWRAP_WORD
	toast.custom_minimum_size = Vector2(900, 0)
	root.add_child(toast)

	_build_archive()
	get_viewport().size_changed.connect(_fit)
	_fit()


func _build_archive() -> void:
	archive_panel = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.12, 0.09, 0.07, 0.97)
	sb.border_color = Color(0.6, 0.45, 0.25)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(12)
	archive_panel.add_theme_stylebox_override("panel", sb)
	archive_panel.visible = false
	root.add_child(archive_panel)
	var v := VBoxContainer.new()
	archive_panel.add_child(v)
	var t := Label.new()
	t.text = Voice.ui("chronicle_screen.archive_title")
	t.add_theme_font_size_override("font_size", 20)
	v.add_child(t)
	archive_list = ItemList.new()
	archive_list.custom_minimum_size = Vector2(620, 380)
	archive_list.item_activated.connect(_open_archived)
	archive_list.item_clicked.connect(func(i, _p, _b): _open_archived(i))
	v.add_child(archive_list)


func _fit() -> void:
	var vs: Vector2 = get_viewport().get_visible_rect().size
	var top := maxf(48.0, (vs.y - Paper.H) * 0.5)
	clip.position = Vector2(0, top)
	clip.size = Vector2(vs.x, Paper.H + 20)
	archive_panel.position = Vector2((vs.x - 650) * 0.5, maxf(40.0, (vs.y - 460) * 0.5))
	toast.position = Vector2(20, vs.y - 36)


func show_data(d: Dictionary) -> void:
	data = d
	paper.set_data(d)
	offset = 0.0
	target_offset = 0.0
	unroll = 0.0
	visible = true
	_toast(Voice.ui("toast.chronicle_ready"))


func _process(delta: float) -> void:
	if paper == null:
		return
	var vs: Vector2 = get_viewport().get_visible_rect().size
	var w: float = paper.total_width()
	unroll = minf(1.0, unroll + delta / UNROLL_SECONDS)
	# Unrolling: the visible width grows from the left like a scroll opening on a table.
	var eased := 1.0 - pow(1.0 - unroll, 3.0)
	clip.size.x = lerpf(60.0, vs.x, eased)
	var max_off := maxf(0.0, w - vs.x)
	target_offset = clampf(target_offset, 0.0, max_off)
	offset = lerpf(offset, target_offset, minf(1.0, delta * 10.0))
	var x := -offset
	if w < vs.x:
		x = (vs.x - w) * 0.5
	paper.position = Vector2(x, 10)


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_ESCAPE:
				if archive_panel.visible:
					archive_panel.visible = false
				else:
					close()
			KEY_E:
				export_png()
			KEY_A:
				toggle_archive()
			KEY_RIGHT, KEY_D:
				target_offset += 400.0
			KEY_LEFT, KEY_Q:
				target_offset -= 400.0
			KEY_HOME:
				target_offset = 0.0
			KEY_END:
				target_offset = 1e9
		get_viewport().set_input_as_handled()
	elif event is InputEventKey:
		get_viewport().set_input_as_handled()


func _on_root_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		match event.button_index:
			MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_RIGHT:
				target_offset += 160.0
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_LEFT:
				target_offset -= 160.0
			MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT:
				dragging = event.pressed
	elif event is InputEventMouseMotion and dragging:
		target_offset -= event.relative.x
		offset = target_offset


func _toast(t: String) -> void:
	if toast != null:
		toast.text = t


# ---------------------------------------------------------------- export

## Renders the whole scroll offscreen and saves it as a PNG next to the archived JSON.
## Returns the path, or "" if this renderer cannot read pixels back (e.g. --headless).
func export_png() -> String:
	if data.is_empty():
		return ""
	var path := Archive.png_path_for(data)
	var img: Image = await render_image(data)
	if img == null or img.is_empty():
		_toast(Voice.ui("toast.export_failed", {"reason": "no renderer"}))
		return ""
	var err := img.save_png(path)
	if err != OK:
		_toast(Voice.ui("toast.export_failed", {"reason": error_string(err)}))
		return ""
	last_export = path
	_toast(Voice.ui("toast.exported", {"path": Archive.os_path(path)}))
	return path


## Draws the scroll into an offscreen SubViewport and reads it back.
func render_image(d: Dictionary) -> Image:
	if DisplayServer.get_name() == "headless":
		return null
	var vp := SubViewport.new()
	var p = Paper.new()
	vp.add_child(p)
	p.set_data(d)
	vp.size = Vector2i(int(ceil(p.total_width())), int(Paper.H))
	vp.transparent_bg = false
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(vp)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	vp.queue_free()
	return img


# ---------------------------------------------------------------- archive

func toggle_archive() -> void:
	if archive_panel.visible:
		archive_panel.visible = false
	else:
		show_archive()


func show_archive() -> void:
	visible = true
	archive_rows = Archive.list()
	archive_list.clear()
	if archive_rows.is_empty():
		archive_list.add_item(Voice.ui("empty.archive"))
		archive_list.set_item_disabled(0, true)
	for row in archive_rows:
		archive_list.add_item(Voice.ui("chronicle_screen.archive_row", {"title": row["title"], "days": row["days"], "when": row["when"]}))
	archive_panel.visible = true


func _open_archived(i: int) -> void:
	if i < 0 or i >= archive_rows.size():
		return
	var d := Archive.load_scroll(archive_rows[i]["path"])
	if d.is_empty():
		return
	archive_panel.visible = false
	show_data(d)


func close() -> void:
	visible = false
	if chronicle != null and chronicle.has_method("close"):
		chronicle.close()
	else:
		queue_free()

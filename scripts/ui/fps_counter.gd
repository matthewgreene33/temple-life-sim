extends CanvasLayer
## F3: a small frame-rate readout in the bottom-left corner, for chasing a smooth frame rate.
##   FPS            frames drawn in the last second
##   avg / worst    frame time in milliseconds over the last second; the worst frame is the
##                  stutter you feel even when the average looks fine
##   1% low         the frame rate of the slowest 1% of frames
##   CPU            time spent running the game's scripts and logic each frame (process + physics)
##   draws          draw calls in the last frame (lots of them usually means a GPU-side cost)
## The choice is remembered for the rest of the session.

const KEY := KEY_F3
const WINDOW := 1.0            # seconds the averages cover

static var shown := true

var _label: Label
var _times: Array[float] = []  # frame times (ms) in the window
var _acc := 0.0
var _refresh := 0.0


func _ready() -> void:
	layer = 120
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Bottom left, just above the key hints, where no panel sits.
	_label = Label.new()
	_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_label.offset_left = 10
	_label.offset_right = 330
	_label.offset_top = -78
	_label.offset_bottom = -34
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_size_override("font_size", 13)
	_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_label.add_theme_constant_override("outline_size", 4)
	add_child(_label)
	visible = shown


func _process(delta: float) -> void:
	var ms := delta * 1000.0
	_times.append(ms)
	_acc += delta
	while _acc > WINDOW and _times.size() > 1:
		_acc -= _times.pop_front() / 1000.0
	_refresh -= delta
	if not visible or _refresh > 0.0:
		return
	_refresh = 0.25
	var n := _times.size()
	var total := 0.0
	var worst := 0.0
	for t in _times:
		total += t
		worst = maxf(worst, t)
	var avg := total / maxf(n, 1)
	var sorted := _times.duplicate()
	sorted.sort()
	var low_ms: float = sorted[clampi(int(n * 0.99), 0, n - 1)] if n > 0 else 0.0
	var cpu := (Performance.get_monitor(Performance.TIME_PROCESS) + Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)) * 1000.0
	var draws := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	_label.text = "%d FPS  ·  avg %.1f ms  ·  worst %.1f ms\n1%% low %d FPS  ·  CPU %.1f ms  ·  %d draws" % [
		int(round(Engine.get_frames_per_second())), avg, worst, int(round(1000.0 / maxf(low_ms, 0.001))), cpu, draws]
	var col := Color(0.6, 1.0, 0.6) if worst < 9.0 else (Color(1.0, 0.9, 0.5) if worst < 17.0 else Color(1.0, 0.55, 0.45))
	_label.add_theme_color_override("font_color", col)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY:
		shown = not shown
		visible = shown
		get_viewport().set_input_as_handled()

extends CanvasLayer
## F4: switch each graphics effect off and on while the game runs, to see what it costs.
## Read the F3 frame-rate counter with an effect on, then off: the difference is its price.
##
## It works on whatever 3D view is up (the diorama, the battle view): it finds the views'
## environments, cameras and lights itself, so nothing else has to report to it.
## An effect switched off here stays off even if another script turns it back on (the
## day/night cycle re-enables the sun's shadow every update, for instance). Switching it on
## again gives back exactly the value it had before.
## The choices are remembered for the rest of the session.

const KEY := KEY_F4
const RESCAN := 0.5            # seconds between looks for new views, lights and cameras

## id -> [label, on]
static var effects := {
	"volumetric_fog": ["Volumetric fog (haze round fires)", true],
	"ssao": ["Ambient occlusion (SSAO)", true],
	"dof": ["Depth of field (tilt-shift blur)", true],
	"glow": ["Glow (bloom)", true],
	"sun_shadows": ["Sun and moon shadows", true],
	"lamp_shadows": ["Lamp and brazier shadows", true],
	"fog": ["Distance fog", true],
}
const SCALES := [1.0, 0.75, 0.5]
static var scale_i := 0        # index into SCALES: 3D resolution
static var shown := false

var _envs: Array = []          # Environment
var _attrs: Array = []         # CameraAttributesPractical
var _suns: Array = []          # DirectionalLight3D
var _lamps: Array = []         # OmniLight3D / SpotLight3D
var _views: Array = []         # Viewports that draw 3D
var _scan_t := 0.0
var _boxes := {}
var _scale_btn: Button


func _ready() -> void:
	layer = 119
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 1000   # after everything else, so an effect held off is off when the frame is drawn
	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	panel.offset_left = -300
	panel.offset_top = 60
	panel.offset_right = -10
	add_child(panel)
	var box := VBoxContainer.new()
	panel.add_child(box)
	var title := Label.new()
	title.text = "Graphics effects (F4)"
	box.add_child(title)
	for id in effects:
		var cb := CheckBox.new()
		cb.text = effects[id][0]
		cb.button_pressed = effects[id][1]
		cb.focus_mode = Control.FOCUS_NONE
		cb.toggled.connect(func(on: bool): _set_effect(id, on))
		box.add_child(cb)
		_boxes[id] = cb
	_scale_btn = Button.new()
	_scale_btn.focus_mode = Control.FOCUS_NONE
	_scale_btn.pressed.connect(func():
		scale_i = (scale_i + 1) % SCALES.size()
		_show_scale()
		_rescan()
		_apply_scale())
	box.add_child(_scale_btn)
	var hint := Label.new()
	hint.text = "Compare the F3 counter with each one on and off."
	hint.add_theme_font_size_override("font_size", 11)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD
	box.add_child(hint)
	_show_scale()
	visible = shown


func _show_scale() -> void:
	_scale_btn.text = "3D resolution: %d%%" % int(SCALES[scale_i] * 100.0)


func _set_effect(id: String, on: bool) -> void:
	effects[id][1] = on
	if on:
		_restore(id)
	else:
		_scan_t = 0.0


func _process(delta: float) -> void:
	if not shown and scale_i == 0 and effects.values().all(func(e): return e[1]):
		return   # nothing to hold off: cost nothing while unused
	_scan_t -= delta
	if _scan_t <= 0.0:
		_scan_t = RESCAN
		_rescan()
	# Effects that are off are held off every frame; the rest are left alone.
	for e in _envs:
		if not is_instance_valid(e):
			continue
		_hold(e, "volumetric_fog", "volumetric_fog_enabled")
		_hold(e, "ssao", "ssao_enabled")
		_hold(e, "glow", "glow_enabled")
		_hold(e, "fog", "fog_enabled")
	for a in _attrs:
		if not is_instance_valid(a):
			continue
		_hold(a, "dof", "dof_blur_far_enabled")
		_hold(a, "dof", "dof_blur_near_enabled")
	for s in _suns:
		if is_instance_valid(s):
			_hold(s, "sun_shadows", "shadow_enabled")
	for l in _lamps:
		if is_instance_valid(l):
			_hold(l, "lamp_shadows", "shadow_enabled")
	_apply_scale()


func _apply_scale() -> void:
	var sc: float = SCALES[scale_i]
	for v in _views:
		if is_instance_valid(v) and v.scaling_3d_scale != sc:
			v.scaling_3d_scale = sc


## Keeps obj.prop false while the effect is off, remembering what it was first.
func _hold(obj: Object, id: String, prop: String) -> void:
	if effects[id][1]:
		return
	var key := "gfx_was_" + prop
	if not obj.has_meta(key):
		obj.set_meta(key, obj.get(prop))
	if obj.get(prop):
		obj.set(prop, false)


func _restore(id: String) -> void:
	var targets: Array = []
	var props: Array = []
	match id:
		"volumetric_fog": targets = _envs; props = ["volumetric_fog_enabled"]
		"ssao": targets = _envs; props = ["ssao_enabled"]
		"glow": targets = _envs; props = ["glow_enabled"]
		"fog": targets = _envs; props = ["fog_enabled"]
		"dof": targets = _attrs; props = ["dof_blur_far_enabled", "dof_blur_near_enabled"]
		"sun_shadows": targets = _suns; props = ["shadow_enabled"]
		"lamp_shadows": targets = _lamps; props = ["shadow_enabled"]
	for t in targets:
		if not is_instance_valid(t):
			continue
		for p in props:
			var key: String = "gfx_was_" + p
			if t.has_meta(key):
				t.set(p, t.get_meta(key))
				t.remove_meta(key)


func _rescan() -> void:
	_envs.clear()
	_attrs.clear()
	_suns.clear()
	_lamps.clear()
	_views = [get_tree().root]
	_walk(get_tree().root)


func _walk(n: Node) -> void:
	if n is WorldEnvironment and n.environment != null:
		_envs.append(n.environment)
	elif n is Camera3D:
		if n.environment != null:
			_envs.append(n.environment)
		if n.attributes is CameraAttributesPractical:
			_attrs.append(n.attributes)
	elif n is DirectionalLight3D:
		_suns.append(n)
	elif n is OmniLight3D or n is SpotLight3D:
		_lamps.append(n)
	elif n is SubViewport:
		_views.append(n)
	for c in n.get_children():
		_walk(c)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY:
		shown = not shown
		visible = shown
		get_viewport().set_input_as_handled()

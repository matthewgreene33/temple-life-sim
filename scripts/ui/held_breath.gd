extends CanvasLayer
## The "held breath" look while paused (systems-map.md §24a): the world desaturates a little
## and dims at the edges. Sits under the UI layer so panels stay in full colour.

const SHADER := """
shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float amount = 0.65;
void fragment() {
	vec3 c = texture(screen_tex, SCREEN_UV).rgb;
	float g = dot(c, vec3(0.299, 0.587, 0.114));
	vec3 held = mix(c, vec3(g) * vec3(1.03, 1.0, 0.94), amount);
	float d = distance(SCREEN_UV, vec2(0.5));
	held *= 1.0 - smoothstep(0.45, 0.85, d) * 0.35;
	COLOR = vec4(held, 1.0);
}
"""


func _ready() -> void:
	layer = 1
	var r := ColorRect.new()
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = SHADER
	var m := ShaderMaterial.new()
	m.shader = sh
	r.material = m
	add_child(r)
	var l := Label.new()
	l.text = "PAUSED  (the temple holds its breath)"
	l.set_anchors_preset(Control.PRESET_CENTER_TOP)
	l.offset_left = -200
	l.offset_right = 200
	l.offset_top = 120
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 18)
	l.add_theme_color_override("font_color", Color(1, 0.95, 0.85, 0.85))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(l)
	visible = false

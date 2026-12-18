// A soft additive light halo, billboarded to the camera: the "glow layer" around
// lanterns, braziers, candles and glowing eyes. Bright enough to feed the bloom.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;   // fog would be added to the whole quad and show as a square

uniform vec4 colour : source_color = vec4(1.0, 0.6, 0.25, 1.0);
uniform float energy = 1.5;
uniform float falloff = 2.2;
uniform float flicker = 1.0;   // set from script each frame

void vertex() {
	vec4 sx = INV_VIEW_MATRIX[0] * length(MODEL_MATRIX[0].xyz);
	vec4 sy = INV_VIEW_MATRIX[1] * length(MODEL_MATRIX[1].xyz);
	vec4 sz = INV_VIEW_MATRIX[2] * length(MODEL_MATRIX[2].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(sx, sy, sz, MODEL_MATRIX[3]);
}

void fragment() {
	float d = length(UV - vec2(0.5)) * 2.0;
	float a = pow(clamp(1.0 - d, 0.0, 1.0), falloff);
	ALBEDO = colour.rgb * energy * flicker * a;
}

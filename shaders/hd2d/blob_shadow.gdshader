// Soft contact shadow under a sprite's feet. Keeps sprites grounded even when
// the real shadow is faint (overcast, lantern light from straight above).
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform float strength = 0.45;

void fragment() {
	float d = length((UV - vec2(0.5)) * 2.0);
	ALBEDO = vec3(0.0);
	ALPHA = strength * clamp(1.0 - d * d, 0.0, 1.0);
}

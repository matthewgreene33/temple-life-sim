// Screen vignette and a touch of warm/cool grading for the HD-2D diorama look.
shader_type canvas_item;

uniform float strength = 0.45;
uniform float radius = 0.75;
uniform vec4 tint : source_color = vec4(0.05, 0.03, 0.08, 1.0);

void fragment() {
	vec2 uv = SCREEN_UV - vec2(0.5);
	uv.x *= SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x;
	float d = length(uv);
	float v = smoothstep(radius * 0.5, radius, d) * strength;
	COLOR = vec4(tint.rgb, v);
}

// Walls that fade see-through on whichever side faces the camera, so you can see into every
// building from any direction (diorama free camera). temple_diorama.gd stores per vertex, in
// CUSTOM0:
//   xy: the wall's outward direction on the ground (x, z); zero for things that never fade
//   z:  1 for parts that never fade (the mountain gate)
//   w:  the wall's full height
// and in CUSTOM1.xy the middle of its tile (x, z), so a whole tile fades together.
// CUSTOM1.z is the simulation crack flag, not a cosmetic randomized damage state.
// camera_back is the camera's horizontal direction from the scene toward the camera, set
// each frame by diorama_view.gd. A wall whose outside faces the camera fades to `ghost`
// opacity above solid_height (the foot of the wall stays, so you still see where it stands). So does any wall in the line of sight from the camera to the spot it looks at
// (focus), and walls right next to a low camera vanish altogether.
//
// The fade is dithered (a 4x4 ordered pattern in screen pixels) rather than alpha-blended:
// it suits the pixel art, keeps depth sorting exact inside the one big wall mesh, and keeps
// the walls in the depth prepass so fog, SSAO and depth of field still see them.
shader_type spatial;
render_mode cull_back;

uniform vec2 camera_back = vec2(0.0, 1.0);
uniform float solid_height = 0.35;
uniform float ghost = 0.12;                    // opacity of a fully faded wall
uniform float roughness_value = 0.85;
uniform vec3 focus = vec3(0.0, -100.0, 0.0);   // y below -50: no line-of-sight test
uniform vec3 camera_pos = vec3(0.0);
uniform float sight_width = 2.6;               // tiles either side of the line of sight
uniform float clear_depth = 0.0;               // a fight is shown: nothing nearer the camera than this hides it

varying float v_fade;   // 0 solid .. 1 faded to ghost
varying float v_hide;   // 1: gone (right by a low camera)
varying float v_y;
varying float v_cracked;
varying vec2 v_crack_uv;
varying float v_crack_seed;

// 1 when this tile stands between the camera and the focus and is taller than the sight line.
float in_the_way(vec2 tile, float top) {
	if (focus.y < -50.0) {
		return 0.0;
	}
	vec2 f = focus.xz;
	vec2 d = camera_pos.xz - f;
	float len2 = dot(d, d);
	if (len2 < 0.01) {
		return 0.0;
	}
	float t = dot(tile - f, d) / len2;
	if (t < 0.0 || t > 1.1) {
		return 0.0;
	}
	float side = length(tile - (f + d * t));
	float sight = mix(focus.y, camera_pos.y, clamp(t, 0.0, 1.0));
	float near = 1.0 - smoothstep(sight_width - 0.8, sight_width, side);
	return near * step(sight - 0.25, top);
}

void vertex() {
	vec2 n = CUSTOM0.xy;
	v_fade = 0.0;
	v_hide = 0.0;
	v_y = VERTEX.y;
	v_cracked = CUSTOM1.z * (1.0 - step(0.5, abs(NORMAL.y)));
	v_crack_uv = vec2(abs(NORMAL.x) > 0.5 ? VERTEX.z - CUSTOM1.y : VERTEX.x - CUSTOM1.x, VERTEX.y / max(CUSTOM0.w, 0.1));
	v_crack_seed = fract(sin(dot(CUSTOM1.xy, vec2(12.9898, 78.233))) * 43758.5453);
	if (CUSTOM0.w > solid_height && CUSTOM0.z < 0.5) {
		if (dot(n, n) > 0.01) {
			float facing = dot(normalize(n), normalize(camera_back));
			v_fade = smoothstep(0.25, 0.6, facing);
		}
		v_fade = max(v_fade, in_the_way(CUSTOM1.xy, CUSTOM0.w));
		if (focus.y > -50.0) {
			// Anything tall right by a low camera: fade, and right up close, gone.
			float d = distance(CUSTOM1.xy, camera_pos.xz);
			v_fade = max(v_fade, 1.0 - smoothstep(5.0, 8.0, d));
			v_hide = 1.0 - smoothstep(3.0, 5.0, d);
		}
	}
}

float bayer4(vec2 p) {
	ivec2 i = ivec2(mod(p, 4.0));
	int idx = i.x + i.y * 4;
	int m[16] = int[](0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5);
	return (float(m[idx]) + 0.5) / 16.0;
}

void fragment() {
	// VERTEX.z is how far in front of the camera this bit of wall is (negative).
	if (clear_depth > 0.0 && v_y > solid_height + 0.01 && -VERTEX.z < clear_depth - 0.9 * bayer4(FRAGCOORD.xy)) {
		discard;
	}
	if (v_y > solid_height + 0.01 && (v_fade > 0.001 || v_hide > 0.001)) {
		float opacity = mix(1.0, ghost, clamp(v_fade, 0.0, 1.0)) * (1.0 - clamp(v_hide, 0.0, 1.0));
		if (opacity < bayer4(FRAGCOORD.xy)) {
			discard;
		}
	}
	ALBEDO = COLOR.rgb;
	if (v_cracked > 0.5) {
		float y = v_crack_uv.y;
		float turn = floor(y * 13.0);
		float jitter = mix(fract(sin(turn * 31.2 + v_crack_seed * 17.0) * 519.3), fract(sin((turn + 1.0) * 31.2 + v_crack_seed * 17.0) * 519.3), fract(y * 13.0));
		float x = (v_crack_seed - 0.5) * 0.32 + (jitter - 0.5) * 0.16;
		float main_crack = (1.0 - smoothstep(0.009, 0.022, abs(v_crack_uv.x - x))) * step(0.18, y) * step(y, 0.84);
		float branch = (1.0 - smoothstep(0.006, 0.016, abs(v_crack_uv.x - x - (y - 0.46) * 0.8))) * step(0.46, y) * step(y, 0.67);
		ALBEDO *= mix(1.0, 0.23, max(main_crack, branch));
	}
	ROUGHNESS = roughness_value;
}

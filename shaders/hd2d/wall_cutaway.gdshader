// Walls that step down on whichever side faces the camera, so you can see into every building
// from any direction (diorama free camera). temple_diorama.gd stores per vertex, in CUSTOM0:
//   xy: the wall's outward direction on the ground (x, z); zero for things that never cut
//   z:  1 for parts that stay up when the wall drops (posts, the eave beam, door lintels)
//   w:  the wall's full height
// and in CUSTOM1.xy the middle of its tile (x, z), so a whole tile sinks together.
// camera_back is the camera's horizontal direction from the scene toward the camera, set
// each frame by diorama_view.gd. A wall whose outside faces the camera sinks to cut_height.
// So does any wall standing in the line of sight from the camera to the spot it looks at
// (focus), which matters when the camera comes down low among the buildings.
shader_type spatial;
render_mode cull_back;

uniform vec2 camera_back = vec2(0.0, 1.0);
uniform float cut_height = 0.35;
uniform float roughness_value = 0.85;
uniform vec3 focus = vec3(0.0, -100.0, 0.0);   // y below -50: no line-of-sight test
uniform vec3 camera_pos = vec3(0.0);
uniform float sight_width = 2.6;               // tiles either side of the line of sight

varying float v_cut;
varying float v_hide;   // sunk walls right by a low camera are left out: up close they're just dark slabs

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
	v_cut = 0.0;
	v_hide = 0.0;
	float block = 0.0;
	if (CUSTOM0.w > cut_height) {
		block = in_the_way(CUSTOM1.xy, CUSTOM0.w);
		// Anything tall right by a low camera goes too, even if the camera just sees over it.
		if (focus.y > -50.0) {
			block = max(block, 1.0 - smoothstep(5.0, 8.0, distance(CUSTOM1.xy, camera_pos.xz)));
		}
	}
	if (block > 0.0) {
		VERTEX.y *= mix(1.0, cut_height / CUSTOM0.w, block);
		v_cut = block;
		v_hide = block * (1.0 - smoothstep(5.0, 8.0, distance(CUSTOM1.xy, camera_pos.xz)));
	} else if (dot(n, n) > 0.01 && CUSTOM0.z < 0.5 && CUSTOM0.w > cut_height) {
		float facing = dot(normalize(n), normalize(camera_back));
		float k = smoothstep(0.25, 0.6, facing);
		float squash = mix(1.0, cut_height / CUSTOM0.w, k);
		VERTEX.y *= squash;
		v_cut = k;
	}
}

void fragment() {
	if (v_hide > 0.5) {
		discard;
	}
	ALBEDO = COLOR.rgb;
	ROUGHNESS = roughness_value;
}

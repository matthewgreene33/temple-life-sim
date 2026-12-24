// Shared code for the HD-2D sprite shaders (palette_sprite*.gdshader).
//
// A sprite part is stored as a grey INDEX map: slot k is stored as grey k*16+8
// (any value works as long as value >> 4 == k), alpha 0 = empty. The palette
// texture holds one 16-wide row per palette. A palette entry's alpha encodes
// glow: alpha 255 = ordinary colour, lower alpha = glows, glow = 1 - alpha.
// That is the "fire palette" trick from the Dwarf Fortress talk: a palette can
// make any part glow without new art.
//
// Lighting runs after recolouring, with the part's normal map (OpenGL, +Y up),
// so one normal map serves every colour of a part.

uniform sampler2D index_tex : filter_nearest, repeat_disable, hint_default_transparent;
uniform sampler2D albedo_tex : source_color, filter_nearest, repeat_disable, hint_default_transparent;
uniform sampler2D normal_tex : hint_normal, filter_nearest, repeat_disable;
uniform sampler2D emission_tex : filter_nearest, repeat_disable, hint_default_black;
uniform sampler2D palette_tex : source_color, filter_nearest, repeat_disable;

uniform bool use_palette = true;        // false = albedo_tex already holds colour (baked atlas)
uniform float palette_row = 0.0;
uniform float palette_rows = 1.0;
uniform float palette_size = 16.0;
uniform vec4 frame_rect = vec4(0.0, 0.0, 1.0, 1.0);  // UV offset (xy) and size (zw) of the current frame
uniform bool flip_h = false;            // mirror (a left-facing frame drawn as right)
uniform vec4 modulate : source_color = vec4(1.0);
uniform float emission_energy = 2.5;    // >1 pushes glowing pixels into HDR so bloom catches them
uniform float layer_depth = 0.0;        // nudges stacked layers toward the camera to avoid z-fighting
uniform bool billboard_y = true;        // stay upright and turn to face the camera
uniform float lean = 0.0;               // 0 = upright, 1 = fully face a tilted camera
uniform float wrap = 0.45;              // half-Lambert wrap: flat sprites shouldn't go black side-on
uniform float light_steps = 0.0;        // >0 quantises diffuse light into bands
uniform float rim_strength = 0.25;      // back-light rim so silhouettes read against lanterns
uniform float alpha_cut = 0.5;

// Severed limbs: the body's limb_mask.png marks each limb (R = limb number * 50, G = the trunk
// is behind it, A = marked); limb_cut switches them on in the order arm_l, arm_r, leg_l, leg_r.
uniform sampler2D limb_mask : filter_nearest, repeat_disable, hint_default_transparent;
uniform vec4 limb_cut = vec4(0.0);

uniform bool fold_floor = false;       // lay the part of the sprite below its feet flat on the floor

void vertex() {
	// Art below the feet shows ground nearer the camera, like a coil or tail coming forward.
	// Upright, it would sink under the floor and be cut off flat, so fold it forward onto the
	// floor by the amount that keeps it in the same place on screen.
	if (fold_floor && VERTEX.y < 0.0) {
		vec3 back = INV_VIEW_MATRIX[2].xyz;
		float k = length(back.xz) / max(back.y, 0.2);
		VERTEX.z -= VERTEX.y * k;
		VERTEX.y = 0.004;
	}
	VERTEX.z += layer_depth;
	if (billboard_y) {
		vec3 up = normalize(mix(vec3(0.0, 1.0, 0.0), INV_VIEW_MATRIX[1].xyz, clamp(lean, 0.0, 1.0)));
		vec3 back = INV_VIEW_MATRIX[2].xyz;
		vec3 x = normalize(cross(up, back));
		vec3 z = normalize(cross(x, up));
		float sx = length(MODEL_MATRIX[0].xyz);
		float sy = length(MODEL_MATRIX[1].xyz);
		float sz = length(MODEL_MATRIX[2].xyz);
		mat4 bb = mat4(vec4(x * sx, 0.0), vec4(up * sy, 0.0), vec4(z * sz, 0.0), MODEL_MATRIX[3]);
		MODELVIEW_MATRIX = VIEW_MATRIX * bb;
		MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	}
}

vec2 frame_uv(vec2 uv) {
	if (flip_h) {
		uv.x = 1.0 - uv.x;
	}
	return frame_rect.xy + uv * frame_rect.zw;
}

// Returns colour (rgb) and glow (a).
vec4 sprite_colour(vec2 uv, out float coverage) {
	if (use_palette) {
		vec4 src = texture(index_tex, uv);
		coverage = src.a;
		float idx = clamp(floor(src.r * 255.0 / 256.0 * palette_size), 0.0, palette_size - 1.0);
		vec2 puv = vec2((idx + 0.5) / palette_size, (palette_row + 0.5) / palette_rows);
		vec4 p = texture(palette_tex, puv);
		return vec4(p.rgb, 1.0 - p.a);
	}
	vec4 c = texture(albedo_tex, uv);
	coverage = c.a;
	return vec4(c.rgb, 0.0);
}

void fragment() {
	vec2 uv = frame_uv(UV);
	float coverage;
	vec4 c = sprite_colour(uv, coverage);
	vec3 col = c.rgb * modulate.rgb;
	float glow = max(c.a, texture(emission_tex, uv).r);
	if (limb_cut != vec4(0.0)) {
		vec4 m = texture(limb_mask, uv);
		int limb = int(m.r * 255.0 / 50.0 + 0.5);
		if (m.a > 0.5 && limb > 0 && limb < 5 && limb_cut[limb - 1] > 0.5) {
			if (m.g > 0.5) {
				col *= 0.55;       // the trunk behind shows where the arm crossed it
			} else {
				coverage = 0.0;
			}
		}
	}

	vec3 n = texture(normal_tex, uv).rgb;
	if (flip_h) {
		n.x = 1.0 - n.x;
	}
	NORMAL_MAP = n;
	ALBEDO = col;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	EMISSION = col * glow * emission_energy;
	ALPHA = coverage * modulate.a;
#ifndef TRANSLUCENT
	ALPHA_SCISSOR_THRESHOLD = alpha_cut;
#endif
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float d = clamp((ndl + wrap) / (1.0 + wrap), 0.0, 1.0);
	if (light_steps > 0.5) {
		d = floor(d * light_steps + 0.5) / light_steps;
	}
	DIFFUSE_LIGHT += d * ATTENUATION * LIGHT_COLOR / PI;
	// Rim: light from behind the sprite (a lantern behind a disciple) outlines the edge.
	float back = clamp(-dot(VIEW, LIGHT), 0.0, 1.0);
	float edge = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	DIFFUSE_LIGHT += rim_strength * back * edge * ATTENUATION * LIGHT_COLOR / PI;
}

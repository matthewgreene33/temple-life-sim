// A fighter in the battle view (docs/battle-presentation-notes.md): one layer of a disciple
// (grey palette index, as palette_sprite) or a beast frame (plain colour), stood up in the live
// temple scene as a depth sprite. The quad lies in the camera's image plane, like the
// orthographic render it shows, and each pixel is written at the depth the renderer found for
// it (assets/tools/build_battle.py), so feet meet the floor and nothing sinks into it. Lit by the
// scene's sun and lanterns through the layer's normal map, the same way as palette_sprite.
shader_type spatial;
render_mode cull_disabled, depth_draw_always, specular_disabled;

uniform sampler2D index_tex : filter_nearest, repeat_disable, hint_default_transparent;
uniform sampler2D albedo_tex : source_color, filter_nearest, repeat_disable, hint_default_transparent;
uniform sampler2D normal_tex : hint_normal, filter_nearest, repeat_disable;
uniform sampler2D depth_tex : filter_nearest, repeat_disable, hint_default_transparent;
uniform sampler2D palette_tex : source_color, filter_nearest, repeat_disable;

uniform bool use_palette = true;     // false: albedo_tex holds colour (a beast frame)
uniform bool use_normal = true;
uniform bool has_depth = true;       // false: no depth image; the whole frame is held flat_px in front
uniform float palette_row = 0.0;
uniform float palette_rows = 1.0;
uniform float palette_size = 16.0;
uniform vec4 frame_rect = vec4(0.0, 0.0, 1.0, 1.0);   // UV offset and size of the current frame
uniform bool flip_h = false;
uniform float world_per_px = 0.03125;
uniform float bias_px = 0.0;         // pulls this layer toward the camera (stacked layers that share a surface)
uniform float flat_px = 24.0;
uniform bool gl_compat = false;      // Compatibility renderer: clip z is -1..1
uniform vec4 modulate : source_color = vec4(1.0);
uniform float flash = 0.0;           // white hit flash
uniform float veil = 0.0;            // half lost in leaves, rain or fog: every other pixel shows
uniform int cuts = 0;                // limbs cut off: no pixel is drawn near these bones
uniform vec3 cut_from[4];            // elbow or knee, in sprite pixels from the feet (x right, y up, z away)
uniform vec3 cut_to[4];              // hand or foot
uniform vec2 cell_px = vec2(64.0);
uniform vec2 pivot_px = vec2(32.0, 60.0);
uniform float wrap = 0.45;
uniform float rim_strength = 0.25;

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

void fragment() {
	vec2 uv = UV;
	vec2 cell_at = UV * cell_px;
	if (flip_h) {
		uv.x = 1.0 - uv.x;
	}
	uv = frame_rect.xy + uv * frame_rect.zw;
	vec3 col;
	float cov;
	if (use_palette) {
		vec4 src = texture(index_tex, uv);
		cov = src.a;
		float idx = clamp(floor(src.r * 255.0 / 256.0 * palette_size), 0.0, palette_size - 1.0);
		col = texture(palette_tex, vec2((idx + 0.5) / palette_size, (palette_row + 0.5) / palette_rows)).rgb;
	} else {
		vec4 c = texture(albedo_tex, uv);
		cov = c.a;
		col = c.rgb;
	}
	float px = -flat_px;
	if (has_depth) {
		vec4 d = texture(depth_tex, uv);
		cov = min(cov, d.a);
		px = (floor(d.r * 255.0 + 0.5) * 256.0 + floor(d.g * 255.0 + 0.5)) / 16.0 - 1024.0;
	}
	if (cov < 0.5) {
		discard;
	}
	vec2 spot = floor(cell_at);
	if (veil > 0.5 && mod(spot.x + spot.y, 2.0) < 0.5) {
		discard;
	}
	for (int i = 0; i < cuts; i++) {
		vec3 here = vec3(cell_at.x - pivot_px.x, pivot_px.y - cell_at.y, has_depth ? px : 0.0);
		vec3 bone = cut_to[i] - cut_from[i];
		float k = dot(here - cut_from[i], bone) / max(dot(bone, bone), 0.001);
		vec3 off = here - cut_from[i] - bone * clamp(k, 0.0, 2.2);
		if (k > 0.12 && length(vec3(off.xy, off.z * 0.6)) < 4.2) {
			discard;
		}
	}
	vec3 v = VERTEX;
	v.z -= (px - bias_px) * world_per_px;     // + px = further from the camera (view space looks down -z)
	vec4 clip = PROJECTION_MATRIX * vec4(v, 1.0);
	float z = clip.z / clip.w;
	DEPTH = gl_compat ? z * 0.5 + 0.5 : z;
	if (use_normal) {
		vec3 n = texture(normal_tex, uv).rgb;
		if (flip_h) {
			n.x = 1.0 - n.x;
		}
		NORMAL_MAP = n;
	}
	col = mix(col * modulate.rgb, vec3(1.0), clamp(flash, 0.0, 1.0));
	ALBEDO = col;
	ROUGHNESS = 1.0;
	EMISSION = vec3(flash) * col * 0.6;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float d = clamp((ndl + wrap) / (1.0 + wrap), 0.0, 1.0);
	DIFFUSE_LIGHT += d * ATTENUATION * LIGHT_COLOR / PI;
	float back = clamp(-dot(VIEW, LIGHT), 0.0, 1.0);
	float edge = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	DIFFUSE_LIGHT += rim_strength * back * edge * ATTENUATION * LIGHT_COLOR / PI;
}

shader_type spatial;
// Depth sprites for the battle camera (docs/battle-presentation-notes.md): a frame rendered from
// a 3D model, plus a second image holding how far each pixel lies in front of or behind the
// model's origin (assets/tools/battle_view_preview.py save_depth). The quad turns to face the
// camera and each pixel is written at its true depth, so feet meet the floor and a tail can pass
// behind a pillar while the head stays in front. The frame must be rendered at the camera's pitch.
render_mode unshaded, cull_disabled, depth_draw_always;

uniform sampler2D color_tex : source_color, filter_nearest;
uniform sampler2D depth_tex : filter_nearest;
uniform float world_per_px = 0.03125;   // world units per sprite pixel
uniform bool gl_compat = false;          // Compatibility renderer: clip z is -1..1
uniform vec4 tint : source_color = vec4(1.0);

void vertex() {
	// full billboard around the node's origin: the quad lies in the camera's image plane, like
	// the orthographic render it shows
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

void fragment() {
	vec4 c = texture(color_tex, UV);
	vec4 d = texture(depth_tex, UV);
	if (c.a < 0.5 || d.a < 0.5) {
		discard;
	}
	float px = (floor(d.r * 255.0 + 0.5) * 256.0 + floor(d.g * 255.0 + 0.5)) / 16.0 - 1024.0;
	vec3 v = VERTEX;
	v.z -= px * world_per_px;     // + = further from the camera (view space looks down -z)
	vec4 clip = PROJECTION_MATRIX * vec4(v, 1.0);
	float z = clip.z / clip.w;
	DEPTH = gl_compat ? z * 0.5 + 0.5 : z;
	ALBEDO = c.rgb * tint.rgb;
}

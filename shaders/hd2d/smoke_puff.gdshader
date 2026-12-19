// A soft smoke puff that faces the camera. Made for MultiMesh: each instance's colour sets the
// puff's tint and opacity, and its transform's scale sets the size.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

void vertex() {
	float s = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * s, INV_VIEW_MATRIX[1] * s, INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

void fragment() {
	vec2 p = (floor(UV * 16.0) + 0.5) / 16.0 - 0.5;   // pixelate to match the art
	float d = length(p) * 2.0;
	float a = clamp(1.0 - d, 0.0, 1.0);
	ALBEDO = COLOR.rgb;
	ALPHA = COLOR.a * a * a * 1.6;
}

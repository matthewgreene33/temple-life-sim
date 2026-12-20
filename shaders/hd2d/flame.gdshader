// A procedural pixel-art flame, billboarded upright. Uses the "rule-breaking"
// fire ramp idea: the core is the brightest part and every pixel is emissive.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque, shadows_disabled;

uniform vec4 core : source_color = vec4(1.0, 0.95, 0.7, 1.0);
uniform vec4 mid : source_color = vec4(1.0, 0.62, 0.15, 1.0);
uniform vec4 edge : source_color = vec4(0.85, 0.22, 0.05, 1.0);
uniform float energy = 3.0;
uniform float pixels = 12.0;    // flame resolution in pixels across
uniform float speed = 1.0;
uniform float seed = 0.0;
// Batched flames (one MultiMesh for a whole fire, diorama_fire.gd): each instance's custom data
// carries its own seed (x) and speed (y) instead of the two uniforms above.
uniform bool batched = false;

varying vec2 inst;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	inst = batched ? INSTANCE_CUSTOM.xy : vec2(seed, speed);
	vec3 up = vec3(0.0, 1.0, 0.0);
	vec3 x = normalize(cross(up, INV_VIEW_MATRIX[2].xyz));
	vec3 z = normalize(cross(x, up));
	float sx = length(MODEL_MATRIX[0].xyz);
	float sy = length(MODEL_MATRIX[1].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(x * sx, 0.0), vec4(up * sy, 0.0), vec4(z, 0.0), MODEL_MATRIX[3]);
}

void fragment() {
	vec2 res = vec2(pixels, pixels * 1.5);
	vec2 p = (floor(UV * res) + 0.5) / res;      // pixelate
	float h = 1.0 - p.y;                           // 0 at base, 1 at tip
	float t = TIME * inst.y + inst.x * 17.0;
	float n = noise(vec2(p.x * 5.0, p.y * 4.0 + t * 3.0)) * 0.6 + noise(vec2(p.x * 11.0, p.y * 9.0 + t * 5.0)) * 0.4;
	float width = (1.0 - h) * 0.42 + 0.04;
	float dx = abs(p.x - 0.5 + (n - 0.5) * 0.18 * h);
	float body = width - dx + (n - 0.5) * 0.2 - h * 0.08;
	if (body <= 0.0) {
		discard;
	}
	float heat = clamp(body / width, 0.0, 1.0) * (1.0 - h * 0.6);
	vec3 col = heat > 0.55 ? core.rgb : (heat > 0.25 ? mid.rgb : edge.rgb);
	ALBEDO = col * energy;
}

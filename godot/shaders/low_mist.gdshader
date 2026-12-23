shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;
// A thin sheet of drifting ground mist; edges and near view fade out.
uniform vec3 tint : source_color = vec3(0.42, 0.74, 0.76);
uniform float strength = 0.20;
varying vec3 spot;

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	spot = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 at = spot.xz * 0.28 + vec2(TIME * 0.05, TIME * 0.02);
	float cloud = noise(at) * 0.65 + noise(at * 2.7 + 5.0) * 0.35;
	vec2 rim = smoothstep(vec2(0.0), vec2(0.06, 0.16), UV) * smoothstep(vec2(1.0), vec2(0.94, 0.84), UV);
	float near = smoothstep(1.5, 5.0, distance(spot, CAMERA_POSITION_WORLD));
	ALBEDO = tint;
	ALPHA = strength * smoothstep(0.35, 0.75, cloud) * rim.x * rim.y * near;
}

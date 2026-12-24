shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;
// A soft bank of salt mist. It thins out at its rims and close to the camera.
uniform vec3 tint : source_color = vec3(0.76, 0.795, 0.805);
uniform float strength = 0.34;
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
	spot = VERTEX;
}

void fragment() {
	vec2 at = vec2(spot.x + spot.z, spot.y * 2.6) * 0.022 + vec2(TIME * 0.018, 0.0);
	float cloud = noise(at) * 0.6 + noise(at * 2.6 + 5.0) * 0.4;
	vec2 rim = smoothstep(vec2(0.0), vec2(0.22, 0.38), UV) * smoothstep(vec2(1.0), vec2(0.78, 0.7), UV);
	// Edge-on from above a sheet would look like a streak, so it fades as the view tips down.
	float level = 1.0 - smoothstep(0.06, 0.24, abs(normalize((INV_VIEW_MATRIX * vec4(VERTEX, 0.0)).xyz).y));
	ALBEDO = tint;
	ALPHA = strength * smoothstep(0.22, 0.72, cloud) * rim.x * rim.y * smoothstep(12.0, 60.0, -VERTEX.z) * level;
}

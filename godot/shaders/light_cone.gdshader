shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

// Light hanging in the air: a flashlight's cone. UV.y runs from the lamp to the far end.
// The lamp hangs two of these inside each other: a wide soft veil and a tight bright core.
uniform vec3 tint : source_color = vec3(1.0, 0.95, 0.82);
uniform float strength = 0.30;
// How quickly it thins out towards its outline. The core is tighter than the veil.
uniform float edge = 1.6;
// How much the dust in the air shows.
uniform float dust : hint_range(0.0, 1.0) = 0.0;

float speck(vec2 at) {
	return fract(sin(dot(at, vec2(127.1, 311.7))) * 43758.5453);
}

// Motes that drift slowly across the beam, one at most in each cell.
float motes(vec2 at) {
	vec2 cell = floor(at);
	vec2 mid = vec2(speck(cell), speck(cell + 7.3)) * 0.6 + 0.2;
	float near = 1.0 - smoothstep(0.02, 0.13, length(fract(at) - mid));
	return near * step(0.72, speck(cell + 19.1)) * (0.6 + 0.4 * sin(TIME * 1.3 + speck(cell + 3.7) * 6.28));
}

void fragment() {
	// Thick through the middle and nothing at the outline, so the cone has no hard edge.
	float facing = abs(dot(normalize(NORMAL), VIEW));
	float thick = pow(facing, edge);
	float along = clamp(UV.y, 0.0, 1.0);
	// Light thins out with distance, and is gone before the mesh ends.
	float far = mix(1.0, 0.10, sqrt(along)) * (1.0 - smoothstep(0.72, 1.0, along));
	// Faded where the camera itself stands in it.
	float close = smoothstep(0.15, 0.9, length(VERTEX));
	float grit = 1.0;
	if (dust > 0.0) {
		// UV.x turns once round the cone, which grows wider along the way.
		vec2 air = vec2(UV.x * 26.0 + TIME * 0.05, along * 16.0 - TIME * 0.11);
		grit = 1.0 + dust * 3.0 * motes(air) * thick;
	}
	ALBEDO = tint * strength * thick * far * close * grit;
}

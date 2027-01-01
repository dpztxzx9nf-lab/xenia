shader_type spatial;
render_mode cull_back, shadows_disabled;

// Nails over a door: sets of four or five gouges down through the paint to the raw wood, with dried
// blood in some of them. Lit like the door that it lies on. `seed` makes every door another one.
uniform float seed = 0.0;
uniform vec3 raw = vec3(0.72, 0.55, 0.38);

float speck(vec2 at) {
	return fract(sin(dot(at, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	float cut = 0.0;
	float wet = 0.0;
	for (int n = 0; n < 9; n++) {
		float k = float(n) + seed * 17.0;
		// Where a hand came down, which way it leaned, and how far it dragged.
		vec2 hand = vec2(0.12 + 0.76 * speck(vec2(k, 1.0)), 0.20 + 0.42 * speck(vec2(k, 2.0)));
		float lean = (speck(vec2(k, 3.0)) - 0.5) * 0.9;
		float far = 0.14 + 0.26 * speck(vec2(k, 4.0));
		vec2 at = UV - hand;
		float down = at.y / far;
		if (down < 0.0 || down > 1.0) {
			continue;
		}
		float across = (at.x - at.y * lean - 0.012 * sin(at.y * 31.0 + k)) / 0.034;
		float finger = floor(across + 2.5);
		if (finger < 0.0 || finger > 3.0 + step(0.5, speck(vec2(k, 5.0)))) {
			continue;
		}
		float starts = 0.25 * speck(vec2(k, 6.0 + finger));
		float ends = 1.0 - 0.45 * speck(vec2(k, 16.0 + finger));
		float off = abs(fract(across + 0.5) - 0.5);
		float deep = smoothstep(starts, starts + 0.08, down) * (1.0 - smoothstep(ends - 0.25, ends, down));
		float ragged = 0.75 + 0.5 * speck(vec2(floor(UV.y * 90.0), finger + k));
		if (off < 0.17 * deep * ragged) {
			cut = 1.0;
			wet = max(wet, step(0.84, speck(vec2(k, 26.0))));
		}
	}
	if (cut < 0.5) {
		discard;
	}
	float grain = 0.8 + 0.35 * speck(floor(UV * vec2(70.0, 9.0)));
	ALBEDO = mix(raw * grain, vec3(0.30, 0.045, 0.035), wet * 0.8);
	ROUGHNESS = 0.9;
	SPECULAR = 0.2;
}

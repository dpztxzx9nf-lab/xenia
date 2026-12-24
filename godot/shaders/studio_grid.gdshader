shader_type spatial;
render_mode cull_back, specular_disabled;

// The Gunsmith studio floor: a satin black sheet with a fine and a coarse grid drawn on it.
// It fades into the backdrop colour, so the room has no visible edge.
uniform vec3 sheet : source_color = vec3(0.052, 0.059, 0.070);
uniform vec3 ink : source_color = vec3(0.25, 0.31, 0.37);
uniform vec3 horizon : source_color = vec3(0.070, 0.082, 0.100);
uniform float fade_from = 0.55;
uniform float fade_to = 3.2;

varying vec3 place;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// Lines that stay about one pixel wide, and dissolve before they can shimmer.
float grid(vec2 at, float cell, float wide) {
	vec2 p = at / cell;
	vec2 step_size = max(fwidth(p), vec2(1e-5));
	vec2 near = abs(fract(p - 0.5) - 0.5);
	vec2 line = 1.0 - smoothstep(vec2(0.0), step_size * 1.2, near - vec2(wide / cell * 0.5));
	line *= 1.0 - smoothstep(vec2(0.15), vec2(0.45), step_size);
	return max(line.x, line.y);
}

void fragment() {
	float far = smoothstep(fade_from, fade_to, length(place.xz));
	float fine = grid(place.xz, 0.05, 0.0004);
	float coarse = grid(place.xz, 0.25, 0.0012);
	float mark = max(fine * 0.17, coarse * 0.46) * (1.0 - far);
	ALBEDO = mix(sheet, ink, mark) * (1.0 - far);
	// The rim lights would glare off a real glossy floor, so the sheen is drawn: a soft band
	// that strengthens at a grazing angle and pools under the weapon.
	float graze = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	float pool = exp(-dot(place.xz, place.xz) * 2.2);
	vec3 sheen = vec3(0.70, 0.84, 1.0) * (0.120 * graze + 0.030) * pool;
	EMISSION = horizon * far + (sheen + ink * mark * 0.05) * (1.0 - far);
	ROUGHNESS = 0.6;
}

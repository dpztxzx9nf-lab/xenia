shader_type spatial;
render_mode cull_disabled, depth_draw_never, shadows_disabled, specular_schlick_ggx;
// The clear sheet of the riot shield: nearly nothing seen straight through, a pale rim where it is
// seen along its edge, and the scratches of a hard life.

// Held in first person: the exact place in front of the camera.
uniform bool held = false;
uniform mat4 held_place = mat4(1.0);

varying vec3 place;

void vertex() {
	if (held) {
		MODELVIEW_MATRIX = held_place;
	}
	place = VERTEX;
}

float scratch(vec2 at, float turn) {
	at = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * at;
	vec2 cell = floor(at * vec2(9.0, 23.0));
	vec2 in_cell = fract(at * vec2(9.0, 23.0));
	float dice = fract(sin(dot(cell, vec2(12.99, 78.23))) * 4375.5);
	return step(0.72, dice) * smoothstep(0.07, 0.0, abs(in_cell.y - 0.5)) * smoothstep(0.0, 0.3, in_cell.x) * smoothstep(1.0, 0.6, in_cell.x);
}

void fragment() {
	float along = 1.0 - abs(dot(normalize(NORMAL), normalize(VIEW)));
	// The cut edge of the sheet, and the last centimetre before it.
	float high = smoothstep(0.446, 0.458, abs(place.x));
	float wide = smoothstep(0.243, 0.255, abs(place.z + 0.105));
	float rim = max(high, wide);
	float marks = max(scratch(place.xz, 0.6), scratch(place.zx + 3.0, 1.9));
	ALBEDO = mix(vec3(0.62, 0.70, 0.76), vec3(0.86, 0.92, 0.96), rim);
	ROUGHNESS = 0.16;
	SPECULAR = 0.6;
	ALPHA = clamp(0.085 + 0.34 * along * along * along + 0.30 * rim + 0.13 * marks, 0.0, 0.75);
}

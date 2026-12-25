shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;

// Bullet streaks, and the vapor a heavy round leaves. Written once per shot:
//   column 0  whole flight            column 1  birth, flight time, streak length
//   column 2  width, start, life      column 3  muzzle
// COLOR.a is the opacity.
uniform bool vapor = false;
uniform float now = 0.0;

varying float along;
varying float faded;

void vertex() {
	vec3 flight = MODEL_MATRIX[0].xyz;
	vec3 clock = MODEL_MATRIX[1].xyz;
	vec3 build = MODEL_MATRIX[2].xyz;
	vec3 from = MODEL_MATRIX[3].xyz;
	float age = now - clock.x;
	float span = length(flight);
	along = UV.x;
	faded = 0.0;
	if (age < 0.0 || age >= build.z || span < 0.01) {
		VERTEX = vec3(0.0, 0.0, 1.0);
	} else {
		vec3 axis = flight / span;
		float u = clamp(age / clock.y, 0.0, 1.0);
		float tail;
		float head;
		float wide = build.x;
		if (vapor) {
			float t = age / build.z;
			tail = min(build.y, span);
			head = max(tail, span * u);
			wide *= 0.6 + 2.6 * t;
			faded = (1.0 - t) * (1.0 - t);
		} else {
			tail = max(min(build.y, span - clock.z), (span - clock.z) * u);
			head = min(span, tail + clock.z);
			faded = 1.0 - smoothstep(0.80, 1.0, u);
		}
		vec3 at = from + axis * mix(tail, head, UV.x);
		if (vapor) {
			vec3 bend = normalize(cross(axis, vec3(0.31, 0.90, 0.17)));
			at += bend * sin(UV.x * span * 0.55 + clock.x * 9.0) * 0.05 * age / build.z;
		}
		vec3 eye = CAMERA_POSITION_WORLD - at;
		float away = length(eye);
		float pixel = away * 2.0 / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);
		// Never thinner than the screen can show, and never a slab across a sight picture.
		wide = clamp(wide, pixel * 2.0, max(pixel * 2.2, away * (vapor ? 0.007 : 0.010)));
		vec3 across = cross(axis, eye);
		across = length(across) > 0.0001 ? normalize(across) : INV_VIEW_MATRIX[0].xyz;
		at += across * VERTEX.y * wide;
		VERTEX = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
	}
}

void fragment() {
	float side = abs(UV.y * 2.0 - 1.0);
	if (vapor) {
		ALBEDO = COLOR.rgb;
		ALPHA = COLOR.a * faded * (1.0 - side * side) * smoothstep(0.0, 0.06, along);
	} else {
		// A hot core in a coloured jacket. The core keeps some of the colour, so the streak
		// still reads as one line in front of pale ground.
		ALBEDO = side < 0.34 && along > 0.45 ? mix(COLOR.rgb, vec3(1.0, 0.93, 0.62), 0.72) : COLOR.rgb;
		ALPHA = COLOR.a * faded * smoothstep(0.0, 0.35, along);
	}
}

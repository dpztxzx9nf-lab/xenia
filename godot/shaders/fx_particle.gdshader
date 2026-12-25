shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;

// Solid combat particles. Each instance is written once, when it is thrown, and flies here:
//   column 0  launch velocity        column 1  birth, life, size
//   column 2  gravity, drag, seed    column 3  where it started
// COLOR.a stretches the piece along its length.
const int STREAK = 0;
const int CHIP = 1;
const int PUFF = 2;
const int STAR = 3;

uniform int form = 0;
uniform float now = 0.0;

varying float shade;

vec3 turned(vec3 v, vec3 axis, float angle) {
	return v * cos(angle) + cross(axis, v) * sin(angle) + axis * dot(axis, v) * (1.0 - cos(angle));
}

void vertex() {
	vec3 launch = MODEL_MATRIX[0].xyz;
	vec3 clock = MODEL_MATRIX[1].xyz;
	vec3 feel = MODEL_MATRIX[2].xyz;
	vec3 from = MODEL_MATRIX[3].xyz;
	float age = now - clock.x;
	float t = age / max(clock.y, 0.001);
	shade = 1.0;
	if (t < 0.0 || t >= 1.0) {
		VERTEX = vec3(0.0, 0.0, 1.0); // Every corner in one place draws nothing.
	} else {
		// The open world is a planet around the origin. Arenas are flat and near it.
		vec3 up = length(from) > 9000.0 ? normalize(from) : vec3(0.0, 1.0, 0.0);
		float drag = max(feel.y, 0.01);
		float left = exp(-drag * age);
		vec3 at = from + launch * (1.0 - left) / drag - up * 0.5 * feel.x * age * age;
		vec3 eye = CAMERA_POSITION_WORLD - at;
		float pixel = length(eye) * 2.0 / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);
		vec3 world = at;
		if (form == STREAK) {
			vec3 going = launch * left - up * feel.x * age;
			vec3 axis = normalize(going + vec3(0.0, 0.0001, 0.0));
			vec3 across = cross(axis, eye);
			across = length(across) > 0.0001 ? normalize(across) : INV_VIEW_MATRIX[0].xyz;
			float shrink = 1.0 - t * t;
			float wide = max(clock.z, pixel * 1.1) * shrink;
			float longness = (clock.z * 3.0 + length(going) * 0.022) * COLOR.a * shrink;
			world += axis * VERTEX.x * longness + across * VERTEX.y * wide;
		} else if (form == STAR) {
			float open = min(1.0, 0.55 + t * 3.0) * sqrt(1.0 - t);
			float turn = feel.z;
			vec2 p = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * VERTEX.xy * clock.z * open;
			world += INV_VIEW_MATRIX[0].xyz * p.x + INV_VIEW_MATRIX[1].xyz * p.y;
			world += normalize(eye) * min(clock.z * 0.5, length(eye) * 0.2); // Clear of the wall behind it.
		} else {
			vec3 axis = normalize(vec3(sin(feel.z * 7.1), cos(feel.z * 3.7), sin(feel.z * 5.3 + 1.0)) + vec3(0.001));
			float turn = feel.z * 6.0 + (form == CHIP ? age * (9.0 + 9.0 * fract(feel.z)) * left : 0.0);
			float size = max(clock.z, pixel * 0.9);
			if (form == CHIP) {
				size *= 1.0 - smoothstep(0.65, 1.0, t);
			} else {
				size *= (0.4 + 0.6 * (1.0 - exp(-10.0 * t))) * (1.0 - smoothstep(0.35, 1.0, t));
			}
			vec3 local = VERTEX * vec3(COLOR.a, 1.0, 1.0);
			world += turned(local, axis, turn) * size;
			// Three flat tones, so a small piece still reads as solid.
			float light = dot(turned(NORMAL, axis, turn), normalize(up + vec3(0.45, 0.0, 0.30)));
			shade = light > 0.35 ? 1.0 : (light > -0.30 ? 0.82 : 0.64);
		}
		VERTEX = (VIEW_MATRIX * vec4(world, 1.0)).xyz;
	}
}

void fragment() {
	vec3 tint = COLOR.rgb * shade;
	if (form == STAR) {
		tint = UV.x < 0.42 ? vec3(1.0) : tint;
	} else if (form == STREAK) {
		tint = mix(tint, vec3(1.0, 0.97, 0.86), step(0.55, UV.x) * 0.75);
	}
	ALBEDO = tint;
}

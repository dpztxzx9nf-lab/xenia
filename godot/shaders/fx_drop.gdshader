shader_type spatial;
render_mode cull_disabled, shadows_disabled, skip_vertex_transform;

// Drops of blood in the air, lit like everything round them. Same instance layout as
// fx_particle.gdshader. Fast ones are drawn out along their way.
uniform float now = 0.0;

void vertex() {
	vec3 launch = MODEL_MATRIX[0].xyz;
	vec3 clock = MODEL_MATRIX[1].xyz;
	vec3 feel = MODEL_MATRIX[2].xyz;
	vec3 from = MODEL_MATRIX[3].xyz;
	float age = now - clock.x;
	float t = age / max(clock.y, 0.001);
	if (t < 0.0 || t >= 1.0) {
		VERTEX = vec3(0.0, 0.0, 1.0);
	} else {
		vec3 up = length(from) > 9000.0 ? normalize(from) : vec3(0.0, 1.0, 0.0);
		float drag = max(feel.y, 0.01);
		float left = exp(-drag * age);
		vec3 at = from + launch * (1.0 - left) / drag - up * 0.5 * feel.x * age * age;
		vec3 going = launch * left - up * feel.x * age;
		vec3 eye = CAMERA_POSITION_WORLD - at;
		float pixel = length(eye) * 2.0 / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);
		vec3 axis = normalize(going + vec3(0.0, 0.0001, 0.0));
		vec3 across = cross(axis, eye);
		across = length(across) > 0.0001 ? normalize(across) : INV_VIEW_MATRIX[0].xyz;
		float size = max(clock.z, pixel * 0.7) * (1.0 - smoothstep(0.75, 1.0, t));
		float longness = size * (1.0 + min(length(going) * 0.55, 3.4) * COLOR.a);
		vec3 world = at + axis * VERTEX.x * longness + across * VERTEX.y * size;
		VERTEX = (VIEW_MATRIX * vec4(world, 1.0)).xyz;
		NORMAL = normalize((VIEW_MATRIX * vec4(up * 0.7 + normalize(eye), 0.0)).xyz);
	}
}

void fragment() {
	// Round in front, and it thins out behind.
	vec2 p = UV * 2.0 - 1.0;
	float wide = p.x > 0.35 ? sqrt(max(1.0 - pow((p.x - 0.35) / 0.65, 2.0), 0.0)) : mix(0.15, 1.0, (p.x + 1.0) / 1.35);
	if (abs(p.y) > wide) {
		discard;
	}
	// The colors of instances come as they are written. Lifted to the red of what lies on the ground.
	ALBEDO = min(pow(COLOR.rgb, vec3(2.2)) * 2.3, vec3(0.45, 0.06, 0.06));
	ROUGHNESS = 0.25;
	SPECULAR = 0.5;
}

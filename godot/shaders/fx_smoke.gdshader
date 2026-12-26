shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;

// Thin muzzle smoke. Same instance layout as fx_particle.gdshader; COLOR.a is the opacity.
uniform float now = 0.0;

varying float faded;

void vertex() {
	vec3 launch = MODEL_MATRIX[0].xyz;
	vec3 clock = MODEL_MATRIX[1].xyz;
	vec3 feel = MODEL_MATRIX[2].xyz;
	vec3 from = MODEL_MATRIX[3].xyz;
	float age = now - clock.x;
	float t = age / max(clock.y, 0.001);
	faded = 0.0;
	if (t < 0.0 || t >= 1.0) {
		VERTEX = vec3(0.0, 0.0, 1.0);
	} else {
		vec3 up = length(from) > 9000.0 ? normalize(from) : vec3(0.0, 1.0, 0.0);
		float drag = max(feel.y, 0.01);
		vec3 at = from + launch * (1.0 - exp(-drag * age)) / drag - up * 0.5 * feel.x * age * age;
		float size = clock.z * (0.45 + 1.0 * sqrt(t));
		vec3 view = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
		// Gone by the time it is close to the eye.
		faded = (1.0 - t) * (1.0 - t) * smoothstep(0.30, 0.95, -view.z);
		VERTEX = view + vec3(VERTEX.xy * size, 0.0);
	}
}

void fragment() {
	float from_middle = length(UV * 2.0 - 1.0);
	ALBEDO = COLOR.rgb;
	ALPHA = COLOR.a * faded * pow(1.0 - smoothstep(0.10, 1.0, from_middle), 1.3);
}

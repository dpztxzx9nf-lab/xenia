shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, skip_vertex_transform;

// The fine spray that hangs in the air for a moment after a hit. Same instance layout as
// fx_particle.gdshader; COLOR.a is the opacity.
uniform float now = 0.0;

varying float faded;
varying flat float seed;

float speck(vec2 at) {
	return fract(sin(dot(at, vec2(127.1, 311.7))) * 43758.5453);
}

float blotch(vec2 at) {
	vec2 cell = floor(at);
	vec2 t = smoothstep(0.0, 1.0, fract(at));
	return mix(mix(speck(cell), speck(cell + vec2(1.0, 0.0)), t.x), mix(speck(cell + vec2(0.0, 1.0)), speck(cell + vec2(1.0, 1.0)), t.x), t.y);
}

void vertex() {
	vec3 launch = MODEL_MATRIX[0].xyz;
	vec3 clock = MODEL_MATRIX[1].xyz;
	vec3 feel = MODEL_MATRIX[2].xyz;
	vec3 from = MODEL_MATRIX[3].xyz;
	float age = now - clock.x;
	float t = age / max(clock.y, 0.001);
	faded = 0.0;
	seed = feel.z;
	if (t < 0.0 || t >= 1.0) {
		VERTEX = vec3(0.0, 0.0, 1.0);
	} else {
		vec3 up = length(from) > 9000.0 ? normalize(from) : vec3(0.0, 1.0, 0.0);
		float drag = max(feel.y, 0.01);
		vec3 at = from + launch * (1.0 - exp(-drag * age)) / drag - up * 0.5 * feel.x * age * age;
		float size = clock.z * (0.40 + 1.25 * sqrt(t));
		vec3 view = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
		// Drawn out along its way, as seen from here.
		vec2 way = (VIEW_MATRIX * vec4(launch, 0.0)).xy;
		way = length(way) > 0.05 ? way : vec2(cos(seed), sin(seed)) * 0.05;
		float stretch = 1.0 + min(length(way) * 0.22, 0.9);
		way = normalize(way);
		faded = (1.0 - t) * (1.0 - t * 0.5) * smoothstep(0.35, 1.0, -view.z);
		VERTEX = view + vec3(way * VERTEX.x * size * stretch + vec2(-way.y, way.x) * VERTEX.y * size, 0.0);
		NORMAL = normalize((VIEW_MATRIX * vec4(up, 0.0)).xyz + vec3(0.0, 0.0, 0.8));
	}
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float grain = blotch(p * 2.6 + seed * 9.0) * 0.55 + blotch(p * 7.0 - seed * 5.0) * 0.45;
	float cloud = clamp(1.0 - length(p) + (grain - 0.55) * 0.9, 0.0, 1.0);
	ALBEDO = pow(COLOR.rgb, vec3(2.2));  // The colors of instances come as they are written.
	ALPHA = clamp(COLOR.a * faded * cloud * 1.35, 0.0, 1.0) * smoothstep(1.0, 0.7, length(p));
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}

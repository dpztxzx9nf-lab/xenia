shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_front, shadows_disabled, fog_disabled;

// The glow of the air around Planet Xenia: the back of a slightly larger ball, brightest where
// the view just misses the ground, and always a little blue so the night edge still reads.

uniform vec3 sun = vec3(0.0, 1.0, 0.0);
uniform float shown = 1.0;
uniform float top = 1.2;

varying vec3 place;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 ray = normalize(place - CAMERA_POSITION_WORLD);
	vec3 nearest = CAMERA_POSITION_WORLD - ray * dot(CAMERA_POSITION_WORLD, ray);
	float miss = length(nearest);
	float part = clamp((top - miss) / (top - 1.0), 0.0, 1.0);
	float day = smoothstep(-0.35, 0.35, dot(nearest / max(miss, 0.001), sun));
	vec3 tint = mix(vec3(0.04, 0.12, 0.42), vec3(0.10, 0.50, 1.0), day);
	ALBEDO = (tint * pow(part, 3.4) + vec3(0.35, 0.8, 1.0) * pow(part, 14.0) * mix(0.12, 0.6, day)) * shown;
}

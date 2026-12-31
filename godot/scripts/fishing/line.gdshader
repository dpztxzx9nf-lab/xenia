shader_type spatial;
// A fishing line from the origin of its node to `to`, hanging by `sag`. However far away it is, it
// stays about a pixel wide.
render_mode unshaded, cull_disabled, shadows_disabled;

instance uniform vec3 to = vec3(0.0, 0.0, -1.0);
instance uniform float sag = 0.0;
instance uniform vec4 tint : source_color = vec4(0.92, 0.94, 0.92, 0.75);

vec3 along(float t) {
	return to * t - vec3(0.0, sag * 4.0 * t * (1.0 - t), 0.0);
}

void vertex() {
	vec3 here = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz + along(UV.x), 1.0)).xyz;
	vec3 next = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz + along(UV.x + 0.02), 1.0)).xyz;
	vec3 across = normalize(cross(next - here, here) + vec3(0.0, 0.00001, 0.0));
	float wide = max(0.0011, length(here) * 0.62 / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y));
	POSITION = PROJECTION_MATRIX * vec4(here + across * wide * UV.y, 1.0);
}

void fragment() {
	ALBEDO = tint.rgb;
	ALPHA = tint.a;
}

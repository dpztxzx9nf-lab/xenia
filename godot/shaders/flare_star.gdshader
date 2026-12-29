shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, fog_disabled, cull_disabled;

// The glow round a burning flare in the sky. It never gets smaller than a point that can still be
// found from the far side of a valley.
uniform vec4 tint : source_color = vec4(1.0, 0.6, 0.2, 1.0);
uniform float size = 20.0;  // Metres across,
uniform float least = 0.06;  // and at least this for each metre away.
instance uniform float power = 1.0;

void vertex() {
	vec4 seen = MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0);
	seen.xy += VERTEX.xy * max(size, -seen.z * least);
	POSITION = PROJECTION_MATRIX * seen;
	VERTEX = seen.xyz;
}

void fragment() {
	float out_to = length(UV * 2.0 - 1.0);
	float soft = pow(max(1.0 - out_to, 0.0), 3.0);
	float heart = smoothstep(0.16, 0.05, out_to);
	ALBEDO = mix(tint.rgb, vec3(1.0, 0.93, 0.8), heart) * power;
	ALPHA = clamp(soft * 0.6 + heart, 0.0, 1.0);
}

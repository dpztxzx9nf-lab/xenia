shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled, fog_disabled, cull_back;

// The column of light over a supply crate. Soft at the sides, fading out towards the top,
// and gone close up so it never covers the view.
uniform vec4 tint : source_color = vec4(1.0, 0.42, 0.1, 1.0);
uniform float height = 140.0;
uniform float strength = 1.0;

varying float rise;

void vertex() {
	rise = VERTEX.y / height + 0.5;
}

void fragment() {
	float side = pow(clamp(dot(NORMAL, VIEW), 0.0, 1.0), 1.1);
	float up = 1.0 - smoothstep(0.2, 1.0, rise);
	float near = smoothstep(4.0, 14.0, length(VERTEX));
	ALBEDO = mix(tint.rgb, vec3(1.0), pow(side, 6.0) * 0.2);
	ALPHA = strength * side * up * near;
}

shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

// A laser beam crossing the open studio. UV.y runs from the far end back to the lens.
uniform vec4 tint : source_color = vec4(0.22, 1.0, 0.42, 1.0);

void fragment() {
	float along = 1.0 - clamp(UV.y, 0.0, 1.0);
	float fade = 1.0 - smoothstep(0.25, 1.0, along);
	ALBEDO = tint.rgb;
	ALPHA = tint.a * fade;
}

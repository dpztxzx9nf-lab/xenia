shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

// Light hanging in the air: a flashlight's cone. UV.y runs from the lamp to the far end.
uniform vec3 tint : source_color = vec3(1.0, 0.95, 0.82);
uniform float strength = 0.30;

void fragment() {
	// Thick through the middle and nothing at the outline, so the cone has no hard edge.
	float thick = pow(abs(dot(normalize(NORMAL), VIEW)), 1.6);
	float along = clamp(UV.y, 0.0, 1.0);
	ALBEDO = tint * strength * thick * mix(1.0, 0.10, sqrt(along));
}

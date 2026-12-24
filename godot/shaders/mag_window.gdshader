shader_type spatial;
render_mode cull_back, depth_draw_never, shadows_disabled;
// The smoked, see-through body of a window magazine. The cartridges are inside it.

uniform vec3 smoke : source_color = vec3(0.20, 0.26, 0.29);
uniform float thin = 0.26;

// Held in first person: the exact place in front of the camera. See weapon.gdshader.
uniform bool held = false;
uniform mat4 held_place = mat4(1.0);

void vertex() {
	if (held) {
		MODELVIEW_MATRIX = held_place;
		MODELVIEW_NORMAL_MATRIX = mat3(held_place);
	}
}

void fragment() {
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	ALBEDO = smoke * (0.8 + 0.7 * edge);
	ROUGHNESS = 0.35;
	SPECULAR = 0.5;
	ALPHA = mix(thin, 0.80, edge);
}

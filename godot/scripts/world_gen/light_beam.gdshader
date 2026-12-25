shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

// A lighthouse beam: brightest at the lantern and at its core, gone at its far end.

uniform vec3 tint : source_color = vec3(1.0, 0.94, 0.74);
uniform float power = 0.0;

varying float along;

void vertex() {
	along = UV.y;
}

void fragment() {
	float core = abs(dot(NORMAL, VIEW));
	ALBEDO = tint * power * along * along * core * core * 0.34;
}

shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

// A soft round glow for a lamp: around its head, or lying on the ground below it.

uniform vec3 tint : source_color = vec3(1.0, 0.86, 0.58);
uniform float power = 0.0;
uniform bool facing = false;

void vertex() {
	if (facing) {
		// Its size is kept: night_lights.gd shrinks the glow of a lamp without power to nothing.
		float size = length(MODEL_MATRIX[0].xyz);
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * size, INV_VIEW_MATRIX[1] * size, INV_VIEW_MATRIX[2] * size, MODEL_MATRIX[3]);
	}
}

void fragment() {
	float out_there = clamp(length(UV - 0.5) * 2.0, 0.0, 1.0);
	float soft = 1.0 - out_there;
	ALBEDO = tint * power * soft * soft;
}

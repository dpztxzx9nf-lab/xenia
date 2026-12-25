shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

// The glow round a warning light on a tower. It breathes slowly, each at its own moment, and
// grows a little with distance so that it still reads from the far side of the valley.

uniform float power = 0.0;

varying vec3 tint;

void vertex() {
	vec3 at = MODEL_MATRIX[3].xyz;
	float away = length((VIEW_MATRIX * vec4(at, 1.0)).xyz);
	float beat = 0.5 + 0.5 * sin(TIME * 2.6 + INSTANCE_CUSTOM.x);
	VERTEX *= 1.0 + min(away, 2500.0) / 170.0;
	tint = COLOR.rgb * mix(0.25, 1.0, smoothstep(0.15, 0.85, beat));
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

void fragment() {
	float soft = 1.0 - clamp(length(UV - 0.5) * 2.0, 0.0, 1.0);
	ALBEDO = tint * power * (soft * soft + smoothstep(0.78, 0.9, soft));
}

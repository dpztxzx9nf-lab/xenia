shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

// The amber warning light on the vent stack of a vault hatch. Fog does not dim it and it grows
// with distance, so it shows from far across the country at night. Every beacon shares this.

uniform vec4 tint : source_color = vec4(1.0, 0.50, 0.08, 1.0);
uniform float power = 2.4;
uniform float calm = 0.0;  // 1 holds it steady, for players who asked for fewer flashes.

varying float beat;

void vertex() {
	float away = length((VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).xyz);
	VERTEX *= 1.0 + min(away, 2400.0) / 32.0;
	float swell = 0.5 + 0.5 * sin(TIME * 2.4);
	beat = mix(mix(0.35, 1.0, swell), 0.75, calm);
	// Up close the lamp itself is enough.
	beat *= mix(0.2, 1.0, smoothstep(12.0, 120.0, away));
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

void fragment() {
	float soft = 1.0 - clamp(length(UV - 0.5) * 2.0, 0.0, 1.0);
	ALBEDO = tint.rgb * power * beat * (pow(soft, 1.5) * 0.95 + smoothstep(0.74, 0.9, soft) * 0.5);
}

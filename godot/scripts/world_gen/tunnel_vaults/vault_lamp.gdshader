shader_type spatial;
render_mode unshaded, shadows_disabled;

// The glass of the same light. It swells in step with vault_beacon.gdshader.

uniform vec4 tint : source_color = vec4(1.0, 0.56, 0.12, 1.0);
uniform float calm = 0.0;

void fragment() {
	float swell = 0.5 + 0.5 * sin(TIME * 2.4);
	ALBEDO = tint.rgb * mix(mix(0.4, 1.25, swell * swell), 1.0, calm);
}

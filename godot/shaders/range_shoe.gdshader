shader_type spatial;
render_mode cull_disabled, specular_disabled;
varying vec3 rest;
uniform vec4 uppers : source_color;
uniform vec4 rubber : source_color;
void vertex() { rest = VERTEX; }
void fragment() {
	float seam = 1.0 - smoothstep(.020, .023, rest.y);
	ALBEDO = mix(uppers.rgb, rubber.rgb, seam);
	ROUGHNESS = 1.0;
}

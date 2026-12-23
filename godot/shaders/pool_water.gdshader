shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// A still green pool at the bottom of the sinkhole, with rings spreading from the falls and columns.
varying vec3 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = at.xz;
	float r = length(p);
	vec3 c = mix(vec3(0.05, 0.42, 0.42), vec3(0.10, 0.62, 0.54), smoothstep(46.0, 6.0, r));
	float web = sin(p.x * 0.7 + sin(p.y * 0.55 + TIME * 0.25) * 1.4) + sin(p.y * 0.8 + sin(p.x * 0.6 - TIME * 0.2) * 1.5);
	c = mix(c, vec3(0.30, 0.80, 0.66), smoothstep(0.10, 0.0, abs(web)) * 0.45);
	float a = atan(p.y, p.x);
	float foam = smoothstep(37.0, 45.0, r + 1.6 * sin(a * 9.0 + TIME * 0.3) + 0.9 * sin(a * 23.0 - TIME * 0.5));
	c = mix(c, vec3(0.80, 0.96, 0.90), foam * 0.65);
	ALBEDO = pow(c, vec3(1.25));
}

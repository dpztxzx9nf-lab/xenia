shader_type spatial;
render_mode unshaded, shadows_disabled;
// Canal water at dusk: ink violet, with lamplight broken into short bars.
varying vec3 place;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = place.xz;
	float swell = sin(p.x * 0.9 + sin(p.y * 1.6 + TIME * 0.5) * 0.9 + TIME * 0.45);
	float bars = sin(p.y * 7.0 + sin(p.x * 1.3 + TIME * 0.8) * 1.1 + TIME * 0.7);
	float lamp = pow(max(0.0, sin(p.x * 0.62 + 0.8)), 5.0);
	vec3 c = mix(vec3(0.055, 0.060, 0.150), vec3(0.120, 0.105, 0.250), smoothstep(-0.1, 0.5, swell));
	c = mix(c, vec3(0.46, 0.20, 0.30), smoothstep(0.62, 0.72, bars * 0.6 + swell * 0.4) * 0.45);
	c = mix(c, vec3(0.98, 0.56, 0.20), smoothstep(0.30, 0.42, bars) * lamp * 0.55);
	ALBEDO = c;
}

shader_type spatial;
render_mode specular_disabled, shadows_disabled;
// Still harbour water: flat slate blue with slow broken bands.
varying vec3 place;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = place.xz;
	float a = sin(p.y * 0.9 + sin(p.x * 0.35 + TIME * 0.25) * 1.6 + TIME * 0.35);
	float b = sin(p.x * 0.5 - p.y * 0.23 + TIME * 0.18);
	float fade = exp(-length(p) * 0.012);
	vec3 deep = vec3(0.045, 0.105, 0.145);
	vec3 pale = vec3(0.105, 0.195, 0.235);
	ALBEDO = mix(deep, pale, smoothstep(0.62, 0.70, a * 0.6 + b * 0.4) * fade);
	ROUGHNESS = 1.0;
}

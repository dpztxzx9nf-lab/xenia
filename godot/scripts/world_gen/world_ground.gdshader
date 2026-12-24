shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_disabled;
// Flat, saturated ground. COLOR is the soil by biome; rock, mesa strata, snow and sand
// are cut in per pixel by slope and altitude so their edges stay crisp at every distance.
// UV = (desert, alpine), UV2 = (wobble, coast). Heights are world heights in every space.

uniform vec3 cliff : source_color = vec3(0.47, 0.47, 0.49);
uniform vec3 cliff_dark : source_color = vec3(0.35, 0.36, 0.40);
uniform vec3 snow : source_color = vec3(0.93, 0.96, 1.0);
uniform vec3 sand : source_color = vec3(0.93, 0.80, 0.52);
uniform vec3 bluff : source_color = vec3(0.71, 0.58, 0.42);
uniform vec3 strata_a : source_color = vec3(0.78, 0.33, 0.17);
uniform vec3 strata_b : source_color = vec3(0.91, 0.52, 0.27);
uniform vec3 strata_c : source_color = vec3(0.62, 0.22, 0.14);
uniform vec3 strata_d : source_color = vec3(0.96, 0.70, 0.43);
uniform float snowline = 345.0;

varying float height;
varying vec3 up;

void vertex() {
	height = VERTEX.y;
	up = NORMAL;
}

vec3 strata(float h) {
	float band = fract(h / 48.0) * 48.0;
	float soft = clamp(fwidth(h) * 0.5, 0.05, 6.0);
	vec3 c = mix(strata_c, strata_a, smoothstep(8.0 - soft, 8.0 + soft, band));
	c = mix(c, strata_d, smoothstep(17.0 - soft, 17.0 + soft, band));
	c = mix(c, strata_a, smoothstep(21.0 - soft, 21.0 + soft, band));
	c = mix(c, strata_b, smoothstep(33.0 - soft, 33.0 + soft, band));
	return mix(c, strata_c, smoothstep(44.0 - soft, 44.0 + soft, band));
}

void fragment() {
	vec3 n = normalize(up);
	float wobble = UV2.x;
	float steep = 1.0 - n.y;
	vec3 c = COLOR.rgb;
	// Bare rock where nothing can hold on.
	float rock = smoothstep(0.17, 0.2, steep + wobble * 0.05 + UV.y * 0.035);
	vec3 stone = mix(cliff, cliff_dark, smoothstep(0.30, 0.33, steep + wobble * 0.08));
	stone = mix(stone, bluff, step(0.5, UV2.y));
	c = mix(c, stone, rock * (1.0 - smoothstep(0.45, 0.55, UV.x)));
	float mesa = smoothstep(0.45, 0.55, UV.x) * smoothstep(0.035, 0.05, steep + wobble * 0.01);
	c = mix(c, strata(height + wobble * 5.0), mesa);
	float white = smoothstep(-4.0, 4.0, height - snowline + wobble * 45.0 - steep * 130.0 + 14.0);
	c = mix(c, snow, white * smoothstep(0.4, 0.5, UV.y) * (1.0 - smoothstep(0.30, 0.34, steep)));
	float beach = 1.0 - smoothstep(3.0, 3.5, height + wobble * 0.8);
	c = mix(c, sand, beach * smoothstep(0.1, 0.2, UV2.y));
	ALBEDO = c;
	ROUGHNESS = 1.0;
}

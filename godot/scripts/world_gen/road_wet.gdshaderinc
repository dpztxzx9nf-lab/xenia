// What rain does to asphalt. WorldWeather sets all of it; dry, these are the road's old numbers.
uniform float wet = 0.0;
uniform float tarmac_roughness = 0.84;
uniform float tarmac_specular = 0.12;
uniform vec3 wet_sky : source_color = vec3(0.0);

float wet_hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

// 1 in the shallow dips, where water stands. `at` is in metres.
float puddles(vec2 at) {
	vec2 p = at * vec2(0.42, 0.17);
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float n = mix(mix(wet_hash(i), wet_hash(i + vec2(1.0, 0.0)), f.x),
		mix(wet_hash(i + vec2(0.0, 1.0)), wet_hash(i + vec2(1.0, 1.0)), f.x), f.y);
	return smoothstep(0.62, 0.80, n) * smoothstep(0.35, 0.9, wet);
}

// Nothing here mirrors the sky, so a low view of wet tarmac gets its colour this way.
vec3 wet_sheen(float facing, float pool) {
	float graze = pow(1.0 - clamp(facing, 0.0, 1.0), 4.0);
	return wet_sky * wet * (mix(0.08, 0.14, pool) + graze * mix(0.45, 0.75, pool));
}

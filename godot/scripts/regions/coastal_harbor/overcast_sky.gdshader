shader_type sky;
// A Pacific Northwest afternoon: a broken grey ceiling, a bright band out over the ocean and
// salt haze along the horizon.
uniform vec3 haze : source_color = vec3(0.735, 0.775, 0.79);
uniform vec3 pale : source_color = vec3(0.80, 0.825, 0.825);
uniform vec3 slate : source_color = vec3(0.45, 0.515, 0.565);
uniform vec3 blue : source_color = vec3(0.50, 0.63, 0.72);
uniform vec3 warm : source_color = vec3(0.96, 0.92, 0.84);
uniform vec3 sun_way = vec3(-0.5, 0.6, 0.35);

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

float cloud(vec2 p) {
	float sum = 0.0;
	float part = 0.5;
	for (int i = 0; i < 5; i++) {
		sum += noise(p) * part;
		p = mat2(vec2(1.62, 1.18), vec2(-1.18, 1.62)) * p + 3.7;
		part *= 0.5;
	}
	return sum;
}

void sky() {
	vec3 d = EYEDIR;
	float up = max(d.y, 0.0);
	vec2 ceiling = d.xz / (up + 0.13);
	vec2 drift = vec2(TIME * 0.006, TIME * 0.002);
	float body = cloud(ceiling * 0.62 + drift);
	float under = cloud(ceiling * 1.25 + drift * 1.6 + 7.0);
	float near = max(dot(d, normalize(sun_way)), 0.0);
	vec3 tone = mix(pale, slate, smoothstep(0.34, 0.66, body * 0.65 + under * 0.35));
	tone = mix(tone, blue, smoothstep(0.36, 0.26, body) * smoothstep(0.12, 0.4, up) * 0.75);
	tone = mix(tone, warm, pow(near, 7.0) * 0.55 * (1.0 - smoothstep(0.45, 0.7, body)));
	tone = mix(tone, warm, pow(near, 40.0) * 0.6);
	COLOR = mix(haze, tone, smoothstep(0.015, 0.24, up));
}

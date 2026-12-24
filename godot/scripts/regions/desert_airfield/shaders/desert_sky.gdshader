shader_type sky;
// Late-morning desert sky: deep clean blue, warm dust along the horizon and a few thin, high
// clouds. It never moves, so its light is worked out only once.
uniform vec3 zenith : source_color = vec3(0.13, 0.36, 0.72);
uniform vec3 middle : source_color = vec3(0.40, 0.66, 0.88);
uniform vec3 horizon : source_color = vec3(0.93, 0.82, 0.70);
uniform vec3 below : source_color = vec3(0.74, 0.50, 0.35);
uniform vec3 cloud : source_color = vec3(1.0, 0.97, 0.92);
uniform sampler2D wisps : filter_linear_mipmap, repeat_enable;
uniform vec3 sun_way = vec3(-0.74, 0.62, 0.36);

void sky() {
	vec3 d = normalize(EYEDIR);
	float h = max(d.y, 0.0);
	vec3 c = mix(horizon, middle, smoothstep(0.0, 0.17, h));
	c = mix(c, zenith, smoothstep(0.10, 0.78, h));
	vec2 p = d.xz / (h + 0.16);
	float n = texture(wisps, p * vec2(0.055, 0.12)).r * 0.65 + texture(wisps, p * vec2(0.16, 0.31) + 0.4).r * 0.35;
	float veil = smoothstep(0.54, 0.80, n) * smoothstep(0.03, 0.22, h);
	c = mix(c, cloud, veil * 0.6);
	float s = max(dot(d, normalize(sun_way)), 0.0);
	c += vec3(1.0, 0.86, 0.62) * (pow(s, 40.0) * 0.16 + pow(s, 6.0) * 0.06);
	c = mix(c, vec3(1.0, 0.98, 0.90), smoothstep(0.99972, 0.99984, s));
	if (d.y < 0.0) {
		c = mix(horizon, below, smoothstep(0.0, 0.18, -d.y));
	}
	COLOR = c;
}

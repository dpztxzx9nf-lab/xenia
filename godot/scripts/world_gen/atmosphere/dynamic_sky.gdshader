shader_type sky;
// The whole day in one sky: clean colour bands, a crisp sun, flat two-tone clouds, a big
// stylized moon and hard little stars. WorldAtmosphere sets every colour and direction.
// It has no TIME of its own; the clouds move by cloud_drift.

uniform vec3 zenith : source_color = vec3(0.13, 0.42, 0.78);
uniform vec3 middle : source_color = vec3(0.33, 0.63, 0.88);
uniform vec3 horizon : source_color = vec3(0.73, 0.86, 0.94);
uniform vec3 ground : source_color = vec3(0.45, 0.55, 0.60);
uniform vec3 glow : source_color = vec3(1.0, 0.85, 0.6);
uniform vec3 sun_paint : source_color = vec3(1.0, 0.95, 0.8);
uniform vec3 moon_paint : source_color = vec3(0.93, 0.96, 1.0);
uniform vec3 cloud_lit : source_color = vec3(1.0);
uniform vec3 cloud_shade : source_color = vec3(0.75, 0.82, 0.9);
uniform vec3 sun_way = vec3(0.0, 1.0, 0.0);
uniform vec3 moon_way = vec3(0.0, -1.0, 0.0);
uniform float glow_power = 0.0;
uniform float stars = 0.0;
uniform mat3 star_turn;
uniform float cover = 0.3;
uniform float gloom = 0.0;
uniform float mist = 0.0;
uniform vec2 cloud_drift;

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

float puffs(vec2 p) {
	return noise(p) * 0.55 + noise(p * 2.03 + 17.0) * 0.28 + noise(p * 4.1 + 5.0) * 0.17;
}

// One star at most in each cell of a cube around the viewer, so none are stretched.
vec3 starfield(vec3 d) {
	vec3 a = abs(d);
	vec2 uv;
	float side;
	if (a.x >= a.y && a.x >= a.z) {
		uv = d.yz / a.x;
		side = d.x > 0.0 ? 1.0 : 2.0;
	} else if (a.y >= a.z) {
		uv = d.xz / a.y;
		side = d.y > 0.0 ? 3.0 : 4.0;
	} else {
		uv = d.xy / a.z;
		side = d.z > 0.0 ? 5.0 : 6.0;
	}
	vec2 grid = uv * 26.0 + side * 61.0;
	vec2 cell = floor(grid);
	float bright = hash(cell + 1.7);
	vec2 spot = fract(grid) - 0.5 - (vec2(hash(cell + 3.1), hash(cell + 7.3)) - 0.5) * 0.7;
	float wide = mix(0.04, 0.09, bright * bright * bright);
	float star = step(0.52, hash(cell)) * (1.0 - smoothstep(wide * 0.55, wide, length(spot)));
	return mix(vec3(0.62, 0.78, 1.0), vec3(1.0, 0.93, 0.80), hash(cell + 9.9)) * star * mix(0.35, 1.0, bright);
}

void sky() {
	vec3 d = EYEDIR;
	float up = d.y;
	float band = mix(0.0, 0.10, mist);
	vec3 c = mix(horizon, middle, smoothstep(band, 0.24 + band * 2.0, up));
	c = mix(c, zenith, smoothstep(0.16 + band, 0.72, up));
	c = mix(c, ground, smoothstep(-0.10, -0.45, up));
	if (!AT_CUBEMAP_PASS) {
		float above = smoothstep(-0.004, 0.004, up);
		float open = 1.0 - gloom;
		float clear = 1.0 - smoothstep(0.35, 0.9, gloom);
		float to_sun = dot(d, sun_way);
		// The warm side of the sky, hugging the horizon.
		float warm = pow(max(to_sun, 0.0), 5.0) * (1.0 - smoothstep(0.0, 0.42, up)) * 0.75;
		warm += pow(max(to_sun, 0.0), 60.0) * 0.45;
		c = mix(c, glow, clamp(warm * glow_power * open, 0.0, 1.0));

		float to_moon = dot(d, moon_way);
		float moon = smoothstep(0.99895, 0.99906, to_moon) * above * stars;
		if (stars > 0.0 && up > 0.0) {
			c += starfield(star_turn * d) * stars * clear * smoothstep(0.02, 0.22, up) * (1.0 - moon);
			c += moon_paint * (pow(max(to_moon, 0.0), 420.0) * 0.20 + pow(max(to_moon, 0.0), 40.0) * 0.07) * stars * open;
			vec3 across = normalize(cross(moon_way, vec3(0.0, 1.0, 0.0)));
			vec2 face = vec2(dot(d, across), dot(d, cross(across, moon_way))) * 44.0;
			float seas = smoothstep(0.50, 0.55, noise(face * 1.5 + 4.0));
			c = mix(c, moon_paint * (1.0 - seas * 0.24), moon * clear);
		}
		c = mix(c, sun_paint, smoothstep(0.99925, 0.99945, to_sun) * above * clear);

		if (up > 0.012 && cover > 0.01) {
			vec2 at = d.xz / (up + 0.16) * 1.15 + cloud_drift;
			float thick = puffs(at);
			float edge = mix(0.78, 0.20, cover);
			float body = smoothstep(edge, edge + 0.022, thick);
			float core = smoothstep(edge + 0.09, edge + 0.15, thick);
			vec3 paint = mix(cloud_lit, cloud_shade, core * 0.75);
			// A lit rim close to the sun.
			paint = mix(paint, glow, pow(max(to_sun, 0.0), 8.0) * glow_power * (1.0 - core) * 0.6 * open);
			c = mix(c, paint, body * smoothstep(0.02 + band, 0.20 + band * 2.0, up) * 0.92);
		}
	}
	COLOR = c;
}

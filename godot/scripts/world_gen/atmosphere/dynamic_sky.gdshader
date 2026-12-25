shader_type sky;
// The whole day in one sky: clean colour bands, a crisp sun, flat clouds with a lit side and
// a cool underside, thin high streaks, a big glowing moon and hard little stars. WorldAtmosphere sets every colour and direction.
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
// Towards the light, in the plane the clouds lie in.
uniform vec2 cloud_light;
// 1 while the sun is close to the horizon, on either side of it.
uniform float low_sun = 0.0;
uniform float gloom = 0.0;
uniform float mist = 0.0;
uniform vec2 cloud_drift;
// Lightning: how bright, from where, and which of many bolts.
uniform float flash = 0.0;
uniform vec3 flash_way = vec3(0.0, 0.0, -1.0);
uniform float flash_seed = 0.0;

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

// Folded noise makes round lobes with sharp creases between them, like the top of a cumulus.
float lobes(vec2 p) {
	return min(abs(noise(p) * 2.0 - 1.0) * 1.5, 1.0);
}

// x is the whole cloud, y the same without its smallest lobes.
vec2 puffs(vec2 p) {
	float big = noise(p) * 0.68 + lobes(p * 2.03 + 17.0) * 0.21;
	return vec2(big + lobes(p * 4.7 + 5.0) * 0.11, big);
}

// One star at most in each cell of a cube around the viewer, so none are stretched.
vec3 starfield(vec3 d, float cells, float share) {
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
	vec2 grid = uv * cells + side * 61.0;
	vec2 cell = floor(grid);
	float bright = hash(cell + 1.7);
	vec2 spot = fract(grid) - 0.5 - (vec2(hash(cell + 3.1), hash(cell + 7.3)) - 0.5) * 0.7;
	float wide = mix(0.045, 0.11, bright * bright * bright);
	float star = step(1.0 - share, hash(cell)) * (1.0 - smoothstep(wide * 0.55, wide, length(spot)));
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
		float facing = max(to_sun, 0.0);
		// The warm side of the sky, hugging the horizon, and a cooler side across from it.
		float low = 1.0 - smoothstep(0.0, 0.40, up);
		float warm = pow(facing, 5.0) * low * mix(0.35, 0.85, low_sun);
		warm += pow(facing, 60.0) * 0.40 + pow(facing, 500.0) * 0.45;
		c = mix(c, middle, max(-to_sun, 0.0) * low * low_sun * glow_power * open * 0.35);
		c = mix(c, glow, clamp(warm * glow_power * open, 0.0, 1.0));

		if (stars > 0.0 && up > 0.0) {
			float to_moon = dot(d, moon_way);
			float moon = smoothstep(0.99868, 0.99880, to_moon) * above * stars;
			vec3 at_star = star_turn * d;
			// A faint river of small stars across the sky.
			float river = 1.0 - smoothstep(0.0, 0.34, abs(dot(at_star, vec3(0.48, 0.60, 0.64))));
			float high = stars * clear * smoothstep(0.02, 0.20, up);
			c += vec3(0.045, 0.040, 0.125) * river * river * high;
			vec3 shine = starfield(at_star, 22.0, 0.45) * 1.25;
			shine += starfield(at_star, 58.0, 0.10 + 0.45 * river) * 0.55;
			float moonlight = max(to_moon, 0.0);
			c += shine * high * (1.0 - smoothstep(0.990, 0.997, to_moon));
			c += moon_paint * vec3(0.55, 0.75, 1.0) * (pow(moonlight, 500.0) * 0.55 + pow(moonlight, 70.0) * 0.20 + pow(moonlight, 9.0) * 0.045) * stars * open;
			vec3 across = normalize(cross(moon_way, vec3(0.0, 1.0, 0.0)));
			vec2 face = vec2(dot(d, across), dot(d, cross(across, moon_way))) * 40.0;
			float seas = smoothstep(0.50, 0.55, noise(face * 1.5 + 4.0));
			c = mix(c, moon_paint * 1.35 * (1.0 - seas * 0.20), moon * clear);
		}
		c = mix(c, sun_paint * 1.8, smoothstep(0.99925, 0.99945, to_sun) * above * clear);

		if (up > 0.012 && cover > 0.01) {
			float far = smoothstep(0.015 + band, 0.13 + band * 2.0, up);
			vec2 at = d.xz / (up + 0.24) * 1.75 + cloud_drift;
			// Thin streaks far above the rest, combed one way by the wind.
			vec2 comb = vec2(at.x * 0.86 + at.y * 0.51, at.y * 0.86 - at.x * 0.51) + cloud_drift * 0.6;
			float patchy = noise(comb * 1.3 + 31.0);
			comb.y += patchy * 0.35;
			float streak = noise(comb * vec2(1.4, 9.0) + 3.0) * patchy;
			streak = smoothstep(0.30, 0.62, streak) * far * open * 0.34;
			c = mix(c, mix(cloud_lit, glow, low_sun * glow_power * 0.45), streak);

			vec2 here = puffs(at);
			float thick = here.x;
			float edge = mix(0.78, 0.20, cover);
			float body = smoothstep(edge, edge + 0.022, thick);
			if (body > 0.0) {
				// Thinner towards the light means this is the side that faces it.
				float lee = puffs(at + cloud_light).y - here.y;
				float deep = smoothstep(edge + 0.03, edge + 0.20, thick);
				float shade = smoothstep(-0.015, 0.03, lee * 0.8 + deep * 0.11 - 0.065);
				vec3 paint = mix(cloud_lit, cloud_shade, shade * 0.9);
				float hot = low_sun * 0.55 + pow(facing, 8.0) * 0.45;
				paint = mix(paint, glow, hot * glow_power * (1.0 - shade) * open * 0.7);
				// The very edge glows where the sun is right behind it.
				paint += glow * pow(facing, 14.0) * (1.0 - smoothstep(edge + 0.02, edge + 0.07, thick)) * glow_power * open * 0.35;
				c = mix(c, paint, body * far * 0.95);
			}
		}
		if (flash > 0.0 && up > -0.02) {
			vec2 flat_way = normalize(d.xz + vec2(0.0001));
			float near = max(dot(flat_way, flash_way.xz), 0.0);
			float lumps = noise(d.xz / (up + 0.24) * 2.2 + flash_seed * 3.7);
			c += vec3(0.50, 0.62, 0.95) * flash * (0.10 + 0.55 * pow(near, 6.0) * (0.35 + lumps)) * (1.0 - 0.5 * smoothstep(0.2, 0.9, up));
			// The bolt itself, low over the horizon and down to it.
			float aside = flat_way.x * flash_way.z - flat_way.y * flash_way.x;
			float bend = (noise(vec2(up * 26.0, flash_seed)) - 0.5) * 0.10 + (noise(vec2(up * 90.0, flash_seed + 7.0)) - 0.5) * 0.025;
			float bolt = 1.0 - smoothstep(0.0009, 0.0026, abs(aside - bend));
			c += vec3(0.85, 0.92, 1.0) * 1.8 * bolt * step(0.5, near) * smoothstep(0.34, 0.20, up) * smoothstep(0.12, 0.45, flash);
		}
		// Break up the bands an 8 bit screen would show in the dark.
		c += (hash(floor(FRAGCOORD.xy)) - 0.5) * 0.009 * sqrt(max(c, vec3(0.0)));
	}
	COLOR = c;
}

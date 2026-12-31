// The one palette of the world. Every painted colour is pulled towards the nearest of twelve,
// and keeps most of its own lightness. Meant for vertex(): one answer for each corner.
// Colours go in and come out in sRGB. COLOR has already been through the usual conversion for
// vertex colours by then, so it is taken as linear, as ALBEDO will be.

const vec3 STYLE_PALETTE[12] = vec3[12](
	vec3(0.96, 0.89, 0.79), vec3(0.77, 0.28, 0.24), vec3(0.93, 0.67, 0.35), vec3(0.29, 0.51, 0.40),
	vec3(0.62, 0.64, 0.35), vec3(0.15, 0.36, 0.35), vec3(0.20, 0.45, 0.57), vec3(0.70, 0.67, 0.65),
	vec3(0.20, 0.18, 0.27), vec3(0.81, 0.65, 0.47), vec3(0.46, 0.28, 0.26), vec3(0.31, 0.29, 0.37));

vec3 style_to_linear(vec3 c) {
	return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
}

vec3 style_to_srgb(vec3 c) {
	return mix(pow(max(c, vec3(0.0)), vec3(1.0 / 2.4)) * 1.055 - 0.055, c * 12.92, lessThan(c, vec3(0.0031308)));
}

// `keep` is how far the palette pulls, `sharp` how surely one entry wins, `own` how much of its
// own lightness the colour keeps.
vec3 style_paint(vec3 c, float keep, float sharp, float own) {
	float light = (c.r + c.g + c.b) / 3.0;
	vec3 hue = (c - vec3(light)) * 1.25;
	float gap[12];
	float least = 1e9;
	for (int i = 0; i < 12; i++) {
		vec3 p = STYLE_PALETTE[i];
		float l = (p.r + p.g + p.b) / 3.0;
		vec3 d = hue - (p - vec3(l));
		// How light it is matters less than which colour it is.
		gap[i] = dot(d, d) * 9.0 + (light - l) * (light - l);
		least = min(least, gap[i]);
	}
	vec3 sum = vec3(0.0);
	float all = 0.0;
	for (int i = 0; i < 12; i++) {
		float w = exp((least - gap[i]) * sharp);
		sum += STYLE_PALETTE[i] * w;
		all += w;
	}
	vec3 near = sum / all;
	near *= mix(1.0, clamp(light / max((near.r + near.g + near.b) / 3.0, 0.05), 0.62, 1.9), own);
	return clamp(mix(c, near, keep), 0.0, 1.0);
}

// Leaves everywhere share the green of the grass.
vec3 style_leaf(vec3 c, float keep) {
	float light = dot(c, vec3(0.3, 0.59, 0.11));
	vec3 green = mix(vec3(0.58, 1.06, 0.68), vec3(0.86, 1.08, 0.55), smoothstep(0.42, 0.64, light)) * (0.15 + 0.76 * light);
	return clamp(mix(c, green, keep * smoothstep(0.0, 0.05, c.g - c.r)), 0.0, 1.0);
}

// Eyes see little colour by moonlight: strong paint gets duller and darker, grey stays as it is.
// `c` is linear. An overcast day counts as day.
vec3 style_moonlit(vec3 c, float sun_up) {
	float most = max(c.r, max(c.g, c.b));
	float strong = smoothstep(0.25, 0.85, (most - min(c.r, min(c.g, c.b))) / max(most, 0.001));
	vec3 dull = mix(vec3(dot(c, vec3(0.30, 0.55, 0.15))) * vec3(0.90, 0.98, 1.10), c, 0.46) * 0.88;
	return mix(c, dull, strong * (1.0 - smoothstep(0.0, 0.25, sun_up)));
}

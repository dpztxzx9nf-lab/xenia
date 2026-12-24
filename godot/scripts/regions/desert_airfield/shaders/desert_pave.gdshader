shader_type spatial;
render_mode specular_disabled;
// Old concrete and lot paving. UV is in metres from the middle of the slab. With `runway` set
// it also carries the runway's paint: numbers, threshold bars, centre line and aiming marks.
uniform vec3 base : source_color = vec3(0.54, 0.50, 0.445);
uniform vec3 sand : source_color = vec3(0.49, 0.345, 0.26);
uniform vec3 paint : source_color = vec3(0.74, 0.71, 0.65);
uniform vec3 taxi_paint : source_color = vec3(0.85, 0.62, 0.17);
uniform float slab = 6.0;  // Distance between joints. 0 for poured asphalt.
uniform vec2 half_size = vec2(20.0, 20.0);
uniform float runway = 0.0;
uniform float taxi_line = 0.0;
uniform float dust_amount = 1.0;
uniform sampler2D grain : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cracks : filter_linear_mipmap_anisotropic, repeat_enable;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float stripe(float off, float half_wide, float pixel) {
	float wide = max(half_wide, pixel * 0.5);
	return clamp((wide - abs(off)) / max(pixel, 0.0001) + 0.5, 0.0, 1.0) * half_wide / wide;
}

float bar(vec2 p, vec2 middle, vec2 half_bar, vec2 pixel) {
	return stripe(p.x - middle.x, half_bar.x, pixel.x) * stripe(p.y - middle.y, half_bar.y, pixel.y);
}

// Block numerals, 3 wide and 9 tall, read with the bottom at y = -4.5.
float digit(vec2 p, int n, vec2 px) {
	float t = 0.42;
	float top = bar(p, vec2(0.0, 4.5 - t), vec2(1.5, t), px);
	float mid = bar(p, vec2(0.0, 0.0), vec2(1.5, t), px);
	float low = bar(p, vec2(0.0, -4.5 + t), vec2(1.5, t), px);
	float ul = bar(p, vec2(-1.5 + t, 2.25), vec2(t, 2.25), px);
	float ur = bar(p, vec2(1.5 - t, 2.25), vec2(t, 2.25), px);
	float ll = bar(p, vec2(-1.5 + t, -2.25), vec2(t, 2.25), px);
	float lr = bar(p, vec2(1.5 - t, -2.25), vec2(t, 2.25), px);
	if (n == 0) return max(max(max(top, low), max(ul, ur)), max(ll, lr));
	if (n == 2) return max(max(max(top, mid), low), max(ur, ll));
	if (n == 7) {
		float lean = stripe(p.x - (0.35 + (p.y - 0.0) * 0.17), t, px.x + px.y * 0.17) * step(abs(p.y), 4.5);
		return max(top, lean);
	}
	return max(max(max(top, mid), low), max(max(ul, ur), lr));  // 9
}

void fragment() {
	vec2 p = UV;
	vec2 px = fwidth(p);
	float far = max(px.x, px.y);
	float calm = 1.0 - smoothstep(0.25, 2.0, far);
	float rough = texture(grain, p * 0.21).g;
	float broad = texture(grain, p * 0.017 + 0.3).g;
	float broad2 = texture(grain, mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * p * 0.041).g;
	float crack = texture(cracks, p * 0.052).r;
	float crack2 = texture(cracks, p.yx * 0.021 + 0.37).r;

	vec3 c = base * (0.80 + rough * 0.42);
	vec2 joint = vec2(0.0);
	if (slab > 0.0) {
		vec2 cell = floor(p / slab);
		c *= 0.93 + 0.13 * hash(cell);
		vec2 f = (fract(p / slab) - 0.5) * slab;
		joint = vec2(stripe(abs(f.x) - slab * 0.5, 0.05, px.x), stripe(abs(f.y) - slab * 0.5, 0.05, px.y));
		// A corner has broken off a slab here and there.
		float chip = step(0.86, hash(cell + 7.0)) * step(slab * 0.62, abs(f.x) + abs(f.y) + (rough - 0.5) * 1.2);
		c *= 1.0 - 0.18 * chip;
	}
	c *= mix(1.0, 0.86 + broad * 0.32, 0.9);
	if (runway > 0.5) {
		// Dark tyre marks where everything used to touch down.
		float lane = 1.0 - smoothstep(1.0, 5.5, abs(abs(p.y) - 2.6));
		float zone = smoothstep(20.0, 60.0, half_size.x - abs(p.x)) * (1.0 - smoothstep(90.0, 150.0, half_size.x - abs(p.x)));
		c *= 1.0 - 0.30 * lane * zone * (0.5 + 0.7 * texture(grain, p * vec2(0.012, 0.6)).g);
	}
	float crack_line = (1.0 - smoothstep(0.0, 0.010 + 0.022 * smoothstep(0.42, 0.60, broad2), crack)) * calm;
	float seam = (1.0 - smoothstep(0.008, 0.03, crack2)) * (1.0 - smoothstep(1.0, 4.0, far));

	float mark = 0.0;
	if (runway > 0.5) {
		float e = half_size.x - abs(p.x);  // From this end.
		vec2 q = vec2(p.y * -sign(p.x), e);  // As a pilot landing at this end sees it.
		vec2 qx = vec2(px.y, px.x);
		mark = stripe(abs(p.y) - (half_size.y - 1.1), 0.32, px.y);
		mark = max(mark, stripe(p.y, 0.32, px.y) * stripe(mod(p.x, 30.0) - 15.0, 9.0, px.x) * step(52.0, e));
		// Threshold bars.
		float across = abs(q.x) - 1.3;
		mark = max(mark, stripe(fract(across / 2.1) * 2.1 - 1.05, 0.62, qx.x) * step(0.0, across) * step(across, 10.5) * stripe(e - 13.0, 7.5, qx.y));
		// Numbers, read on the way in: 09 at the west end, 27 at the east.
		vec2 n = vec2(q.x, e - 34.0) / 1.35;
		vec2 nx = qx / 1.35;
		if (p.x < 0.0) {
			mark = max(mark, max(digit(n + vec2(2.1, 0.0), 0, nx), digit(n - vec2(2.1, 0.0), 9, nx)));
		} else {
			mark = max(mark, max(digit(n + vec2(2.1, 0.0), 2, nx), digit(n - vec2(2.1, 0.0), 7, nx)));
		}
		// Aiming blocks.
		mark = max(mark, stripe(abs(q.x) - 5.2, 1.3, qx.x) * stripe(e - 92.0, 11.0, qx.y));
	}
	float worn = smoothstep(0.20, 0.46, rough * 0.62 + broad2 * 0.52);
	c = mix(c, paint, mark * (0.38 + 0.52 * worn));
	c = mix(c, taxi_paint, stripe(p.y, 0.14, px.y) * taxi_line * (0.35 + 0.5 * worn));

	c *= 1.0 - 0.40 * max(joint.x, joint.y) * (1.0 - smoothstep(1.0, 3.0, far));
	c *= 1.0 - 0.34 * max(crack_line * smoothstep(0.42, 0.54, broad), seam * 0.8);

	// Sand along the edges and in wide, thin drifts.
	vec3 dust = sand * (0.80 + rough * 0.42);
	vec2 rim = half_size - abs(p);
	float edge = min(rim.x, rim.y) - broad2 * 3.0 + rough * 1.2;
	float cover = (1.0 - smoothstep(-0.4, 0.9, edge)) * 0.95;
	cover = max(cover, smoothstep(0.47, 0.66, broad * 0.75 + broad2 * 0.35 + rough * 0.10) * 0.45);
	cover = max(cover, 0.04);
	ALBEDO = mix(c, dust, clamp(cover * dust_amount, 0.0, 1.0));
	ROUGHNESS = 1.0;
}

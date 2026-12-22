shader_type canvas_item;
// What the eye sees through a scope: a bright circle in a dark tube, with the reticle etched in it.
// The centre of the reticle is the centre of the screen, which is where the shot goes.

uniform vec2 screen = vec2(1280.0, 720.0);
// 0 mil grid with a lit cross, 1 mil dots, 2 hash marks, 3 wide drop tree, 4 three heavy posts,
// 5 hunting duplex, 6 fine numbered tree with a lit dot, 7 lit horseshoe over a ladder
uniform int style = 0;
uniform float view = 0.455;
uniform float shade = 0.20;
uniform vec4 tint : source_color = vec4(1.0);
uniform vec4 lit : source_color = vec4(0.0);
uniform vec2 drift = vec2(0.0); // the eye moving behind the scope
uniform float amount = 1.0;

const float MIL = 0.045;

float cover(float d, float px) {
	return 1.0 - smoothstep(-0.5, 0.5, d / px);
}

float bar(vec2 p, vec2 at, vec2 half_size, float px) {
	vec2 d = abs(p - at) - half_size;
	return cover(max(d.x, d.y), px);
}

float disc(vec2 p, vec2 at, float r, float px) {
	return cover(length(p - at) - r, px);
}

// A cross of two fine lines from one distance to another.
float cross_lines(vec2 a, float from, float to, float half_width, float px) {
	float arm = max(a.x, a.y);
	return cover(max(min(a.x, a.y) - half_width, max(from - arm, arm - to)), px);
}

// Marks along both lines, one every step, up to a count.
float marks(vec2 a, float gap, float count, float tall, float half_width, float px) {
	float n = clamp(floor(max(a.x, a.y) / gap + 0.5), 1.0, count);
	vec2 d = vec2(abs(max(a.x, a.y) - n * gap) - half_width, min(a.x, a.y) - tall);
	return cover(max(d.x, d.y), px);
}

// A number, 0 to 9, drawn from seven strokes.
float digit(vec2 p, vec2 at, int n, float size, float px) {
	const int LIT[10] = {119, 18, 93, 91, 58, 107, 111, 82, 127, 123};
	vec2 q = (p - at) / size;
	if (abs(q.x) > 0.6 || abs(q.y) > 0.9) {
		return 0.0;
	}
	float w = max(0.07, px / size * 0.45);
	float e = px / size;
	float ink = 0.0;
	int on = LIT[n];
	if ((on & 64) != 0) { ink = max(ink, bar(q, vec2(0.0, -0.6), vec2(0.33, w), e)); }
	if ((on & 32) != 0) { ink = max(ink, bar(q, vec2(-0.33, -0.3), vec2(w, 0.33), e)); }
	if ((on & 16) != 0) { ink = max(ink, bar(q, vec2(0.33, -0.3), vec2(w, 0.33), e)); }
	if ((on & 8) != 0) { ink = max(ink, bar(q, vec2(0.0, 0.0), vec2(0.33, w), e)); }
	if ((on & 4) != 0) { ink = max(ink, bar(q, vec2(-0.33, 0.3), vec2(w, 0.33), e)); }
	if ((on & 2) != 0) { ink = max(ink, bar(q, vec2(0.33, 0.3), vec2(w, 0.33), e)); }
	if ((on & 1) != 0) { ink = max(ink, bar(q, vec2(0.0, 0.6), vec2(0.33, w), e)); }
	return ink;
}

// Rows of dots that widen on the way down, for holding over at long range.
float tree(vec2 p, float gap, int first, int last, float grow, float size, float px) {
	float row = clamp(floor(p.y / gap + 0.5), float(first), float(last));
	float most = floor((row - float(first)) * grow + 2.0);
	float n = clamp(floor(abs(p.x) / (gap * 0.5) + 0.5), 1.0, most);
	return disc(vec2(abs(p.x), p.y), vec2(n * gap * 0.5, row * gap), size, px);
}

void fragment() {
	// Heights run from -0.5 to 0.5, so the view is the same on any screen shape.
	vec2 p = (UV - 0.5) * vec2(screen.x / screen.y, 1.0);
	// One real pixel, whatever size the window is drawn at.
	float px = max(length(vec2(dFdx(p.y), dFdy(p.y))), 1e-5);
	float r = length(p);
	vec2 a = abs(p);
	float hair = max(0.0007, px * 0.70);
	float thin = max(0.0010, px * 0.85);
	float ink = 0.0;
	float glow = 0.0;
	if (style == 0) {
		ink = cross_lines(a, MIL * 0.55, 0.5, hair, px);
		ink = max(ink, marks(a, MIL, 7.0, 0.0080, hair, px));
		ink = max(ink, marks(a, MIL * 0.5, 14.0, 0.0040, hair, px));
		ink = max(ink, tree(p, MIL, 2, 7, 1.0, max(0.0012, px * 0.8), px));
		for (int i = 2; i <= 6; i += 2) {
			ink = max(ink, digit(p, vec2(float(i) * MIL * 0.5 + MIL * 0.75, float(i) * MIL), i, 0.0085, px));
		}
		glow = cross_lines(a, 0.004, MIL * 0.42, thin, px);
	} else if (style == 1) {
		ink = cross_lines(a, 0.0, 0.5, thin, px);
		float n = clamp(floor(max(a.x, a.y) / MIL + 0.5), 1.0, 5.0);
		vec2 along = vec2(max(a.x, a.y) - n * MIL, min(a.x, a.y));
		ink = max(ink, cover(length(along * vec2(0.72, 1.0)) - 0.0036, px));
		ink = max(ink, cross_lines(a, MIL * 5.6, 0.5, 0.0048, px));
	} else if (style == 2) {
		ink = cross_lines(a, MIL * 0.22, 0.5, hair, px);
		ink = max(ink, bar(a, vec2(0.0), vec2(0.0052, hair), px));
		ink = max(ink, bar(a, vec2(0.0), vec2(hair, 0.0052), px));
		ink = max(ink, marks(a, MIL, 5.0, 0.0100, hair, px));
		ink = max(ink, marks(a, MIL * 0.5, 10.0, 0.0055, hair, px));
		float close = clamp(floor((max(a.x, a.y) - MIL * 4.0) / (MIL * 0.2) + 0.5), 0.0, 5.0) * MIL * 0.2 + MIL * 4.0;
		ink = max(ink, cover(max(abs(max(a.x, a.y) - close) - hair, min(a.x, a.y) - 0.0040), px));
		ink = max(ink, cross_lines(a, MIL * 5.6, 0.5, 0.0040, px) * (p.y < 0.0 && a.y > a.x ? 0.0 : 1.0));
	} else if (style == 3) {
		ink = cross_lines(a, 0.0, 0.5, hair, px);
		ink = max(ink, marks(a, MIL * 0.5, 14.0, 0.0050, hair, px));
		for (int i = 1; i <= 7; i++) {
			float reach = MIL * (0.9 + 0.42 * float(i));
			float at = float(i) * MIL;
			ink = max(ink, bar(p, vec2(0.0, at), vec2(reach, hair), px) * 0.85);
			float n = clamp(floor(a.x / (MIL * 0.5) + 0.5), 0.0, floor(reach / (MIL * 0.5)));
			ink = max(ink, bar(vec2(a.x, p.y), vec2(n * MIL * 0.5, at), vec2(hair, 0.0042), px));
			ink = max(ink, digit(p, vec2(reach + 0.012, at), i, 0.0080, px));
			ink = max(ink, digit(p, vec2(-reach - 0.012, at), i, 0.0080, px));
		}
	} else if (style == 4) {
		ink = cross_lines(a, 0.0, 0.5, thin, px);
		float post = cross_lines(a, 0.105, 0.5, 0.0085, px);
		ink = max(ink, p.y < 0.0 && a.y > a.x ? 0.0 : post);
	} else if (style == 5) {
		ink = cross_lines(a, 0.0, 0.5, thin, px);
		float arm = max(a.x, a.y);
		float wide = mix(thin, 0.0042, smoothstep(0.135, 0.150, arm));
		ink = max(ink, cross_lines(a, 0.135, 0.5, wide, px));
	} else if (style == 6) {
		float fine = MIL * 0.8;
		ink = cross_lines(a, fine * 0.30, 0.5, hair, px);
		ink = max(ink, marks(a, fine, 10.0, 0.0075, hair, px));
		ink = max(ink, marks(a, fine * 0.5, 20.0, 0.0048, hair, px));
		ink = max(ink, marks(a, fine * 0.1, 50.0, 0.0018, hair * 0.7, px) * 0.6);
		ink = max(ink, tree(p, fine, 1, 9, 1.0, max(0.0010, px * 0.75), px));
		for (int i = 2; i <= 8; i += 2) {
			ink = max(ink, digit(p, vec2(float(i) * fine, -0.0165), i, 0.0080, px));
			ink = max(ink, digit(p, vec2(-float(i) * fine, -0.0165), i, 0.0080, px));
			ink = max(ink, digit(p, vec2(0.0165, -float(i) * fine), i, 0.0080, px));
			ink = max(ink, digit(p, vec2(-fine * (float(i) * 0.5 + 1.2), float(i) * fine), i, 0.0080, px));
		}
		glow = disc(p, vec2(0.0), max(0.0026, px * 1.4), px);
	} else {
		float ring = MIL * 1.1;
		glow = cover(max(abs(r - ring) - 0.0030, p.y - ring * 0.62), px);
		glow = max(glow, disc(p, vec2(0.0), max(0.0036, px * 1.5), px));
		ink = cross_lines(a, ring * 1.35, 0.5, thin, px) * (p.y < 0.0 && a.y > a.x ? 0.0 : 1.0);
		ink = max(ink, bar(p, vec2(0.0, ring * 0.72), vec2(hair, ring * 0.62), px));
		for (int i = 2; i <= 7; i++) {
			float half_width = 0.026 - 0.0028 * float(i);
			ink = max(ink, bar(p, vec2(0.0, float(i) * MIL), vec2(half_width, hair), px));
			ink = max(ink, digit(p, vec2(half_width + 0.012, float(i) * MIL), i, 0.0080, px));
		}
		ink = max(ink, bar(vec2(mod(a.x + MIL * 0.5, MIL) - MIL * 0.5, p.y), vec2(0.0), vec2(hair, 0.0070), px) * step(ring * 1.35, a.x) * step(a.x, MIL * 6.4));
		ink = max(ink, cross_lines(a, MIL * 6.9, 0.5, 0.0045, px) * step(a.y, a.x));
	}
	glow *= step(0.5, lit.a);
	float inside = 1.0 - smoothstep(-0.7, 0.7, (r - view) / px);
	// The shadow at the edge slides as the eye moves off centre.
	float dim = smoothstep(view * (1.0 - shade), view * 1.01, length(p - drift));
	float dark = mix(max(0.94 * dim * dim, 0.05), 1.0, max(ink * 0.96, glow));
	// The tube around the glass: black, with one faint machined ring.
	float ring_light = smoothstep(0.004, 0.0, abs(r - view - 0.012)) * 0.040 + smoothstep(0.020, 0.0, abs(r - view - 0.040)) * 0.012;
	vec3 tube = vec3(ring_light) * (0.55 - 0.45 * p.y / max(r, 0.01));
	// Lens coatings colour the light a little. The reticle is black, and its lit part glows.
	vec3 lens = mix(tint.rgb * 0.45, vec3(0.012), dim);
	lens = mix(lens, vec3(0.004), ink);
	lens = mix(lens, lit.rgb, glow);
	COLOR = vec4(mix(tube, lens, inside), mix(1.0, dark, inside) * amount);
}

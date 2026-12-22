shader_type canvas_item;
// What the eye sees through a scope: a bright circle in a dark tube, with the reticle etched in it.
// The centre of the reticle is the centre of the screen, which is where the shot goes.

uniform vec2 screen = vec2(1280.0, 720.0);
uniform int style = 0; // 0 mil dots, 1 mil lines with a drop ladder, 2 hunting duplex
uniform vec2 drift = vec2(0.0); // the eye moving behind the scope
uniform float amount = 1.0;

float bar(vec2 p, vec2 at, vec2 half_size, float px) {
	vec2 d = abs(p - at) - half_size;
	return 1.0 - smoothstep(-0.5, 0.5, max(d.x, d.y) / px);
}

float disc(vec2 p, vec2 at, float r, float px) {
	return 1.0 - smoothstep(-0.5, 0.5, (length(p - at) - r) / px);
}

void fragment() {
	// Heights run from -0.5 to 0.5, so the view is the same on any screen shape.
	vec2 p = (UV - 0.5) * vec2(screen.x / screen.y, 1.0);
	// One real pixel, whatever size the window is drawn at.
	float px = max(length(vec2(dFdx(p.y), dFdy(p.y))), 1e-5);
	float view = 0.455;
	float r = length(p);
	float thin = max(0.0008, px * 0.75);
	float ink = 0.0;
	vec2 a = abs(p);
	float arm = max(a.x, a.y);
	float off = min(a.x, a.y);
	float gap = style == 2 ? 0.0 : 0.006;
	// Fine cross, open at the very centre with a small dot in it.
	ink = max(ink, (1.0 - smoothstep(-0.5, 0.5, (off - thin) / px)) * smoothstep(gap - px, gap, arm));
	if (style != 2) {
		ink = max(ink, disc(p, vec2(0.0), max(0.0011, px * 0.9), px));
	}
	// Heavy posts come in from the edge. The top one is left off on the drop ladder.
	float start = style == 2 ? 0.150 : 0.300;
	float post = (1.0 - smoothstep(-0.5, 0.5, (off - 0.0036) / px)) * smoothstep(start - px, start, arm);
	if (style == 1 && p.y < 0.0 && a.y > a.x) {
		post = 0.0;
	}
	ink = max(ink, post);
	float mil = 0.050;
	if (style == 0) {
		float n = floor(arm / mil + 0.5);
		if (n >= 1.0 && n <= 5.0) {
			vec2 along = a.x > a.y ? vec2(n * mil, 0.0) : vec2(0.0, n * mil);
			ink = max(ink, disc(a, along, 0.0032, px));
		}
	} else if (style == 1) {
		float n = floor(arm / (mil * 0.5) + 0.5);
		if (n >= 1.0 && n <= 11.0) {
			float tall = mod(n, 2.0) < 0.5 ? 0.0085 : 0.0045;
			vec2 at = a.x > a.y ? vec2(n * mil * 0.5, 0.0) : vec2(0.0, n * mil * 0.5);
			vec2 half_size = a.x > a.y ? vec2(thin, tall) : vec2(tall, thin);
			ink = max(ink, bar(a, at, half_size, px));
		}
		for (int i = 2; i <= 5; i++) {
			float row = float(i) * mil;
			float reach = float(i - 1) * mil * 0.5;
			float n2 = clamp(floor(a.x / (mil * 0.5) + 0.5), 0.0, float(i - 1));
			ink = max(ink, disc(vec2(a.x, p.y), vec2(n2 * mil * 0.5, row), max(0.0013, px * 0.8), px) * step(a.x, reach + 0.01));
		}
	}
	float inside = 1.0 - smoothstep(-0.7, 0.7, (r - view) / px);
	// The shadow at the edge slides as the eye moves off centre.
	float dim = smoothstep(view * 0.80, view * 1.01, length(p - drift));
	float dark = mix(0.94 * dim * dim, 1.0, ink * 0.96);
	// The tube around the glass: black, with one faint machined ring.
	float ring = smoothstep(0.004, 0.0, abs(r - view - 0.012)) * 0.040 + smoothstep(0.020, 0.0, abs(r - view - 0.040)) * 0.012;
	vec3 tube = vec3(ring) * (0.55 - 0.45 * p.y / max(r, 0.01));
	vec3 lens = mix(vec3(0.012, 0.018, 0.020), vec3(0.004), ink);
	COLOR = vec4(mix(tube, lens, inside), mix(1.0, max(dark, 0.035), inside) * amount);
}

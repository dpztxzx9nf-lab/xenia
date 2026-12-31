shader_type spatial;
// Fish seen through the water from above: a dark shape that swims, laid just over the surface. One
// square for each, in a MultiMesh. INSTANCE_CUSTOM is how dark, how wide, how fast it beats its
// tail, and what it is: 0 is a fish, 1 a ray and 2 a bag.
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;

uniform vec4 tint : source_color = vec4(0.02, 0.06, 0.09, 1.0);

varying flat vec4 v_kind;

void vertex() {
	v_kind = INSTANCE_CUSTOM;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;  // -1 is the nose.
	float t = (p.y + 1.0) * 0.5;
	float shape = 0.0;
	if (v_kind.a > 1.5) {
		vec2 q = abs(p) - vec2(0.42, 0.30);
		shape = 1.0 - smoothstep(0.0, 0.32, length(max(q, vec2(0.0))));
	} else {
		float x = p.x - sin(p.y * 3.2 - TIME * v_kind.b) * 0.10 * (0.15 + t * t);
		float wide = v_kind.g;
		float body = wide * pow(max(sin(3.14159 * pow(clamp(t / 0.86, 0.0, 1.0), 0.62)), 0.0), 0.8);
		if (v_kind.a > 0.5) {
			body = wide * max(1.0 - abs(t - 0.32) / 0.30, 0.0);
			body = max(body, step(t, 0.98) * 0.018);
		}
		float tail = smoothstep(0.80, 0.98, t) * wide * 0.75 * step(v_kind.a, 0.5);
		float side = max(max(body, tail), 0.0);
		// The fins behind its head.
		side = max(side, step(v_kind.a, 0.5) * wide * 1.65 * smoothstep(0.045, 0.0, abs(t - 0.33 - abs(x) * 0.35)));
		shape = smoothstep(0.05, -0.05, abs(x) - side) * step(0.01, t) * step(t, 0.99);
	}
	ALBEDO = tint.rgb;
	ALPHA = shape * v_kind.r;
}

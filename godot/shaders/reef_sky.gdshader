shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled, depth_draw_never, fog_disabled;
// Open sea from below: bright rippling surface overhead, falling to deep blue at eye level.
varying vec3 way;
void vertex() { way = normalize(VERTEX); }
void fragment() {
	vec3 d = normalize(way);
	float h = d.y;
	vec3 c = mix(vec3(0.05, 0.27, 0.50), vec3(0.08, 0.46, 0.68), smoothstep(-0.05, 0.35, h));
	c = mix(c, vec3(0.30, 0.78, 0.86), smoothstep(0.30, 0.95, h));
	vec2 p = d.xz / max(h, 0.12) * 5.0;
	float web = sin(p.x + sin(p.y * 0.8 + TIME * 0.5) * 1.4) + sin(p.y * 1.1 + sin(p.x * 0.9 - TIME * 0.4) * 1.5);
	c = mix(c, vec3(0.80, 0.98, 0.96), smoothstep(0.22, 0.0, abs(web)) * smoothstep(0.35, 0.85, h) * 0.75);
	float a = atan(d.z, d.x);
	float ray = pow(max(0.0, sin(a * 9.0 + TIME * 0.07) * 0.5 + sin(a * 23.0 - TIME * 0.05) * 0.5), 2.0);
	c += vec3(0.05, 0.13, 0.14) * ray * smoothstep(0.05, 0.6, h);
	ALBEDO = pow(c, vec3(1.25));
}

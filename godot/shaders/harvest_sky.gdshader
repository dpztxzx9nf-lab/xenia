shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled, depth_draw_never, fog_disabled;
// Late harvest afternoon: honey horizon, soft blue above, long combed clouds.
uniform vec3 sun_way = vec3(-0.6, 0.35, -0.7);
varying vec3 way;
void vertex() { way = normalize(VERTEX); }
void fragment() {
	vec3 d = normalize(way);
	float h = clamp(d.y, 0.0, 1.0);
	float a = atan(d.x, -d.z);
	vec3 c = mix(vec3(0.98, 0.86, 0.60), vec3(0.78, 0.86, 0.80), smoothstep(0.02, 0.28, h));
	c = mix(c, vec3(0.36, 0.60, 0.76), smoothstep(0.2, 0.9, h));
	float comb = sin(h * 46.0 + sin(a * 3.0) * 1.8 + a * 2.0) * 0.5 + 0.5;
	float patchy = smoothstep(0.1, 0.8, sin(a * 2.3 + h * 5.0) * 0.6 + sin(a * 5.1 - h * 3.0) * 0.4);
	c = mix(c, vec3(1.0, 0.95, 0.84), smoothstep(0.62, 0.95, comb) * patchy * smoothstep(0.08, 0.2, h) * (1.0 - smoothstep(0.55, 0.85, h)) * 0.85);
	float s = dot(d, normalize(sun_way));
	c = mix(c, vec3(1.0, 0.88, 0.58), smoothstep(0.80, 1.0, s) * 0.55);
	c = mix(c, vec3(1.0, 0.97, 0.82), smoothstep(0.9965, 0.9972, s));
	ALBEDO = pow(c, vec3(1.3));
}

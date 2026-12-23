shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled, depth_draw_never, fog_disabled;
// A bright winter morning: milk-white low down, soft blue above, long thin cloud and a pale sun.
uniform vec3 sun_way = vec3(0.4, 0.4, -0.8);
varying vec3 way;

void vertex() {
	way = normalize(VERTEX);
}

void fragment() {
	vec3 d = normalize(way);
	float h = clamp(d.y, 0.0, 1.0);
	float a = atan(d.z, d.x);
	vec3 c = mix(vec3(0.95, 0.93, 0.94), vec3(0.76, 0.86, 0.95), smoothstep(0.02, 0.35, h));
	c = mix(c, vec3(0.50, 0.68, 0.88), smoothstep(0.25, 1.0, h));
	float drift = sin(h * 26.0 + sin(a * 2.0) * 1.8) * 0.5 + sin(a * 5.0 + h * 9.0) * 0.35;
	c = mix(c, vec3(0.97, 0.96, 0.97), smoothstep(0.25, 0.45, drift) * smoothstep(0.08, 0.2, h) * (1.0 - smoothstep(0.5, 0.8, h)) * 0.7);
	float s = dot(d, normalize(sun_way));
	c = mix(c, vec3(1.0, 0.97, 0.90), smoothstep(0.90, 0.995, s) * 0.6);
	c = mix(c, vec3(1.0), smoothstep(0.9975, 0.9982, s));
	ALBEDO = pow(c, vec3(1.25));
}

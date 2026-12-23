shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled, depth_draw_never, fog_disabled;
// Bright haze over a rainforest: pale jade low down, soft white cloud, deep teal straight up.
uniform vec3 sun_way = vec3(0.3, 0.8, -0.4);
varying vec3 way;

void vertex() {
	way = normalize(VERTEX);
}

void fragment() {
	vec3 d = normalize(way);
	float h = clamp(d.y, 0.0, 1.0);
	float a = atan(d.z, d.x);
	vec3 c = mix(vec3(0.88, 0.95, 0.80), vec3(0.58, 0.84, 0.76), smoothstep(0.05, 0.45, h));
	c = mix(c, vec3(0.20, 0.58, 0.64), smoothstep(0.35, 1.0, h));
	float lump = sin(a * 3.0 + sin(h * 9.0)) * 0.4 + sin(a * 8.0 - h * 14.0) * 0.3 + sin(h * 22.0 + a * 2.0) * 0.4;
	c = mix(c, vec3(0.97, 0.98, 0.90), smoothstep(0.30, 0.42, lump) * smoothstep(0.12, 0.3, h) * (1.0 - smoothstep(0.7, 0.95, h)) * 0.75);
	float s = dot(d, normalize(sun_way));
	c = mix(c, vec3(1.0, 0.99, 0.84), smoothstep(0.75, 1.0, s) * 0.6);
	ALBEDO = pow(c, vec3(1.3));
}

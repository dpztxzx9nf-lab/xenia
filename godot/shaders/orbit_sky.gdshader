shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled, depth_draw_never, fog_disabled;
// Space above a sunlit deck: ink blue, crisp stars, and one enormous ringed coral world.
uniform vec3 world_way = vec3(-0.25, 0.42, -1.0);
varying vec3 way;
float hash(vec3 p) { return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5); }
void vertex() { way = normalize(VERTEX); }
void fragment() {
	vec3 d = normalize(way);
	vec3 c = mix(vec3(0.05, 0.05, 0.16), vec3(0.10, 0.07, 0.24), sin(d.x * 3.0 + d.y * 4.0) * 0.5 + 0.5);
	c += vec3(0.16, 0.06, 0.20) * pow(max(0.0, sin(d.x * 2.2 - d.y * 5.0 + sin(d.z * 4.0))), 3.0) * 0.7;
	vec3 g = d * 70.0;
	vec3 cell = floor(g);
	float h = hash(cell);
	float dotted = length(fract(g) - 0.5);
	c += vec3(1.0, 0.96, 0.88) * step(0.968, h) * smoothstep(0.26 * fract(h * 91.0) + 0.10, 0.05, dotted);
	vec3 w = normalize(world_way);
	vec3 side = normalize(cross(w, vec3(0.0, 1.0, 0.0)));
	vec3 up = cross(side, w);
	vec2 p = vec2(dot(d, side), dot(d, up)) / max(dot(d, w), 0.001);
	float ahead = step(0.0, dot(d, w));
	float tilt = 0.32;
	vec2 q = vec2(p.x * cos(tilt) + p.y * sin(tilt), -p.x * sin(tilt) + p.y * cos(tilt));
	float R = 0.40;
	float r = length(p);
	float ring = length(vec2(q.x, q.y * 4.6));
	float band = smoothstep(0.52, 0.525, ring) * smoothstep(0.80, 0.795, ring) * (1.0 - smoothstep(0.62, 0.625, ring) * smoothstep(0.65, 0.645, ring));
	vec3 rc = mix(vec3(0.96, 0.80, 0.62), vec3(0.80, 0.52, 0.52), sin(ring * 60.0) * 0.5 + 0.5);
	if (ahead > 0.5) {
		if (q.y > 0.0) { c = mix(c, rc, band); }
		if (r < R) {
			vec3 n = vec3(p / R, sqrt(max(0.0, 1.0 - r * r / (R * R))));
			float l = q.y / R;
			vec3 body = mix(vec3(0.95, 0.42, 0.30), vec3(0.98, 0.66, 0.40), smoothstep(-0.2, 0.2, sin(l * 11.0 + sin(q.x * 9.0) * 0.5)));
			body = mix(body, vec3(0.86, 0.26, 0.32), smoothstep(0.55, 0.75, sin(l * 5.0 + 1.2)));
			body *= mix(0.30, 1.0, smoothstep(-0.15, 0.25, dot(n, normalize(vec3(0.6, 0.5, 0.45)))));
			c = body;
		}
		if (q.y <= 0.0) { c = mix(c, rc, band); }
	}
	ALBEDO = pow(c, vec3(1.3));
}

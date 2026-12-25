shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled, fog_disabled;

// Deep space behind Planet Xenia: faint nebula, the sun and the moon. The stars are a mesh.

uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
uniform vec3 sun = vec3(0.0, 1.0, 0.0);
uniform vec3 moon = vec3(0.0, -1.0, 0.0);

varying vec3 way_out;

void vertex() {
	way_out = normalize(VERTEX);
}

float around(vec3 at, vec3 way) {
	vec3 part = way * way;
	return texture(grain, at.yz).r * part.x + texture(grain, at.zx).r * part.y + texture(grain, at.xy).r * part.z;
}

void fragment() {
	vec3 way = normalize(way_out);
	float gas = around(way * 0.5 + 0.3, way) * 0.7 + around(way * 1.7, way) * 0.3;
	float lane = 1.0 - abs(dot(way, normalize(vec3(0.5, 0.35, 0.8))));
	vec3 tint = vec3(0.004, 0.009, 0.028);
	tint += mix(vec3(0.02, 0.05, 0.14), vec3(0.075, 0.03, 0.13), smoothstep(0.4, 0.65, gas)) * smoothstep(0.42, 0.78, gas) * (0.4 + pow(lane, 3.0)) * 1.3;
	float to_sun = max(dot(way, sun), 0.0);
	tint += vec3(1.0, 0.85, 0.6) * (smoothstep(0.9988, 0.9992, to_sun) * 2.0 + pow(to_sun, 700.0) * 0.7 + pow(to_sun, 40.0) * 0.12);
	float to_moon = max(dot(way, moon), 0.0);
	tint += vec3(0.62, 0.7, 0.86) * (smoothstep(0.99984, 0.99988, to_moon) + pow(to_moon, 2500.0) * 0.16);
	ALBEDO = tint;
}

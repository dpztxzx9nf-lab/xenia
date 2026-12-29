shader_type spatial;
// Shallow water running along a storm drain: a flat, clear colour with a few pale streaks
// that drift the way it flows. u is metres along the trough, v metres across it.
render_mode cull_disabled, depth_draw_opaque;

uniform vec3 deep : source_color = vec3(0.12, 0.33, 0.36);
uniform vec3 pale : source_color = vec3(0.42, 0.66, 0.66);
uniform float speed = 0.9;

varying vec2 spot;

void vertex() {
	spot = UV;
}

void fragment() {
	float along = spot.x - TIME * speed;
	float wobble = sin(spot.x * 1.7 + TIME * 0.8) * 0.07;
	float lane = sin((spot.y + wobble) * 13.0);
	float gaps = sin(along * 0.9 + spot.y * 6.0) * sin(along * 0.37 + spot.y * 3.0);
	float streak = smoothstep(0.86, 0.97, lane) * smoothstep(0.1, 0.5, gaps);
	ALBEDO = mix(deep, pale, streak * 0.8);
	ALPHA = mix(0.72, 0.9, streak);
	ROUGHNESS = 0.12;
	SPECULAR = 0.6;
}

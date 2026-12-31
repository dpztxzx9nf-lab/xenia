shader_type spatial;
// Shallow water running along a storm drain: a flat, clear colour with a few pale streaks
// that drift the way it flows. u is metres along the trough, v metres across it.
render_mode cull_disabled, depth_draw_opaque;

uniform vec3 deep : source_color = vec3(0.12, 0.33, 0.36);
uniform vec3 pale : source_color = vec3(0.42, 0.66, 0.66);
uniform float speed = 0.9;
uniform float rough = 0.0; // A flood, 0 to 1: faster, thicker and full of foam.

varying vec2 spot;

void vertex() {
	spot = UV;
}

void fragment() {
	float along = spot.x - TIME * (speed + rough);
	float wobble = sin(spot.x * 1.7 + TIME * 0.8) * 0.07;
	float lane = sin((spot.y + wobble) * 13.0);
	float gaps = sin(along * 0.9 + spot.y * 6.0) * sin(along * 0.37 + spot.y * 3.0);
	float streak = smoothstep(0.86, 0.97, lane) * smoothstep(0.1, 0.5, gaps);
	// Rags of foam that ride on it, all at the one speed.
	vec2 rag = vec2(along * 0.55, spot.y * 1.5);
	float torn = sin(rag.x * 2.1 + sin(rag.y * 1.7) * 1.3) * sin(rag.y * 2.3 + sin(rag.x * 1.1) * 1.6) + 0.3 * sin(rag.x * 7.0 + rag.y * 5.0) + 0.3 * sin(rag.x * 13.0 - rag.y * 11.0);
	streak = max(streak, rough * smoothstep(0.62, 0.8, torn));
	ALBEDO = mix(deep, pale, streak * 0.8);
	ALPHA = mix(mix(0.72, 0.9, streak), mix(0.97, 0.99, streak), rough);
	EMISSION = ALBEDO * 0.07 * rough; // Or it would be a black hole between two lamps.
	ROUGHNESS = 0.12;
	SPECULAR = 0.6;
}

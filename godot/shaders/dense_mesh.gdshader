shader_type spatial;
render_mode cull_disabled, shadows_disabled;
// Tight anti-climb mesh. Far away the wires blend into one even screen.
uniform vec3 wire : source_color = vec3(0.45, 0.57, 0.60);
uniform vec3 gap : source_color = vec3(0.10, 0.16, 0.18);
uniform float gap_alpha = 0.50;
uniform vec2 pitch = vec2(9.0, 16.0);
varying vec2 local;

void vertex() {
	local = VERTEX.xy;
}

void fragment() {
	vec2 at = local * pitch;
	vec2 blur = fwidth(at);
	vec2 line = smoothstep(vec2(0.17) + blur, vec2(0.17) - blur * 0.2, abs(fract(at) - 0.5));
	line = mix(line, vec2(0.34), clamp(blur * 1.6 - 0.4, 0.0, 1.0));
	float solid = max(line.x, line.y);
	ALBEDO = mix(gap, wire, solid);
	ALPHA = mix(gap_alpha, 0.96, solid);
	ROUGHNESS = 1.0;
	SPECULAR = 0.1;
}

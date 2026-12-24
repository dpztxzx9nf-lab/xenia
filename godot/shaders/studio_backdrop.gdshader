shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled, fog_disabled;

// The studio wall: the floor's horizon colour, a soft pool of light above it, then near black.
uniform vec3 horizon : source_color = vec3(0.070, 0.082, 0.100);
uniform vec3 glow : source_color = vec3(0.150, 0.180, 0.215);
uniform vec3 top : source_color = vec3(0.022, 0.026, 0.034);

varying vec3 way;

void vertex() {
	way = VERTEX;
}

void fragment() {
	float up = normalize(way).y;
	vec3 wall = mix(horizon, glow, smoothstep(0.0, 0.16, up));
	wall = mix(wall, top, smoothstep(0.14, 0.75, up));
	// A little noise, so the dark gradient does not band.
	float grit = fract(sin(dot(FRAGCOORD.xy, vec2(12.9898, 78.233))) * 43758.5453) - 0.5;
	ALBEDO = wall + grit / 255.0;
}

shader_type canvas_item;
// Snow and slipping lines over the drone's picture as the radio link thins out.

uniform float strength : hint_range(0.0, 1.0) = 0.0;
uniform float still = 0.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	float beat = floor(TIME * 18.0) * (1.0 - still);
	vec2 cell = floor(UV * vec2(320.0, 180.0));
	float snow = hash(cell + beat * 1.7);
	float band = step(0.86, hash(vec2(floor(UV.y * 26.0), beat)));
	float edge = smoothstep(0.25, 0.75, distance(UV, vec2(0.5)));
	float cover = strength * (0.16 + 0.30 * edge + 0.26 * band);
	COLOR = vec4(vec3(mix(0.35, 0.92, snow)), cover * step(0.35, snow));
}

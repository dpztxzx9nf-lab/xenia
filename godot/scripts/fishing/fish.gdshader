shader_type spatial;
// A fish, from fish_mesh.gd. UV runs from its nose to its tail and from its back down to its belly.
// COLOR.r is 1 on fins, .g is 1 on the eye and .b on the pupil.
render_mode cull_disabled;

#include "res://scripts/world_gen/surfaces/style_paint.gdshaderinc"

uniform vec4 back : source_color = vec4(0.3, 0.4, 0.3, 1.0);
uniform vec4 flank : source_color = vec4(0.7, 0.7, 0.6, 1.0);
uniform vec4 belly : source_color = vec4(0.9, 0.9, 0.85, 1.0);
uniform vec4 marks : source_color = vec4(0.2, 0.2, 0.2, 1.0);
uniform vec4 fins : source_color = vec4(0.5, 0.5, 0.4, 1.0);
uniform int pattern = 0;  // As in fish_mesh.gd.
uniform float sick = 0.0;
uniform float ratio = 4.0;  // How much longer than high it is.
instance uniform float swim = 1.0;  // How hard it beats its tail.
instance uniform float curl = 0.0;  // How it hangs or bends.
instance uniform float beat = 9.0;

varying flat vec3 v_back;
varying flat vec3 v_side;
varying flat vec3 v_belly;
varying flat vec3 v_marks;
varying flat vec3 v_fins;

vec3 own(vec4 c) {
	return style_to_linear(style_paint(style_to_srgb(c.rgb), 0.34, 45.0, 0.9));
}

void vertex() {
	v_back = own(back);
	v_side = own(flank);
	v_belly = own(belly);
	v_marks = own(marks);
	v_fins = own(fins);
	float along = clamp(VERTEX.z + 0.5, 0.0, 1.1);
	float whip = 0.12 + along * along;
	float wave = sin(VERTEX.z * 5.0 - TIME * beat) * 0.075 * swim * whip + curl * along * along * 0.45;
	VERTEX.x += wave;
	NORMAL = normalize(NORMAL - vec3(0.0, 0.0, NORMAL.x * (cos(VERTEX.z * 5.0 - TIME * beat) * 0.375 * swim * whip + curl * along * 0.9)));
}

float grain(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float cloud(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(grain(cell), grain(cell + vec2(1, 0)), f.x), mix(grain(cell + vec2(0, 1)), grain(cell + vec2(1, 1)), f.x), f.y);
}

// How much of the marks' colour lies here.
float marked(vec2 uv) {
	vec2 even = vec2(uv.x * ratio, uv.y * 1.4);
	float body = smoothstep(0.16, 0.24, uv.x);
	if (pattern == 1 || pattern == 8) {  // Spots, thicker along the back.
		vec2 cell = floor(even * 9.0);
		vec2 off = vec2(grain(cell), grain(cell + 7.0)) * 0.5 + 0.25;
		float here = step(uv.y * 0.95, grain(cell + 3.0));
		return (1.0 - smoothstep(0.14, 0.22, distance(fract(even * 9.0), off))) * here * smoothstep(0.62, 0.5, uv.y) * mix(body, 1.0, 0.4);
	}
	if (pattern == 2) {  // Bars.
		float bar = sin(uv.x * 52.0 + cloud(even * 5.0) * 1.6);
		return smoothstep(0.35, 0.6, bar) * smoothstep(0.72, 0.42, uv.y) * body * 0.85;
	}
	if (pattern == 3) {  // One stripe along the side.
		return smoothstep(0.075, 0.045, abs(uv.y - 0.42 + (cloud(even * 9.0) - 0.5) * 0.10)) * 0.9;
	}
	if (pattern == 4) {  // Thin lines from the gills to the tail.
		return smoothstep(0.25, 0.55, sin(uv.y * 78.0)) * step(uv.y, 0.60) * step(0.12, uv.y) * body * step(0.12, cloud(vec2(uv.x * 26.0, floor(uv.y * 12.4))));
	}
	if (pattern == 5) {  // Clouds.
		return smoothstep(0.52, 0.60, cloud(even * 6.0) * 0.65 + cloud(even * 13.0) * 0.35) * smoothstep(0.78, 0.55, uv.y) * 0.8;
	}
	if (pattern == 6) {  // Pale beans in rows.
		vec2 grid = vec2(uv.x * 24.0 + floor(uv.y * 11.0) * 0.5, uv.y * 11.0);
		vec2 f = fract(grid) - 0.5;
		return (1.0 - smoothstep(0.26, 0.36, length(f * vec2(0.9, 1.5)))) * smoothstep(0.75, 0.6, uv.y) * body;
	}
	if (pattern == 7) {  // Tiger lines over the back.
		return smoothstep(0.1, 0.35, sin(uv.x * 95.0 + sin(uv.y * 24.0) * 1.8)) * smoothstep(0.36, 0.30, uv.y) * body;
	}
	if (pattern == 9) {  // Scales with a dark edge.
		vec2 grid = vec2(uv.x * 26.0, uv.y * 13.0);
		grid.x += mod(floor(grid.y), 2.0) * 0.5;
		vec2 f = fract(grid) - vec2(0.35, 0.5);
		return smoothstep(0.40, 0.52, length(f)) * body * 0.45 * smoothstep(0.85, 0.7, uv.y);
	}
	if (pattern == 10) {  // An eye on the tail.
		return 1.0 - smoothstep(0.75, 1.0, length((uv - vec2(0.80, 0.30)) * vec2(ratio, 1.2) / 0.10));
	}
	if (pattern == 11) {  // Rows of plates.
		float row = min(abs(uv.y - 0.03), min(abs(uv.y - 0.44), abs(uv.y - 0.74)));
		return smoothstep(0.045, 0.02, row) * step(0.25, fract(uv.x * 22.0)) * body;
	}
	return 0.0;
}

void fragment() {
	vec3 c = mix(v_back, v_side, smoothstep(0.16, 0.34, UV.y));
	c = mix(c, v_belly, smoothstep(0.56, 0.72, UV.y));
	if (pattern == 8) {  // The rose band of a rainbow trout, under its spots.
		c = mix(c, style_to_linear(vec3(0.85, 0.44, 0.46)), smoothstep(0.13, 0.05, abs(UV.y - 0.42)) * 0.75);
		c = mix(c, v_back * 0.35, marked(UV));
	} else {
		c = mix(c, v_marks, marked(UV));
	}
	// The gill cover and the line of the mouth.
	float gill = abs(UV.x - 0.205 + (UV.y - 0.45) * (UV.y - 0.45) * 0.22);
	c *= 1.0 - 0.45 * smoothstep(0.008, 0.003, gill) * step(0.2, UV.y) * step(UV.y, 0.8);
	c *= 1.0 - 0.6 * smoothstep(0.022, 0.008, abs(UV.y - 0.56 - UV.x * 0.5)) * step(UV.x, 0.075);
	if (COLOR.r > 0.5) {
		c = mix(v_fins, v_fins * 0.72, step(0.55, fract(UV.y * 11.0)));
		c = mix(c, v_marks, marked(vec2(UV.x, 0.1)) * 0.35);
	}
	float wet = 0.38;
	if (sick > 0.0) {
		float rot = cloud(vec2(UV.x * ratio, UV.y) * 5.0 + 11.0);
		float grey = dot(c, vec3(0.3, 0.55, 0.15));
		c = mix(c, vec3(grey) * vec3(0.86, 1.0, 0.72), 0.72 * sick);
		c = mix(c, vec3(0.16, 0.025, 0.02), smoothstep(0.60, 0.68, rot) * sick);
		c = mix(c, vec3(0.55, 0.47, 0.33), smoothstep(0.76, 0.80, rot) * sick);
		if (COLOR.r > 0.5 && cloud(UV * vec2(38.0, 9.0)) > 0.86 - UV.y * 0.34) {
			discard;
		}
	}
	vec3 iris = mix(style_to_linear(vec3(0.86, 0.72, 0.36)), vec3(0.72, 0.74, 0.66), sick);
	c = mix(c, iris, step(0.5, COLOR.g));
	c = mix(c, mix(vec3(0.008), vec3(0.52, 0.55, 0.50), sick), step(0.5, COLOR.b));
	ALBEDO = c;
	ROUGHNESS = wet;
}

#define STYLE_SHINE 1.3
#include "res://scripts/world_gen/surfaces/style_light.gdshaderinc"

shader_type spatial;
render_mode specular_disabled;
// The Measure Court floor: 1 m and 0.25 m lines in world space, with the two axes in color.

uniform vec3 slate : source_color = vec3(0.082, 0.090, 0.102);
uniform vec3 minor_line : source_color = vec3(0.145, 0.157, 0.176);
uniform vec3 major_line : source_color = vec3(0.330, 0.352, 0.385);
uniform vec3 axis_x : source_color = vec3(0.900, 0.220, 0.200);
uniform vec3 axis_z : source_color = vec3(0.200, 0.450, 0.980);

varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// How much of this pixel a line covers. It thins into nothing instead of shimmering far away.
float line(float at, float every, float half_width, float pixel) {
	float away = abs(fract(at / every - 0.5) - 0.5) * every;
	float soft = max(pixel, 0.0005);
	float cover = 1.0 - smoothstep(half_width, half_width + soft, away);
	return cover * clamp(1.0 - pixel * 3.0 / every, 0.0, 1.0);
}

float axis(float at, float half_width, float pixel) {
	return 1.0 - smoothstep(half_width, half_width + max(pixel, 0.0005), abs(at));
}

void fragment() {
	vec2 pixel = fwidth(world.xz);
	float minor = max(line(world.x, 0.25, 0.0022, pixel.x), line(world.z, 0.25, 0.0022, pixel.y));
	float major = max(line(world.x, 1.0, 0.0065, pixel.x), line(world.z, 1.0, 0.0065, pixel.y));
	vec3 color = mix(slate, minor_line, minor);
	color = mix(color, major_line, major);
	color = mix(color, axis_x, axis(world.z, 0.014, pixel.y));
	color = mix(color, axis_z, axis(world.x, 0.014, pixel.x));
	ALBEDO = color;
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
}

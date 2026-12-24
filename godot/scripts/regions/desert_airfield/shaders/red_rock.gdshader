shader_type spatial;
render_mode specular_disabled;
// Layered sandstone. The beds are level across the whole region, because they follow the
// height in the region rather than each rock. UV is metres around the rock and up it. The red
// vertex channel is loose rubble at the foot, green is a sandy top, blue shades the hollows.
uniform sampler2D grain : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cracks : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 rubble : source_color = vec3(0.485, 0.265, 0.17);
uniform vec3 top_sand : source_color = vec3(0.45, 0.28, 0.19);
varying vec3 spot;
varying vec3 facing;

// Thickness and colour of the beds, from the bottom up. They repeat every 46 m.
const float BED_TOP[9] = float[](5.0, 9.0, 16.0, 18.5, 26.0, 29.5, 37.0, 39.0, 46.0);
const vec3 BED[9] = vec3[](
	vec3(0.47, 0.22, 0.14), vec3(0.60, 0.33, 0.20), vec3(0.63, 0.32, 0.19), vec3(0.73, 0.53, 0.38),
	vec3(0.61, 0.29, 0.17), vec3(0.50, 0.23, 0.15), vec3(0.68, 0.38, 0.23), vec3(0.75, 0.57, 0.41),
	vec3(0.58, 0.27, 0.17));

void vertex() {
	spot = VERTEX;
	facing = NORMAL;
}

vec3 bed_color(float y) {
	y = mod(y, 46.0);
	vec3 c = BED[8];
	float low = 0.0;
	for (int i = 0; i < 9; i++) {
		if (y >= low && y < BED_TOP[i]) {
			vec3 next = BED[(i + 1) % 9];
			c = mix(BED[i], next, smoothstep(BED_TOP[i] - 0.35, BED_TOP[i], y));
		}
		low = BED_TOP[i];
	}
	return c;
}

void fragment() {
	float far = -VERTEX.z;
	float near = 1.0 - smoothstep(15.0, 90.0, far);
	float broad = texture(grain, UV * vec2(0.021, 0.034)).g;
	float fine = texture(grain, UV * 0.22).g;
	float y = spot.y + (broad - 0.45) * 5.0 + sin(UV.x * 0.05) * 0.7;
	vec3 c = bed_color(y);
	// Thin lines inside every bed.
	float line = texture(grain, vec2(UV.x * 0.004, y * 0.115)).g;
	c *= 0.80 + line * 0.46;
	// Dark desert varnish runs down the faces in streaks.
	float streak = texture(grain, vec2(UV.x * 0.047, UV.y * 0.0035 + 0.2)).g;
	float cliff = 1.0 - smoothstep(0.35, 0.65, facing.y);
	c = mix(c, vec3(0.34, 0.15, 0.10), smoothstep(0.50, 0.72, streak) * 0.50 * cliff);
	c = mix(c, vec3(0.93, 0.68, 0.48), smoothstep(0.40, 0.24, streak) * 0.22 * cliff);
	// Upright joints, where whole columns will fall next.
	float joint = texture(cracks, UV * vec2(0.055, 0.013)).r;
	c *= 1.0 - 0.22 * (1.0 - smoothstep(0.012, 0.045, joint)) * cliff * (1.0 - smoothstep(120.0, 320.0, far));
	c = mix(c, rubble * (0.82 + broad * 0.4), smoothstep(0.35, 0.75, COLOR.r + (fine - 0.4) * 0.5));
	c = mix(c, top_sand, smoothstep(0.35, 0.75, COLOR.g * smoothstep(0.5, 0.8, facing.y) + (broad - 0.45) * 0.4));
	c *= mix(1.0, 0.74 + fine * 0.6, 0.25 + near * 0.55);
	c *= 1.0 - COLOR.b * 0.55;
	ALBEDO = c;
	ROUGHNESS = 1.0;
}

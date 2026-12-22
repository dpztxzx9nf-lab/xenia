shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

// Burning gas at the muzzle. facing: a ragged burst turned to the camera. Otherwise a
// tongue of flame lying along the barrel, with UV.x running away from the muzzle.
uniform bool facing = true;
uniform float seed = 0.0;
uniform float heat = 1.0;

float hash(float n) {
	return fract(sin(n * 12.9898 + seed * 78.233) * 43758.5453);
}

float ragged(float at) {
	float cell = floor(at);
	return mix(hash(cell), hash(cell + 1.0), smoothstep(0.0, 1.0, fract(at)));
}

void vertex() {
	if (facing) {
		float size = length(MODEL_MATRIX[0].xyz);
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * size, INV_VIEW_MATRIX[1] * size, INV_VIEW_MATRIX[2] * size, MODEL_MATRIX[3]);
	}
}

void fragment() {
	float glow;
	if (facing) {
		vec2 p = UV * 2.0 - 1.0;
		float turn = atan(p.y, p.x) / TAU + 0.5;
		// Whole numbers of steps around the circle, so the two ends meet.
		float spikes = mix(hash(floor(turn * 9.0)), hash(mod(floor(turn * 9.0) + 1.0, 9.0)), smoothstep(0.0, 1.0, fract(turn * 9.0)));
		float edge = 0.30 + 0.62 * spikes * spikes;
		glow = pow(clamp(1.0 - length(p) / edge, 0.0, 1.0), 1.5);
	} else {
		float across = abs(UV.y * 2.0 - 1.0);
		float width = (0.30 + 0.55 * ragged(UV.x * 5.0)) * sin(PI * clamp(UV.x * 0.9 + 0.1, 0.0, 1.0));
		glow = pow(clamp(1.0 - across / max(width, 0.01), 0.0, 1.0), 1.3) * (1.0 - UV.x);
	}
	vec3 cool = vec3(0.95, 0.26, 0.05);
	vec3 warm = vec3(1.0, 0.62, 0.24);
	vec3 white = vec3(1.0, 0.95, 0.82);
	vec3 colour = mix(mix(cool, warm, smoothstep(0.0, 0.35, glow)), white, smoothstep(0.35, 0.8, glow));
	ALBEDO = colour * glow * heat * 1.7;
}

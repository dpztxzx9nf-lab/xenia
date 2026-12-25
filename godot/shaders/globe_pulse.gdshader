shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, depth_test_disabled, shadows_disabled, fog_disabled;

// A soft pool of light lying on the globe, with rings that run out of it. globe_map_3d.gd
// hides the ones on the far side, so the land's own bumps never cut a ring.

uniform vec3 tint : source_color = vec3(1.0);
uniform float pool = 0.5;
uniform float rings = 1.0;
uniform float beat = 0.0;  // Turns of the pulse. Set by the script, so it rests with the map.

void fragment() {
	float out_there = length(UV - 0.5) * 2.0;
	float soft = max(1.0 - out_there, 0.0);
	float thin = max(fwidth(out_there), 0.001);
	float glow = soft * soft * pool;
	for (int i = 0; i < 2; i++) {
		float turn = fract(beat + float(i) * 0.5);
		float gap = abs(out_there - 0.18 - turn * 0.76);
		glow += (1.0 - smoothstep(0.022, 0.022 + thin * 1.5, gap)) * (1.0 - turn) * rings;
	}
	ALBEDO = tint;
	ALPHA = clamp(glow, 0.0, 1.0) * smoothstep(0.0, 0.08, 1.0 - out_there);
}

shader_type spatial;
render_mode cull_disabled, specular_disabled;
// Someone of a horde, far off: legs and arms swing about their joints, the body rocks and leans.
// UV is how far a part swings and the height of its joint. INSTANCE_CUSTOM is where in the step
// they are, whether they walk, and how fast.

varying vec3 cloth;

void vertex() {
	float beat = (TIME * 1.15 * INSTANCE_CUSTOM.z + INSTANCE_CUSTOM.x) * TAU;
	float walks = mix(0.12, 1.0, INSTANCE_CUSTOM.y);
	float below = max(UV.y - VERTEX.y, 0.0);
	float turn = UV.x * sin(beat) * 0.42 * walks;
	float knee = max(0.0, -UV.x * cos(beat)) * step(VERTEX.y, 0.5) * 0.10 * walks;
	VERTEX.z += sin(turn) * below * step(0.01, abs(UV.x));
	VERTEX.y += (1.0 - cos(turn)) * below + knee;
	VERTEX.x += sin(beat) * 0.035 * VERTEX.y * walks;
	VERTEX.y += abs(cos(beat)) * 0.025 * walks * step(0.6, VERTEX.y);
	cloth = COLOR.rgb * 0.6;  // The real ones look this dark from as far.
}

void fragment() {
	ALBEDO = cloth;
	ROUGHNESS = 0.95;
}

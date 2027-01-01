shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, skip_vertex_transform;

// Seeds on the wind, in a box round the player. INSTANCE_CUSTOM says where in it each of them is.
uniform float box = 9.0;
uniform float shown = 0.0;
uniform vec3 drift = vec3(0.0);

varying flat float pale;

void vertex() {
	vec4 dice = INSTANCE_CUSTOM;
	vec3 at = mod(dice.xyz * box + drift, box) - 0.5 * box;
	at.y = at.y * 0.28 + 1.0 + 0.16 * sin(TIME * (0.7 + dice.w) + dice.x * 40.0);
	// None pops in at the edge.
	float edge = 1.0 - smoothstep(0.36, 0.5, max(abs(at.x), abs(at.z)) / box);
	float size = mix(0.010, 0.026, dice.w) * edge * shown;
	float turn = TIME * (0.6 + dice.y) + dice.z * 6.3;
	vec2 corner = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * VERTEX.xy;
	VERTEX = (MODELVIEW_MATRIX * vec4(at, 1.0)).xyz + vec3(corner * size, 0.0);
	pale = 0.7 + 0.3 * dice.x;
}

void fragment() {
	if (length(UV * 2.0 - 1.0) > 0.9) {
		discard;
	}
	ALBEDO = vec3(0.62, 0.60, 0.50) * pale;
}

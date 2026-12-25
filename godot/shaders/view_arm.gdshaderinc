// The first-person hands and arms are cut from one body, so both bend across the wrist the
// same way here. That keeps the hand, the skin and the cuff joined however the wrist turns.
// Every piece is placed by its forearm: the wrist is the origin and +Y runs to the fingers.

// How the hand is turned from the forearm, as a quaternion.
uniform vec4 hand_turn = vec4(0.0, 0.0, 0.0, 1.0);
// The exact place in front of the camera. The world is so large that going through world
// positions shifts each piece by a millimetre or two, which shows this close to the eye.
uniform mat4 held_place = mat4(1.0);
// The view is close and brightly lit, so the colors are held back a little.
const float SHADE = 0.88;

vec3 bend(vec3 along, float height) {
	// Part of the turn at each place, rather than part of the way there, so the wrist stays thick.
	vec4 turn = normalize(mix(vec4(0.0, 0.0, 0.0, 1.0), hand_turn, smoothstep(-0.085, 0.0, height)));
	return along + 2.0 * cross(turn.xyz, cross(turn.xyz, along) + turn.w * along);
}

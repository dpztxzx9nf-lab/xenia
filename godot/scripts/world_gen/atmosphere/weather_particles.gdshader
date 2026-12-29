shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// Snow, rain and dust with nothing to simulate. Every piece has a fixed seed in a box that
// repeats through the world, and the box around the camera is the one that is drawn. The
// box divides WorldOrigin.SNAP, so a recentring does not move a single flake.
// VERTEX = seed in the box, UV = corner, UV2 = (rank, variety).

uniform float box = 32.0;
uniform vec3 drift;
uniform vec3 velocity = vec3(0.0, -1.0, 0.0);
uniform float amount = 0.0;
uniform vec4 tint : source_color = vec4(1.0);
uniform vec2 size = vec2(0.04, 0.04);
uniform float streak = 0.0;
uniform float sway = 0.0;
uniform float sway_phase = 0.0;
// WeatherCover's map: the highest thing over each square metre, repeating every 32 m.
uniform bool covered = false;
uniform highp sampler2D cover : filter_nearest, repeat_disable, hint_default_black;

varying float fade;

// The highest cover around this spot. It takes the four nearest metres, so a drop never
// shows on the inner face of a wall.
float cover_over(vec2 at) {
	ivec2 low = ivec2(floor(at - 0.5));
	float high = -100000.0;
	for (int k = 0; k < 4; k++) {
		ivec2 cell = low + ivec2(k & 1, k >> 1);
		high = max(high, texelFetch(cover, ivec2(mod(vec2(cell), 32.0)), 0).r);
	}
	return high;
}

void vertex() {
	float rank = UV2.x;
	// Three speeds; WeatherParticles wraps the drift where all three meet again.
	float pace = 0.75 + 0.25 * floor(UV2.y * 2.999);
	vec3 eye = CAMERA_POSITION_WORLD;
	vec3 spot = VERTEX * box + drift * pace;
	float turn = sway_phase + rank * 200.0;
	spot += sway * vec3(sin(turn), 0.0, cos(turn));
	spot = mod(spot - eye, vec3(box)) - box * 0.5;
	float away = length(spot);
	vec3 right = INV_VIEW_MATRIX[0].xyz;
	vec3 along = INV_VIEW_MATRIX[1].xyz;
	if (streak > 0.5) {
		along = normalize(velocity);
		right = normalize(cross(along, spot));
	}
	// Never thinner than a pixel or so, or it would shimmer.
	float wide = max(size.x * mix(0.65, 1.35, UV2.y), away * 0.0011);
	float here = step(rank, amount) * step(2.0, away);
	spot += (right * UV.x * wide + along * UV.y * max(size.y, wide)) * here;
	fade = (1.0 - smoothstep(box * 0.36, box * 0.5, away)) * smoothstep(2.0, 4.5, away);
	if (covered && eye.y + spot.y < cover_over(eye.xz + spot.xz)) {
		fade = 0.0;
	}
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(eye + spot, 1.0);
}

void fragment() {
	float shape = streak > 0.5 ? 1.0 - abs(UV.y) : 1.0 - smoothstep(0.72, 1.0, length(UV));
	ALBEDO = tint.rgb;
	ALPHA = tint.a * shape * fade;
}

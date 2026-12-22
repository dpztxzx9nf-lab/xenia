shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
// The window of a red dot sight. The dot is drawn by direction, not by place: it stays on
// the line of the barrel however the eye moves, as it does in a real sight.

uniform vec2 size = vec2(0.03, 0.02);
uniform float corner = 0.004;
uniform int mark = 0; // 0 dot, 1 ring with a dot, 2 triangle, aimed with its tip
uniform float mark_size = 0.0038; // radius or height, in radians
uniform vec3 tint : source_color = vec3(1.0, 0.06, 0.03);

// Held in first person: the exact place in front of the camera. The world is so large
// that going through world positions rounds each point to about half a millimetre.
uniform bool held = false;
uniform mat4 held_place = mat4(1.0);

varying vec3 ahead;
varying vec3 upward;
varying vec2 place;

void vertex() {
	if (held) {
		MODELVIEW_MATRIX = held_place;
	}
	// The quad lies across the barrel, so its own Z runs along it.
	ahead = (MODELVIEW_MATRIX * vec4(0.0, 0.0, -1.0, 0.0)).xyz;
	upward = (MODELVIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
	place = VERTEX.xy;
}

void fragment() {
	vec2 inside = abs(place) - size * 0.5 + corner;
	float rim = length(max(inside, 0.0)) + min(max(inside.x, inside.y), 0.0) - corner;
	if (rim > 0.0) {
		discard;
	}
	vec3 forward = normalize(ahead);
	vec3 up = normalize(upward);
	vec3 side = cross(forward, up);
	vec3 look = normalize(VERTEX);
	float facing = dot(look, forward);
	vec2 off = vec2(dot(look, side), dot(look, up));
	float px = max(length(fwidth(off)) * 0.7071, 1e-6);
	float r = length(off);
	float glow;
	if (mark == 2) {
		// The tip is the aim point. A thin outline with a clear middle, so the target shows.
		float tall = mark_size;
		float down = -off.y;
		float edge_out = max((abs(off.x) - down * 0.50) * 0.894, down - tall);
		float wide = max(0.0011, px * 0.9);
		glow = 1.0 - smoothstep(-0.5, 0.5, (abs(edge_out + wide) - wide) / px);
	} else {
		float dot_size = mark == 1 ? 0.0014 : mark_size;
		glow = 1.0 - smoothstep(-0.5, 0.5, (r - max(dot_size, px * 1.5)) / px);
	}
	float haze = exp(-r * r / 0.000030) * 0.18;
	if (mark == 1) {
		float wide = max(0.0012, px * 0.9);
		glow = max(glow, 1.0 - smoothstep(-0.5, 0.5, (abs(r - mark_size) - wide) / px));
		vec2 a = abs(off);
		float tick = max(min(a.x, a.y) - wide, abs(max(a.x, a.y) - mark_size * 1.15) - 0.0028);
		glow = max(glow, 1.0 - smoothstep(-0.5, 0.5, tick / px));
	}
	glow *= step(0.9, facing);
	haze *= step(0.9, facing);
	float edge = smoothstep(-0.0016, 0.0, rim);
	vec3 coat = mix(vec3(0.10, 0.16, 0.20), vec3(0.02), edge);
	float veil = mix(0.055, 0.35, edge);
	ALBEDO = mix(coat, tint * 1.35, clamp(glow + haze, 0.0, 1.0));
	ALPHA = clamp(max(veil, glow + haze), 0.0, 1.0);
}

shader_type spatial;
render_mode cull_disabled, shadows_disabled, fog_disabled, specular_disabled;

// A column of signal smoke, out of one canister. Every puff is solid and shaded like a small cloud, so
// nothing is ever seen through it. The puffs climb, grow and lean with the wind. One instance is one
// puff: its number says where it is just now. See signal_smoke.gd.

uniform vec4 tint : source_color = vec4(0.94, 0.45, 0.13, 1.0);
uniform float tall = 80.0;
uniform float wide = 3.4;  // Of a puff near the top, from its middle.
uniform float seconds = 26.0;  // From the canister to the top.
uniform vec2 lean = vec2(6.0, 2.0);  // How far the top has gone with the wind, in metres.
uniform float count = 72.0;
uniform float flare = 0.0;  // How brightly the canister burns, which lights the smoke from below.
uniform vec4 fire : source_color = vec4(1.0, 0.18, 0.07, 1.0);
uniform float veil = 0.38;  // Light that finds its way through. Without it the shaded side looks like rock.
uniform float share = 1.0;  // How much of the column stands by now, from 0 to 1.

varying float turn;
varying float lit;

void vertex() {
	float id = float(INSTANCE_ID);
	float dice = fract(sin(id * 12.9898) * 43758.5453);
	float t = fract(TIME / seconds + id / count);
	float up = pow(t, 1.7);
	float swing = 0.12 + 2.6 * pow(up, 0.7);
	vec3 at = vec3(lean.x * pow(up, 1.35), up * tall, lean.y * pow(up, 1.35));
	// It rolls as a whole, and each puff goes a little its own way.
	float roll = up * tall * 0.13 - TIME * 0.5;
	float own = fract(dice * 57.31) * 6.2832;
	at.x += (sin(roll) * 0.45 + cos(own) * 0.5) * swing;
	at.z += (cos(roll * 0.8) * 0.45 + sin(own) * 0.5) * swing;
	float size = mix(0.07, wide, pow(up, 0.5)) * mix(0.8, 1.35, dice);
	// It thins out at the top, and as it comes up at first.
	size *= smoothstep(0.0, 0.012, t) * (1.0 - smoothstep(0.72, 1.0, t)) * smoothstep(up - 0.02, up + 0.04, share);
	vec4 seen = MODELVIEW_MATRIX * vec4(at, 1.0);
	// A puff that drifts up to the eye is gone before it can cover the view.
	size *= smoothstep(0.7, 1.0, -seen.z / (size + 1.2));
	turn = dice * 6.2832 + TIME * mix(-0.12, 0.12, dice);
	lit = exp(-up * tall / 9.0) + 0.16;
	seen.xy += VERTEX.xy * size * 2.0;
	POSITION = PROJECTION_MATRIX * seen;
	VERTEX = seen.xyz;
}

void fragment() {
	vec2 way = UV * 2.0 - 1.0;
	way.y = -way.y;
	float round_way = atan(way.y, way.x) + turn;
	float edge = 0.88 + 0.07 * sin(round_way * 3.0) + 0.045 * sin(round_way * 7.0 + 1.3);
	float out_to = length(way) / edge;
	if (out_to > 1.0) {
		discard;
	}
	NORMAL = normalize(vec3(way / edge, sqrt(max(1.0 - out_to * out_to, 0.0)) + 0.6));
	ALBEDO = tint.rgb;
	ROUGHNESS = 1.0;
	EMISSION = fire.rgb * flare * lit + tint.rgb * 0.05;
}

// Not the crisp edge of solid things: light goes through a cloud and round it softly.
void light() {
	float side = mix(veil, 1.0, smoothstep(-0.7, 0.8, dot(NORMAL, LIGHT)));
	DIFFUSE_LIGHT += side * ATTENUATION * LIGHT_COLOR / PI;
}

shader_type spatial;
render_mode cull_disabled, shadows_disabled, specular_disabled;

// The cloud of a smoke grenade. Every puff is solid and shaded like a small cloud, as those of the
// signal smoke are, so nobody sees through it. One instance is one puff: its number says where it is.
// See throwables/smoke_cloud.gd.

uniform vec4 tint : source_color = vec4(0.70, 0.715, 0.73, 1.0);
uniform float wide = 4.6;  // Metres from the middle to the edge.
uniform float count = 110.0;
uniform float age = 0.0;
uniform float share = 1.0;  // How much of its width it has by now.
uniform float thin = 0.0;  // 1 when the last of it is gone.
uniform vec2 lean = vec2(0.35, 0.1);  // Metres that it drifts each second.
uniform float veil = 0.42;  // Light that finds its way through.
// Whoever plays, in the world, and how wide a gap is kept between the camera and them.
uniform vec3 mine = vec3(0.0, -9999.0, 0.0);
uniform float gap = 0.75;

varying float turn;
varying float deep;

float dice(float n) {
	return fract(sin(n * 12.9898) * 43758.5453);
}

void vertex() {
	float id = float(INSTANCE_ID);
	float a = dice(id + 0.5);
	float b = dice(id + 31.7);
	float c = dice(id + 77.1);
	// Even over a low dome, the first puffs in the middle and the last at the rim.
	float out_to = sqrt((id + 0.5) / count);
	float way = id * 2.39996 + age * mix(0.05, 0.16, a) * (b > 0.5 ? 1.0 : -1.0);
	float up = b * sqrt(max(1.0 - out_to * out_to * 0.85, 0.0));
	vec3 at = vec3(cos(way) * out_to, up * 0.78, sin(way) * out_to) * wide * share;
	at.y += 0.35 + 0.18 * sin(age * 0.7 + a * 6.28);
	at.xz += lean * max(age - 6.0, 0.0) * 0.35 * (0.4 + b);
	float size = mix(0.95, 1.65, c) * mix(0.25, 1.0, share);
	// It comes apart puff by puff.
	size *= 1.0 - smoothstep(a * 0.7, a * 0.7 + 0.3, thin);
	vec4 seen = MODELVIEW_MATRIX * vec4(at, 1.0);
	// A puff at the eye is gone before it can cover the view, and so is one between it and its own player.
	size *= smoothstep(0.5, 1.3, -seen.z / (size + 0.6));
	vec3 me = (VIEW_MATRIX * vec4(mine, 1.0)).xyz;
	if (me.z < -0.8 && seen.z > me.z - 0.4) {
		vec2 aside = seen.xy - me.xy * (seen.z / me.z);
		size = min(size, max(length(aside) - gap, 0.0) * 1.1);
	}
	turn = a * 6.2832 + age * mix(-0.25, 0.25, c);
	deep = clamp(at.y / (wide * 0.8), 0.0, 1.0);
	seen.xy += VERTEX.xy * size * 2.0;
	POSITION = PROJECTION_MATRIX * seen;
	VERTEX = seen.xyz;
}

void fragment() {
	vec2 way = UV * 2.0 - 1.0;
	way.y = -way.y;
	float round_way = atan(way.y, way.x) + turn;
	float edge = 0.87 + 0.07 * sin(round_way * 3.0) + 0.05 * sin(round_way * 7.0 + 1.3) + 0.02 * sin(round_way * 15.0);
	float out_to = length(way) / edge;
	if (out_to > 1.0) {
		discard;
	}
	NORMAL = normalize(vec3(way / edge * 0.8, sqrt(max(1.0 - out_to * out_to, 0.0)) + 0.8));
	ALBEDO = tint.rgb * mix(0.80, 1.06, deep);
	ROUGHNESS = 1.0;
}

// Light goes through a cloud and round it softly.
void light() {
	float side = mix(veil, 1.0, smoothstep(-0.8, 0.9, dot(NORMAL, LIGHT)));
	DIFFUSE_LIGHT += side * ATTENUATION * LIGHT_COLOR / PI;
}

shader_type spatial;
render_mode diffuse_lambert, specular_disabled, ambient_light_disabled, fog_disabled;

// The lining of the tunnel vaults. The strip lights are lines, so what they give each wall is
// worked out here instead of with a lamp every few metres, and so is the glow of the amber lamps
// at the gates. vault_lights.gd says which of them burn. Real lamps, a torch or a muzzle flash
// come on top of that. UV is metres along the bore and round it, for the joints between
// the cast segments; the smaller parts have none and set `joints` to 0.

#include "res://scripts/world_gen/surfaces/surface_pbr.gdshaderinc"

uniform float joints = 1.0;

// From 0 to 1, in the order of vault_sites.gd's strips() and beacons().
uniform float strips[42];
uniform float beacons[12];
uniform float mains = 1.0;  // How much of the hub's own light there is, for what bounces about.
uniform float calm = 0.0;  // 1 holds the amber lamps steady.

const float GATE_EVERY = 18.0;

varying vec3 here;
varying vec3 way;
varying flat int kind;

void vertex() {
	here = VERTEX;
	way = NORMAL;
	kind = surface_kind(COLOR.a);
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(41.7, 289.3))) * 43758.5);
}

float cloud(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(cell), hash(cell + vec2(1, 0)), f.x), mix(hash(cell + vec2(0, 1)), hash(cell + vec2(1, 1)), f.x), f.y);
}

// A thin dark line wherever `at` is a whole number of `every`.
float seam(float at, float every, float wide) {
	float off = abs(fract(at / every + 0.5) - 0.5) * every;
	float soft = fwidth(at) + 0.004;
	return (1.0 - smoothstep(wide, wide + soft, off)) * clamp(wide * 2.0 / soft, 0.0, 1.0);
}

// `end_on` is how far the face looks along the lamps, which still light it a little.
float line_of_light(vec2 at, vec2 facing, vec2 lamp, float end_on) {
	vec2 gap = lamp - at;
	float far = length(gap);
	return max(dot(facing, gap / far) * 0.85 + 0.15 + 0.3 * end_on, 0.0) * 2.1 / (1.1 + far * 0.62);
}

void fragment() {
	vec3 stone = mix(COLOR.rgb / 12.92, pow((COLOR.rgb + 0.055) / 1.055, vec3(2.4)), step(0.04045, COLOR.rgb));
	vec3 n = normalize(way);
	vec3 flat_n = n;
	// The lining is laid out along the bore and round it, so nothing stretches over the curve.
	vec3 spot = joints > 0.5 ? vec3(UV.x, UV.y, 0.0) : here;
	surface(kind, spot, joints > 0.5 ? vec3(0.0, 0.0, 1.0) : n, length(VERTEX), here, stone, n);
	if (joints > 0.5) {
		float dirt = cloud(UV * 0.7) * 0.6 + cloud(UV * 3.1) * 0.4;
		stone *= 0.84 + 0.26 * dirt;
		if (flat_n.y > 0.9) {
			stone *= 1.0 - 0.45 * max(seam(UV.x, 3.0, 0.012), seam(UV.y - 1.5, 3.0, 0.012));
		} else {
			float ring = floor(UV.x / 1.5);
			float shift = mod(ring, 2.0) * 1.2;
			stone *= 0.95 + 0.1 * hash(vec2(ring, floor((UV.y + shift) / 2.4)));
			stone *= 1.0 - 0.6 * max(seam(UV.x, 1.5, 0.016), seam(UV.y + shift, 2.4, 0.012));
			// The pockets for the bolts that hold one ring to the next.
			vec2 pocket = vec2(abs(fract(UV.x / 1.5 + 0.5) - 0.5) * 1.5 - 0.17, abs(fract((UV.y + shift) / 1.2) - 0.5) * 1.2);
			float hole = (1.0 - smoothstep(0.05, 0.07, abs(pocket.x))) * (1.0 - smoothstep(0.08, 0.1, pocket.y));
			stone *= 1.0 - 0.5 * hole;
		}
	}
	float out_there = abs(here.x);
	// Between two lamps of a row the light sinks a little, and it is gone where both are broken.
	float along = clamp((here.z + 30.0) / 5.0 - 0.5, 0.0, 11.0);
	int first = int(min(floor(along), 10.0));
	float part = smoothstep(0.15, 0.85, along - float(first));
	float pools = 0.86 + 0.2 * cos(6.2832 * along);
	float hall = line_of_light(here.xy, n.xy, vec2(1.7, 6.2), abs(n.z)) * mix(strips[first], strips[first + 1], part);
	hall += line_of_light(here.xy, n.xy, vec2(-1.7, 6.2), abs(n.z)) * mix(strips[12 + first], strips[13 + first], part);
	hall *= pools * mix(1.0, 0.72, smoothstep(24.0, 30.0, abs(here.z)));
	hall *= 1.0 - smoothstep(4.25, 8.5, out_there);
	int row = int(clamp(floor(here.z / GATE_EVERY + 0.5), -1.0, 1.0)) + 1;
	float gate = float(row - 1) * GATE_EVERY;
	int side = here.x > 0.0 ? 0 : 1;
	float deep = clamp((out_there - 6.41) / 3.8, 0.0, 2.0);
	int lamp = 24 + (row * 2 + side) * 3 + int(min(floor(deep), 1.0));
	float bore = line_of_light(vec2(here.z - gate, here.y), n.zy, vec2(0.0, 3.4), abs(n.x)) * smoothstep(2.6, 5.4, out_there);
	bore *= mix(strips[lamp], strips[lamp + 1], smoothstep(0.15, 0.85, fract(min(deep, 1.999)))) * (0.88 + 0.16 * cos(6.2832 * deep));
	bore *= 1.0 - smoothstep(16.2, 17.2, out_there) * 0.45;
	bore *= 1.0 - smoothstep(2.4, 4.5, abs(here.z - gate));
	// The nearest amber lamp. They burn brighter once the hub is dark.
	float post = here.z > gate ? 1.0 : 0.0;
	vec3 gap = vec3((side == 0 ? 3.85 : -3.85), 3.12, gate + (post * 2.0 - 1.0) * 2.84) - here;
	float far = length(gap);
	float swell = 0.5 + 0.5 * sin(TIME * 2.4);
	float amber = beacons[(row * 2 + side) * 2 + int(post)] * mix(mix(0.6, 1.0, swell), 0.85, calm);
	amber *= (max(dot(n, gap / max(far, 0.05)), 0.0) * 0.75 + 0.25) / (1.0 + far * far * 0.9) * (1.0 - smoothstep(6.0, 9.0, far));
	// Corners are darker where little light bounces into them.
	float corner = mix(0.72, 1.0, smoothstep(0.0, 0.9, here.y));
	corner = flat_n.y > 0.9 ? 1.0 : corner;
	vec3 lit = mix(vec3(0.125, 0.125, 0.14), vec3(0.24, 0.265, 0.30), max(mains, smoothstep(5.0, 7.0, out_there)));
	lit += vec3(1.0, 0.95, 0.87) * hall * 1.02 + vec3(1.0, 0.84, 0.62) * bore * 1.15 + vec3(1.0, 0.46, 0.10) * amber * mix(3.0, 1.3, mains);
	ALBEDO = stone * 0.4;
	EMISSION = stone * lit * corner;
	ROUGHNESS = 1.0;
}

shader_type spatial;
render_mode diffuse_lambert, specular_disabled, ambient_light_disabled, fog_disabled;

// The lining of the tunnel vaults. The strip lights are lines, so what they give each wall is
// worked out here instead of with a lamp every few metres. Real lamps, a torch or a muzzle
// flash come on top of that. UV is metres along the bore and round it, for the joints between
// the cast segments; the smaller parts have none and set `joints` to 0.

#include "res://scripts/world_gen/surfaces/surface_pbr.gdshaderinc"

uniform float joints = 1.0;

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

float line_of_light(vec2 at, vec2 facing, vec2 lamp) {
	vec2 gap = lamp - at;
	float far = length(gap);
	return max(dot(facing, gap / far) * 0.85 + 0.15, 0.0) * 2.1 / (1.1 + far * 0.62);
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
	float hall = line_of_light(here.xy, n.xy, vec2(1.7, 6.35)) + line_of_light(here.xy, n.xy, vec2(-1.7, 6.35));
	hall *= mix(1.0, 0.72, smoothstep(24.0, 30.0, abs(here.z)));
	hall *= 1.0 - smoothstep(4.25, 8.5, out_there);
	float gate = clamp(floor(here.z / GATE_EVERY + 0.5), -1.0, 1.0) * GATE_EVERY;
	float bore = line_of_light(vec2(here.z - gate, here.y), n.zy, vec2(0.0, 3.5)) * smoothstep(2.6, 5.4, out_there);
	bore *= 1.0 - smoothstep(16.2, 17.2, out_there) * 0.45;
	bore *= 1.0 - smoothstep(2.4, 4.5, abs(here.z - gate));
	// Corners are darker where little light bounces into them.
	float corner = mix(0.72, 1.0, smoothstep(0.0, 0.9, here.y));
	corner = flat_n.y > 0.9 ? 1.0 : corner;
	vec3 lit = vec3(0.30, 0.33, 0.37) + vec3(1.0, 0.95, 0.87) * hall * 0.95 + vec3(1.0, 0.88, 0.70) * bore * 1.15;
	ALBEDO = stone * 0.4;
	EMISSION = stone * lit * corner;
	ROUGHNESS = 1.0;
}

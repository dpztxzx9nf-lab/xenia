// Real concrete, asphalt, metal and wood over the flat vertex colours, from one shared pair of
// texture arrays (see assets/surfaces/SOURCES.txt). One place is one draw as before: which
// material a face is made of travels in the alpha of its vertex colour, see surface_pbr.gd.
//
// The pattern is laid out in metres in the space of the mesh, so nothing stretches and nothing
// slides when the floating origin moves. A face takes it along the axis it looks along the most,
// for two texture reads and not the six of a blended projection. Further off there is one, then none.

// Not a source_color: Compatibility leaves texture arrays as they are, so surface() converts it.
uniform sampler2DArray surface_paint : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray surface_bump : filter_linear_mipmap, repeat_enable;

#include "res://scripts/world_gen/surfaces/style_land.gdshaderinc"

const int SURFACE_PLAIN = 0;
const int SURFACE_STEEL = 4;
const int SURFACE_ASPHALT = 3;
// What a wall, a roof or a street is built from, laid at its real size over the paint.
const int SURFACE_BRICK = 8;
const int SURFACE_SIDING = 9;
const int SURFACE_SHINGLE = 10;
const int SURFACE_METAL_ROOF = 11;
const int SURFACE_SLABS = 12;
const int SURFACE_STUCCO = 13;
const int SURFACE_CANVAS = 14;
const int SURFACE_LEAVES = 15;
const int SURFACE_BARK = 16;
const int SURFACE_EARTH = 17;
const int SURFACE_LAWN = 18;
const int SURFACE_PAVED = 19;  // Slabs and asphalt outdoors, told apart only for the snow.
const int SURFACE_STREET = 20;
const float SURFACE_FADE_FROM = 45.0;
const float SURFACE_FADE_TO = 80.0;
// Bumps are too fine to be seen from further off than this.
const float SURFACE_BUMP_FROM = 20.0;
const float SURFACE_BUMP_TO = 35.0;
// The colours are stored around this brightness, so on average the paint under them stays as it is.
const float SURFACE_MIDDLE = 0.35;
// By layer: aged concrete, board-formed concrete, asphalt, scratched iron, weathered wood.
const float SURFACE_WIDE[5] = float[5](3.0, 2.4, 2.0, 1.6, 1.5);  // Metres of one repeat.
const float SURFACE_TINT[5] = float[5](0.50, 0.60, 0.55, 0.14, 0.75);
const float SURFACE_DEEP[5] = float[5](0.8, 0.7, 0.6, 0.1, 0.9);
const float SURFACE_ROUGH[5] = float[5](0.64, 0.57, 0.80, 0.70, 0.51);  // The mean of the layer.

// How much of the light from all around a face gets, by the way it looks in the world. The light
// of the sky is one flat colour, so without this the walls and the ceiling of a room are one.
float surface_open(vec3 world_normal) {
	float side = dot(world_normal, vec3(0.80, 0.0, 0.60));
	return clamp(0.92 + 0.08 * world_normal.y + 0.17 * side - 0.22 * max(-world_normal.y, 0.0), 0.0, 1.0);
}

int surface_kind(float alpha) {
	return int(round((1.0 - alpha) * 32.0));
}

float surface_dice(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

float surface_grain(vec2 p) {
	vec2 i = floor(p);
	vec2 f = p - i;
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(surface_dice(vec3(i, 1.0)), surface_dice(vec3(i + vec2(1.0, 0.0), 1.0)), f.x),
		mix(surface_dice(vec3(i + vec2(0.0, 1.0), 1.0)), surface_dice(vec3(i + vec2(1.0), 1.0)), f.x), f.y) - 0.5;
}

// 1 on lines `wide` to each side, one every `every`. Thinner than a pixel they fade, not flicker.
float surface_line(float at, float every, float wide, float px) {
	float off = abs(fract(at / every + 0.5) - 0.5) * every;
	return (1.0 - smoothstep(wide, wide + px, off)) * clamp(wide * 2.0 / px, 0.0, 1.0);
}

// Bricks, boards, tiles, seams, slabs, plaster and cloth. `px` is how wide a pixel is here, in metres.
void surface_built(int kind, vec3 spot, vec3 n, float px, inout vec3 paint, inout float rough) {
	bool flat_lying = abs(n.y) > 0.99;
	// Along the face and level, whichever way the building is turned.
	float along = flat_lying ? spot.x : dot(spot, normalize(vec3(n.z, 0.0, -n.x)));
	float rise = flat_lying ? spot.z : spot.y;
	float down = rise / max(sqrt(1.0 - n.y * n.y), 0.2);  // Metres along a slope.
	float fine = 1.0 - smoothstep(0.003, 0.012, px);
	if (kind == SURFACE_BRICK) {
		float row = floor(rise / 0.076);
		float at = along + mod(row, 2.0) * 0.1125;
		float joint = max(surface_line(rise, 0.076, 0.005, px), surface_line(at, 0.225, 0.005, px));
		float tone = surface_dice(vec3(row, floor(at / 0.225), 5.0));
		paint *= mix(1.0, 0.87 + 0.26 * tone, 1.0 - smoothstep(0.012, 0.045, px));
		paint *= 1.0 + surface_grain(vec2(along, rise) * 95.0) * 0.12 * fine;
		vec3 mortar = vec3(dot(paint, vec3(0.3, 0.59, 0.11))) * 1.25 + vec3(0.075, 0.065, 0.055);
		paint = mix(paint, mortar, joint * 0.75);
	} else if (kind == SURFACE_SIDING && !flat_lying) {
		float board = floor(rise / 0.17);
		float up = fract(rise / 0.17);
		paint *= mix(1.0, (0.985 + 0.03 * surface_dice(vec3(board, 2.0, 9.0))) * mix(1.03, 0.97, up), 1.0 - smoothstep(0.02, 0.08, px));
		paint *= 1.0 + surface_grain(vec2(along * 5.0, rise * 130.0)) * 0.05 * fine;
		// The board above throws a thin shadow.
		float lip = (1.0 - smoothstep(0.010, 0.010 + px, (1.0 - up) * 0.17)) * clamp(0.020 / px, 0.0, 1.0);
		float butt = surface_line(along + surface_dice(vec3(board, 8.0, 1.0)) * 3.6, 3.6, 0.0015, px);
		paint *= (1.0 - 0.42 * lip) * (1.0 - 0.35 * butt);
	} else if (kind == SURFACE_SHINGLE && !flat_lying) {
		float row = floor(down / 0.14);
		float at = along + mod(row, 2.0) * 0.15;
		paint *= mix(1.0, 0.87 + 0.26 * surface_dice(vec3(row, floor(at / 0.30), 4.0)), 1.0 - smoothstep(0.03, 0.10, px));
		paint *= 1.0 - 0.4 * max(surface_line(down, 0.14, 0.006, px), surface_line(at, 0.30, 0.003, px));
	} else if (kind == SURFACE_METAL_ROOF && !flat_lying) {
		float seam = surface_line(along, 0.42, 0.010, px);
		paint *= (1.0 - 0.35 * seam) * (1.0 + 0.18 * surface_line(along + 0.018, 0.42, 0.008, px));
		rough = 0.62;
	} else if (kind == SURFACE_SLABS && flat_lying) {
		vec2 slab = floor(spot.xz / 1.5);
		paint *= 0.965 + 0.07 * surface_dice(vec3(slab, 2.0));
		paint *= 1.0 - 0.45 * max(surface_line(spot.x, 1.5, 0.007, px), surface_line(spot.z, 1.5, 0.007, px));
	} else if (kind == SURFACE_STUCCO) {
		paint *= 1.0 + surface_grain(vec2(along, rise) * 160.0) * 0.10 * fine;
	} else if (kind == SURFACE_CANVAS) {
		float weave = 1.0 - smoothstep(0.0008, 0.003, px);
		paint *= 1.0 - 0.10 * weave * max(surface_line(along, 0.004, 0.0006, px), surface_line(down, 0.004, 0.0006, px));
		rough = 1.1;
	}
}

// `spot` is metres, `n` the normal in the same space, `at` and `normal` whatever space the bumps
// are wanted in. Returns how much rougher than usual it is here.
float surface(int kind, vec3 spot, vec3 n, float far, vec3 at, inout vec3 paint, inout vec3 normal) {
	// Before any branch, where neighbouring pixels still agree.
	vec3 spot_x = dFdx(spot);
	vec3 spot_y = dFdy(spot);
	vec3 at_x = dFdx(at);
	vec3 at_y = dFdy(at);
	float near = 1.0 - smoothstep(SURFACE_FADE_FROM, SURFACE_FADE_TO, far);
	if (kind == SURFACE_PLAIN || near <= 0.0) {
		return 1.0;
	}
	if (kind == SURFACE_EARTH || kind == SURFACE_LAWN) {
		if (n.y < 0.5) {
			return 1.0;  // The cut edge of a yard.
		}
		// Trodden ground: the grit and pebbles of the land around it, in patches packed harder and softer.
		vec2 lay = spot.xz;
		float px = max(length(max(abs(spot_x), abs(spot_y))), 0.0008);
		if (kind == SURFACE_LAWN) {
			paint *= mix(1.0, land_turf(lay, px), near);
			return 1.0;
		}
		float worn = surface_grain(lay * 0.22) * 0.6 + surface_grain(lay * 0.9 + 31.0) * 0.4;
		paint *= mix(1.0, (1.0 + worn * 0.24) * land_earth(lay, px), near);
		return 1.0;
	}
	float made_rough = 1.0;
	if (kind >= SURFACE_BRICK && kind != SURFACE_BARK) {
		vec3 was = paint;
		surface_built(kind, spot, normalize(n), max(length(max(abs(spot_x), abs(spot_y))), 0.0008), paint, made_rough);
		paint = mix(was, paint, near);
		if (kind != SURFACE_SLABS) {
			return mix(1.0, made_rough, near);
		}
	}
	// Slabs are cast from the first layer, aged concrete.
	int layer = kind == SURFACE_SLABS ? 0 : min(kind, 5) - 1;
	vec3 a = abs(n);
	vec3 right = vec3(1.0, 0.0, 0.0);
	vec3 up = vec3(0.0, 1.0, 0.0);
	if (a.y > a.x && a.y > a.z) {
		up = vec3(0.0, 0.0, -1.0);
	} else if (a.x > a.z) {
		right = vec3(0.0, 0.0, 1.0);
	}
	if (kind > 4 && kind < SURFACE_BRICK) {
		// The grain of this board runs along x, y or z.
		vec3 grain = vec3(kind == 5 ? 1.0 : 0.0, kind == 6 ? 1.0 : 0.0, kind == 7 ? 1.0 : 0.0);
		if (dot(grain, right) > 0.5) {
			vec3 was = right;
			right = up;
			up = -was;
		}
		// Drawn, not photographed: thin streaks along the board and a slow change of tone, so that
		// cut timber never looks like bark. Bark itself is SURFACE_BARK and keeps the photograph.
		vec2 lay = vec2(dot(spot, right), dot(spot, up));
		float px = max(length(max(abs(spot_x), abs(spot_y))), 0.0008);
		float fine = 1.0 - smoothstep(0.002, 0.012, px);
		float sway = surface_grain(vec2(lay.x * 6.0, lay.y * 1.3)) * 0.05;
		paint *= 1.0 + near * 0.16 * surface_grain(vec2((lay.x + sway) * 16.0, lay.y * 0.7));
		paint *= 1.0 + near * fine * 0.22 * surface_grain(vec2((lay.x + sway) * 90.0, lay.y * 2.2));
		return 1.0;
	}
	float each = 1.0 / SURFACE_WIDE[layer];
	vec3 uv = vec3(vec2(dot(spot, right), -dot(spot, up)) * each, float(layer));
	vec2 uv_x = vec2(dot(spot_x, right), -dot(spot_x, up)) * each;
	vec2 uv_y = vec2(dot(spot_y, right), -dot(spot_y, up)) * each;
	vec4 seen = textureGrad(surface_paint, uv, uv_x, uv_y);
	seen.rgb *= seen.rgb * (seen.rgb * 0.305306011 + 0.682171111) + 0.012522878;
	float rough = mix(1.0, seen.a / SURFACE_ROUGH[layer], near);
	paint *= mix(vec3(1.0), seen.rgb / SURFACE_MIDDLE, SURFACE_TINT[layer] * near);
	float close = 1.0 - smoothstep(SURFACE_BUMP_FROM, SURFACE_BUMP_TO, far);
	if (close <= 0.0) {
		return rough;
	}
	vec2 lean = (textureGrad(surface_bump, uv, uv_x, uv_y).xy * 2.0 - 1.0) * SURFACE_DEEP[layer] * close;
	// The slope of the bumps along the screen, turned into a new normal. This needs no tangents
	// and holds for scaled, turned and instanced meshes alike.
	vec3 slope = -(right * lean.x + up * lean.y);
	vec3 over_x = cross(at_y, normal);
	vec3 over_y = cross(normal, at_x);
	float area = dot(at_x, over_x);
	vec3 bent = abs(area) * normal - sign(area) * (dot(slope, spot_x) * over_x + dot(slope, spot_y) * over_y);
	if (abs(area) > 1e-12) {
		normal = normalize(bent);
	}
	return rough;
}

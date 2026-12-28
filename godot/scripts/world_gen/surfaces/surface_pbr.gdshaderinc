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

const int SURFACE_PLAIN = 0;
const int SURFACE_STEEL = 4;
const int SURFACE_ASPHALT = 3;
const int SURFACE_WOOD_LAST = 7;  // The kinds after it have no texture of their own yet.
const float SURFACE_FADE_FROM = 45.0;
const float SURFACE_FADE_TO = 80.0;
// Bumps are too fine to be seen from further off than this.
const float SURFACE_BUMP_FROM = 20.0;
const float SURFACE_BUMP_TO = 35.0;
// The colours are stored around this brightness, so on average the paint under them stays as it is.
const float SURFACE_MIDDLE = 0.35;
// By layer: aged concrete, board-formed concrete, asphalt, scratched iron, weathered wood.
const float SURFACE_WIDE[5] = float[5](3.0, 2.4, 2.0, 1.6, 1.5);  // Metres of one repeat.
const float SURFACE_TINT[5] = float[5](0.65, 0.85, 0.7, 0.6, 0.5);
const float SURFACE_DEEP[5] = float[5](1.6, 1.3, 1.0, 0.7, 1.0);
const float SURFACE_ROUGH[5] = float[5](0.64, 0.57, 0.80, 0.70, 0.51);  // The mean of the layer.

int surface_kind(float alpha) {
	return int(round((1.0 - alpha) * 16.0));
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
	if (kind == SURFACE_PLAIN || kind > SURFACE_WOOD_LAST || near <= 0.0) {
		return 1.0;
	}
	int layer = min(kind, 5) - 1;
	vec3 a = abs(n);
	vec3 right = vec3(1.0, 0.0, 0.0);
	vec3 up = vec3(0.0, 1.0, 0.0);
	if (a.y > a.x && a.y > a.z) {
		up = vec3(0.0, 0.0, -1.0);
	} else if (a.x > a.z) {
		right = vec3(0.0, 0.0, 1.0);
	}
	if (kind > 4) {
		// The grain of this board runs along x, y or z.
		vec3 grain = vec3(kind == 5 ? 1.0 : 0.0, kind == 6 ? 1.0 : 0.0, kind == 7 ? 1.0 : 0.0);
		if (dot(grain, right) > 0.5) {
			vec3 was = right;
			right = up;
			up = -was;
		}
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

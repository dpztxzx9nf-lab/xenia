shader_type spatial;
// Every weapon shares this material. Vertex colour carries the finish (rgb) and
// the kind of surface (alpha). The mask is baked per weapon: soft shading in the
// red channel, worn edges in green, crevices in blue. Fine detail tiles over UV2.

uniform sampler2D mask : hint_default_white, filter_linear_mipmap_anisotropic;
uniform sampler2D grain : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stipple : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wood : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;

// Held in first person: the exact place in front of the camera. The world is so large
// that going through world positions rounds each point to about half a millimetre.
uniform bool held = false;
uniform mat4 held_place = mat4(1.0);

const int POLYMER = 0;
const int COATED = 1;
const int STEEL = 2;
const int STIPPLE = 3;
const int WOOD = 4;
const int CLOTH = 5;
const int LENS = 6;
const int CAMO = 7;
const int PRISMA = 8;

varying flat float kind;

void vertex() {
	if (held) {
		MODELVIEW_MATRIX = held_place;
		MODELVIEW_NORMAL_MATRIX = mat3(held_place);
	}
	kind = COLOR.a;
}

// Tilt the normal by a tiling pattern without needing tangents along UV2.
vec3 bump(vec3 n, vec3 view_pos, vec2 uv, vec2 slope) {
	vec3 px = dFdx(view_pos);
	vec3 py = dFdy(view_pos);
	vec2 ux = dFdx(uv);
	vec2 uy = dFdy(uv);
	vec3 a = cross(py, n);
	vec3 b = cross(n, px);
	vec3 t = a * ux.x + b * uy.x;
	vec3 s = a * ux.y + b * uy.y;
	float size = inversesqrt(max(max(dot(t, t), dot(s, s)), 1e-20));
	return normalize(n + (t * slope.x + s * slope.y) * size);
}

void fragment() {
	int k = int(kind * 16.0);
	vec3 base = COLOR.rgb;
	vec3 baked = texture(mask, UV).rgb;
	vec3 fine = texture(grain, UV2 * 2.0).rgb;
	vec3 broad = texture(grain, UV2 * 0.37).rgb;
	float wear = smoothstep(0.16, 0.46, baked.g + (broad.b - 0.5) * 0.45);
	float grime = 1.0 - baked.b;
	vec2 slope = (fine.rg - 0.5) * 0.35;
	float rough = 0.62;
	float metal = 0.0;
	float shine = 0.3;
	base *= 0.91 + 0.18 * broad.b;
	if (k == POLYMER) {
		base = mix(base, base * 1.7 + 0.018, wear * 0.62);
		rough = 0.82 - 0.06 * wear;
	} else if (k == COATED) {
		base = mix(base, vec3(0.34, 0.335, 0.325), wear * 0.58);
		rough = 0.58 - 0.14 * wear + 0.08 * (fine.b - 0.5);
		metal = 0.20 + 0.40 * wear;
		slope *= 0.5;
	} else if (k == STEEL) {
		float scratch = texture(grain, UV2 * vec2(0.45, 7.0)).b;
		base *= 0.90 + 0.20 * scratch;
		base = mix(base, vec3(0.42, 0.41, 0.39), wear * 0.55);
		rough = 0.37 + 0.10 * (scratch - 0.5);
		metal = 0.70;
		shine = 0.5;
		slope *= 0.35;
	} else if (k == STIPPLE) {
		vec3 dots = texture(stipple, UV2 * 5.0).rgb;
		slope = (dots.rg - 0.5) * 1.5;
		base *= 0.62 + 0.55 * dots.b;
		base = mix(base, base * 1.5 + 0.01, wear * 0.4);
		rough = 0.88;
	} else if (k == WOOD) {
		vec3 rings = texture(wood, UV2 * vec2(0.30, 1.0)).rgb;
		base *= mix(0.80, 1.12, rings.r) * (0.74 + 0.32 * rings.g);
		base = mix(base, base * 1.7 + vec3(0.05, 0.03, 0.012), wear * 0.5);
		slope = vec2(0.0, (rings.g - 0.6) * 0.25);
		rough = 0.76 + 0.10 * (1.0 - rings.r);
	} else if (k == CLOTH) {
		slope *= 1.6;
		rough = 0.92;
		shine = 0.25;
	} else if (k == LENS) {
		float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 1.5);
		base = mix(vec3(0.010, 0.018, 0.035), vec3(0.10, 0.05, 0.16), rim);
		slope = vec2(0.0);
		rough = 0.12;
		shine = 0.6;
		wear = 0.0;
	} else if (k == CAMO) {
		float one = texture(grain, UV2 * 0.33).b;
		float two = texture(grain, UV2 * 0.24 + 0.37).b;
		base = mix(base, vec3(0.050, 0.060, 0.032), step(0.54, one));
		base = mix(base, vec3(0.078, 0.060, 0.040), step(0.60, two));
		slope = (texture(stipple, UV2 * 9.0).rg - 0.5) * 0.9;
		rough = 0.95;
		shine = 0.2;
	} else if (k == PRISMA) {
		// Anodised metal. The film's colour runs from teal through blue and violet to rose
		// as the surface turns away, and drifts slowly along the weapon.
		float turn = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
		float film = turn * 1.15 + dot(UV2, vec2(0.085, 0.10)) + 0.10 * (broad.b - 0.5);
		// Teal, blue, violet, rose, and back by way of violet, so it never turns to a rainbow.
		float mixed = 0.5 - 0.5 * cos(film * TAU * 0.55);
		vec3 sheen = mix(vec3(0.02, 0.34, 0.42), vec3(0.09, 0.12, 0.62), smoothstep(0.0, 0.42, mixed));
		sheen = mix(sheen, vec3(0.36, 0.07, 0.56), smoothstep(0.35, 0.72, mixed));
		base = mix(sheen, vec3(0.70, 0.16, 0.40), smoothstep(0.70, 1.0, mixed));
		base = mix(base, vec3(0.50, 0.50, 0.54), wear * 0.30);
		rough = 0.36 + 0.08 * (fine.b - 0.5);
		metal = 0.35;
		shine = 0.6;
		slope *= 0.25;
	}
	NORMAL = bump(NORMAL, VERTEX, UV2, slope);
	if (k != CLOTH && k != CAMO) {
		// The maps have no reflections, so a soft sky band stands in for them.
		// It tints the surface rather than glowing, and stays dark in the dark.
		vec3 bounce = reflect(-VIEW, NORMAL);
		float band = smoothstep(-0.15, 0.75, bounce.y) * (1.0 - 0.55 * smoothstep(0.80, 1.0, bounce.y));
		float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
		base += (vec3(0.062) + base * 0.36) * band * (1.2 - rough) * (0.6 + metal) + vec3(0.05) * edge * (1.0 - rough);
	}
	// Metal scatters less light, and there is no sky here for it to mirror instead.
	base *= 1.0 + metal;
	base *= mix(1.0, 0.40, smoothstep(0.15, 0.75, grime));
	base *= mix(0.35, 1.0, baked.r);
	ALBEDO = base;
	ROUGHNESS = clamp(rough + grime * 0.15, 0.05, 1.0);
	METALLIC = metal;
	SPECULAR = shine;
	AO = baked.r;
	AO_LIGHT_AFFECT = 0.35;
}

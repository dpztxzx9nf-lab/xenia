shader_type spatial;
#include "res://shaders/sound_normal.gdshaderinc"
// Every weapon shares this material. Vertex colour carries the finish (rgb) and
// the kind of surface (alpha). The mask is baked per weapon: soft shading in the
// red channel, worn edges in green, crevices in blue. Fine detail tiles over UV2.
// Default lighting is a grounded tactical grade. Skins 1-3 keep the same mesh and
// paint animated emissive accents in the shader.

uniform sampler2D mask : hint_default_white, filter_linear_mipmap_anisotropic;
uniform sampler2D grain : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stipple : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wood : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;

// Held in first person: the exact place in front of the camera. The world is so large
// that going through world positions rounds each point to about half a millimetre.
uniform bool held = false;
uniform mat4 held_place = mat4(1.0);

// 0 Default Tactical, 1 Ember Pulse, 2 Cobalt Arc, 3 Verdant Volt.
instance uniform int skin : hint_range(0, 3) = 0;

// The colour of its condition while it lies in the world, and how strong. Nothing in the hands has any.
instance uniform vec4 rarity : source_color = vec4(0.0);

// How worn it is: 0 as it left the factory, 1 scratched, rusty and caked with dirt.
instance uniform float worn : hint_range(0.0, 1.0) = 0.0;

const int POLYMER = 0;
const int COATED = 1;
const int STEEL = 2;
const int STIPPLE = 3;
const int WOOD = 4;
const int CLOTH = 5;
const int LENS = 6;
const int CAMO = 7;
const int PRISMA = 8;

// 1 in the open world, whose picture is not tone mapped: gunmetal would sink to black there.
global uniform float style_lift;

varying flat float kind;
varying vec3 weapon_pos;

void vertex() {
	weapon_pos = VERTEX;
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

vec3 tactical_grade(vec3 c, int k) {
	float mx = max(c.r, max(c.g, c.b));
	float mn = min(c.r, min(c.g, c.b));
	float sat = mx - mn;
	// Toy orange, lime, and signal red settle into industrial rust or olive.
	// FDE tan stays tan: its green sits close to its red. Wood keeps its grain.
	if (k != WOOD && c.r > 0.48 && c.g < 0.50 && (c.r - c.g) > 0.16 && sat > 0.22) {
		c = mix(c, vec3(0.18, 0.10, 0.06), 0.94);
	} else if (k != WOOD && c.g > 0.50 && c.r < 0.38 && sat > 0.18) {
		c = mix(c, vec3(0.12, 0.18, 0.08), 0.88);
	}
	// Pale plastic and bare toy metal become brushed steel or charcoal.
	if (mx > 0.52 && sat < 0.18) {
		c = mix(c, vec3(0.24, 0.25, 0.27), 0.92);
	}
	// Washed factory tan pulls toward FDE.
	if (c.r > 0.55 && c.g > 0.46 && c.b > 0.34 && sat < 0.22) {
		c = mix(c, vec3(0.42, 0.34, 0.24), 0.52);
	}
	if (k == POLYMER || k == STIPPLE || k == CLOTH) {
		c *= 0.90;
	} else if (k == STEEL) {
		c = mix(c, vec3(0.34, 0.35, 0.37), 0.18);
	}
	return c;
}

vec3 skin_base(int look, int k, vec3 factory) {
	vec3 charcoal = vec3(0.046, 0.048, 0.052);
	vec3 gunmetal = vec3(0.105, 0.110, 0.118);
	vec3 steel = vec3(0.28, 0.29, 0.31);
	if (look == 2) {
		charcoal = vec3(0.038, 0.046, 0.058);
		gunmetal = vec3(0.078, 0.092, 0.112);
		steel = vec3(0.26, 0.30, 0.36);
	} else if (look == 3) {
		charcoal = vec3(0.040, 0.050, 0.038);
		gunmetal = vec3(0.072, 0.090, 0.068);
		steel = vec3(0.24, 0.28, 0.25);
	}
	if (k == STEEL) {
		return mix(steel, charcoal, 0.35);
	}
	if (k == COATED) {
		return gunmetal;
	}
	if (k == WOOD) {
		return mix(charcoal, vec3(0.12, 0.09, 0.06), 0.35);
	}
	if (k == LENS) {
		return factory;
	}
	return charcoal;
}

vec3 skin_glow(int look) {
	if (look == 2) {
		return vec3(0.18, 0.72, 1.15);
	}
	if (look == 3) {
		return vec3(0.16, 0.92, 0.34);
	}
	return vec3(1.18, 0.48, 0.10);
}

void fragment() {
	NORMAL = sound_normal(NORMAL, VIEW);
	int k = int(kind * 16.0);
	int look = skin;
	vec3 base = COLOR.rgb;
	if (look == 0 && k != LENS && k != PRISMA) {
		base = tactical_grade(base, k);
	}
	vec3 baked = texture(mask, UV).rgb;
	vec3 fine = texture(grain, UV2 * 2.0).rgb;
	vec3 broad = texture(grain, UV2 * 0.37).rgb;
	float wear = smoothstep(0.16 - 0.10 * worn, 0.46 - 0.16 * worn, baked.g + (broad.b - 0.5) * 0.45);
	float grime = 1.0 - baked.b;
	vec2 slope = (fine.rg - 0.5) * 0.35;
	float rough = 0.62;
	float metal = 0.0;
	float shine = 0.3;
	base *= 0.91 + 0.18 * broad.b;
	if (k == POLYMER) {
		base = mix(base, base * 1.7 + 0.018, wear * 0.62);
		rough = 0.88 - 0.05 * wear;
	} else if (k == COATED) {
		base = mix(base, vec3(0.34, 0.335, 0.325), wear * 0.58);
		rough = 0.52 - 0.16 * wear + 0.08 * (fine.b - 0.5);
		metal = 0.28 + 0.42 * wear;
		slope *= 0.5;
	} else if (k == STEEL) {
		float scratch = texture(grain, UV2 * vec2(0.45, 7.0)).b;
		base *= 0.90 + 0.20 * scratch;
		base = mix(base, vec3(0.42, 0.41, 0.39), wear * 0.55);
		rough = 0.28 + 0.10 * (scratch - 0.5);
		metal = 0.82;
		shine = 0.58;
		slope *= 0.35;
	} else if (k == STIPPLE) {
		vec3 dots = texture(stipple, UV2 * 5.0).rgb;
		slope = (dots.rg - 0.5) * 1.5;
		base *= 0.62 + 0.55 * dots.b;
		base = mix(base, base * 1.5 + 0.01, wear * 0.4);
		rough = 0.92;
	} else if (k == WOOD) {
		vec3 rings = texture(wood, UV2 * vec2(0.30, 1.0)).rgb;
		base *= mix(0.80, 1.12, rings.r) * (0.74 + 0.32 * rings.g);
		base = mix(base, base * 1.7 + vec3(0.05, 0.03, 0.012), wear * 0.5);
		slope = vec2(0.0, (rings.g - 0.6) * 0.25);
		rough = 0.78 + 0.10 * (1.0 - rings.r);
	} else if (k == CLOTH) {
		slope *= 1.6;
		rough = 0.94;
		shine = 0.22;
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
	float glow = 0.0;
	vec3 emit = vec3(0.0);
	if (look > 0 && k != LENS) {
		base = skin_base(look, k, base);
		float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
		float rim = pow(1.0 - ndv, 2.6);
		float flow = 0.5 + 0.5 * sin(weapon_pos.x * 26.0 + weapon_pos.y * 11.0 - TIME * 2.6 + UV2.x * 4.0);
		float vein = smoothstep(0.74, 0.96, flow);
		float pulse = 0.72 + 0.28 * sin(TIME * 3.4 + weapon_pos.x * 5.0);
		float rail = smoothstep(0.14, 0.58, baked.g);
		float mag = smoothstep(-0.01, -0.07, weapon_pos.y);
		glow = max(vein * (0.22 + 0.78 * rail), rim * 0.16);
		glow = max(glow, mag * vein * 0.90);
		glow *= pulse;
		if (k == STEEL || k == COATED) {
			glow *= 1.08;
		}
		emit = skin_glow(look) * glow;
		base = mix(base, skin_glow(look) * 0.12, glow * 0.18);
		rough = mix(rough, 0.34, glow * 0.40);
	}
	if (worn > 0.0 && k != LENS) {
		float blotch = texture(grain, UV2 * 0.21 + 0.13).b * 0.6 + broad.b * 0.4;
		if (k == STEEL || k == COATED || k == PRISMA) {
			// Rust comes up in patches, first where the finish is rubbed off and in the corners.
			float rust = smoothstep(0.66 - 0.24 * worn, 0.80 - 0.20 * worn, blotch + 0.16 * wear + 0.14 * grime) * min(worn * 1.5, 1.0);
			base = mix(base, mix(vec3(0.105, 0.040, 0.016), vec3(0.235, 0.098, 0.034), fine.b), rust * 0.88);
			rough = mix(rough, 0.95, rust);
			metal *= 1.0 - 0.9 * rust;
			shine *= 1.0 - 0.7 * rust;
			slope += (fine.rg - 0.5) * 1.1 * rust;
		}
		// Dried mud and powder in what is left.
		float caked = worn * clamp(0.25 + 0.9 * grime + 0.7 * (blotch - 0.45), 0.0, 1.0);
		base = mix(base, vec3(0.150, 0.118, 0.082), caked * 0.42);
		rough = mix(rough, 0.95, caked * 0.6);
		emit *= 1.0 - 0.4 * caked;
	}
	NORMAL = bump(NORMAL, VERTEX, UV2, slope);
	if (k != CLOTH && k != CAMO) {
		// The maps have no reflections, so a soft sky band stands in for them.
		// It tints the surface rather than glowing, and stays dark in the dark.
		vec3 bounce = reflect(-VIEW, NORMAL);
		float band = smoothstep(-0.15, 0.75, bounce.y) * (1.0 - 0.55 * smoothstep(0.80, 1.0, bounce.y));
		float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.4);
		base += (vec3(0.070) + base * 0.40) * band * (1.25 - rough) * (0.55 + metal);
		// Soft rim, never a black outline: steel catches more of it than polymer.
		base += vec3(0.085, 0.088, 0.094) * edge * mix(0.22, 0.70, metal) * (1.15 - rough);
	}
	// Metal scatters less light, and there is no sky here for it to mirror instead.
	base *= 1.0 + metal;
	base *= mix(1.0, 0.40, smoothstep(0.15, 0.75, grime));
	base *= mix(0.35, 1.0, baked.r);
	// The same as a fifth brighter and a touch paler to the eye.
	ALBEDO = mix(base, base * 1.55 + 0.012, style_lift * (k == LENS ? 0.0 : 1.0));
	ROUGHNESS = clamp(rough + grime * 0.15, 0.05, 1.0);
	METALLIC = metal;
	SPECULAR = shine;
	AO = baked.r;
	AO_LIGHT_AFFECT = 0.35;
	if (rarity.a > 0.0) {
		// Strongest along the outline, so the shape and the finish of the gun still read.
		float turned = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
		emit += rarity.rgb * rarity.a * (0.10 + 1.25 * turned * turned);
	}
	EMISSION = emit;
}

// Strong sun would wash the metal out to silver and stain it brown. Above the strength of moonlight
// it rolls off and turns to a plain, slightly cool white, and pale paint takes less of it than dark
// paint, so gunmetal stays gunmetal and tan stays tan. Lamps and the moon pass as they are.
const float MOON = 1.46;

void light() {
	vec3 lit = LIGHT_COLOR;
	float pale = 1.0;
	float peak = max(lit.r, max(lit.g, lit.b));
	if (LIGHT_IS_DIRECTIONAL && peak > MOON) {
		float over = peak - MOON;
		lit *= (MOON + 0.4 * over / (0.4 + over)) / peak;
		float strong = over / (0.3 + over);
		lit = mix(lit, dot(lit, vec3(0.2126, 0.7152, 0.0722)) * vec3(0.96, 1.0, 1.07), strong);
		pale = 1.0 - 0.55 * strong * smoothstep(0.10, 0.55, dot(ALBEDO, vec3(0.2126, 0.7152, 0.0722)));
	}
	float ndl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	// Four crisp bands, with a little wrap so night silhouettes stay readable.
	float stepped = clamp(floor(ndl * 3.0 + 0.18) / 3.0, 0.10, 1.0);
	float shade = mix(ndl, stepped, 0.74);
	DIFFUSE_LIGHT += shade * ATTENUATION * lit * pale;
	float spec = pow(clamp(dot(NORMAL, normalize(LIGHT + VIEW)), 0.0, 1.0), mix(10.0, 56.0, 1.0 - ROUGHNESS));
	SPECULAR_LIGHT += spec * ATTENUATION * lit * (1.0 - ROUGHNESS) * (0.18 + METALLIC);
}

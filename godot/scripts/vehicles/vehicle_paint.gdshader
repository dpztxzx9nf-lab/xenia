shader_type spatial;
// Flat vertex colour for vehicles and aircraft. The colour itself says what a part is made of:
// near-black is rubber and trim, plain grey is bare steel, brown is leather or wood, and
// everything else is satin body paint.

// Seen from the driver's seat: the exact place in front of the camera. The world is so large
// that going through world positions shifts each point by a millimetre or two, which would
// make a dashboard this close to the eye shimmer.
uniform bool held = false;
uniform mat4 held_place = mat4(1.0);
// Backlight for the dials.
uniform float lit = 0.0;
uniform vec4 tint : source_color = vec4(1.0);

#include "res://scripts/world_gen/surfaces/style_paint.gdshaderinc"

varying flat vec3 finish;  // Roughness, metallic, specular.

vec3 finish_of(vec3 c) {
	float high = max(c.r, max(c.g, c.b));
	float low = min(c.r, min(c.g, c.b));
	if (high - low < 0.12) {
		if (high < 0.30) {
			return vec3(0.82, 0.0, 0.2);
		}
		if (high > 0.40 && high < 0.82) {
			return vec3(0.36, 0.7, 0.5);
		}
	}
	float warm = (c.g - c.b) / max(c.r - c.b, 0.001);
	if (c.r == high && high < 0.68 && warm > 0.36 && warm < 0.56) {
		return vec3(0.78, 0.0, 0.25);
	}
	return vec3(0.33, 0.0, 0.4);
}

void vertex() {
	finish = finish_of(COLOR.rgb);
	if (held) {
		MODELVIEW_MATRIX = held_place;
		MODELVIEW_NORMAL_MATRIX = mat3(held_place);
	}
	if (!OUTPUT_IS_SRGB) {
		COLOR.rgb = style_to_linear(COLOR.rgb);
	}
	COLOR.rgb = style_to_linear(style_paint(style_to_srgb(COLOR.rgb), 0.88, 45.0, 0.75));
}

void fragment() {
	// Metal scatters less light, and there is no sky here for it to mirror instead.
	ALBEDO = COLOR.rgb * tint.rgb * (1.0 + finish.y);
	ROUGHNESS = finish.x;
	METALLIC = finish.y;
	SPECULAR = finish.z;
	EMISSION = COLOR.rgb * lit * 0.45;
}

#define STYLE_RIM 0.9
#define STYLE_SHINE 1.0
#include "res://scripts/world_gen/surfaces/style_light.gdshaderinc"

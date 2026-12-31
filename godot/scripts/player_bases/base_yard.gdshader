shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;
// The trodden earth in a base. COLOR is the soil, and its alpha how bare it is worn. In winter snow
// lies on it too, thinner than outside the walls and trodden through where people walk.

#include "res://scripts/world_gen/surfaces/surface_pbr.gdshaderinc"
#include "res://scripts/world_gen/surfaces/style_paint.gdshaderinc"
#include "res://scripts/world_gen/surfaces/season.gdshaderinc"

const vec3 SLUSH = vec3(0.330, 0.300, 0.280);

varying vec2 spot;

void vertex() {
	spot = VERTEX.xz;
	if (!OUTPUT_IS_SRGB) {
		COLOR.rgb = style_to_linear(COLOR.rgb);
	}
}

void fragment() {
	vec3 c = COLOR.rgb;
	if (season_here.x > 0.0) {
		float broad = surface_grain(spot * 0.31) + 0.5;
		float grain = broad * 0.65 + (surface_grain(spot * 1.3) + 0.5) * 0.35;
		// From the gate to the core, and round the core.
		float path = max(1.0 - smoothstep(0.9, 2.3, abs(spot.x) + (grain - 0.5) * 1.6), 0.0) * smoothstep(0.0, 2.0, spot.y);
		path = max(path, 1.0 - smoothstep(2.4, 4.2, length(spot) + (grain - 0.5) * 2.0));
		vec3 lain = mix(SEASON_SNOW * (0.88 + 0.2 * grain), SLUSH * (0.85 + 0.4 * grain), path * 0.75 * smoothstep(0.2, 0.55, grain));
		c = mix(c, lain, season_cover(season_here.x, grain) * mix(0.93, 0.7, path));
	}
	ALBEDO = c;
	ALPHA = COLOR.a;
	ROUGHNESS = 0.96;
	SPECULAR = 0.2;
}

shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

// The glowing pieces of the weapon mods: arcs, hot edges, lamps and reticle hoods. Over 1.2 the
// picture grade gives them a halo.
uniform vec3 tint : source_color = vec3(1.0);
uniform float emission_energy_multiplier = 2.4;
// 0 burns steadily, 1 breathes like embers, 2 jumps like a spark.
uniform int beat = 0;
uniform float phase = 0.0;

// Held in first person: the exact place in front of the camera, as in shaders/weapon.gdshader.
uniform bool held = false;
uniform mat4 held_place = mat4(1.0);

void vertex() {
	if (held) {
		MODELVIEW_MATRIX = held_place;
		MODELVIEW_NORMAL_MATRIX = mat3(held_place);
	}
}

void fragment() {
	float power = emission_energy_multiplier;
	if (beat == 1) {
		power *= 0.88 + 0.12 * sin(TIME * 5.0 + phase) * sin(TIME * 2.3 + phase * 2.0);
	} else if (beat == 2) {
		float turn = floor(TIME * 18.0);
		float dice = fract(sin(turn * 12.9898 + phase * 78.233) * 43758.5453);
		if (dice < 0.35) {
			discard;
		}
		power *= 0.75 + 0.35 * dice;
	}
	ALBEDO = tint * power;
}

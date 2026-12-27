shader_type spatial;
render_mode unshaded, shadows_disabled;

// The glass of every lamp down in the tunnel vaults. Each one's colour comes from its MultiMesh,
// and vault_lights.gd makes it dark once the lamp is off or broken. The amber ones swell in step
// with what vault_concrete.gdshader puts on the walls round them.

uniform float power = 1.5;
uniform float swells = 0.0;
uniform float calm = 0.0;

varying flat vec3 glass;

void vertex() {
	glass = pow(COLOR.rgb, vec3(2.2));
}

void fragment() {
	float beat = mix(mix(0.6, 1.0, 0.5 + 0.5 * sin(TIME * 2.4)), 0.85, calm);
	// A dome is brightest where it is looked straight into.
	float into = mix(1.0, 0.45 + 0.75 * pow(clamp(NORMAL.z, 0.0, 1.0), 2.0), swells);
	ALBEDO = glass * power * mix(1.0, beat, swells) * into;
}

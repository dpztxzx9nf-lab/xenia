shader_type canvas_item;
render_mode unshaded;

// A tint around the edge of the screen, with the middle left clear. `strength` is how solid it is
// at the corners. `toward` leans it to one side, y down like the screen; zero is all round.
uniform vec4 tint : source_color = vec4(0.7, 0.02, 0.04, 1.0);
uniform float strength = 0.0;
uniform float inner = 0.62;
uniform vec2 toward = vec2(0.0);

void fragment() {
	vec2 at = UV * 2.0 - 1.0;
	float out_from = length(at);
	float edge = smoothstep(inner, 1.38, out_from);
	float lean = min(length(toward), 1.0);
	float side = smoothstep(-0.05, 0.9, dot(at / max(out_from, 0.001), toward));
	COLOR = vec4(tint.rgb, edge * strength * mix(1.0, 0.08 + 1.1 * side, lean));
}

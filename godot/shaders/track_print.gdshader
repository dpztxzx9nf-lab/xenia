shader_type spatial;
render_mode cull_disabled, shadows_disabled, skip_vertex_transform, depth_draw_never, blend_mix;

// The print of a hoof or a paw, pressed into the ground. INSTANCE_CUSTOM.x says which: 0 a cloven
// hoof, 1 a paw. .y is how fresh it is, .z how much snow lies. -Z is the way the animal went.

varying flat vec3 look;

float oval(vec2 p, vec2 at, vec2 size, float lean) {
	p -= at;
	p.x += p.y * lean;
	return 1.0 - length(p / size);
}

void vertex() {
	look = INSTANCE_CUSTOM.xyz;
	vec3 seen = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// A little towards the eye, so that no blade of the ground swallows it.
	VERTEX = seen * (1.0 - min(0.004, 0.09 / max(length(seen), 0.001)));
	NORMAL = normalize((MODELVIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float inside;
	if (look.x < 0.5) {
		inside = max(oval(p, vec2(-0.27, -0.02), vec2(0.23, 0.74), 0.18), oval(p, vec2(0.27, -0.02), vec2(0.23, 0.74), -0.18));
	} else {
		inside = oval(p, vec2(0.0, 0.34), vec2(0.46, 0.36), 0.0);
		inside = max(inside, max(oval(p, vec2(-0.58, -0.08), vec2(0.19, 0.27), 0.2), oval(p, vec2(0.58, -0.08), vec2(0.19, 0.27), -0.2)));
		inside = max(inside, max(oval(p, vec2(-0.21, -0.46), vec2(0.19, 0.29), 0.1), oval(p, vec2(0.21, -0.46), vec2(0.19, 0.29), -0.1)));
	}
	float edge = smoothstep(0.0, 0.3, inside);
	// Bare earth, darker where it went in deepest.
	ALBEDO = mix(vec3(0.115, 0.075, 0.045), vec3(0.038, 0.024, 0.015), edge);
	// In snow it is a hollow with blue shade in it.
	ALBEDO = mix(ALBEDO, mix(vec3(0.50, 0.56, 0.66), vec3(0.27, 0.33, 0.44), edge), smoothstep(0.25, 0.5, look.z));
	ALPHA = edge * mix(0.45, 0.9, look.y);
	ROUGHNESS = 0.95;
	SPECULAR = 0.1;
}

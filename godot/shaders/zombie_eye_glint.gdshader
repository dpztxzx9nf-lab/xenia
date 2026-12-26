shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;

// Light thrown back by a dead eye: a pinprick on each eyeball that turns to the camera. The
// vertices all sit at the middle of the eye, and UV says which corner each one is.
uniform vec3 tint : source_color = vec3(0.94, 0.80, 0.54);
uniform float size = 0.022;
instance uniform float shine : hint_range(0.0, 1.0) = 0.0;

varying float seen;

void vertex() {
	vec3 mid = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 ahead = normalize((MODELVIEW_MATRIX * vec4(0.0, 0.0, 1.0, 0.0)).xyz);
	vec3 back = normalize(-mid);
	// Nothing to see from the side of the head or from behind it.
	seen = smoothstep(0.15, 0.65, dot(ahead, back));
	// Never thinner than a pixel or two, or it would crawl in the distance.
	float wide = max(size, -mid.z * 0.0032);
	VERTEX = mid + back * 0.016 + vec3((UV - 0.5) * wide, 0.0);
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	float out_there = length(UV - 0.5) * 2.0;
	float spark = exp(-out_there * out_there * 7.0) * (1.0 - smoothstep(0.8, 1.0, out_there));
	ALBEDO = tint * spark * shine * seen;
}

shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled, fog_disabled, cull_back;

// Drifting cloud over Planet Xenia. Thin over the open world, so the map stays readable, and
// gone by the time the view is down among the pins.

uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
uniform vec3 sun = vec3(0.0, 1.0, 0.0);
uniform float shown = 1.0;
uniform float drift = 0.0;

varying vec3 way_out;

void vertex() {
	way_out = normalize(VERTEX);
}

float around(vec3 at, vec3 way) {
	vec3 part = way * way;
	return texture(grain, at.yz).r * part.x + texture(grain, at.zx).r * part.y + texture(grain, at.xy).r * part.z;
}

// How high the sun stands. The open world is really level and has one hour, so over it the
// ball counts as flatter than it is. globe_map_3d.gd reckons the same way in _sun_over().
float sun_over(vec3 way) {
	return dot(normalize(way + vec3(0.0, 0.9 * smoothstep(-0.2, 0.6, way.y), 0.0)), sun);
}

void fragment() {
	vec3 way = normalize(way_out);
	float broad = around(way * 1.15 + vec3(drift, 0.0, drift * 0.6), way);
	float small = around(way * 3.1 - vec3(drift * 0.7), way);
	float body = broad * 0.72 + small * 0.28;
	float cover = smoothstep(0.54, 0.70, body);
	float toward_sun = around((way + sun * 0.05) * 1.15 + vec3(drift, 0.0, drift * 0.6), way);
	float bright = clamp(0.86 + (broad - toward_sun) * 1.6, 0.6, 1.0);
	float height_of_sun = sun_over(way);
	float day = smoothstep(-0.13, 0.18, height_of_sun);
	vec3 sunlight = mix(vec3(1.0, 0.60, 0.42), vec3(1.0), smoothstep(0.02, 0.35, height_of_sun));
	ALBEDO = mix(vec3(0.05, 0.085, 0.2), sunlight * bright, day);
	float over_home = 1.0 - smoothstep(0.42, 0.98, acos(clamp(way.y, -1.0, 1.0)));
	vec3 eye = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	float edge = smoothstep(0.02, 0.3, dot(way, eye));
	ALPHA = cover * shown * edge * mix(0.78, 0.26, over_home) * mix(0.55, 1.0, day);
}

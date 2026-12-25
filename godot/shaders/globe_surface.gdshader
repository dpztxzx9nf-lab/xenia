shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled, ambient_light_disabled;

// Planet Xenia on the full map, painted by globe_map_3d.gd. The planet's own frame is the
// world's: +y is up at the middle of the open world, -z is north and +x is east, so the
// game's sun direction lights it as it stands.
//
// `land` and `relief` hold the open world itself, laid on the ball by distance and bearing
// from its middle. `planet` and `planet_relief` hold the rest of it by longitude and latitude.

uniform sampler2D land : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D relief : filter_linear, repeat_disable;  // slope east, slope south, height, road
uniform sampler2D planet : source_color, filter_linear, repeat_enable;  // rgb, lights
uniform sampler2D planet_relief : filter_linear, repeat_enable;  // slope east, slope north, height
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;

uniform vec3 sun = vec3(0.0, 1.0, 0.0);
uniform float ball = 7900.0;  // Metres to the radius.
uniform float reach = 8200.0;  // Metres from the middle to the edge of `land`.
uniform float lift = 1.6;  // How much taller than life the land stands.
uniform float pixel = 20.0;  // Metres to a pixel.
uniform float clouds = 1.0;
uniform float drift = 0.0;

varying vec3 out_way;

const float TALLEST = 500.0;

float metres(float code) {
	float s = code * 2.0 - 1.0;
	return sign(s) * s * s * TALLEST;
}

// Where a direction lies on the open world, in metres.
vec2 world_spot(vec3 way) {
	float flat_part = length(way.xz);
	return flat_part < 0.00001 ? vec2(0.0) : way.xz / flat_part * atan(flat_part, way.y) * ball;
}

vec2 planet_spot(vec3 way) {
	return vec2(atan(way.x, way.y) / TAU + 0.5, 0.5 + asin(clamp(way.z, -1.0, 1.0)) / PI);
}

float home_share(vec2 spot) {
	return 1.0 - smoothstep(reach - 420.0, reach - 40.0, max(abs(spot.x), abs(spot.y)));
}

void vertex() {
	vec3 way = normalize(VERTEX);
	vec2 spot = world_spot(way);
	float share = home_share(spot);
	// Land that is only made up stands lower, so the ball stays round against the sky.
	float h = metres(textureLod(planet_relief, planet_spot(way), 0.0).b) * mix(0.45, 1.0, home_share(spot * 0.86));
	if (share > 0.0) {
		h = mix(h, metres(textureLod(relief, spot / reach * 0.5 + 0.5, 0.0).b), share);
	}
	VERTEX = way * (1.0 + max(h, 0.0) / ball * lift);
	NORMAL = way;
	out_way = way;
}

// The same noise from three sides, so the ball has no seam and no pole.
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
	vec3 way = normalize(out_way);
	vec2 spot = world_spot(way);
	float share = home_share(spot);

	vec2 at = planet_spot(way);
	vec4 far_land = textureLod(planet, at, 0.0);
	vec4 far_shape = textureLod(planet_relief, at, 0.0);
	vec4 near_land = texture(land, spot / reach * 0.5 + 0.5);
	vec4 near_shape = textureLod(relief, spot / reach * 0.5 + 0.5, 0.0);

	float speck = around(way * 9.0, way) - 0.5;
	float fine = around(way * 41.0, way) - 0.5;
	float h = mix(metres(far_shape.b), metres(near_shape.b), share);
	// Coasts far from home are drawn small, so give them some bays of their own.
	h += (speck * 16.0 + fine * 7.0) * (1.0 - share) * (1.0 - smoothstep(20.0, 70.0, abs(h)));
	vec3 ground = mix(far_land.rgb, near_land.rgb, share);

	// Which way the ground leans, in the planet's frame.
	float round_part = max(length(way.xz), 0.0001);
	vec2 bearing = way.xz / round_part;
	vec3 outward = vec3(bearing.x * way.y, -round_part, bearing.y * way.y);
	vec3 across = vec3(-bearing.y, 0.0, bearing.x);
	vec3 east = outward * bearing.x - across * bearing.y;
	vec3 south = outward * bearing.y + across * bearing.x;
	vec2 near_lean = (near_shape.rg * 2.0 - 1.0) * 1.25;
	vec3 far_east = normalize(vec3(way.y, -way.x, 0.0) + vec3(0.00001, 0.0, 0.0));
	vec3 far_north = cross(way, far_east);
	vec2 far_lean = (far_shape.rg * 2.0 - 1.0) * 1.25;
	vec3 lean = mix(far_east * far_lean.x + far_north * far_lean.y, east * near_lean.x + south * near_lean.y, share);
	float dry_land = smoothstep(-0.4, 0.4, h);
	vec3 up = normalize(way - lean * 1.35 * dry_land);

	// Land, then sea over it.
	ground *= 1.0 + (speck * 0.34 + fine * 0.13) * dry_land;
	float deep = smoothstep(0.0, 42.0, -h + speck * 9.0);
	vec3 sea = mix(vec3(0.075, 0.46, 0.56), vec3(0.012, 0.125, 0.36), pow(deep, 0.62));
	sea *= 1.0 + speck * 0.16;
	float line = max(fwidth(h), 0.05);
	float wet = 1.0 - smoothstep(-line, line, h);
	vec3 tint = mix(ground, sea, wet);
	// A band of foam in the shallows.
	tint = mix(tint, vec3(0.62, 0.86, 0.86), wet * smoothstep(-2.3, -0.2, h) * 0.55);

	// Roads, never thinner than the eye can follow.
	float road_far = near_shape.a * 120.0;
	float half_road = max(17.0, pixel * 0.95);
	float road = (1.0 - smoothstep(half_road - pixel * 0.5, half_road + pixel * 0.5, road_far)) * share;
	float verge = (1.0 - smoothstep(half_road + pixel * 0.5, half_road + pixel * 2.0, road_far)) * share;
	tint = mix(tint, tint * 0.55, verge * 0.6);
	tint = mix(tint, vec3(0.97, 0.88, 0.64), road * 0.95);

	// Day, dusk and moonlight.
	float height_of_sun = sun_over(way);
	float day = smoothstep(-0.13, 0.16, height_of_sun);
	float lit = max(height_of_sun + dot(up - way, sun), 0.0);
	// Even flat noon land shows its shape.
	float shape = clamp(dot(up - way, normalize(vec3(-0.6, 0.35, -0.7))), -0.4, 0.4);
	float cloud_shade = smoothstep(0.52, 0.78, around(way * 1.15 + sun * 0.02 + vec3(drift, 0.0, drift * 0.6), way) * 0.72 + around(way * 3.1 - vec3(drift * 0.7), way) * 0.28);
	vec3 sunlight = mix(vec3(1.0, 0.52, 0.26), vec3(1.0, 0.96, 0.87), smoothstep(0.02, 0.38, height_of_sun));
	vec3 light = sunlight * (0.5 + 0.66 * lit) * (1.0 - cloud_shade * 0.3 * clouds) + vec3(0.05, 0.09, 0.16);
	vec3 moonlight = vec3(0.21, 0.32, 0.60) * (0.8 + 0.8 * max(dot(up, normalize(way * 0.7 - sun)), 0.0));
	vec3 shown = tint * mix(moonlight, light, day) * (1.0 + shape * 0.75);

	// The sun on open water.
	vec3 eye = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	vec3 half_way = normalize(eye + sun);
	float glint = pow(max(dot(way, half_way), 0.0), 90.0) * 0.5 + pow(max(dot(way, half_way), 0.0), 14.0) * 0.1;
	shown += sunlight * glint * wet * day;

	// Towns and roads after dark.
	float night = 1.0 - smoothstep(-0.12, 0.05, height_of_sun);
	float town = smoothstep(0.56, 0.78, around(way * 23.0, way)) * smoothstep(-0.06, 0.1, speck) * far_land.a * (1.0 - share) * (1.0 - wet);
	shown += vec3(1.0, 0.56, 0.17) * night * (town * 2.0 + road * 0.34 + verge * 0.1);

	// The air, thickest at the edge.
	float rim = 1.0 - max(dot(way, eye), 0.0);
	float air = pow(rim, 3.2);
	vec3 air_tint = mix(vec3(0.05, 0.16, 0.48), vec3(0.16, 0.58, 1.0), day);
	ALBEDO = mix(shown, air_tint, air * 0.72 * clouds) + air_tint * pow(rim, 7.0) * 0.35 * clouds;
}

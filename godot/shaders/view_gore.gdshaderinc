// The blood of the infected on a player's own arms while they wear the gut poncho.
uniform float gore = 0.0;
varying vec3 gore_at;

float gore_dice(vec3 p) {
	p = fract(p * 0.3183099 + 0.1) * 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float gore_cloud(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(gore_dice(i), gore_dice(i + vec3(1, 0, 0)), f.x), mix(gore_dice(i + vec3(0, 1, 0)), gore_dice(i + vec3(1, 1, 0)), f.x), f.y),
			mix(mix(gore_dice(i + vec3(0, 0, 1)), gore_dice(i + vec3(1, 0, 1)), f.x), mix(gore_dice(i + vec3(0, 1, 1)), gore_dice(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

float gore_cover() {
	if (gore <= 0.0) {
		return 0.0;
	}
	return gore * 0.94 * smoothstep(0.44, 0.58, gore_cloud(gore_at * vec3(38.0, 22.0, 38.0)) * 0.6 + gore_cloud(gore_at * 120.0) * 0.4);
}

vec3 gore_color() {
	return mix(vec3(0.030, 0.004, 0.003), vec3(0.085, 0.004, 0.005), gore_cloud(gore_at * 60.0));
}

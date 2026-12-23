shader_type spatial;
render_mode unshaded;
// Flat harbour water with a broken path of moonlight.
uniform vec3 deep : source_color = vec3(0.035, 0.13, 0.19);
uniform vec3 pale : source_color = vec3(0.22, 0.52, 0.55);
uniform vec3 glint : source_color = vec3(0.80, 1.0, 0.92);
uniform vec2 moon_way = vec2(0.88, 0.47);
varying vec3 spot;

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	spot = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 way = normalize(moon_way);
	vec2 off = spot.xz - CAMERA_POSITION_WORLD.xz;
	float far = length(off);
	float along = dot(off, way) / max(far, 0.01);
	vec2 wave = vec2(dot(spot.xz, way) * 0.55, dot(spot.xz, vec2(-way.y, way.x)) * 0.16);
	float swell = noise(wave + vec2(-TIME * 0.35, TIME * 0.05));
	float path = smoothstep(0.90, 0.995, along);
	float lit = smoothstep(0.62 - path * 0.18, 0.66 - path * 0.18, swell) * path;
	vec3 sea = mix(deep, pale, smoothstep(20.0, 260.0, far));
	sea = mix(sea, pale, smoothstep(0.66, 0.70, swell) * 0.22);
	ALBEDO = mix(sea, glint, lit * 0.75);
}

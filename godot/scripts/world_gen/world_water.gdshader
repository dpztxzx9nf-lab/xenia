shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_disabled;
// Bands of water by depth, UV.x in metres, with ripples that drift and the sky lying on it
// where it is seen from the side. No texture: it is all worked out here.

uniform vec3 foam : source_color = vec3(0.90, 0.95, 0.94);
uniform vec3 shallow : source_color = vec3(0.20, 0.58, 0.58);
uniform vec3 middle : source_color = vec3(0.09, 0.42, 0.53);
uniform vec3 deep : source_color = vec3(0.05, 0.29, 0.44);
uniform vec3 sky : source_color = vec3(0.56, 0.72, 0.80);
// How far the sun is up, 0 to 1. WorldAtmosphere sets it.
uniform float day = 1.0;

varying vec2 place;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

// Repeats every 1024 metres, which is how far the floating origin jumps, so nothing slides.
float patches(vec2 p, float cells) {
	p *= cells / 1024.0;
	vec2 i = floor(p);
	vec2 f = p - i;
	f = f * f * (3.0 - 2.0 * f);
	vec4 at = mod(vec4(i, i + 1.0), cells);
	vec4 h = fract(vec4(at.xz, at.xz) * 0.1031 + at.yyww * 0.11369 + 0.137);
	h = fract(h * (h + 33.33) * 17.17);
	return mix(mix(h.x, h.y, f.x), mix(h.z, h.w, f.x), f.y);
}

void fragment() {
	float depth = UV.x;
	float soft = clamp(fwidth(depth), 0.02, 3.0);
	float far = length(VERTEX);
	float swell = patches(place + vec2(TIME * 0.5, TIME * 0.3), 64.0);
	float lap = 0.45 + 0.18 * sin(TIME * 0.9 + swell * 5.0);
	vec3 c = mix(shallow, middle, smoothstep(2.2, 5.0, depth + swell * 1.2));
	c = mix(c, deep, smoothstep(10.0, 18.0, depth + swell * 4.0));
	c *= 0.78 + 0.26 * swell;
	// Thin bright lines between the ripples, gone before they could shimmer.
	float near = 1.0 - smoothstep(18.0, 90.0, far);
	if (near > 0.0) {
		float a = patches(place * vec2(1.0, 2.0) + vec2(TIME * 0.55, TIME * 0.2), 512.0);
		float b = patches(place * vec2(1.0, 2.0) - vec2(TIME * 0.35, TIME * 0.45) + 311.0, 1024.0);
		float line = 1.0 - abs(a * 1.2 + b * 0.8 - 1.0);
		c = mix(c, c * 1.35 + 0.02, smoothstep(0.86, 0.96, line) * near * 0.6);
		c *= 1.0 - 0.14 * near * smoothstep(0.55, 0.30, a);
	}
	float flat_on = clamp(dot(normalize(VIEW), normalize(NORMAL)), 0.0, 1.0);
	c = mix(c, sky, pow(1.0 - flat_on, 4.0) * (0.42 + 0.22 * swell));
	// Foam: a solid lip at the sand that frays and thins out towards the water, and no lamp by night.
	float up = smoothstep(0.0, 0.25, day);
	float fray = patches(place * 2.0 + vec2(TIME * 0.12, -TIME * 0.09), 1024.0) * 0.6 + patches(place * 5.0 - vec2(TIME * 0.2), 1024.0) * 0.4;
	fray = mix(fray, 0.5, smoothstep(25.0, 80.0, far));
	float edge = lap * (0.35 + 1.1 * fray);
	float blur = max(soft * 0.5, 0.05);
	float lace = 1.0 - smoothstep(edge - blur, edge + blur, depth);
	// By night it is the dark of the sky that lies on it, not the blue of the day.
	vec3 dark = mix(vec3(dot(c, vec3(0.30, 0.55, 0.15))) * vec3(0.62, 0.86, 1.20), c, 0.30) * 0.78;
	c = mix(dark, c, up);
	ALBEDO = mix(c, foam * mix(0.5, 1.0, up), lace * mix(0.92, 0.7, clamp(depth / max(lap, 0.01), 0.0, 1.0)));
	ROUGHNESS = 1.0;
}

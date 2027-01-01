shader_type spatial;
render_mode cull_back, shadows_disabled, skip_vertex_transform;

// Blood on the ground and on walls: spatter thrown one way, drops, and the smear behind a body that
// drags itself along. Lit like what it lies on. INSTANCE_CUSTOM holds when it lands, its look, a
// seed and how long it lasts. +X is the way it was thrown.
uniform float now = 0.0;
uniform vec3 tint = vec3(1.0); // Redder, where it is there to be followed.
uniform float night = 0.0; // By the moon it would be as black as a hole in the ground.

varying flat vec3 look; // which form, the seed, and how dry it is

float speck(vec2 at) {
	return fract(sin(dot(at, vec2(127.1, 311.7))) * 43758.5453);
}

float blotch(vec2 at) {
	vec2 cell = floor(at);
	vec2 t = smoothstep(0.0, 1.0, fract(at));
	return mix(mix(speck(cell), speck(cell + vec2(1.0, 0.0)), t.x), mix(speck(cell + vec2(0.0, 1.0)), speck(cell + vec2(1.0, 1.0)), t.x), t.y);
}

void vertex() {
	float age = now - INSTANCE_CUSTOM.x;
	float life = INSTANCE_CUSTOM.w;
	look = vec3(INSTANCE_CUSTOM.yz, clamp(age / 14.0, 0.0, 1.0));
	// It spreads in a moment and shrinks away at the end. Nothing here is see-through.
	float spread = abs(look.x - 3.0) < 0.5 ? 0.25 + 0.75 * (1.0 - exp(-age * 0.9)) : 0.35 + 0.65 * smoothstep(0.0, 0.12, age);
	float size = age < 0.0 || age >= life ? 0.0 : spread * (1.0 - smoothstep(life - 1.5, life, age));
	vec3 seen = (MODELVIEW_MATRIX * vec4(VERTEX * size, 1.0)).xyz;
	VERTEX = seen * (1.0 - min(0.0016, 0.07 / max(length(seen), 0.001)));
	NORMAL = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float seed = look.y * 91.0;
	int form = int(look.x + 0.5);
	float inside; // Above 0 is blood.
	if (form == 2) {
		// Dragged: streaks along the way, frayed at both ends.
		float streaks = blotch(vec2(p.x * 1.6 + seed, p.y * 9.0 + seed * 1.7));
		inside = 0.92 - abs(p.y) - 0.55 * streaks - pow(abs(p.x), 4.0) * 0.8;
	} else {
		// A pool where it struck, with lobes, and drops that flew on.
		vec2 pool = form == 3 ? p : p - vec2(-0.42, 0.0);
		float lobes = blotch(p * 3.1 + seed) * 0.62 + blotch(p * 7.3 - seed) * 0.26 + blotch(p * 17.0 + seed * 0.5) * 0.12;
		if (form == 3) {
			inside = 0.52 + 0.80 * (lobes - 0.35) - length(pool);
		} else {
			pool.x *= pool.x > 0.0 ? 0.62 : 1.25;
			inside = 0.24 + 0.62 * (lobes - 0.40) - length(pool);
		}
		if (form == 0) {
			// Two sizes of drops, thinning out along the way.
			float along = p.x * 0.5 + 0.5;
			float fan = step(abs(p.y), 0.16 + 0.66 * along) * step(length(p), 0.97);
			for (int n = 0; n < 2; n++) {
				vec2 grid = (n == 0 ? vec2(3.1, 4.3) : vec2(6.7, 9.1)) * p + seed * float(n + 1);
				grid.y += floor(grid.x) * 0.37;
				vec2 cell = floor(grid);
				float pick = speck(cell + 3.1);
				vec2 off = (vec2(speck(cell + 5.3), speck(cell + 7.7)) - 0.5) * 0.7;
				vec2 gap = fract(grid) - 0.5 - off;
				gap.x *= 0.45 + 0.4 * speck(cell + 11.9);
				inside = max(inside, (0.26 * pick * pick * (1.15 - 0.6 * along) - length(gap)) * fan);
			}
		}
	}
	if (inside <= 0.0) {
		discard;
	}
	float thick = smoothstep(0.0, 0.16, inside);
	vec3 fresh = mix(vec3(0.150, 0.008, 0.007), vec3(0.070, 0.003, 0.003), thick);
	vec3 dried = mix(vec3(0.105, 0.017, 0.011), vec3(0.062, 0.009, 0.007), thick);
	// What a wounded friend leaves is there to be followed, so it is redder than the rest.
	vec3 blood = mix(fresh, dried, look.z) * (form == 4 ? vec3(2.6, 1.6, 1.6) : max(tint, vec3(2.3, 1.5, 1.5)));
	ALBEDO = min(blood * mix(vec3(1.0), vec3(1.9, 1.5, 1.5), night), vec3(0.40, 0.05, 0.05));
	ROUGHNESS = mix(0.22, 0.75, look.z);
	SPECULAR = 0.5;
}

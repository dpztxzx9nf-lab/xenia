shader_type spatial;
render_mode cull_back, shadows_disabled, skip_vertex_transform;

// Bullet holes, in flat tones with hard edges. They are lit like the wall they are on, so
// none of them glows at night. INSTANCE_CUSTOM holds when it was made, its look and a seed.
uniform float now = 0.0;
uniform float life = 16.0;

varying flat vec2 look; // which surface, and the seed

void vertex() {
	float age = now - INSTANCE_CUSTOM.x;
	look = INSTANCE_CUSTOM.yz;
	// It shrinks away at the end. Nothing here is see-through, so nothing has to be sorted.
	float size = age < 0.0 || age >= life ? 0.0 : 1.0 - smoothstep(life - 0.8, life, age);
	vec3 seen = (MODELVIEW_MATRIX * vec4(VERTEX * size, 1.0)).xyz;
	// Towards the eye with distance, where depth is too coarse to tell it from the wall.
	VERTEX = seen * (1.0 - min(0.0012, 0.05 / max(length(seen), 0.001)));
	NORMAL = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float turn = atan(p.y, p.x);
	float seed = look.y * 40.0;
	float ragged = sin(turn * 3.0 + seed) * 0.5 + sin(turn * 7.0 - seed * 1.7) * 0.32 + sin(turn * 13.0 + seed * 2.3) * 0.18;
	int kind = int(look.x + 0.5);
	vec3 hole;
	vec3 rim;
	float inner;
	float outer;
	if (kind == 0) { // A punched dent with scraped steel round it.
		hole = vec3(0.020, 0.022, 0.026);
		rim = vec3(0.46, 0.48, 0.52);
		inner = 0.46 + 0.03 * ragged;
		outer = 0.74 + 0.10 * ragged;
	} else if (kind == 1) { // Pale splinters along the grain.
		p.x *= 1.7;
		hole = vec3(0.030, 0.016, 0.008);
		rim = vec3(0.50, 0.29, 0.12);
		inner = 0.36 + 0.05 * ragged;
		outer = 0.72 + 0.24 * ragged;
	} else if (kind == 2) { // A chipped crater.
		hole = vec3(0.030, 0.029, 0.028);
		rim = vec3(0.42, 0.40, 0.36);
		inner = 0.28 + 0.05 * ragged;
		outer = 0.74 + 0.22 * ragged;
	} else { // Turned earth.
		hole = vec3(0.060, 0.036, 0.020);
		rim = kind == 4 ? vec3(0.115, 0.082, 0.036) : vec3(0.200, 0.122, 0.066);
		inner = 0.40 + 0.10 * ragged;
		outer = 0.74 + 0.22 * ragged;
	}
	float away = length(p);
	if (away > outer) {
		discard;
	}
	// The lower half of the rim catches the light and the upper half does not.
	vec3 lip = rim * (p.y < -0.12 * ragged ? 0.62 : 1.0);
	ALBEDO = away < inner ? hole : lip;
	ROUGHNESS = 1.0;
	SPECULAR = 0.1;
}

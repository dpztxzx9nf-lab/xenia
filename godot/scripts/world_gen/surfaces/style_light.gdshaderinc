// The one light of the world: a crisp edge between a light side and a shadow side, as on the
// clouds, and no soft gradient in between. Include it last. Before it a shader may define
//   STYLE_FROM, STYLE_TO  where the edge lies, as the cosine between face and light
//   STYLE_SOFT            a varying float, 1 on leaves and rock, whose edge wanders and whose
//                         shadow side keeps some light
//   STYLE_WANDER          a varying float, 0 to 1, how the edge wanders there
//   STYLE_RIM             how brightly the outline facing the light catches it
//   STYLE_SHINE           how strongly smooth and metal faces shine
#ifndef STYLE_FROM
#define STYLE_FROM 0.10
#define STYLE_TO 0.18
#endif

void light() {
	float facing = dot(NORMAL, LIGHT);
	float side = smoothstep(STYLE_FROM, STYLE_TO, facing);
#ifdef STYLE_SOFT
	side = mix(side, mix(0.16, 1.0, smoothstep(0.24, 0.28, facing + (STYLE_WANDER - 0.5) * 0.22)), STYLE_SOFT);
#endif
	// The sun's shadows end as crisply. A lamp still fades out, or its pool would be a disc.
	float reach = smoothstep(0.25, 0.75, ATTENUATION);
	DIFFUSE_LIGHT += side * (LIGHT_IS_DIRECTIONAL ? reach : reach + 0.4 * ATTENUATION) * LIGHT_COLOR / PI;
#ifdef STYLE_RIM
	float outline = smoothstep(0.66, 0.70, 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0)) * smoothstep(-0.35, 0.1, facing);
	DIFFUSE_LIGHT += outline * ATTENUATION * LIGHT_COLOR / PI * STYLE_RIM;
#endif
#ifdef STYLE_SHINE
	float gloss = 1.0 - ROUGHNESS;
	float glint = pow(clamp(dot(NORMAL, normalize(LIGHT + VIEW)), 0.0, 1.0), mix(8.0, 90.0, gloss));
	SPECULAR_LIGHT += smoothstep(0.35, 0.60, glint) * gloss * (0.25 + METALLIC) * reach * side * LIGHT_COLOR / PI * STYLE_SHINE;
#endif
}

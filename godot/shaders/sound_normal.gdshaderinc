// Where a surface folds sharply, two normals in one triangle can cancel out. Evening that out to
// length one gives a pixel that is not a number, and glow spreads it into a large black spot.
// Such a pixel takes `otherwise` instead. Nothing is ever larger than what is not a number.
vec3 sound_normal(vec3 normal, vec3 otherwise) {
	return dot(normal, normal) > 0.5 ? normal : otherwise;
}

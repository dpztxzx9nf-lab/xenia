extends Node3D
## Sandbag firing slits. The bags are solid cover; the gap in the middle is a real slit.

const Look := preload("res://scripts/world_gen/base_fortifications/fort_mesh.gd")
const Kit := preload("res://scripts/world_gen/poi_generator_mesh.gd")


func setup() -> void:
	name = "FortSandbags"
	Look.sandbags(self)
	Kit.solid(self, Vector3(-1.35, 0.48, 0), Vector3(1.5, 0.96, 0.55))
	Kit.solid(self, Vector3(1.35, 0.48, 0), Vector3(1.5, 0.96, 0.55))

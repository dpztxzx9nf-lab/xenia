extends Node3D
## What makes a campfire a camp: a bedroll, a pack and a small pennant beside it. There is one,
## it belongs to this player alone, and it stands where they would wake up.

const Kit := preload("res://scripts/map_kit.gd")

const CANVAS := Color("7C8A5A")
const BLANKET := Color("B5563C")
const LEATHER := Color("6B4A30")
const POLE := Color("8A6A45")
const PENNANT := Color("8FD18A")


func _init() -> void:
	name = "Camp"
	var kit := Kit.new()
	kit.batch = "camp"
	kit.box(Vector3(1.55, 0.05, 0), Vector3(0.78, 0.09, 1.9), CANVAS)
	kit.box(Vector3(1.55, 0.11, 0.18), Vector3(0.72, 0.07, 1.3), BLANKET)
	kit.tube(Vector3(1.2, 0.17, -0.78), Vector3(1.9, 0.17, -0.78), 0.11, CANVAS.lightened(0.15), 10)
	kit.box(Vector3(2.25, 0.24, -0.7), Vector3(0.4, 0.46, 0.3), LEATHER)
	kit.box(Vector3(2.25, 0.5, -0.7), Vector3(0.42, 0.1, 0.32), LEATHER.lightened(0.12))
	kit.tube(Vector3(2.25, 0.0, 0.95), Vector3(2.25, 2.3, 0.95), 0.028, POLE, 6)
	for k in 4:
		kit.box(Vector3(2.05 - k * 0.13, 2.12, 0.95), Vector3(0.13, 0.36 - k * 0.09, 0.02), PENNANT, Basis.IDENTITY, 0.0)
	var part: MeshInstance3D = kit.commit(self, Kit.painted())["camp"]
	part.visibility_range_end = 180.0

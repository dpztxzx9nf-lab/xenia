extends Node3D
## A supply crate that missed the place it was meant for: down hard in open country, its canopy over
## the grass beside it. There until it has been opened, and a while longer.

const Meshes := preload("res://scripts/world_gen/supply_drops/supply_drop_meshes.gd")
const Cargo := preload("res://scripts/supply_drop.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")

const LEANS := deg_to_rad(7.0)  # One edge of the pallet has gone into the ground.
const STAYS := 90.0  # Seconds, opened.

var crate: Node3D
var open := false
var left := STAYS

var _cloth: Node3D
var _step := 0


## `at` is in the parent's space, on the ground.
func setup(id: int, at: Vector3) -> void:
	name = "LostCrate_%d" % id
	position = at
	crate = Meshes.crate()
	var slope := Vector3(Places.height_at(at.x - 0.8, at.z) - Places.height_at(at.x + 0.8, at.z), 1.6, Places.height_at(at.x, at.z - 0.8) - Places.height_at(at.x, at.z + 0.8)).normalized()
	var flat := Basis(Quaternion(Vector3.UP, slope))
	crate.basis = flat * Basis(Vector3.UP, id * 1.7) * Basis(Vector3.BACK, LEANS)
	crate.position.y = -0.06
	add_child(crate)
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Meshes.CRATE_SIZE
	shape.shape = box
	shape.position.y = Meshes.CRATE_SIZE.y * 0.5
	body.add_child(shape)
	crate.add_child(body)
	_cloth = Cargo.new()
	add_child(_cloth)


## The canopy follows the ground, and is laid out bit by bit.
func tick(delta: float) -> bool:
	if _step < Cargo.chute_steps():
		_cloth.build_chute(_step, func(spot: Vector3) -> float: return Places.height_at(position.x + spot.x, position.z + spot.z) - position.y)
		_step += 1
	if open:
		left -= delta
	return left > 0.0


func break_open() -> void:
	open = true
	Meshes.open_lid(crate)

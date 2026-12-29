extends "res://scripts/world_gen/interactive_props/shootable_light.gd"
## The lamp on a power pole: the shootable streetlamp's glass, glow, shot test and mending, on an
## arm that reaches out from a wooden pole over the verge. The pole itself belongs to
## power_pole_network.gd.

const Post := Meshes.Lamp.STREET
## From the pole's foot to where this lamp's own space begins: out towards the road, and up.
const OUT := 1.6
const UP := 1.55
const LIT := 2.6  # emission_energy_multiplier at midnight.

const CAN := Color("8b979c")
const CREAM := Color("e8d7ae")

static var _bulb: StandardMaterial3D
static var _arm: Mesh


## `at` is the foot of the pole and `towards` the way to the road, level.
func hang(at: Vector3, towards: Vector3) -> void:
	setup(Post, &"roadside", at + towards * OUT + Vector3.UP * UP, atan2(towards.x, towards.z))
	name = "PoleLamp"
	if _bulb == null:
		_bulb = StandardMaterial3D.new()
		_bulb.albedo_color = Color("fff1cc")
		_bulb.emission_enabled = true
		_bulb.emission = Color("ffcf7a")
	# Its own steel pole goes, and an arm from the wooden one takes its place.
	get_child(0).free()
	_pole.free()
	_pole = null
	var arm := MeshInstance3D.new()
	arm.name = "Arm"
	arm.mesh = _arm_mesh()
	arm.material_override = Meshes.paint()
	arm.visibility_range_end = SEEN_FROM
	add_child(arm)
	_lens.material_override = _bulb
	# The pool lies on the ground, which is further down than for a lamp on its own foot.
	_pool.position.y = 0.2 - UP


func ground(_at: Vector3, _up: Vector3) -> void:
	position = spot
	grounded = true
	visible = true
	_head.disabled = false


## Weapons look through the group "barrels" at every shot, so only the lamps near enough join it.
func reachable(near: bool) -> void:
	var listed := is_in_group("barrels")
	if near and not broken and not listed:
		add_to_group("barrels")
	elif not near and listed:
		remove_from_group("barrels")


func pole() -> StaticBody3D:
	return null


## Where the light comes out, in the parent's space.
func head() -> Vector3:
	return transform * Meshes.LENS_AT[Post]


func _lit_glass() -> StandardMaterial3D:
	return _bulb


static func shine(power: float) -> void:
	if _bulb:
		_bulb.emission_energy_multiplier = lerpf(0.0, LIT, power)


static func _arm_mesh() -> Mesh:
	if _arm:
		return _arm
	var kit := preload("res://scripts/map_kit.gd").new()
	kit.ground_shade = false
	var head_at := Meshes.HEAD_AT[Post]
	var from := Vector3(0, head_at.y - 0.1, -OUT)
	var knee := Vector3(0, head_at.y + 0.3, 0.1)
	var to := Vector3(0, head_at.y + 0.12, 1.0)
	kit.tube(from, knee, 0.05, Meshes.SLATE, 10)
	kit.tube(knee, to, 0.05, Meshes.SLATE, 10)
	kit.tube(Vector3(0, head_at.y - 0.75, -OUT), from.lerp(knee, 0.6), 0.025, Meshes.STEEL, 8)
	for y: float in [-0.75, -0.1]:
		kit.box(Vector3(0, head_at.y + y, -OUT + 0.02), Vector3(0.36, 0.14, 0.36), Meshes.SLATE, Basis.IDENTITY, 0.02)
	kit.box(head_at + Vector3(0, 0.11, 0), Vector3(0.44, 0.13, 0.84), Meshes.SLATE, Basis.IDENTITY, 0.05)
	kit.box(head_at + Vector3(0, 0.01, 0), Vector3(0.58, 0.13, 1.0), Meshes.SLATE, Basis.IDENTITY, 0.04)
	kit.box(head_at + Vector3(0, -0.055, 0), Vector3(0.61, 0.035, 1.03), Meshes.YELLOW, Basis.IDENTITY, 0.0)
	# The transformer that feeds it: a can with cooling fins in two straps on the pole, two
	# bushings with leads up to the wires, and a third lead down to the lamp.
	var can := Vector3(0.43, 6.35 - UP, -OUT)
	kit.tube(can, can + Vector3.UP * 0.86, 0.25, CAN, 14)
	kit.tube(can + Vector3.UP * 0.86, can + Vector3.UP * 0.96, 0.27, CAN, 14, 0.12)
	for k in 5:
		var turn := Basis(Vector3.UP, (k - 2) * 0.5)
		kit.box(can + Vector3.UP * 0.42 + turn * Vector3(0.28, 0, 0), Vector3(0.1, 0.6, 0.025), CAN, turn, 0.0)
	for y: float in [0.16, 0.68]:
		kit.box(Vector3(0.12, can.y + y, -OUT), Vector3(0.4, 0.07, 0.1), Meshes.SLATE, Basis.IDENTITY, 0.0)
	for z: float in [-0.1, 0.1]:
		var bushing := can + Vector3(0.02, 0.9, z)
		kit.tube(bushing, bushing + Vector3.UP * 0.2, 0.045, CREAM, 8, 0.025)
		kit.tube(bushing + Vector3.UP * 0.2, Vector3(0.45 * signf(z) + 0.3, 7.8 - UP, -OUT + z), 0.014, Meshes.SLATE, 5)
	kit.tube(can + Vector3(0, 0.3, 0.24), from.lerp(knee, 0.3) + Vector3.UP * 0.04, 0.014, Meshes.SLATE, 5)
	var holder := Node3D.new()
	_arm = kit.commit(holder, null)["main"].mesh
	holder.free()
	return _arm

extends Node3D
## A pump island that works: beside it any vehicle can be filled up and put right. The pumps
## that belong to a place's own gas station can be served from here too, as extra bays.

const Meshes := preload("res://scripts/world_gen/interactive_props/prop_meshes.gd")

## How far a vehicle's middle may be from the pump, and a player on foot.
const VEHICLE_REACH := 5.5
const HELICOPTER_REACH := 10.5  # The rotor has to stay clear of the canopy.
const WALK_REACH := 3.4
const PUMP := AABB(Vector3(-0.6, 0.1, -0.45), Vector3(1.2, 1.95, 0.9))
const MOST_SPEED := 6.0  # Metres a second, driving up.
const SEEN_FROM := 260.0
const TIPPED := 0.55  # Up is less upright than this: it is lying on its side or its roof.

var pad := &""
var spot := Vector3.ZERO
var yaw := 0.0
var grounded := false
## Other pumps served from here, in world metres.
var bays: Array[Vector3] = []

var _body: StaticBody3D

static var _lit: StandardMaterial3D


func setup(place: StringName, at: Vector3, facing: float, more: Array[Vector3] = []) -> void:
	name = "GasPumpStation"
	pad = place
	spot = at
	yaw = facing
	bays = more
	position = at
	rotation.y = facing
	visible = false
	if _lit == null:
		_lit = Meshes.glow()
	for part: Array in [[Meshes.pump(), Meshes.paint()], [Meshes.pump_glow(), _lit]]:
		var piece := MeshInstance3D.new()
		piece.mesh = part[0]
		piece.material_override = part[1]
		piece.visibility_range_end = SEEN_FROM
		add_child(piece)


## Lit signs are only pale by day.
static func shine(power: float) -> void:
	if _lit:
		var bright := lerpf(0.8, 1.0, power)
		_lit.albedo_color = Color(bright, bright, bright)


func ground(at: Vector3, up: Vector3) -> void:
	position = at
	var side := up.cross(Basis(Vector3.UP, yaw).z).normalized()
	basis = Basis(side, up, side.cross(up))
	grounded = true
	visible = true
	_body = StaticBody3D.new()
	_body.name = "PumpSteel"
	_body.set_meta(&"surface", "metal")
	# The island, the pump, the two posts, and the roof with its sign.
	for part: Array in [[Vector3(0, 0.08, 0), Vector3(3.3, 0.16, 1.3)], [Vector3(0, 1.08, 0), Vector3(1.12, 1.86, 0.66)],
			[Vector3(-1.05, 1.55, 0), Vector3(0.18, 2.9, 0.18)], [Vector3(1.05, 1.55, 0), Vector3(0.18, 2.9, 0.18)],
			[Vector3(-1.4, 0.55, 0), Vector3(0.2, 0.8, 1.04)], [Vector3(1.4, 0.55, 0), Vector3(0.2, 0.8, 1.04)],
			[Vector3(0, 3.1, 0), Vector3(3.3, 0.28, 1.9)], [Vector3(0, 3.8, 0), Vector3(2.04, 0.76, 0.26)]]:
		var shape := CollisionShape3D.new()
		var block := BoxShape3D.new()
		block.size = part[1]
		shape.shape = block
		shape.position = part[0]
		_body.add_child(shape)
	add_child(_body)


func solid() -> StaticBody3D:
	return _body


## How far a place in the world is from the nearest pump here, on the level.
func gap_to(at: Vector3) -> float:
	var best := INF
	for bay: Vector3 in [position] + bays:
		if absf(bay.y - at.y) < 3.0:
			best = minf(best, Vector2(bay.x - at.x, bay.z - at.z).length())
	return best


## The nearest of the pumps here, in world metres.
func nearest(at: Vector3) -> Vector3:
	var best := position
	for bay in bays:
		if bay.distance_squared_to(at) < best.distance_squared_to(at):
			best = bay
	return best


static func reach_for(vehicle: Node3D) -> float:
	return HELICOPTER_REACH if vehicle.is_in_group("aircraft") else VEHICLE_REACH


## Whether this vehicle, standing here in world metres, can be served.
func serves(vehicle: Node3D, at: Vector3) -> bool:
	# One that another player's game runs would be put back by its next message.
	if vehicle.is_in_group("aircraft") and not vehicle.grounded:
		return false
	return grounded and vehicle.get("following") != true and gap_to(at) <= reach_for(vehicle) and (vehicle.velocity as Vector3).length() <= MOST_SPEED


## Is there anything to do for it?
static func needs(vehicle: Node3D) -> bool:
	return float(vehicle.fuel) < 99.0 or float(vehicle.health) < 99.0 or float(vehicle.get("boost") if vehicle.get("boost") != null else 1.0) < 0.95 or is_tipped(vehicle)


static func is_tipped(vehicle: Node3D) -> bool:
	return vehicle.global_basis.y.normalized().dot(vehicle.up_way()) < TIPPED


## Fill the tank and the boost, mend the damage, and stand it up if it is lying on its side.
static func service(vehicle: Node3D) -> void:
	vehicle.add_fuel(100.0)
	vehicle.repair_vehicle(100.0)
	if vehicle.get("boost") != null:
		vehicle.boost = 1.0
		vehicle.boost_wait = 0.0
	if is_tipped(vehicle):
		var up: Vector3 = vehicle.up_way()
		vehicle.global_position += up * 0.6
		Boot.align_to_up(vehicle, up)
		vehicle.settle()

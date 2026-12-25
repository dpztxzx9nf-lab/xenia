extends Node3D
## The small-boat pontoon beside the Coastal Harbor quay: a gangway down from the quay, a low deck
## to board from, a pump that fills a boat's tank, and ladders up the tall piers for swimmers. It
## also draws the lone mooring posts of the coves. Lies over the zone, in world metres.

const Meshes := preload("res://scripts/water/marine_meshes.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")

## From the middle of the port's pad.
const DECK := {"x0": 14.1, "x1": 16.5, "z0": 341.4, "z1": 374.0, "top": 0.5}
const GANGWAY_TOP := Vector3(15.3, 3.59, 332.4)
const GANGWAY_END := Vector3(15.3, 0.52, 342.2)
const PUMP := Vector3(15.95, 0.5, 354.5)
const PUMP_REACH := 9.5
const LAMPS: Array[Vector3] = [Vector3(14.35, 0.5, 342.2), Vector3(14.35, 0.5, 373.6)]

var pad: Dictionary
var _lamps: Array[StandardMaterial3D] = []
var _lights: Array[OmniLight3D] = []


func setup(zone: Node3D, coves: Array) -> void:
	name = "Marina"
	pad = zone.field.poi(&"kelp_bay_port")
	var k := Meshes.kit()
	var solid := StaticBody3D.new()
	solid.name = "Pontoon"
	solid.add_to_group(&"step_wood")
	add_child(solid)
	var middle := Vector3((DECK["x0"] + DECK["x1"]) * 0.5, 0, (DECK["z0"] + DECK["z1"]) * 0.5)
	var size := Vector3(DECK["x1"] - DECK["x0"], 0.42, DECK["z1"] - DECK["z0"])
	var top: float = DECK["top"]
	# Floats, frame, then the planks across.
	for z in range(int(DECK["z0"]) + 2, int(DECK["z1"]), 4):
		k.box(Vector3(middle.x, 0.02, z), Vector3(size.x - 0.3, 0.55, 2.4), Color("3D6E8F"), Basis.IDENTITY, 0.08)
	for x: float in [DECK["x0"] + 0.08, DECK["x1"] - 0.08]:
		k.box(Vector3(x, top - 0.13, middle.z), Vector3(0.16, 0.24, size.z), Meshes.TIMBER_DARK, Basis.IDENTITY, 0.03)
	var planks := int(size.z / 0.34)
	for i in planks:
		k.box(Vector3(middle.x, top - 0.035, DECK["z0"] + 0.17 + i * size.z / planks), Vector3(size.x + 0.08, 0.07, 0.30), Meshes.TIMBER if i % 5 else Meshes.TIMBER.darkened(0.12), Basis.IDENTITY, 0.012)
	_block(solid, Vector3(middle.x, top - 0.21, middle.z), size + Vector3(0.08, 0, 0), Basis.IDENTITY)
	for spot: Vector2 in [Vector2(DECK["x0"] - 0.2, 346), Vector2(DECK["x1"] + 0.2, 352), Vector2(DECK["x0"] - 0.2, 364), Vector2(DECK["x1"] + 0.2, 373)]:
		k.tube(Vector3(spot.x, -7.0, spot.y), Vector3(spot.x, 2.0, spot.y), 0.17, Meshes.TIMBER_DARK, 12)
		k.tube(Vector3(spot.x, 2.0, spot.y), Vector3(spot.x, 2.10, spot.y), 0.20, Meshes.CREAM, 12)
		_block(solid, Vector3(spot.x, -2.5, spot.y), Vector3(0.32, 9.2, 0.32), Basis.IDENTITY)
	for z: float in [345.2, 349.8, 356.8, 361.4]:
		for x: float in [DECK["x0"] + 0.22, DECK["x1"] - 0.22]:
			k.box(Vector3(x, top + 0.05, z), Vector3(0.14, 0.10, 0.12), Meshes.STEEL, Basis.IDENTITY, 0.02)
			k.tube(Vector3(x, top + 0.12, z - 0.17), Vector3(x, top + 0.12, z + 0.17), 0.035, Meshes.STEEL, 10)
	_gangway(k, solid)
	k.box(PUMP + Vector3(0, 0.02, 0), Vector3(0.9, 0.05, 0.8), Meshes.DARK, Basis.IDENTITY, 0.01)
	_block(solid, PUMP + Vector3(0, 0.8, 0), Vector3(0.44, 1.6, 0.58), Basis.IDENTITY)
	for at in LAMPS:
		k.tube(at, at + Vector3.UP * 2.5, 0.05, Meshes.STEEL, 10)
		k.box(at + Vector3.UP * 2.72, Vector3(0.24, 0.05, 0.24), Meshes.DARK, Basis.IDENTITY, 0.015)
		var glow := Meshes.lamp(Meshes.STERN_LAMP)
		var bulb := SphereMesh.new()
		bulb.radius = 0.11
		bulb.height = 0.22
		bulb.radial_segments = 14
		bulb.rings = 7
		Meshes.piece(self, bulb, "Lamp", 700.0, glow).position = _at(at + Vector3.UP * 2.6)
		_lamps.append(glow)
		var light := OmniLight3D.new()
		light.position = _at(at + Vector3.UP * 2.5)
		light.omni_range = 13.0
		light.light_color = Color("FFE3AE")
		light.light_energy = 1.6
		light.distance_fade_enabled = true
		light.distance_fade_begin = 90.0
		light.distance_fade_length = 30.0
		add_child(light)
		_lights.append(light)
	Meshes.piece(self, k.mesh(), "PontoonModel", 900.0).position = _at(Vector3.ZERO)
	var pump := Meshes.piece(self, Meshes.fuel_pump(), "FuelPump", 260.0)
	pump.position = _at(PUMP)
	pump.rotation.y = PI * 0.5
	solid.position = _at(Vector3.ZERO)
	for i in coves.size():
		_mooring(zone, i, coves[i])
	set_lamps(false)


func _at(local: Vector3) -> Vector3:
	return Vector3(pad["x"] + local.x, local.y, pad["z"] + local.z)


func pump_place() -> Vector3:
	return _at(PUMP)


func deck_place(along := 0.5) -> Vector3:
	return _at(Vector3((DECK["x0"] + DECK["x1"]) * 0.5, DECK["top"], lerpf(DECK["z0"], DECK["z1"], along)))


func set_lamps(on: bool) -> void:
	for glow in _lamps:
		Meshes.shut_off(glow, Meshes.STERN_LAMP, 1.0 if on else 0.0)
	for light in _lights:
		light.visible = on


func _gangway(k: Meshes.Kit, solid: StaticBody3D) -> void:
	var along := GANGWAY_END - GANGWAY_TOP
	var turn := Basis.looking_at(along.normalized(), Vector3.UP)
	var middle := (GANGWAY_TOP + GANGWAY_END) * 0.5
	var long := along.length()
	k.box(middle - turn.y * 0.06, Vector3(1.7, 0.12, long), Meshes.STEEL, turn, 0.02)
	for i in 14:
		k.box(GANGWAY_TOP + along * ((i + 0.5) / 14.0) + turn.y * 0.012, Vector3(1.5, 0.03, 0.09), Meshes.TIMBER_DARK, turn, 0.008)
	_block(solid, middle - turn.y * 0.06, Vector3(1.7, 0.12, long), turn)
	for x: float in [-0.82, 0.82]:
		for part: float in [0.02, 0.26, 0.5, 0.74, 0.98]:
			var foot := GANGWAY_TOP + along * part + turn.x * x
			k.tube(foot, foot + Vector3.UP * 1.0, 0.03, Meshes.CREAM, 8)
		k.tube(GANGWAY_TOP + along * 0.02 + turn.x * x + Vector3.UP, GANGWAY_TOP + along * 0.98 + turn.x * x + Vector3.UP, 0.035, Meshes.YELLOW, 10)
		_block(solid, middle + turn.x * x + Vector3.UP * 0.5, Vector3(0.08, 1.0, long * 0.98), turn)


## A post in the shallows with a line around it, beside a boat that lies on its own.
func _mooring(zone: Node3D, i: int, cove: Array) -> void:
	var yaw: float = cove[2]
	var spot := Vector2(cove[0], cove[1]) + Vector2(-cos(yaw), sin(yaw)) * 1.75
	var bed: float = zone.field.height_at(spot.x, spot.y)
	var k := Meshes.kit()
	k.tube(Vector3(0, bed - 0.8, 0), Vector3(0, 1.35, 0), 0.14, Meshes.TIMBER_DARK, 12)
	k.tube(Vector3(0, 1.35, 0), Vector3(0, 1.45, 0), 0.17, Meshes.CREAM, 12)
	for y: float in [0.72, 0.79, 0.86]:
		k.tube(Vector3(0, y, 0), Vector3(0, y + 0.055, 0), 0.165, Meshes.YELLOW, 12)
	Meshes.piece(self, k.mesh(), "Mooring%d" % i, 420.0).position = Vector3(spot.x, 0, spot.y)
	var post := StaticBody3D.new()
	post.name = "MooringSolid%d" % i
	post.position = Vector3(spot.x, 0, spot.y)
	_block(post, Vector3(0, (bed + 1.4) * 0.5, 0), Vector3(0.26, 1.4 - bed, 0.26), Basis.IDENTITY)
	add_child(post)


static func _block(into: StaticBody3D, at: Vector3, size: Vector3, turn: Basis) -> void:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.transform = Transform3D(turn, at)
	into.add_child(shape)


## Ways up onto the tall piers. They belong to the landmarks, which offer the climb on land too.
func hang_ladders(landmarks: Node3D) -> Array[Node3D]:
	var made: Array[Node3D] = []
	# [name, x, z, which way a climber looks away from the wall, the height of the deck]
	for row: Array in [[&"main_pier", -15.95, 410.0, Vector3.RIGHT], [&"main_pier_west", -24.05, 372.0, Vector3.LEFT], [&"small_pier", 40.45, 370.0, Vector3.RIGHT], [&"harbor_quay", 26.0, 332.05, Vector3.BACK]]:
		var out: Vector3 = row[3]
		var foot := Transform3D(Basis(Vector3.UP.cross(out), Vector3.UP, out), _at(Vector3(row[1], -1.1, row[2])))
		made.append(landmarks.add_ladder(StringName("water_" + String(row[0])), foot, 4.6, Vector3(0, 4.62, -1.1)))
	return made

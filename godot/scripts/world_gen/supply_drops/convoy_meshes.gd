extends RefCounted
## The shapes of a highway convoy ambush: an armored supply truck that will not drive again, and the
## burnt-out pickup that rode with it. Each is drawn once and shared. No outlines.

const Kit := preload("res://scripts/vehicles/vehicle_mesh.gd")
const Pickup := preload("res://scripts/vehicles/pickup_model.gd")
const WorldStyle := preload("res://scripts/world_gen/surfaces/world_style.gd")

const PLATE := Color("66717A")
const PLATE_DEEP := Color("4B555D")
const TAN := Color("C4A15A")
const CHARCOAL := Color("2B2E30")
const STEEL := Color("8A939C")
const BARE := Color("AEB4B8")  # Where paint is chipped off.
const RUBBER := Color("24221F")
const GLASS := Color("26323C")
const CRAZED := Color("8FA3AD")
const LINER := Color("3A4148")
const GREEN := Color("66713F")
const GREEN_DEEP := Color("4C5530")
const WEB := Color("DB6420")
const SOOT := Color("221E1B")
const ASH := Color("5B5550")
const RUST := Color("8A4A28")

## Down on its two flat tyres, on the side of the wreck.
const LEAN := Vector3(0.012, 0.0, -0.045)
const DOOR_WIDE := 1.05
const DOOR_LOW := 0.86
const DOOR_HIGH := 2.13
const DOOR_AT := -2.8
const OPEN_AT := deg_to_rad(112.0)
const WHEEL := 0.5

static var _shapes: Dictionary[StringName, Mesh] = {}
static var _coat: ShaderMaterial


## Its cab is at +z. "DoorL" and "DoorR" turn about their hinges, over a bay full of crates.
static func truck() -> Node3D:
	var root := Node3D.new()
	root.name = "ArmoredTruck"
	root.add_child(_piece(&"Body", _draw_truck))
	for side: float in [-1.0, 1.0]:
		var door := _piece(&"DoorL" if side < 0.0 else &"DoorR", _draw_door.bind(side))
		door.transform = _leaning() * Transform3D(Basis.IDENTITY, Vector3(side * (DOOR_WIDE + 0.02), 0, DOOR_AT))
		root.add_child(door)
	return root


## Throws both cargo doors wide open.
static func open_doors(of: Node3D) -> void:
	for side: float in [-1.0, 1.0]:
		var door := of.get_node_or_null("DoorL" if side < 0.0 else "DoorR") as Node3D
		if door == null:
			continue
		var shut := door.basis
		var turn := func(part: float) -> void: door.basis = shut * Basis(Vector3.UP, -side * OPEN_AT * part)
		if door.is_inside_tree():
			door.create_tween().tween_method(turn, 0.0, 1.0, 0.7 + 0.12 * side).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		else:
			turn.call(1.0)


## Lies on its side: turned so, its left wheels and door are on the ground.
static func escort() -> Node3D:
	var root := Node3D.new()
	root.name = "EscortWreck"
	root.rotation_degrees = Vector3(0, 18, 82)
	root.add_child(_piece(&"Escort", _draw_escort))
	return root


static func _piece(named: StringName, draw: Callable) -> MeshInstance3D:
	if not _shapes.has(named):
		var kit := Kit.new()
		draw.call(kit)
		_shapes[named] = kit.mesh()
	if _coat == null:
		_coat = WorldStyle.loose(0.74)
	var piece := MeshInstance3D.new()
	piece.name = named
	piece.mesh = _shapes[named]
	piece.material_override = _coat
	return piece


# The truck

static func _leaning() -> Transform3D:
	return Transform3D(Basis.from_euler(LEAN), Vector3(0, -0.03, 0))


static func _draw_truck(kit: Kit) -> void:
	kit.frame = _leaning()
	_chassis(kit)
	_bay(kit)
	_cab(kit)
	_nose(kit)
	_hits(kit)
	kit.frame = Transform3D.IDENTITY
	_wheels(kit)
	_scorch(kit)


static func _chassis(kit: Kit) -> void:
	for side: float in [-1.0, 1.0]:
		kit.box(Vector3(side * 0.45, 0.68, 0), Vector3(0.12, 0.18, 5.3), CHARCOAL, Basis.IDENTITY, 0.02)
		# A fuel tank and a locker between the wheels, with a step under the cab door.
		kit.shell(Transform3D(Basis.IDENTITY, Vector3(side * 0.93, 0.55, -0.42)), [[-0.55, 0.16, 0.15], [-0.52, 0.19, 0.18], [0.52, 0.19, 0.18], [0.55, 0.16, 0.15]], PLATE_DEEP, 5.0)
		for z: float in [-0.75, -0.1]:
			kit.box(Vector3(side * 0.93, 0.55, z), Vector3(0.40, 0.38, 0.05), STEEL, Basis.IDENTITY, 0.012)
		kit.box(Vector3(side * 1.02, 0.46, 0.98), Vector3(0.26, 0.05, 0.62), CHARCOAL, Basis.IDENTITY, 0.012)
		for z: float in [0.74, 1.22]:
			kit.box(Vector3(side * 0.98, 0.58, z), Vector3(0.05, 0.26, 0.05), CHARCOAL, Basis.IDENTITY, 0.0)
		# Mud flaps.
		kit.box(Vector3(side * 0.98, 0.46, -2.38), Vector3(0.36, 0.5, 0.025), RUBBER, Basis(Vector3.RIGHT, 0.06), 0.0)
	for z: float in [-1.75, 2.05]:
		kit.tube(Vector3(-0.9, 0.5, z), Vector3(0.9, 0.5, z), 0.075, CHARCOAL, 12)
		kit.pillow(Vector3(0.1, 0.5, z), Vector3(0.42, 0.36, 0.36), CHARCOAL)
	kit.tube(Vector3(0.1, 0.52, -1.7), Vector3(0.1, 0.62, 1.4), 0.045, STEEL, 10)
	# The rear bumper is a step.
	kit.box(Vector3(0, 0.56, -2.8), Vector3(2.2, 0.12, 0.2), CHARCOAL, Basis.IDENTITY, 0.02)
	for side: float in [-1.0, 1.0]:
		kit.box(Vector3(side * 0.6, 0.64, -2.78), Vector3(0.1, 0.12, 0.1), CHARCOAL, Basis.IDENTITY, 0.0)
		kit.box(Vector3(side * 0.9, 0.56, -2.905), Vector3(0.24, 0.07, 0.02), Color("6E1420"), Basis.IDENTITY, 0.0)


## The armored box on its back, and what is in it.
static func _bay(kit: Kit) -> void:
	kit.box(Vector3(0, 0.81, -1.09), Vector3(2.34, 0.1, 3.44), PLATE_DEEP, Basis.IDENTITY, 0.02)
	kit.box(Vector3(0, 2.21, -1.09), Vector3(2.36, 0.09, 3.46), PLATE, Basis.IDENTITY, 0.025)
	kit.box(Vector3(0, 1.5, 0.6), Vector3(2.3, 1.4, 0.06), PLATE, Basis.IDENTITY, 0.02)
	for side: float in [-1.0, 1.0]:
		kit.box(Vector3(side * 1.14, 1.51, -1.09), Vector3(0.07, 1.36, 3.44), PLATE, Basis.IDENTITY, 0.02)
		kit.box(Vector3(side * 1.095, 1.51, -1.09), Vector3(0.02, 1.3, 3.36), LINER, Basis.IDENTITY, 0.0)
		# Three bolted plates down each side, with a firing slot in the outer two.
		for i in 3:
			var z := -2.21 + i * 1.12
			kit.box(Vector3(side * 1.185, 1.72, z), Vector3(0.045, 0.78, 1.04), PLATE, Basis.IDENTITY, 0.018)
			kit.box(Vector3(side * 1.185, 1.03, z), Vector3(0.045, 0.34, 1.04), PLATE_DEEP, Basis.IDENTITY, 0.018)
			for x: float in [-0.44, 0.44]:
				for y: float in [0.92, 1.14, 1.41, 2.03]:
					kit.tube(Vector3(side * 1.2, y, z + x), Vector3(side * 1.22, y, z + x), 0.022, PLATE_DEEP, 6)
			if i != 1:
				kit.box(Vector3(side * 1.215, 1.86, z), Vector3(0.03, 0.2, 0.46), CHARCOAL, Basis.IDENTITY, 0.0)
				kit.box(Vector3(side * 1.225, 1.86, z), Vector3(0.025, 0.11, 0.36), GLASS, Basis.IDENTITY, 0.0)
		kit.box(Vector3(side * 1.195, 1.27, -1.09), Vector3(0.05, 0.1, 3.4), TAN, Basis.IDENTITY, 0.01)
		# The frame the doors shut into.
		kit.box(Vector3(side * 1.13, 1.5, -2.79), Vector3(0.1, 1.44, 0.12), PLATE_DEEP, Basis.IDENTITY, 0.02)
		# Rails along the roof.
		kit.pipe([Vector3(side * 0.98, 2.24, -2.6), Vector3(side * 0.98, 2.29, -2.52), Vector3(side * 0.98, 2.29, 0.3), Vector3(side * 0.98, 2.24, 0.38)], 0.02, CHARCOAL, false, 8)
	kit.box(Vector3(0, 2.19, -2.79), Vector3(2.3, 0.11, 0.12), PLATE_DEEP, Basis.IDENTITY, 0.02)
	kit.box(Vector3(0, 2.265, -0.7), Vector3(0.72, 0.05, 0.72), PLATE_DEEP, Basis.IDENTITY, 0.02)
	kit.tube(Vector3(-0.2, 2.3, -0.92), Vector3(0.2, 2.3, -0.92), 0.018, STEEL, 8)
	# Crates and sacks, stacked to the doors and strapped.
	for load: Array in [
			[Vector3(-0.54, 1.13, -2.3), Vector3(0.98, 0.52, 0.76), GREEN], [Vector3(0.52, 1.06, -2.28), Vector3(0.94, 0.38, 0.72), PLATE_DEEP],
			[Vector3(0.5, 1.45, -2.26), Vector3(0.88, 0.4, 0.68), GREEN], [Vector3(-0.6, 1.6, -2.28), Vector3(0.8, 0.4, 0.66), TAN.darkened(0.12)]]:
		var at: Vector3 = load[0]
		var size: Vector3 = load[1]
		var tone: Color = load[2]
		kit.box(at, size, tone, Basis.IDENTITY, 0.025)
		kit.box(at + Vector3(0, size.y * 0.5 - 0.07, 0), size * Vector3(1, 0, 1) + Vector3(0.03, 0.05, 0.03), tone.darkened(0.2), Basis.IDENTITY, 0.0)
		for x: float in [-0.3, 0.3]:
			kit.box(at + Vector3(x * size.x, 0, -size.z * 0.5 - 0.012), Vector3(0.07, size.y, 0.02), WEB, Basis.IDENTITY, 0.0)
		kit.box(at + Vector3(0, -0.02, -size.z * 0.5 - 0.02), Vector3(0.16, 0.06, 0.04), CHARCOAL, Basis.IDENTITY, 0.0)
	kit.box(Vector3(0, 1.5, -1.86), Vector3(2.16, 1.3, 0.04), CHARCOAL.darkened(0.3), Basis.IDENTITY, 0.0)


## About its hinge. The left door reaches to +x, the right one to -x.
static func _draw_door(kit: Kit, side: float) -> void:
	var middle := -side * DOOR_WIDE * 0.5
	var y := (DOOR_LOW + DOOR_HIGH) * 0.5
	kit.box(Vector3(middle, y, 0), Vector3(DOOR_WIDE - 0.01, DOOR_HIGH - DOOR_LOW, 0.07), PLATE, Basis.IDENTITY, 0.02)
	kit.box(Vector3(middle, y, 0.038), Vector3(DOOR_WIDE - 0.12, 1.12, 0.02), LINER, Basis.IDENTITY, 0.0)
	kit.box(Vector3(middle, 1.12, -0.045), Vector3(0.82, 0.36, 0.03), PLATE_DEEP, Basis.IDENTITY, 0.0)
	kit.box(Vector3(middle, 1.37, -0.043), Vector3(DOOR_WIDE - 0.03, 0.1, 0.02), TAN, Basis.IDENTITY, 0.0)
	kit.box(Vector3(middle, 1.78, -0.045), Vector3(0.5, 0.3, 0.03), CHARCOAL, Basis.IDENTITY, 0.0)
	kit.box(Vector3(middle, 1.78, -0.06), Vector3(0.4, 0.2, 0.02), GLASS, Basis.IDENTITY, 0.0)
	for h: float in [1.02, 1.5, 1.98]:
		kit.tube(Vector3(0, h - 0.07, -0.05), Vector3(0, h + 0.07, -0.05), 0.028, STEEL, 10)
		kit.box(Vector3(-side * 0.12, h, -0.045), Vector3(0.2, 0.06, 0.025), STEEL, Basis.IDENTITY, 0.0)
	# The locking bar, top to bottom, with its handle.
	var bar := -side * (DOOR_WIDE - 0.13)
	kit.tube(Vector3(bar, DOOR_LOW + 0.02, -0.07), Vector3(bar, DOOR_HIGH - 0.02, -0.07), 0.018, STEEL, 8)
	for h: float in [0.95, 1.6, 2.05]:
		kit.box(Vector3(bar, h, -0.055), Vector3(0.08, 0.05, 0.05), CHARCOAL, Basis.IDENTITY, 0.0)
	kit.tube(Vector3(bar, 1.27, -0.09), Vector3(bar + side * 0.26, 1.25, -0.1), 0.016, STEEL, 8)


static func _cab(kit: Kit) -> void:
	# [z, y, half width], round the side of the cab.
	_hull(kit, [Vector3(0.66, 0.74, 1.1), Vector3(1.42, 0.74, 1.1), Vector3(1.9, 1.14, 1.1), Vector3(1.94, 1.42, 1.1), Vector3(1.56, 2.14, 1.0), Vector3(0.66, 2.2, 1.0)], PLATE)
	# The windscreen: two thick panes in a bolted frame. One is crazed by shots.
	var foot := Vector3(0, 1.42, 1.94)
	var head := Vector3(0, 2.14, 1.56)
	var out := (head - foot).normalized().cross(Vector3.LEFT)
	var tilt := Basis(Vector3.RIGHT, (head - foot).normalized(), Vector3.RIGHT.cross((head - foot).normalized()))
	var face := (foot + head) * 0.5
	kit.box(face, Vector3(1.92, 0.7, 0.05), CHARCOAL, tilt, 0.015)
	for side: float in [-1.0, 1.0]:
		var pane := face + tilt * Vector3(side * 0.47, 0, 0.028)
		kit.box(pane, Vector3(0.84, 0.54, 0.02), GLASS, tilt, 0.0)
		if side > 0.0:
			_craze(kit, pane + tilt * Vector3(-0.1, 0.06, 0.012), tilt, 0.26)
	for side: float in [-1.0, 1.0]:
		# The door, its handle, and an armored window that follows the lean of the cab.
		kit.box(Vector3(side * 1.11, 1.1, 1.06), Vector3(0.05, 0.6, 0.66), PLATE, Basis.IDENTITY, 0.018)
		kit.box(Vector3(side * 1.115, 1.27, 1.06), Vector3(0.05, 0.1, 0.68), TAN, Basis.IDENTITY, 0.01)
		kit.box(Vector3(side * 1.145, 1.13, 0.84), Vector3(0.03, 0.04, 0.16), CHARCOAL, Basis.IDENTITY, 0.0)
		var lean := Basis(Vector3.BACK, side * 0.135)
		kit.box(Vector3(side * 1.055, 1.77, 1.06), Vector3(0.05, 0.58, 0.68), PLATE, lean, 0.018)
		kit.box(Vector3(side * 1.082, 1.78, 1.06), Vector3(0.02, 0.4, 0.5), CHARCOAL, lean, 0.0)
		kit.box(Vector3(side * 1.09, 1.78, 1.06), Vector3(0.02, 0.3, 0.4), GLASS, lean, 0.0)
		# Mirrors. One hangs by its arm.
		var drop := 0.0 if side < 0.0 else 0.9
		kit.tube(Vector3(side * 1.05, 1.5, 1.5), Vector3(side * 1.19, 1.56 - drop * 0.12, 1.54), 0.016, CHARCOAL, 8)
		kit.box(Vector3(side * 1.19, 1.66 - drop * 0.24, 1.55), Vector3(0.09, 0.26, 0.14), CHARCOAL, Basis(Vector3.RIGHT, drop), 0.02)
	# A dead beacon and a snapped aerial.
	kit.box(Vector3(0, 2.2, 1.15), Vector3(0.9, 0.05, 0.2), CHARCOAL, Basis.IDENTITY, 0.0)
	for x: float in [-0.3, 0.0, 0.3]:
		kit.box(Vector3(x, 2.245, 1.15), Vector3(0.24, 0.07, 0.16), Color("8A5A22") if x != 0.3 else CHARCOAL, Basis.IDENTITY, 0.015)
	kit.pipe([Vector3(-0.85, 2.18, 0.8), Vector3(-0.85, 2.3, 0.8), Vector3(-0.98, 2.27, 0.62)], 0.01, CHARCOAL, false, 6)


## The engine, open to the sky under a hood that was blown up off its latch.
static func _nose(kit: Kit) -> void:
	for side: float in [-1.0, 1.0]:
		kit.box(Vector3(side * 0.7, 1.06, 2.32), Vector3(0.07, 0.6, 0.92), PLATE, Basis.IDENTITY, 0.02)
		# Flat armored wings over the wheels.
		kit.box(Vector3(side * 0.95, 1.19, 2.12), Vector3(0.44, 0.06, 1.0), PLATE, Basis.IDENTITY, 0.02)
		kit.box(Vector3(side * 0.95, 1.06, 2.69), Vector3(0.44, 0.06, 0.34), PLATE, Basis(Vector3.RIGHT, 0.85), 0.02)
		kit.box(Vector3(side * 1.155, 1.13, 2.12), Vector3(0.03, 0.12, 1.0), PLATE_DEEP, Basis.IDENTITY, 0.0)
		# Lamps in cages. The one by the crumpled corner is gone.
		kit.box(Vector3(side * 0.56, 1.03, 2.79), Vector3(0.26, 0.26, 0.1), CHARCOAL, Basis.IDENTITY, 0.02)
		if side < 0.0:
			kit.tube(Vector3(side * 0.56, 1.03, 2.82), Vector3(side * 0.56, 1.03, 2.855), 0.095, Color("B9BDB8"), 16)
		for y: float in [0.97, 1.09]:
			kit.tube(Vector3(side * 0.56 - 0.12, y, 2.87), Vector3(side * 0.56 + 0.12, y, 2.87), 0.01, CHARCOAL, 6)
	kit.box(Vector3(0, 0.82, 2.3), Vector3(1.34, 0.06, 0.9), CHARCOAL, Basis.IDENTITY, 0.0)
	kit.box(Vector3(0, 1.03, 2.77), Vector3(1.36, 0.56, 0.06), PLATE_DEEP, Basis.IDENTITY, 0.02)
	for i in 5:
		kit.box(Vector3(0, 0.88 + i * 0.075, 2.805), Vector3(0.78, 0.035, 0.05), CHARCOAL, Basis(Vector3.RIGHT, 0.4), 0.0)
	# The block, its covers, the radiator and hoses.
	kit.box(Vector3(0, 1.04, 2.22), Vector3(0.5, 0.4, 0.66), CHARCOAL.lightened(0.08), Basis.IDENTITY, 0.03)
	for side: float in [-1.0, 1.0]:
		kit.box(Vector3(side * 0.19, 1.25, 2.22), Vector3(0.17, 0.1, 0.62), RUST.darkened(0.25), Basis(Vector3.BACK, -side * 0.4), 0.02)
		kit.pipe([Vector3(side * 0.32, 1.12, 1.98), Vector3(side * 0.44, 1.1, 2.1), Vector3(side * 0.44, 1.04, 2.5), Vector3(side * 0.3, 0.98, 2.62)], 0.04, STEEL.darkened(0.35))
	kit.tube(Vector3(0, 1.27, 2.2), Vector3(0, 1.36, 2.2), 0.17, STEEL.darkened(0.3), 16)
	kit.box(Vector3(0, 1.08, 2.66), Vector3(1.1, 0.42, 0.08), SOOT, Basis.IDENTITY, 0.0)
	# The hood, bent along its middle.
	var up := Basis(Vector3.RIGHT, -0.42)
	for half: Array in [[0.0, 0.42], [0.42, 0.44]]:
		var bend := up * Basis(Vector3.RIGHT, 0.0 if half[0] == 0.0 else 0.3)
		var from := Vector3(0, 1.46, 1.93) + up * Vector3(0, 0, half[0])
		kit.box(from + bend * Vector3(0, 0, half[1] * 0.5), Vector3(1.42, 0.05, half[1] + 0.02), PLATE, bend * Basis(Vector3.BACK, 0.04), 0.018)
		kit.box(from + bend * Vector3(0, 0.035, half[1] * 0.5), Vector3(0.5, 0.03, half[1] - 0.08), PLATE_DEEP, bend * Basis(Vector3.BACK, 0.04), 0.0)
	# A ram bumper with a push bar, pulled off its mount at one end.
	var torn := Basis(Vector3.BACK, -0.1) * Basis(Vector3.UP, 0.07)
	kit.box(Vector3(0.02, 0.64, 2.84), Vector3(2.24, 0.24, 0.14), CHARCOAL, torn, 0.03)
	for x: float in [-0.4, 0.4]:
		kit.box(Vector3(x, 0.86, 2.89) + torn * Vector3(0, 0, 0), Vector3(0.07, 0.5, 0.07), CHARCOAL, torn, 0.015)
		kit.pipe([Vector3(x * 1.7, 0.6, 2.9), Vector3(x * 1.7, 0.52, 2.96), Vector3(x * 1.9, 0.52, 2.96), Vector3(x * 1.9, 0.6, 2.9)], 0.018, WEB.darkened(0.2), false, 8)
	kit.tube(torn * Vector3(-0.46, 0, 0) + Vector3(0, 1.08, 2.9), torn * Vector3(0.46, 0, 0) + Vector3(0, 1.08, 2.9), 0.035, CHARCOAL, 10)


## Shots along both sides: bare metal round a dark dent.
static func _hits(kit: Kit) -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = 41
	for side: float in [-1.0, 1.0]:
		for burst: Array in [[-1.9, 1.62, 6], [0.02, 1.7, 5], [1.05, 1.02, 4]]:
			for i: int in burst[2]:
				var at := Vector3(side * (1.209 if burst[0] < 0.6 else 1.137), burst[1] + dice.randf_range(-0.2, 0.2), burst[0] + dice.randf_range(-0.42, 0.42) * (0.6 if burst[0] > 0.6 else 1.0))
				var wide := dice.randf_range(0.028, 0.042)
				kit.disc(at, Vector3.RIGHT * side, wide, BARE, 9)
				kit.disc(at + Vector3(side * 0.003, 0, 0), Vector3.RIGHT * side, wide * 0.55, SOOT, 8)


## Cracks run out from where a shot struck, joined by two rings.
static func _craze(kit: Kit, at: Vector3, turn: Basis, far: float) -> void:
	var tips: Array[Vector3] = []
	for i in 9:
		var angle := TAU * i / 9.0 + 0.3 * sin(i * 2.4)
		tips.append(Vector3(cos(angle), sin(angle) * 0.72, 0) * far * (0.75 + 0.25 * sin(i * 5.1)))
	for i in 9:
		_crack(kit, at, turn, Vector3.ZERO, tips[i])
		for ring: float in [0.35, 0.7]:
			_crack(kit, at, turn, tips[i] * ring, tips[(i + 1) % 9] * ring)
	kit.disc(at + turn.z * 0.004, turn.z, 0.035, CRAZED.lightened(0.3), 9)


static func _crack(kit: Kit, at: Vector3, turn: Basis, a: Vector3, b: Vector3) -> void:
	var wide := (b - a).normalized().cross(Vector3.BACK) * 0.004
	kit.quad(at + turn * (a - wide), at + turn * (a + wide), at + turn * (b + wide), at + turn * (b - wide), turn.z, CRAZED)


## The two at +x are flat, and splay out on the ground.
static func _wheels(kit: Kit) -> void:
	var maker := Pickup.new()
	maker._look = {"rim": PLATE_DEEP, "spoke": CHARCOAL, "cap": STEEL}
	for z: float in [-1.75, 2.05]:
		for side: float in [-1.0, 1.0]:
			var flat := side > 0.0
			var high := WHEEL * (0.84 if flat else 1.0)
			var turn := Basis(Vector3.UP, 0.0 if flat else PI)
			if z > 0.0:
				turn = Basis(Vector3.UP, 0.24) * turn
			if flat:
				turn = Basis.from_scale(Vector3(1.12, 0.84, 1.03)) * turn
			kit.frame = Transform3D(turn, Vector3(side * 0.95, high, z))
			maker._road_wheel(kit, WHEEL, 0.17, 0.58, 16, 0.03, 6)
	kit.frame = Transform3D.IDENTITY
	maker.free()


## Soot, deepest over the engine and thinning out up the cab.
static func _scorch(kit: Kit) -> void:
	var tints: PackedColorArray = kit._colors[kit.batch]
	var spots: PackedVector3Array = kit._verts[kit.batch]
	for i in tints.size():
		var away := (spots[i] - Vector3(0.35, 1.3, 2.35)) * Vector3(0.8, 0.8, 1.0)
		var burnt := 0.86 * (1.0 - smoothstep(0.25, 1.15, away.length()))
		tints[i] = tints[i].lerp(SOOT, burnt)
	kit._colors[kit.batch] = tints


## A flat-sided body across x, from its outline seen from the side: [z, y, half width], in order.
static func _hull(kit: Kit, outline: Array[Vector3], tint: Color, bevel := 0.03) -> void:
	var middle := Vector3.ZERO
	for p in outline:
		middle += p / outline.size()
	for side: float in [-1.0, 1.0]:
		var inner: Array[Vector3] = []
		var outer: Array[Vector3] = []
		for p in outline:
			var inward := Vector3(middle.x - p.x, middle.y - p.y, 0).normalized() * bevel * 1.4
			inner.append(Vector3(side * p.z, p.y + inward.y, p.x + inward.x))
			outer.append(Vector3(side * (p.z - bevel), p.y, p.x))
		for i in range(1, outline.size() - 1):
			kit._tri(inner[0], inner[i], inner[i + 1], ((inner[i] - inner[0]).cross(inner[i + 1] - inner[0]).normalized() * _way(inner, i, side)), tint)
		for i in outline.size():
			var k := (i + 1) % outline.size()
			var out := (outer[i] + outer[k]) * 0.5 - Vector3(0, middle.y, middle.x)
			kit.quad(outer[i], outer[k], inner[k], inner[i], out, tint)
	for i in outline.size():
		var a := outline[i]
		var b := outline[(i + 1) % outline.size()]
		var out := Vector3(0, (a.y + b.y) * 0.5 - middle.y, (a.x + b.x) * 0.5 - middle.x)
		kit.quad(Vector3(-a.z + bevel, a.y, a.x), Vector3(a.z - bevel, a.y, a.x), Vector3(b.z - bevel, b.y, b.x), Vector3(-b.z + bevel, b.y, b.x), out, tint)


static func _way(ring: Array[Vector3], i: int, side: float) -> float:
	return 1.0 if (ring[i] - ring[0]).cross(ring[i + 1] - ring[0]).x * side > 0.0 else -1.0


# The escort

const ESCORT_OFF := 0.86  # From its left side, which lies on the ground, to its middle.


## The same pickup players drive, burnt to the metal: no glass, no lamps, one wheel gone.
static func _draw_escort(kit: Kit) -> void:
	var maker := Pickup.new()
	maker._look = {"body": PLATE, "deep": PLATE_DEEP, "stripe": TAN, "seat": CHARCOAL, "seat_deep": SOOT, "rim": STEEL, "spoke": CHARCOAL, "cap": CHARCOAL}
	maker.variant = ""  # It carries nothing.
	kit.frame = Transform3D(Basis(Vector3.UP, PI), Vector3(ESCORT_OFF, 0, 0))
	maker._draw_body(kit)
	for at: Vector3 in [Vector3(-0.80, 0.45, -1.55), Vector3(0.80, 0.45, 1.5), Vector3(-0.80, 0.45, 1.5)]:
		var turn := Basis(Vector3.UP, 0.0 if at.x > 0.0 else PI)
		kit.frame = Transform3D(Basis(Vector3.UP, PI), Vector3(ESCORT_OFF, 0, 0)) * Transform3D(turn, at)
		maker._draw_tyre(kit, 0)
	for z: float in [-1.55, 1.5]:
		kit.frame = Transform3D(Basis(Vector3.UP, PI), Vector3(ESCORT_OFF, 0, 0))
		kit.tube(Vector3(-0.72, 0.46, z), Vector3(0.72, 0.46, z), 0.055, CHARCOAL, 10)
		kit.pillow(Vector3(0, 0.46, z), Vector3(0.34, 0.3, 0.3), CHARCOAL)
	kit.frame = Transform3D.IDENTITY
	maker.free()
	_burn(kit)


## Fire strips a car from the middle out: soot in the cab, rust beside it, paint left at the tail.
static func _burn(kit: Kit) -> void:
	var tints: PackedColorArray = kit._colors[kit.batch]
	var spots: PackedVector3Array = kit._verts[kit.batch]
	for i in tints.size():
		var at := spots[i]
		var tone := tints[i]
		var painted := smoothstep(0.32, 0.45, tone.get_luminance())
		var heat := 1.0 - smoothstep(0.5, 2.5, absf(at.z - 0.75))
		var metal := RUST.lerp(ASH, smoothstep(0.7, 1.0, heat) * 0.7)
		tints[i] = tone.lerp(metal, painted * smoothstep(0.08, 0.45, heat)).lerp(SOOT, (1.0 - painted) * 0.6 + 0.35 * heat * smoothstep(1.0, 1.7, at.y))
	kit._colors[kit.batch] = tints

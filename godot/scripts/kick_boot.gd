extends Node3D
## The boot that comes up in front of the first-person view during a kick: a work boot and the
## shin behind it. It is drawn with the hands, in metres from the eye.

const TROUSER := Color("2E3440")
const LEATHER := Color("4A3222")
const SOLE := Color("17181C")
const LACE := Color("C9B48A")

# [time, where the ankle is, how far the toes point up, in radians]
const KEYS := [
	[0.00, Vector3(0.10, -0.95, -0.15), 0.35],
	[0.20, Vector3(0.09, -0.50, -0.38), 0.95],
	[0.32, Vector3(0.05, -0.30, -0.86), 1.25],
	[0.50, Vector3(0.05, -0.31, -0.84), 1.22],
	[1.00, Vector3(0.11, -0.98, -0.20), 0.45],
]
const HIP := Vector3(0.12, -0.92, 0.10)

var _foot := Node3D.new()
var _shin: MeshInstance3D
var _cuff: MeshInstance3D


func _init() -> void:
	name = "KickBoot"
	add_child(_foot)
	# The foot points along -Z with the ankle at its origin and the sole below.
	_block(Vector3(0.0, -0.095, -0.075), Vector3(0.100, 0.028, 0.290), SOLE)
	_block(Vector3(0.0, -0.100, 0.045), Vector3(0.098, 0.038, 0.075), SOLE)
	for i in 5:
		_block(Vector3(0.0, -0.112, -0.200 + 0.040 * i), Vector3(0.092, 0.012, 0.018), SOLE)
	_ball(Vector3(0.0, -0.050, -0.140), Vector3(0.098, 0.082, 0.170), LEATHER)
	_ball(Vector3(0.0, -0.030, -0.045), Vector3(0.094, 0.120, 0.180), LEATHER)
	_ball(Vector3(0.0, -0.035, 0.035), Vector3(0.090, 0.125, 0.105), LEATHER)
	var cuff := CylinderMesh.new()
	cuff.top_radius = 0.074
	cuff.bottom_radius = 0.054
	cuff.height = 0.170
	cuff.radial_segments = 20
	_cuff = _piece(cuff, Vector3.ZERO, LEATHER, self)
	for i in 4:
		_block(Vector3(0.0, 0.032 - 0.012 * i, -0.070 - 0.022 * i), Vector3(0.056, 0.007, 0.008), LACE)
	var leg := CylinderMesh.new()
	leg.top_radius = 0.088
	leg.bottom_radius = 0.066
	leg.height = 1.0
	leg.radial_segments = 20
	_shin = _piece(leg, Vector3.ZERO, TROUSER, self)
	hide()


func _block(at: Vector3, wide: Vector3, tint: Color) -> void:
	var box := BoxMesh.new()
	box.size = wide
	_piece(box, at, tint, _foot)


func _ball(at: Vector3, wide: Vector3, tint: Color) -> void:
	var ball := SphereMesh.new()
	ball.radial_segments = 20
	ball.rings = 12
	_piece(ball, at, tint, _foot).scale = wide


func _piece(mesh: Mesh, at: Vector3, tint: Color, into: Node3D) -> MeshInstance3D:
	var coat := StandardMaterial3D.new()
	coat.albedo_color = tint
	coat.roughness = 0.78
	coat.metallic_specular = 0.35
	var piece := MeshInstance3D.new()
	piece.mesh = mesh
	piece.material_override = coat
	piece.position = at
	piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	into.add_child(piece)
	return piece


## `phase` runs from 0 to 1 through a kick and is below zero otherwise. `held` is how the hands
## have been moved, which the boot does not follow.
func pose(phase: float, held: Transform3D) -> void:
	visible = phase >= 0.0
	if not visible:
		return
	transform = held.affine_inverse()
	var i := 0
	while i < KEYS.size() - 2 and phase > float(KEYS[i + 1][0]):
		i += 1
	var t := smoothstep(float(KEYS[i][0]), float(KEYS[i + 1][0]), phase)
	var ankle := (KEYS[i][1] as Vector3).lerp(KEYS[i + 1][1], t)
	_foot.position = ankle
	_foot.rotation = Vector3(lerpf(KEYS[i][2], KEYS[i + 1][2], t), 0.06, 0.0)
	# The cuff and the shin run back to the knee, out of sight below.
	var up := (HIP - ankle).normalized()
	var side := up.cross(Vector3.FORWARD).normalized()
	var long := 0.62
	_cuff.transform = Transform3D(Basis(side, up, side.cross(up)), ankle + up * 0.055)
	_shin.transform = Transform3D(Basis(side, up * long, side.cross(up)), ankle + up * (long * 0.5 + 0.07))

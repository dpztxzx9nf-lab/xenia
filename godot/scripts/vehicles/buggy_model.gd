extends Node3D
## The looks of the buggy: open sides, two seats and a roll cage. Forward is -Z and the ground is
## y = 0. It only shows what it is told; drivable_buggy.gd decides everything.
##
## Each region has its own variant: the same chassis, seats and dashboard with different paint,
## roof, bumper and load. dress() changes one into another.

const Shapes := preload("res://scripts/vehicles/vehicle_mesh.gd")
const PAINT := preload("res://scripts/vehicles/vehicle_paint.gdshader")

const CREAM := Color("FFF4D6")
const YELLOW := Color("F7B317")
const NEEDLE := Color("D44E12")
const TRIM := Color("4A4A55")
const WIRE := Color("1AA6B8")
const RUBBER := Color("29242F")
const METAL := Color("A7AFBA")
const RED := Color("E11851")
const AMBER := Color("FFA51F")
const FRAME := Color("2B2A33")

const DEFAULT_VARIANT := "town_patrol"
## Paint for each variant, and how much larger its tyres are: x adds to the radius, y to the
## half width.
const LOOKS := {
	"town_patrol": {
		"body": Color("414B57"), "deep": Color("2C343E"), "roof": Color("343D48"), "stripe": Color("E8EEF2"),
		"cage": Color("23272F"), "bars": Color("2F7DD1"), "seat": Color("2F6CB0"), "seat_deep": Color("234F83"),
		"rim": Color("C9D1D8"), "spoke": Color("333D49"), "cap": Color("2F7DD1"), "tyre": Vector2.ZERO,
	},
	"mountain_trail": {
		"body": Color("5A6A2A"), "deep": Color("404C1F"), "roof": Color("404C1F"), "stripe": Color("DE9A26"),
		"cage": Color("2E2B24"), "bars": Color("DE9A26"), "seat": Color("9A6236"), "seat_deep": Color("744725"),
		"rim": Color("DE9A26"), "spoke": Color("48551F"), "cap": Color("2E2B24"), "tyre": Vector2(0.035, 0.032),
	},
	"desert_baja": {
		"body": Color("E3AE6C"), "deep": Color("C25A32"), "roof": Color("C25A32"), "stripe": Color("C25A32"),
		"cage": Color("B24A28"), "bars": Color("FFF0D2"), "seat": Color("2C8C8C"), "seat_deep": Color("1F6A6C"),
		"rim": Color("FFF0D2"), "spoke": Color("C25A32"), "cap": Color("B24A28"), "tyre": Vector2.ZERO,
	},
	"harbor_utility": {
		"body": Color("1E3F68"), "deep": Color("162F4F"), "roof": Color("F2B51D"), "stripe": Color("F2B51D"),
		"cage": Color("26303B"), "bars": Color("F2B51D"), "seat": Color("56677A"), "seat_deep": Color("3E4C5C"),
		"rim": Color("F2B51D"), "spoke": Color("1A3A61"), "cap": Color("E8EEF2"), "tyre": Vector2.ZERO,
	},
}

const WHEEL_RADIUS := 0.34
## Front left, front right, rear left, rear right.
const WHEELS: Array[Vector3] = [Vector3(-0.66, WHEEL_RADIUS, -1.02), Vector3(0.66, WHEEL_RADIUS, -1.02), Vector3(-0.66, WHEEL_RADIUS, 0.98), Vector3(0.66, WHEEL_RADIUS, 0.98)]
const WHEELBASE := 2.0
## Where the feet of a seated player go. The driver sits on the left.
const SEATS: Array[Vector3] = [Vector3(-0.36, 0.36, -0.03), Vector3(0.36, 0.36, -0.03)]
const RIM_CENTRE := Vector3(-0.36, 1.16, -0.08)
const RIM_RADIUS := 0.165
const RIM_LEAN := 0.42
const DASH_CENTRE := Vector3(-0.06, 1.03, -0.32)
const LAMPS: Array[Vector3] = [Vector3(-0.36, 0.86, -1.43), Vector3(0.36, 0.86, -1.43)]
const DIALS: Array[Vector3] = [Vector3(-0.448, 1.085, -0.274), Vector3(-0.274, 1.085, -0.274)]
const DIAL_RADIUS: Array[float] = [0.078, 0.062]
const DIAL_LEAN := 0.35
## Needles sweep from here, this far, turning clockwise.
const NEEDLE_FROM := 2.2
const NEEDLE_SWEEP := 4.4
const SPARE_DISTANCE := 70.0

var hub := Node3D.new()  # The body, which leans and bobs over the wheels.
var column := Node3D.new()
var rim: MeshInstance3D
var variant := DEFAULT_VARIANT
var tyre_radius := WHEEL_RADIUS
var _paint := ShaderMaterial.new()
var _body: MeshInstance3D
var _shadow: MeshInstance3D
var _needles: Array[MeshInstance3D] = []
var _dials: MeshInstance3D
var _wheels: Array[Node3D] = []
var _arms: Array[Node3D] = []
var _springs: Array[Node3D] = []
var _lens := StandardMaterial3D.new()
var _tail := StandardMaterial3D.new()
var _radio := StandardMaterial3D.new()
var _dial_paint: ShaderMaterial
var _beams: Array[SpotLight3D] = []
var _key: MeshInstance3D
var _wires: MeshInstance3D
var _held: Array[MeshInstance3D] = []
var _is_held := false
var _look: Dictionary = LOOKS[DEFAULT_VARIANT]
var _markers: MeshInstance3D  # The lightbar or fog lights, when a variant has them.
var _marker_paint := StandardMaterial3D.new()
var _brake_glow := OmniLight3D.new()
var _tyres: Array[MeshInstance3D] = []

## Meshes shared by every buggy that looks the same, for as long as one of them needs it.
static var _shared: Dictionary = {}  # "variant/part" -> WeakRef


func _ready() -> void:
	_paint.shader = PAINT
	add_child(hub)
	_build_body()
	_build_rim()
	_build_dials()
	_build_lamps()
	_build_wheels()
	dress(variant)
	show_lights(false, false)
	show_radio(false)
	show_ignition(true, false)


## Changes the paint and the sculpted parts. Unknown names get the default.
func dress(wanted: String) -> void:
	variant = wanted if LOOKS.has(wanted) else DEFAULT_VARIANT
	_look = LOOKS[variant]
	tyre_radius = WHEEL_RADIUS + (_look["tyre"] as Vector2).x
	if _body == null:
		return  # Not built yet; _ready() comes back here.
	_body.mesh = _part("Body", _draw_body)
	_shadow.mesh = _body.mesh
	rim.mesh = _part("SteeringWheel", _draw_rim)
	_markers.mesh = _part("Markers", _draw_markers) if variant in ["town_patrol", "mountain_trail"] else null
	var tyre := _part("Tyre", _draw_tyre)
	for wheel in _tyres:
		wheel.mesh = tyre


func _part(title: String, draw: Callable) -> Mesh:
	var key := variant + "/" + title
	var kept: WeakRef = _shared.get(key)
	var mesh: Mesh = kept.get_ref() if kept else null
	if mesh == null:
		var kit := Shapes.new()
		draw.call(kit)
		mesh = kit.mesh()
		_shared[key] = weakref(mesh)
	return mesh


# What it shows

## Heights are how far each wheel sits above its resting place.
func pose_wheels(heights: Array[float], steer: float, spins: Array[float]) -> void:
	for i in 4:
		var side := signf(WHEELS[i].x)
		var centre := WHEELS[i] + Vector3(0, heights[i] + tyre_radius - WHEEL_RADIUS, 0)
		_wheels[i].position = centre
		_wheels[i].rotation = Vector3(0, -steer if i < 2 else 0.0, 0)
		_wheels[i].get_child(0).rotation.x = -spins[i] * side
		# The arm and spring reach from the body to the wheel, so they show the travel.
		var knuckle := hub.transform.affine_inverse() * (centre - Vector3(side * 0.13, 0, 0))
		_stretch(_arms[i], Vector3(side * 0.24, 0.41, WHEELS[i].z), knuckle)
		_stretch(_springs[i], Vector3(side * 0.40, 0.76, WHEELS[i].z + (0.05 if i < 2 else -0.05)), knuckle + Vector3(-side * 0.03, 0.03, 0))


func pose_dash(rim_turn: float, speed: float, fuel: float) -> void:
	rim.rotation.z = -rim_turn
	for i in 2:
		_needles[i].rotation.z = NEEDLE_FROM - NEEDLE_SWEEP * clampf([speed, fuel][i], 0.0, 1.0)


func show_lights(on: bool, braking: bool, bright := false) -> void:
	for beam in _beams:
		beam.visible = on
		beam.light_energy = 9.0 if bright else 5.0
		beam.spot_range = 78.0 if bright else 46.0
	_glow(_lens, (Color("FFFFFF") if bright else Color("FFEDB0")) if on else Color("CFCBC0"), on)
	_glow(_tail, Color("FF2A2A") if braking else (Color("C01038") if on else Color("7A1230")), on or braking)
	_glow(_marker_paint, Color.WHITE if on else Color(0.80, 0.80, 0.80), on)
	_brake_glow.visible = braking
	_dial_paint.set_shader_parameter("lit", 1.0 if on else 0.0)


func show_radio(on: bool) -> void:
	_glow(_radio, Color("7CF5E2") if on else Color("1E3438"), on)


func show_ignition(keyed: bool, hotwired: bool) -> void:
	_key.visible = keyed
	_wires.visible = hotwired or not keyed


## In the driver's own view, nearby parts are placed straight in front of the camera.
func hold(eye: Transform3D) -> void:
	if not _is_held:
		_is_held = true
		_set_held(true)
	var view := eye.affine_inverse()
	for piece in _held:
		var place := piece.transform
		var above := piece.get_parent() as Node3D
		while above != self:
			place = above.transform * place
			above = above.get_parent() as Node3D
		(piece.material_override as ShaderMaterial).set_shader_parameter("held_place", Projection(view * place))


## Hands on the wheel are drawn the same exact way.
func hold_also(piece: MeshInstance3D) -> void:
	_held.append(piece)
	(piece.material_override as ShaderMaterial).set_shader_parameter("held", _is_held)


func let_go() -> void:
	if _is_held:
		_is_held = false
		_set_held(false)


## The rim's place on the body, so hands can follow it. The angle runs from 3 o'clock, anticlockwise.
func rim_point(angle: float) -> Transform3D:
	var turned := column.transform * Transform3D(rim.basis, Vector3.ZERO)
	var out := Vector3(cos(angle), sin(angle), 0)
	return turned * Transform3D(Basis(Vector3.BACK, angle), out * RIM_RADIUS)


func _set_held(on: bool) -> void:
	for piece in _held:
		(piece.material_override as ShaderMaterial).set_shader_parameter("held", on)
	_body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if on else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_shadow.visible = on


static func _glow(paint: StandardMaterial3D, color: Color, on: bool) -> void:
	paint.albedo_color = color
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED if on else BaseMaterial3D.SHADING_MODE_PER_PIXEL


static func _stretch(part: Node3D, from: Vector3, to: Vector3) -> void:
	var along := to - from
	var across := along.cross(Vector3.BACK).normalized()
	part.transform = Transform3D(Basis(across, along, across.cross(along.normalized())), from)


# Building

func _build_body() -> void:
	_body = _hold_piece(_piece(hub, "Body"))
	_shadow = _piece(hub, "BodyShadow")
	_shadow.material_override = _paint
	_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	_shadow.visible = false


func _draw_body(kit: Shapes) -> void:
	_chassis(kit)
	_nose(kit)
	_dash(kit)
	_cage(kit)
	for seat in SEATS:
		_seat(kit, seat.x)
	_tail_end(kit)
	match variant:
		"town_patrol": _town_patrol(kit)
		"mountain_trail": _mountain_trail(kit)
		"desert_baja": _desert_baja(kit)
		"harbor_utility": _harbor_utility(kit)


static func _piece(root: Node3D, title: String) -> MeshInstance3D:
	var made := MeshInstance3D.new()
	made.name = title
	root.add_child(made)
	return made


func _chassis(kit: Shapes) -> void:
	for side: float in [-1.0, 1.0]:
		kit.pipe([Vector3(side * 0.30, 0.50, -1.50), Vector3(side * 0.30, 0.38, -1.25), Vector3(side * 0.34, 0.36, 0.0), Vector3(side * 0.34, 0.38, 1.0), Vector3(side * 0.32, 0.50, 1.42)], 0.045, FRAME)
		# The step also keeps rocks off the side.
		kit.pipe([Vector3(side * 0.56, 0.36, -0.60), Vector3(side * 0.72, 0.33, -0.48), Vector3(side * 0.72, 0.33, 0.44), Vector3(side * 0.56, 0.36, 0.58)], 0.035, FRAME)
	for z: float in [-1.02, -0.45, 0.45, 0.98]:
		kit.tube(Vector3(-0.32, 0.38, z), Vector3(0.32, 0.38, z), 0.035, FRAME)
	kit.box(Vector3(0, 0.335, -0.02), Vector3(1.24, 0.05, 1.24), TRIM, Basis.IDENTITY, 0.02)
	for x: float in [-0.36, 0.36]:
		kit.box(Vector3(x, 0.365, -0.18), Vector3(0.46, 0.014, 0.62), RUBBER)
		for i in 5:
			kit.box(Vector3(x, 0.375, -0.42 + i * 0.12), Vector3(0.40, 0.010, 0.03), TRIM)
	# Pedals.
	kit.box(Vector3(-0.27, 0.45, -0.50), Vector3(0.09, 0.15, 0.025), METAL, Basis(Vector3.RIGHT, -0.5), 0.01)
	kit.box(Vector3(-0.42, 0.46, -0.50), Vector3(0.13, 0.10, 0.025), METAL, Basis(Vector3.RIGHT, -0.5), 0.01)


func _nose(kit: Shapes) -> void:
	var here := Transform3D(Basis.IDENTITY, Vector3.ZERO)
	# The front wall of the footwell flows into the hood.
	kit.shell(here, [[-0.52, 0.55, 0.30, 0.69], [-0.60, 0.57, 0.33, 0.68], [-0.70, 0.50, 0.325, 0.70], [-0.84, 0.41, 0.265, 0.735], [-1.10, 0.375, 0.225, 0.745], [-1.36, 0.355, 0.195, 0.735], [-1.50, 0.33, 0.165, 0.725], [-1.56, 0.27, 0.12, 0.72]], _look["body"])
	# Racing stripe, laid just over the hood.
	var path: Array[Vector3] = [Vector3(0, 1.033, -0.69), Vector3(0, 1.006, -0.84), Vector3(0, 0.977, -1.10), Vector3(0, 0.937, -1.36), Vector3(0, 0.897, -1.50)]
	for i in path.size() - 1:
		for x: float in [0.0, 0.17, -0.17]:
			var half := 0.10 if x == 0.0 else 0.022
			var w := Vector3(half, 0, 0)
			var at := Vector3(x, 0, 0)
			kit.quad(path[i] + at - w, path[i] + at + w, path[i + 1] + at + w, path[i + 1] + at - w, Vector3.UP, _look["stripe"])
	# Grille.
	kit.box(Vector3(0, 0.70, -1.555), Vector3(0.40, 0.13, 0.03), FRAME, Basis.IDENTITY, 0.012)
	for i in 3:
		kit.box(Vector3(0, 0.66 + i * 0.04, -1.574), Vector3(0.34, 0.014, 0.012), METAL)
	# Mudguards.
	for side: float in [-1.0, 1.0]:
		_guard(kit, Vector3(side * 0.665, tyre_radius + 0.04, -1.02), 0.30, 2.62)
		_guard(kit, Vector3(side * 0.665, tyre_radius + 0.04, 0.98), 0.42, 2.84)
		kit.box(Vector3(side * 0.47, 0.78, -1.02), Vector3(0.24, 0.05, 0.30), _look["deep"], Basis.IDENTITY, 0.02)
		kit.box(Vector3(side * 0.54, 0.78, 0.98), Vector3(0.16, 0.05, 0.40), _look["deep"], Basis.IDENTITY, 0.02)
		# Headlight pods.
		var pod := Transform3D(Basis.IDENTITY, LAMPS[int(side > 0.0)])
		kit.shell(pod, [[0.20, 0.03, 0.03], [0.17, 0.07, 0.07], [0.09, 0.105, 0.105], [0.0, 0.118, 0.118], [-0.02, 0.118, 0.118]], _look["body"], 2.0)
		kit.shell(pod, [[0.0, 0.124, 0.124], [-0.035, 0.124, 0.124], [-0.036, 0.098, 0.098]], METAL, 2.0)
	# Bumper. Each variant adds its own bar in front.
	kit.pipe([Vector3(-0.60, 0.50, -1.36), Vector3(-0.56, 0.50, -1.64), Vector3(0.56, 0.50, -1.64), Vector3(0.60, 0.50, -1.36)], 0.05, FRAME)


## A curved guard over a wheel, between two angles measured from the front.
func _guard(kit: Shapes, hub_at: Vector3, from: float, to: float) -> void:
	var grown: Vector2 = _look["tyre"]
	var rows: Array[PackedVector3Array] = []
	for i in 13:
		var turn := lerpf(from, to, i / 12.0)
		var out := Vector3(0, sin(turn), -cos(turn))
		var width := (0.165 + grown.y * 0.8) * (0.80 if i in [0, 12] else 1.0)
		rows.append(Shapes.outline(hub_at + out * (0.45 + grown.x), Vector3.RIGHT, out, Vector2(width, 0.026), 4.0, 16))
	kit.loft(rows, _look["body"])


func _dash(kit: Shapes) -> void:
	# A padded beam from side to side, with a flat face leaning towards the driver.
	var along := Transform3D(Basis(Vector3.FORWARD, Vector3.UP, Vector3.RIGHT), Vector3(0, 1.03, -0.45))
	kit.shell(along, [[-0.58, 0.10, 0.08], [-0.565, 0.135, 0.105], [0.565, 0.135, 0.105], [0.58, 0.10, 0.08]], TRIM, 5.0)
	kit.shell(Transform3D(along.basis, Vector3(0, 1.125, -0.43)), [[-0.57, 0.08, 0.014], [-0.55, 0.105, 0.022], [0.55, 0.105, 0.022], [0.57, 0.08, 0.014]], FRAME, 4.0)
	var face := Basis(Vector3.RIGHT, -DIAL_LEAN)
	# Dial surrounds in one hooded housing.
	kit.shell(Transform3D(face, Vector3(-0.363, 1.082, -0.276)), [[-0.10, 0.195, 0.105], [-0.012, 0.195, 0.105], [-0.004, 0.185, 0.096]], TRIM, 5.0)
	for i in 2:
		var at := DIALS[i] + face * Vector3(0, 0, -0.012)
		var ring: Array[Vector3] = []
		for k in 16:
			ring.append(at + face * Vector3(cos(TAU * k / 16) * (DIAL_RADIUS[i] + 0.006), sin(TAU * k / 16) * (DIAL_RADIUS[i] + 0.006), 0.012))
		kit.pipe(ring, 0.010, METAL, true, 8)
	kit.pipe([Vector3(-0.557, 1.04, -0.262), Vector3(-0.557, 1.178, -0.300), Vector3(-0.169, 1.178, -0.300), Vector3(-0.169, 1.04, -0.262)], 0.013, _look["body"])
	# Radio.
	kit.box(Vector3(0.05, 1.045, -0.318), Vector3(0.24, 0.105, 0.03), RUBBER, face, 0.012)
	for x: float in [-0.055, 0.155]:
		kit.tube(Vector3(x, 1.025, -0.305), Vector3(x, 1.031, -0.283), 0.017, CREAM, 12)
	for i in 4:
		kit.box(Vector3(-0.005 + i * 0.037, 1.018, -0.297), Vector3(0.026, 0.016, 0.012), METAL, face)
	# Ignition barrel.
	kit.tube(Vector3(-0.112, 0.985, -0.325), Vector3(-0.112, 0.992, -0.300), 0.020, METAL, 14)
	# Grab handle and glovebox for the passenger.
	kit.box(Vector3(0.38, 1.015, -0.318), Vector3(0.28, 0.11, 0.02), FRAME, face, 0.01)
	kit.pipe([Vector3(0.25, 1.07, -0.315), Vector3(0.25, 1.085, -0.255), Vector3(0.51, 1.085, -0.255), Vector3(0.51, 1.07, -0.315)], 0.014, YELLOW, false, 8)
	# Steering column.
	kit.tube(RIM_CENTRE + Vector3(0, -0.012, -0.03), Vector3(-0.36, 0.94, -0.46), 0.032, FRAME, 12)
	kit.tube(Vector3(-0.33, 1.12, -0.14), Vector3(-0.21, 1.15, -0.13), 0.008, RUBBER, 8)


func _cage(kit: Shapes) -> void:
	var r := 0.040 if variant == "desert_baja" else 0.031
	for side: float in [-1.0, 1.0]:
		var at := func(x: float, y: float, z: float) -> Vector3: return Vector3(side * x, y, z)
		# One pipe runs from the cowl, over the roof and down behind the seats.
		kit.pipe([at.call(0.57, 0.52, -0.58), at.call(0.58, 1.02, -0.60), at.call(0.55, 1.89, -0.26), at.call(0.55, 1.91, 0.72), at.call(0.58, 0.90, 0.80), at.call(0.55, 0.42, 0.62)], r, _look["cage"])
		kit.pipe([at.call(0.55, 1.87, 0.70), at.call(0.46, 0.93, 1.34)], r * 0.9, _look["cage"])
		# Low side bars stand in for doors.
		kit.pipe([at.call(0.575, 0.80, -0.59), at.call(0.63, 0.66, -0.40), at.call(0.63, 0.66, 0.42), at.call(0.58, 0.84, 0.79)], 0.026, _look["bars"])
		kit.tube(at.call(0.63, 0.66, 0.0), at.call(0.62, 0.36, 0.0), 0.020, _look["cage"])
	for bar: Array in [[1.885, -0.25], [1.905, 0.71]]:
		kit.tube(Vector3(-0.55, bar[0], bar[1]), Vector3(0.55, bar[0], bar[1]), r * 0.95, _look["cage"])
	kit.tube(Vector3(-0.575, 1.25, 0.775), Vector3(0.575, 1.25, 0.775), r * 0.9, _look["cage"])
	kit.tube(Vector3(-0.55, 1.86, 0.725), Vector3(0.55, 1.28, 0.775), 0.022, _look["cage"])
	kit.tube(Vector3(0.55, 1.86, 0.725), Vector3(-0.55, 1.28, 0.775), 0.022, _look["cage"])
	if variant == "desert_baja":
		return  # Open to the sky.
	# Sun roof.
	kit.shell(Transform3D.IDENTITY, [[-0.47, 0.50, 0.012, 1.925], [-0.44, 0.60, 0.024, 1.945], [-0.20, 0.635, 0.030, 1.965], [0.25, 0.64, 0.030, 1.975], [0.72, 0.635, 0.030, 1.965], [0.90, 0.60, 0.024, 1.945], [0.93, 0.50, 0.012, 1.93]], _look["roof"], 7.0, 28)


func _seat(kit: Shapes, x: float) -> void:
	var cushion := Transform3D(Basis(Vector3.RIGHT, 0.07), Vector3(x, 0.735, 0.0))
	kit.shell(cushion, [[0.0, 0.17, 0.035], [0.03, 0.21, 0.062], [0.10, 0.225, 0.07], [0.44, 0.225, 0.07], [0.50, 0.20, 0.05]], _look["seat"])
	var lean := Basis(Vector3.RIGHT, 0.16)
	# The backrest grows upwards, so its own forward is up.
	var back := Transform3D(lean * Basis(Vector3.RIGHT, Vector3.FORWARD, Vector3.UP), Vector3(x, 0.74, 0.535))
	kit.shell(back, [[0.0, 0.20, 0.05], [0.06, 0.225, 0.060], [0.40, 0.225, 0.060], [0.56, 0.19, 0.052], [0.62, 0.14, 0.035]], _look["seat"])
	kit.shell(Transform3D(back.basis, back * Vector3(0, 0.002, 0.65)), [[0.0, 0.09, 0.03], [0.02, 0.115, 0.045], [0.13, 0.115, 0.045], [0.16, 0.09, 0.03]], _look["seat_deep"])
	for side: float in [-1.0, 1.0]:
		var w := side * 0.215
		# Bolsters make it a bucket.
		kit.pipe([back * Vector3(w * 0.85, 0.06, 0.55), back * Vector3(w, 0.085, 0.34), back * Vector3(w, 0.085, 0.06)], 0.042, _look["seat_deep"])
		kit.pipe([cushion * Vector3(w, 0.055, 0.06), cushion * Vector3(w, 0.07, 0.42)], 0.040, _look["seat_deep"])
		kit.tube(back * Vector3(side * 0.05, 0, 0.58), back * Vector3(side * 0.05, 0, 0.70), 0.010, METAL, 8)
	for i in 2:
		kit.box(back * Vector3(0, 0.062, 0.18 + i * 0.16), Vector3(0.30, 0.012, 0.010), _look["seat_deep"], lean)
	kit.box(Vector3(x, 0.52, 0.26), Vector3(0.36, 0.30, 0.40), FRAME, Basis.IDENTITY, 0.03)


func _tail_end(kit: Shapes) -> void:
	kit.shell(Transform3D.IDENTITY, [[0.64, 0.46, 0.17, 0.72], [0.68, 0.50, 0.20, 0.72], [1.28, 0.49, 0.19, 0.72], [1.40, 0.46, 0.165, 0.72], [1.43, 0.40, 0.12, 0.72]], _look["body"], 5.0)
	kit.box(Vector3(0, 0.925, 1.02), Vector3(0.86, 0.02, 0.62), RUBBER)
	for i in 6:
		kit.box(Vector3(-0.35 + i * 0.14, 0.94, 1.02), Vector3(0.03, 0.014, 0.60), TRIM)
	# Engine vents, number plate and rear bumper.
	for i in 4:
		kit.box(Vector3(0, 0.66 + i * 0.045, 1.432), Vector3(0.30, 0.018, 0.02), FRAME)
	kit.box(Vector3(0, 0.555, 1.44), Vector3(0.26, 0.075, 0.012), CREAM)
	kit.pipe([Vector3(-0.56, 0.50, 1.24), Vector3(-0.52, 0.50, 1.54), Vector3(0.52, 0.50, 1.54), Vector3(0.56, 0.50, 1.24)], 0.045, FRAME)
	kit.pipe([Vector3(0.30, 0.46, 1.10), Vector3(0.30, 0.40, 1.40), Vector3(0.30, 0.41, 1.58)], 0.032, METAL)


## A low rail round the rear tray.
func _tray_rail(kit: Shapes) -> void:
	kit.pipe([Vector3(-0.44, 0.92, 0.84), Vector3(-0.44, 1.05, 0.84), Vector3(-0.44, 1.05, 1.36), Vector3(0.44, 1.05, 1.36), Vector3(0.44, 1.05, 0.84), Vector3(0.44, 0.92, 0.84)], 0.018, FRAME, false, 8)
	for x: float in [-0.22, 0.22]:
		kit.tube(Vector3(x, 0.92, 1.36), Vector3(x, 1.05, 1.36), 0.014, FRAME)


# The variants

## Town: a push bumper for shunting wrecks, a lightbar across the roof and a kit locker.
func _town_patrol(kit: Shapes) -> void:
	for side: float in [-1.0, 1.0]:
		kit.box(Vector3(side * 0.21, 0.70, -1.72), Vector3(0.075, 0.56, 0.10), FRAME, Basis.IDENTITY, 0.02)
		kit.box(Vector3(side * 0.21, 0.70, -1.775), Vector3(0.050, 0.48, 0.03), RUBBER, Basis.IDENTITY, 0.0)
		# The wings turn back to cover the corners, below the headlights.
		kit.pipe([Vector3(side * 0.20, 0.66, -1.70), Vector3(side * 0.54, 0.66, -1.68), Vector3(side * 0.62, 0.62, -1.42)], 0.034, FRAME)
	for y: float in [0.54, 0.92]:
		kit.tube(Vector3(-0.21, y, -1.71), Vector3(0.21, y, -1.71), 0.030, FRAME, 12)
	# Lightbar: feet, a slim base and a centre block. The lenses are in _draw_markers().
	for side: float in [-1.0, 1.0]:
		kit.box(Vector3(side * 0.40, 2.010, 0.10), Vector3(0.07, 0.06, 0.16), FRAME, Basis.IDENTITY, 0.01)
	kit.box(Vector3(0, 2.050, 0.10), Vector3(1.10, 0.040, 0.26), FRAME, Basis.IDENTITY, 0.012)
	kit.box(Vector3(0, 2.115, 0.10), Vector3(0.18, 0.105, 0.24), _look["stripe"], Basis.IDENTITY, 0.02)
	# The locker, on the tray.
	_tray_rail(kit)
	kit.box(Vector3(0, 1.06, 1.08), Vector3(0.76, 0.24, 0.42), _look["body"], Basis.IDENTITY, 0.03)
	kit.box(Vector3(0, 1.19, 1.08), Vector3(0.80, 0.05, 0.46), _look["deep"], Basis.IDENTITY, 0.02)
	for x: float in [-0.22, 0.22]:
		kit.box(Vector3(x, 1.13, 1.30), Vector3(0.09, 0.07, 0.03), METAL, Basis.IDENTITY, 0.008)


## Mountains: a gear rack with a fuel canister, a winch and fog lights, over deeper tyres.
func _mountain_trail(kit: Shapes) -> void:
	var ochre: Color = _look["stripe"]
	kit.pipe([Vector3(-0.25, 0.50, -1.67), Vector3(-0.22, 0.98, -1.63), Vector3(0.22, 0.98, -1.63), Vector3(0.25, 0.50, -1.67)], 0.034, FRAME)
	kit.box(Vector3(0, 0.56, -1.68), Vector3(0.34, 0.14, 0.14), METAL, Basis.IDENTITY, 0.025)
	kit.tube(Vector3(-0.12, 0.56, -1.75), Vector3(0.12, 0.56, -1.75), 0.045, FRAME, 14)
	kit.box(Vector3(0, 0.45, -1.70), Vector3(0.05, 0.11, 0.05), Color("CF3527"), Basis.IDENTITY, 0.012)
	for side: float in [-1.0, 1.0]:
		kit.box(Vector3(side * 0.43, 0.56, -1.66), Vector3(0.05, 0.06, 0.06), FRAME, Basis.IDENTITY, 0.0)
		kit.shell(Transform3D(Basis.IDENTITY, Vector3(side * 0.43, 0.645, -1.66)), [[0.07, 0.03, 0.03], [0.05, 0.065, 0.065], [-0.035, 0.080, 0.080], [-0.045, 0.080, 0.080]], FRAME, 2.0)
	# The rack: a rim on posts with slats under the load.
	for y: float in [2.045, 2.165]:
		kit.pipe([Vector3(-0.56, y, -0.38), Vector3(0.56, y, -0.38), Vector3(0.56, y, 0.86), Vector3(-0.56, y, 0.86)], 0.020, FRAME, true, 8)
	for x: float in [-0.56, 0.0, 0.56]:
		for z: float in [-0.38, 0.86]:
			kit.tube(Vector3(x, 1.95, z), Vector3(x, 2.165, z), 0.018, FRAME)
	for side: float in [-1.0, 1.0]:
		kit.tube(Vector3(side * 0.56, 1.95, 0.24), Vector3(side * 0.56, 2.165, 0.24), 0.018, FRAME)
	for i in 6:
		kit.box(Vector3(0, 2.035, -0.22 + i * 0.19), Vector3(1.10, 0.018, 0.055), FRAME, Basis.IDENTITY, 0.0)
	# On it: a red canister standing at the front, a hard case beside it and a bedroll behind.
	var red := Color("CF3527")
	kit.shell(Transform3D(Basis.IDENTITY, Vector3(-0.29, 2.245, -0.12)), [[-0.115, 0.17, 0.175], [-0.095, 0.20, 0.200], [0.095, 0.20, 0.200], [0.115, 0.17, 0.175]], red, 6.0)
	for turn: float in [-0.76, 0.76]:
		kit.box(Vector3(-0.29, 2.235, -0.238), Vector3(0.38, 0.030, 0.014), Color("9A2219"), Basis(Vector3.BACK, turn), 0.0)
	kit.pipe([Vector3(-0.42, 2.43, -0.12), Vector3(-0.42, 2.505, -0.12), Vector3(-0.25, 2.505, -0.12), Vector3(-0.25, 2.43, -0.12)], 0.018, red, false, 8)
	kit.tube(Vector3(-0.16, 2.43, -0.12), Vector3(-0.14, 2.495, -0.12), 0.028, FRAME, 12)
	kit.box(Vector3(0.24, 2.140, 0.02), Vector3(0.50, 0.19, 0.56), _look["deep"], Basis.IDENTITY, 0.03)
	kit.box(Vector3(0.24, 2.245, 0.02), Vector3(0.52, 0.035, 0.58), _look["body"], Basis.IDENTITY, 0.012)
	kit.turned(Vector3(0, 2.150, 0.62), [[-0.46, 0.060], [-0.44, 0.115], [0.44, 0.115], [0.46, 0.060]], ochre, 18)
	for x: float in [-0.24, 0.24]:
		kit.turned(Vector3(x, 2.150, 0.62), [[-0.025, 0.119], [0.025, 0.119]], FRAME, 18)
	_tray_rail(kit)
	kit.box(Vector3(0, 1.04, 1.10), Vector3(0.62, 0.20, 0.36), Color("8A5A32"), Basis.IDENTITY, 0.025)
	kit.box(Vector3(0, 1.15, 1.10), Vector3(0.65, 0.04, 0.39), Color("6E4526"), Basis.IDENTITY, 0.012)


## Desert: an open, braced cage, a skid plate, a slanted spare wheel and a whip antenna.
func _desert_baja(kit: Shapes) -> void:
	var pipe: Color = _look["cage"]
	# Over the roof, and from the roof down to the nose and the tail.
	kit.tube(Vector3(-0.54, 1.90, -0.24), Vector3(0.54, 1.92, 0.70), 0.030, pipe, 12)
	kit.tube(Vector3(0.54, 1.90, -0.24), Vector3(-0.54, 1.92, 0.70), 0.030, pipe, 12)
	for side: float in [-1.0, 1.0]:
		kit.tube(Vector3(side * 0.565, 1.46, -0.43), Vector3(side * 0.55, 1.90, 0.12), 0.026, pipe, 12)
		kit.tube(Vector3(side * 0.565, 1.40, 0.745), Vector3(side * 0.55, 1.90, 0.28), 0.026, pipe, 12)
		kit.pipe([Vector3(side * 0.46, 1.25, 0.775), Vector3(side * 0.42, 1.12, 1.30), Vector3(side * 0.40, 0.90, 1.38)], 0.032, pipe)
	# A short visor is all the shade there is.
	kit.shell(Transform3D.IDENTITY, [[-0.50, 0.50, 0.012, 1.900], [-0.47, 0.57, 0.022, 1.915], [-0.12, 0.59, 0.024, 1.955], [-0.09, 0.54, 0.012, 1.955]], _look["roof"], 7.0, 28)
	for side: float in [-1.0, 1.0]:
		# Pre-runner nose: two hoops and a slanted plate.
		kit.pipe([Vector3(side * 0.27, 0.42, -1.52), Vector3(side * 0.27, 0.52, -1.74), Vector3(side * 0.20, 0.96, -1.60)], 0.034, pipe)
	kit.tube(Vector3(-0.20, 0.95, -1.60), Vector3(0.20, 0.95, -1.60), 0.034, pipe, 12)
	kit.box(Vector3(0, 0.44, -1.62), Vector3(0.62, 0.035, 0.34), METAL, Basis(Vector3.RIGHT, 0.55), 0.012)
	# Hood scoop.
	kit.shell(Transform3D.IDENTITY, [[-1.24, 0.13, 0.055, 0.985], [-1.21, 0.15, 0.070, 0.990], [-0.92, 0.14, 0.050, 1.005], [-0.80, 0.10, 0.015, 1.010]], _look["deep"], 5.0)
	kit.box(Vector3(0, 1.000, -1.243), Vector3(0.21, 0.070, 0.012), RUBBER)
	# The spare leans back over the tail, held by a cross strap.
	var lean := Transform3D(Basis(Vector3.RIGHT, -0.62) * Basis(Vector3.UP, -PI * 0.5), Vector3(0, 1.235, 1.205))
	var before := kit.frame
	kit.frame = lean
	_draw_tyre(kit)
	kit.frame = before
	for side: float in [-1.0, 1.0]:
		kit.tube(Vector3(side * 0.20, 0.90, 1.30), lean * Vector3(-0.10, -0.10, side * 0.18), 0.026, pipe, 12)
	# Whip antenna with a pennant.
	var foot := Vector3(-0.50, 0.93, 1.30)
	var mast: Array[Vector3] = [foot, foot + Vector3(0, 0.85, 0.02), foot + Vector3(0, 1.60, 0.09), foot + Vector3(0, 2.15, 0.21)]
	kit.tube(foot + Vector3(0, -0.06, 0), foot + Vector3(0, 0.10, 0), 0.028, FRAME, 12)
	kit.pipe(mast, 0.011, FRAME, false, 8)
	kit.box(foot + Vector3(-0.02, -0.03, -0.02), Vector3(0.12, 0.04, 0.12), FRAME, Basis.IDENTITY, 0.0)
	var tip: Vector3 = mast[3]
	for face: float in [-1.0, 1.0]:
		kit.quad(tip + Vector3(face * 0.006, 0, 0), tip + Vector3(face * 0.006, -0.24, -0.048), tip + Vector3(face * 0.006, -0.135, 0.42), tip + Vector3(face * 0.006, -0.105, 0.42), Vector3.RIGHT * face, Color("FF5A1F"))
	kit.turned(tip, [[-0.022, 0.004], [-0.014, 0.018], [0.014, 0.018], [0.022, 0.004]], CREAM, 10)


## Harbor: a drop-side bed of strapped crates, rails down both sides and a fender bumper.
func _harbor_utility(kit: Shapes) -> void:
	var paint: Color = _look["stripe"]
	var navy: Color = _look["body"]
	kit.box(Vector3(0, 0.60, -1.68), Vector3(1.24, 0.17, 0.12), paint, Basis.IDENTITY, 0.03)
	for x: float in [-0.46, 0.0, 0.46]:
		kit.box(Vector3(x, 0.60, -1.755), Vector3(0.20, 0.13, 0.06), RUBBER, Basis.IDENTITY, 0.02)
	for side: float in [-1.0, 1.0]:
		# Rails between the wheels, with rubber pads for bumping along a quay.
		kit.pipe([Vector3(side * 0.60, 0.50, -0.60), Vector3(side * 0.80, 0.50, -0.50), Vector3(side * 0.80, 0.50, 0.46), Vector3(side * 0.60, 0.50, 0.56)], 0.050, paint)
		for z: float in [-0.30, 0.26]:
			kit.box(Vector3(side * 0.845, 0.50, z), Vector3(0.05, 0.13, 0.20), RUBBER, Basis.IDENTITY, 0.015)
			kit.tube(Vector3(side * 0.60, 0.40, z), Vector3(side * 0.80, 0.50, z), 0.024, FRAME)
	# The bed reaches past the tail on both sides.
	kit.box(Vector3(0, 0.945, 1.16), Vector3(1.24, 0.05, 0.84), FRAME, Basis.IDENTITY, 0.015)
	for side: float in [-1.0, 1.0]:
		kit.box(Vector3(side * 0.61, 1.045, 1.16), Vector3(0.045, 0.19, 0.84), paint, Basis.IDENTITY, 0.012)
	kit.box(Vector3(0, 1.045, 1.565), Vector3(1.24, 0.19, 0.045), paint, Basis.IDENTITY, 0.012)
	kit.box(Vector3(0, 1.045, 1.592), Vector3(0.70, 0.07, 0.010), navy, Basis.IDENTITY, 0.0)
	_crate(kit, Vector3(-0.27, 1.17, 1.20), Vector3(0.52, 0.40, 0.60), Color("C98B4A"), Color("8F5C2C"))
	_crate(kit, Vector3(0.28, 1.145, 1.20), Vector3(0.48, 0.35, 0.60), Color("2F8F8A"), Color("1F6663"))
	_crate(kit, Vector3(-0.20, 1.52, 1.20), Vector3(0.42, 0.30, 0.44), Color("D5532E"), Color("9C3919"))
	# Straps over the stack, down to the bed.
	for z: float in [1.10, 1.30]:
		var strap: Array[Vector3] = [Vector3(-0.575, 1.10, z), Vector3(-0.545, 1.385, z), Vector3(-0.42, 1.685, z), Vector3(0.02, 1.685, z), Vector3(0.53, 1.335, z), Vector3(0.575, 1.10, z)]
		kit.pipe(strap, 0.014, Color("F4F1E6"), false, 8)
	# Lifting rails on the roof.
	for side: float in [-1.0, 1.0]:
		kit.pipe([Vector3(side * 0.44, 1.97, -0.26), Vector3(side * 0.44, 2.05, -0.22), Vector3(side * 0.44, 2.05, 0.70), Vector3(side * 0.44, 1.97, 0.74)], 0.022, FRAME)


## A box with a frame round its edges.
func _crate(kit: Shapes, at: Vector3, size: Vector3, face: Color, edge: Color) -> void:
	kit.box(at, size - Vector3.ONE * 0.03, face, Basis.IDENTITY, 0.0)
	var half := size * 0.5
	var bar := 0.045
	for a: float in [-1.0, 1.0]:
		for b: float in [-1.0, 1.0]:
			kit.box(at + Vector3(0, a * (half.y - bar * 0.5), b * (half.z - bar * 0.5)), Vector3(size.x, bar, bar), edge, Basis.IDENTITY, 0.0)
			kit.box(at + Vector3(a * (half.x - bar * 0.5), 0, b * (half.z - bar * 0.5)), Vector3(bar, size.y - bar * 2.0, bar), edge, Basis.IDENTITY, 0.0)
			kit.box(at + Vector3(a * (half.x - bar * 0.5), b * (half.y - bar * 0.5), 0), Vector3(bar, bar, size.z - bar * 2.0), edge, Basis.IDENTITY, 0.0)


## Lenses that light up with the headlights.
func _draw_markers(kit: Shapes) -> void:
	if variant == "town_patrol":
		for side: float in [-1.0, 1.0]:
			kit.box(Vector3(side * 0.315, 2.112, 0.10), Vector3(0.44, 0.095, 0.22), Color("2E8BFF") if side < 0.0 else Color("FF3B3B"), Basis.IDENTITY, 0.03)
	else:
		for side: float in [-1.0, 1.0]:
			kit.shell(Transform3D(Basis.IDENTITY, Vector3(side * 0.43, 0.645, -1.66)), [[-0.044, 0.066, 0.066], [-0.056, 0.058, 0.058], [-0.064, 0.02, 0.02]], AMBER, 2.0)


func _build_rim() -> void:
	column.position = RIM_CENTRE
	column.rotation.x = -RIM_LEAN
	hub.add_child(column)
	rim = _hold_piece(_piece(column, "SteeringWheel"))
	rim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _draw_rim(kit: Shapes) -> void:
	var ring: Array[Vector3] = []
	for i in 20:
		ring.append(Vector3(cos(TAU * i / 20), sin(TAU * i / 20), 0) * RIM_RADIUS)
	kit.pipe(ring, 0.0135, RUBBER, true)
	for angle: float in [0.0, PI, -PI * 0.5]:
		var out := Vector3(cos(angle), sin(angle), 0)
		kit.box(out * RIM_RADIUS * 0.5 + Vector3(0, 0, -0.010), Vector3(RIM_RADIUS, 0.026, 0.010), METAL, Basis(Vector3.BACK, angle))
	kit.shell(Transform3D.IDENTITY, [[-0.03, 0.030, 0.030], [-0.01, 0.046, 0.046], [0.006, 0.042, 0.042], [0.012, 0.030, 0.030]], _look["body"], 2.6)
	# A mark at the top shows how far the wheel is turned.
	kit.pipe([Vector3(-0.026, RIM_RADIUS - 0.002, 0), Vector3(0, RIM_RADIUS, 0), Vector3(0.026, RIM_RADIUS - 0.002, 0)], 0.0148, YELLOW)


func _build_dials() -> void:
	var kit := Shapes.new()
	var face := Basis(Vector3.RIGHT, -DIAL_LEAN)
	for i in 2:
		var at := DIALS[i] + face * Vector3(0, 0, 0.004)
		var r := DIAL_RADIUS[i]
		kit.disc(at, face.z, r, CREAM, 28)
		var ticks: int = [10, 5][i]
		for k in ticks:
			var part := float(k) / (ticks - 1)
			var turn := NEEDLE_FROM - NEEDLE_SWEEP * part
			var out := face * Vector3(-sin(turn), cos(turn), 0)
			var hot := part > 0.85 if i == 0 else part < 0.2
			var big := k % 3 == 0 or i == 1
			kit.box(at + out * r * 0.82 + face.z * 0.001, Vector3(0.008 if big else 0.005, r * (0.24 if big else 0.16), 0.002), RED if hot else FRAME, face * Basis(Vector3.BACK, turn))
	_dials = _hold_piece(kit.single(hub, null, "Dials"))
	_dials.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Dials glow a little when the lights are on, so they read at night.
	_dial_paint = _dials.material_override as ShaderMaterial
	for i in 2:
		var r := DIAL_RADIUS[i]
		kit.box(Vector3(0, r * 0.34, 0), Vector3(0.008, r * 0.84, 0.003), NEEDLE)
		kit.disc(Vector3(0, 0, 0.004), Vector3.BACK, 0.012, FRAME, 12)
		var pivot := Node3D.new()
		pivot.transform = Transform3D(face, DIALS[i] + face * Vector3(0, 0, 0.008))
		hub.add_child(pivot)
		var needle := _hold_piece(kit.single(pivot, null, "Needle%d" % i))
		needle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_needles.append(needle)
	kit.box(Vector3(-0.112, 1.0, -0.282), Vector3(0.007, 0.026, 0.028), METAL)
	kit.box(Vector3(-0.112, 1.003, -0.258), Vector3(0.010, 0.038, 0.026), YELLOW)
	kit.pipe([Vector3(-0.112, 0.99, -0.262), Vector3(-0.107, 0.95, -0.258), Vector3(-0.115, 0.915, -0.262)], 0.0035, RED, false, 6)
	_key = _hold_piece(kit.single(hub, null, "Key"))
	kit.pipe([Vector3(-0.107, 0.975, -0.305), Vector3(-0.097, 0.93, -0.285), Vector3(-0.132, 0.90, -0.29), Vector3(-0.122, 0.86, -0.30)], 0.0045, RED, false, 6)
	kit.pipe([Vector3(-0.119, 0.975, -0.305), Vector3(-0.142, 0.93, -0.28), Vector3(-0.107, 0.89, -0.285), Vector3(-0.112, 0.85, -0.29)], 0.0045, YELLOW, false, 6)
	kit.pipe([Vector3(-0.127, 0.978, -0.305), Vector3(-0.157, 0.94, -0.29), Vector3(-0.147, 0.90, -0.29)], 0.0045, WIRE, false, 6)
	_wires = _hold_piece(kit.single(hub, null, "Wires"))
	for part: MeshInstance3D in [_key, _wires]:
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _build_lamps() -> void:
	var kit := Shapes.new()
	for lamp in LAMPS:
		kit.shell(Transform3D(Basis.IDENTITY, lamp), [[-0.034, 0.099, 0.099], [-0.048, 0.090, 0.090], [-0.058, 0.055, 0.055], [-0.061, 0.01, 0.01]], Color.WHITE, 2.0)
	kit.single(hub, _lens, "HeadlightLenses")
	for side: float in [-1.0, 1.0]:
		kit.box(Vector3(side * 0.36, 0.78, 1.43), Vector3(0.15, 0.17, 0.05), Color.WHITE, Basis.IDENTITY, 0.02)
	kit.box(Vector3(0, 1.255, 0.812), Vector3(0.34, 0.03, 0.02), Color.WHITE, Basis.IDENTITY, 0.008)
	kit.single(hub, _tail, "Taillights")
	_marker_paint.vertex_color_use_as_albedo = true
	_marker_paint.vertex_color_is_srgb = true
	_marker_paint.roughness = 0.9
	_markers = _piece(hub, "Markers")
	_markers.material_override = _marker_paint
	_markers.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_brake_glow.position = Vector3(0, 0.35, 2.15)  # Low and behind, so it lights the road and not the paint.
	_brake_glow.light_color = Color("FF2A2A")
	_brake_glow.light_energy = 0.5
	_brake_glow.light_specular = 0.0
	_brake_glow.omni_range = 2.3
	_brake_glow.distance_fade_enabled = true
	_brake_glow.distance_fade_begin = 45.0
	_brake_glow.distance_fade_length = 10.0
	hub.add_child(_brake_glow)
	kit.box(Vector3(0.05, 1.066, -0.2965), Vector3(0.15, 0.030, 0.004), Color.WHITE, Basis(Vector3.RIGHT, -DIAL_LEAN))
	kit.single(hub, _radio, "RadioScreen").cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for lamp in LAMPS:
		var beam := SpotLight3D.new()
		beam.position = lamp + Vector3(0, 0, -0.08)
		beam.rotation = Vector3(-0.055, -signf(lamp.x) * 0.05, 0)
		beam.light_color = Color("FFE9B0")
		beam.light_energy = 5.0
		beam.spot_range = 46.0
		beam.spot_angle = 33.0
		beam.spot_attenuation = 0.7
		beam.spot_angle_attenuation = 1.3
		beam.light_specular = 0.1
		beam.distance_fade_enabled = true
		beam.distance_fade_begin = 90.0
		beam.distance_fade_length = 20.0
		hub.add_child(beam)
		_beams.append(beam)


func _draw_tyre(kit: Shapes) -> void:
	var r := tyre_radius
	var extra: float = (_look["tyre"] as Vector2).y
	var beefy := extra > 0.0
	var wide := func(x: float) -> float: return x + signf(x) * extra
	kit.turned(Vector3.ZERO, [[wide.call(-0.085), r * 0.62], [wide.call(-0.112), r * 0.76], [wide.call(-0.108), r * 0.90], [wide.call(-0.075), r * 0.975], [wide.call(0.075), r * 0.975], [wide.call(0.108), r * 0.90], [wide.call(0.112), r * 0.76], [wide.call(0.085), r * 0.62]], RUBBER, 30)
	var lugs := 14 if beefy else 20
	for i in lugs:
		for side: float in [-1.0, 1.0]:
			var turn := Basis(Vector3.RIGHT, TAU * (i + (0.5 if side > 0.0 else 0.0)) / lugs)
			var size := Vector3(0.13, r * 0.09, 0.085) if beefy else Vector3(0.10, r * 0.066, 0.055)
			kit.box(turn * Vector3(side * (0.072 if beefy else 0.052), r - size.y * 0.5, 0), size, RUBBER.lightened(0.05), turn * Basis(Vector3.UP, side * 0.35), 0.0)
	# The outer face is +X. The rim is dished, with five fat spokes.
	kit.turned(Vector3(extra, 0, 0), [[0.030, 0.02], [0.030, r * 0.56], [0.094, r * 0.60], [0.102, r * 0.655], [0.080, r * 0.67], [-0.080, r * 0.66]], _look["rim"], 30)
	for i in 5:
		var turn := Basis(Vector3.RIGHT, TAU * i / 5)
		kit.box(turn * Vector3(0.062 + extra, r * 0.34, 0), Vector3(0.045, r * 0.52, 0.062), _look["spoke"], turn, 0.016)
	kit.turned(Vector3(extra, 0, 0), [[0.05, 0.058], [0.10, 0.052], [0.112, 0.034], [0.114, 0.004]], _look["cap"], 16)


func _build_wheels() -> void:
	var kit := Shapes.new()
	for i in 4:
		var wheel := Node3D.new()
		add_child(wheel)
		_wheels.append(wheel)
		var turning := _piece(wheel, "Tyre")
		turning.material_override = _paint
		_tyres.append(turning)
		if WHEELS[i].x < 0.0:
			turning.rotation_order = EULER_ORDER_YXZ
			turning.rotation.y = PI
	for z: float in [-0.14, 0.14]:
		kit.tube(Vector3(0, 0, z), Vector3(0, 1, z * 0.25), 0.022, TRIM, 8)
	var arm := kit.single(self, _paint, "Arm")
	for i in 9:
		var y := 0.18 + i * 0.075
		kit.turned(Vector3.ZERO, [[y, 0.030], [y + 0.018, 0.048], [y + 0.036, 0.030]], YELLOW, 12)
	kit.turned(Vector3.ZERO, [[0.0, 0.020], [0.55, 0.020], [0.56, 0.028], [1.0, 0.028]], METAL, 10)
	var spring := kit.single(self, _paint, "Spring")
	for i in 4:
		for made: Array in [[arm, _arms], [spring, _springs]]:
			var pivot := Node3D.new()
			hub.add_child(pivot)
			(made[1] as Array).append(pivot)
			var part := made[0] as MeshInstance3D if i == 0 else (made[0] as MeshInstance3D).duplicate() as MeshInstance3D
			if i == 0:
				part.reparent(pivot, false)
			else:
				pivot.add_child(part)
			if made[0] == spring:
				# Turned shapes lie along X; the part stretches along Y.
				part.basis = Basis(Vector3.BACK, PI * 0.5)
			part.visibility_range_end = SPARE_DISTANCE
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _hold_piece(piece: MeshInstance3D) -> MeshInstance3D:
	piece.material_override = _paint.duplicate()
	_held.append(piece)
	return piece

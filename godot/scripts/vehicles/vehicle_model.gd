extends Node3D
## The looks every vehicle class shares: a body on its springs, wheels, a dashboard, lights, and the
## exact close-up view from the seat. Forward is -Z and the ground is y = 0. It only shows what it
## is told; drivable_buggy.gd decides everything.
##
## Each class has its own file that sculpts its body. Each region has its own paint and load for
## every class: dress() changes one into another.

const PARKED_LIGHT := 0.35  # How much of their light the lamps of an empty vehicle give.
const ShadowDouble := preload("res://scripts/shadow_double.gd")
const Shapes := preload("res://scripts/vehicles/vehicle_mesh.gd")
const Profiles := preload("res://scripts/vehicles/vehicle_profiles.gd")
const PAINT := preload("res://scripts/vehicles/vehicle_paint.gdshader")
const Mount := preload("res://scripts/vehicles/gun_mount.gd")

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
const REGIONS: Array[String] = ["town_patrol", "mountain_trail", "desert_baja", "harbor_utility"]

## The cockpit, as laid out in the buggy. Other classes move the dashboard with cockpit, and move
## and lean the seats with seating.
## Where the feet of a seated player go. The driver sits on the left.
const SEATS: Array[Vector3] = [Vector3(-0.36, 0.36, -0.03), Vector3(0.36, 0.36, -0.03)]
const EYE := Vector3(0, 1.24, 0.43)  # From the feet.
const RIM_CENTRE := Vector3(-0.36, 1.16, -0.08)
const RIM_RADIUS := 0.165
const RIM_LEAN := 0.42
const DASH_CENTRE := Vector3(-0.06, 1.03, -0.32)
const DIALS: Array[Vector3] = [Vector3(-0.448, 1.085, -0.274), Vector3(-0.274, 1.085, -0.274)]
const DIAL_RADIUS: Array[float] = [0.078, 0.062]
const DIAL_LEAN := 0.35
## Needles sweep from here, this far, turning clockwise.
const NEEDLE_FROM := 2.2
const NEEDLE_SWEEP := 4.4
const SPARE_DISTANCE := 70.0
const WHEELBASE: float = Profiles.PROFILES["dune_buggy"]["wheelbase"]  # The default buggy's.
const GLASS := Color(0.62, 0.80, 0.88, 0.30)

var kind := Profiles.DEFAULT
var hub := Node3D.new()  # The body, over the wheels.
var cabin := Node3D.new()  # Everything on the dashboard.
var column := Node3D.new()
var rim: MeshInstance3D
var variant := DEFAULT_VARIANT
var tyre_radius := 0.34
## The rest of the layout, which a class sets in _lay_out().
var wheels: Array[Vector3] = []
var cockpit := Transform3D.IDENTITY
var seating := Transform3D.IDENTITY
var lamps: Array[Vector3] = [Vector3(-0.36, 0.86, -1.43), Vector3(0.36, 0.86, -1.43)]
var tail_at := Vector3(0, 0.35, 2.15)  # The brake light's glow on the road.
var arm_from := Vector3(0.24, 0.41, 0.0)
var spring_from := Vector3(0.40, 0.76, 0.05)
var knuckle_in := 0.13
var mount: Mount  # The gun that the second seat can work, on the classes that carry one.
var _paint := ShaderMaterial.new()
var _body: MeshInstance3D
var _shadow: MeshInstance3D
var _shade_apart := false
var _glass: MeshInstance3D
var _needles: Array[MeshInstance3D] = []
var _dials: MeshInstance3D
var _wheels: Array[Node3D] = []
var _arms: Array[Node3D] = []
var _springs: Array[Node3D] = []
var _lens := StandardMaterial3D.new()
var _tail := StandardMaterial3D.new()
var _radio := StandardMaterial3D.new()
var _dial_paint: ShaderMaterial
var _screen: MeshInstance3D
var _lenses: MeshInstance3D
var _beams: Array[SpotLight3D] = []
var _parked := false
var _key: MeshInstance3D
var _wires: MeshInstance3D
var _held: Array[MeshInstance3D] = []
var _is_held := false
var _look: Dictionary = {}
var _markers: MeshInstance3D  # A lightbar or fog lights, when a variant has them.
var _marker_paint := StandardMaterial3D.new()
var _brake_glow := OmniLight3D.new()
var _tyres: Array[MeshInstance3D] = []

## Meshes shared by every vehicle that looks the same, for as long as one of them needs it.
static var _shared: Dictionary = {}  # "class/variant/part" -> WeakRef


func _init() -> void:
	add_child(hub)
	hub.add_child(cabin)
	hub.add_child(_brake_glow)
	cabin.add_child(column)


func _ready() -> void:
	_paint.shader = PAINT
	wheels.assign(Profiles.of(kind)["wheels"])
	_lay_out()
	cabin.transform = cockpit
	_build_body()
	_build_rim()
	_build_dials()
	_build_lamps()
	_build_wheels()
	if Mount.fits(kind):
		mount = Mount.new(kind)
		hub.add_child(mount)
	dress(variant)
	show_lights(false, false)
	show_radio(false)
	show_ignition(true, false)


# What each class decides

## The paint for each variant.
func looks() -> Dictionary:
	return {}


func _lay_out() -> void:
	pass


func _draw_body(_kit: Shapes) -> void:
	pass


## Lenses that light up with the headlights.
func _draw_markers(_kit: Shapes) -> void:
	pass


func _has_markers() -> bool:
	return false


func _draw_glass(_kit: Shapes) -> void:
	pass


func _draw_lenses(_kit: Shapes) -> void:
	pass


func _draw_tail(_kit: Shapes) -> void:
	pass


## The outer face of a wheel is +X.
func _draw_tyre(_kit: Shapes, _wheel: int) -> void:
	pass


## Puts the driver's feet somewhere else, with the seat leaning back.
func _seat_at(feet: Vector2, back: float) -> void:
	var turn := Basis(Vector3.RIGHT, back)
	seating = Transform3D(turn, Vector3(0, feet.x, feet.y) - turn * Vector3(0, SEATS[0].y, SEATS[0].z))


# Dressing

## Changes the paint and the sculpted parts. Unknown names get the default.
func dress(wanted: String) -> void:
	variant = wanted if wanted in REGIONS else DEFAULT_VARIANT
	_look = looks()[variant]
	if _body == null:
		return  # Not built yet; _ready() comes back here.
	tyre_radius = wheels[0].y + (_look.get("tyre", Vector2.ZERO) as Vector2).x
	_body.mesh = _part("Body", _draw_body)
	# The sun draws the body once more for each stretch of shadows, and needs far less of it.
	var coarse := ShadowDouble.thin(_body.mesh as ArrayMesh)
	_shadow.mesh = coarse if coarse else _body.mesh
	_shade_apart = coarse != null
	_shade(_is_held)
	rim.mesh = _part("SteeringWheel", _draw_rim)
	_markers.mesh = _part("Markers", _draw_markers) if _has_markers() else null
	for i in _tyres.size():
		var same := 0 if wheels[i].y == wheels[0].y else i
		_tyres[i].mesh = _part("Tyre%d" % same, _draw_tyre.bind(same))


func _part(title: String, draw: Callable) -> Mesh:
	var key := kind + "/" + variant + "/" + title
	var kept: WeakRef = _shared.get(key)
	var mesh: Mesh = kept.get_ref() if kept else null
	if mesh == null:
		var kit := Shapes.new()
		draw.call(kit)
		mesh = kit.mesh()
		_shared[key] = weakref(mesh)
	return mesh


# Where things are

## Where a seated player's feet go, and how far their seat leans back.
func seat_place(seat: int) -> Transform3D:
	return Transform3D(seating.basis, seating * SEATS[seat])


func eye(seat: int) -> Vector3:
	return seating * (SEATS[seat] + EYE)


func dash_point() -> Vector3:
	return cockpit * DASH_CENTRE


func rim_centre() -> Vector3:
	return cockpit * RIM_CENTRE


## The limbs a driver holds on with: three bones, where the last one goes and where the joint
## between points.
func driver_limbs() -> Array:
	var limbs: Array = []
	for hand: Array in [["r", 0.12, 1.0], ["l", PI - 0.12, -1.0]]:
		var side: float = hand[2]
		var wrist := rim_point(hand[1]).origin + cockpit.basis * Vector3(side * 0.03, -0.015, 0.06)
		var elbow := seating * (SEATS[0] + Vector3(side * 0.42, 0.55, 0.30))
		limbs.append(["upperarm_" + hand[0], "lowerarm_" + hand[0], "hand_" + hand[0], wrist, elbow])
	return limbs


# What it shows

## Heights are how far each wheel sits above its resting place. `flats` squashes a blown tyre.
func pose_wheels(heights: Array[float], steer: float, spins: Array[float], flats: Array = []) -> void:
	for i in wheels.size():
		var side := signf(wheels[i].x)
		var squash := float(flats[i]) if i < flats.size() else 1.0
		var centre := wheels[i] + Vector3(0, heights[i] + tyre_radius * squash - wheels[0].y, 0)
		_wheels[i].position = centre
		_wheels[i].rotation = Vector3(0, -steer if i < 2 else 0.0, 0)
		var tyre := _wheels[i].get_child(0) as Node3D
		tyre.basis = _rolled(-spins[i], squash) * Basis(Vector3.UP, PI if side < 0.0 else 0.0)
		# The arm and spring reach from the body to the wheel, so they show the travel.
		var knuckle := hub.transform.affine_inverse() * (centre - Vector3(side * knuckle_in, 0, 0))
		_stretch(_arms[i], Vector3(side * arm_from.x, arm_from.y, wheels[i].z), knuckle)
		_stretch(_springs[i], Vector3(side * spring_from.x, spring_from.y, wheels[i].z + spring_from.z * (1.0 if i < 2 else -1.0)), knuckle + Vector3(-side * 0.03, 0.03, 0))


## A tyre turned this far. A flat one is squashed where it meets the ground, and not round with the wheel.
static func _rolled(angle: float, squash: float) -> Basis:
	return Basis.from_scale(Vector3(1.0, squash, lerpf(1.0, 0.9, 1.0 - squash))) * Basis(Vector3.RIGHT, angle)


func pose_dash(rim_turn: float, speed: float, fuel: float) -> void:
	rim.rotation.z = -rim_turn
	_needles[0].rotation.z = NEEDLE_FROM - NEEDLE_SWEEP * clampf(speed, 0.0, 1.0)
	_needles[1].rotation.z = NEEDLE_FROM - NEEDLE_SWEEP * clampf(fuel, 0.0, 1.0)


func show_lights(on: bool, braking: bool, bright := false, tails := false) -> void:
	for beam in _beams:
		beam.visible = on
		beam.light_energy = (11.0 if bright else 7.0) * (PARKED_LIGHT if _parked else 1.0)
		beam.spot_range = 78.0 if bright else 46.0
	_glow(_lens, (Color("FFFFFF") if bright else Color("FFEDB0")) if on else Color("CFCBC0"), on)
	var tail_on := on or braking or tails
	_glow(_tail, Color("FF2A2A") if braking else (Color("C01038") if tail_on else Color("7A1230")), tail_on)
	_glow(_marker_paint, Color.WHITE if on else Color(0.80, 0.80, 0.80), on)
	_dial_paint.set_shader_parameter("lit", 1.0 if on else 0.0)


## The brake light on the road, from 0 to 1. It swells with the pedal.
func pose_glow(amount: float) -> void:
	_brake_glow.visible = amount > 0.02
	_brake_glow.light_energy = 2.15 * amount


## Nobody is on it and it stands still. Its lamps live off the battery, and a bike leans on its stand.
func show_parked(on: bool) -> void:
	if on == _parked:
		return
	_parked = on
	for beam in _beams:
		beam.light_energy *= PARKED_LIGHT if on else 1.0 / PARKED_LIGHT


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
	var turned := cockpit * column.transform * Transform3D(rim.basis, Vector3.ZERO)
	var out := Vector3(cos(angle), sin(angle), 0)
	return turned * Transform3D(Basis(Vector3.BACK, angle), out * RIM_RADIUS)


func _set_held(on: bool) -> void:
	for piece in _held:
		(piece.material_override as ShaderMaterial).set_shader_parameter("held", on)
	_shade(on)
	_glass.visible = not on


## Whether the body throws its own shadow or its stand-in does.
func _shade(held: bool) -> void:
	var apart := held or _shade_apart
	_body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if apart else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_shadow.visible = apart


static func _glow(paint: StandardMaterial3D, color: Color, on: bool) -> void:
	paint.albedo_color = WorldGrade.hot(color) if on else color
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
	_glass = _piece(hub, "Glass")
	var pane := StandardMaterial3D.new()
	pane.albedo_color = GLASS
	pane.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pane.cull_mode = BaseMaterial3D.CULL_DISABLED
	pane.roughness = 0.1
	pane.metallic_specular = 0.7
	_glass.material_override = pane
	_glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var kit := Shapes.new()
	_draw_glass(kit)
	if not kit.is_empty():
		_glass.mesh = kit.mesh()


static func _piece(root: Node3D, title: String) -> MeshInstance3D:
	var made := MeshInstance3D.new()
	made.name = title
	root.add_child(made)
	return made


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


func _build_rim() -> void:
	column.position = RIM_CENTRE
	column.rotation.x = -RIM_LEAN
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
	_dials = _hold_piece(kit.single(cabin, null, "Dials"))
	_dials.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Dials glow a little when the lights are on, so they read at night.
	_dial_paint = _dials.material_override as ShaderMaterial
	for i in 2:
		var r := DIAL_RADIUS[i]
		kit.box(Vector3(0, r * 0.34, 0), Vector3(0.008, r * 0.84, 0.003), NEEDLE)
		kit.disc(Vector3(0, 0, 0.004), Vector3.BACK, 0.012, FRAME, 12)
		var pivot := Node3D.new()
		pivot.transform = Transform3D(face, DIALS[i] + face * Vector3(0, 0, 0.008))
		cabin.add_child(pivot)
		var needle := _hold_piece(kit.single(pivot, null, "Needle%d" % i))
		needle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_needles.append(needle)
	kit.box(Vector3(-0.112, 1.0, -0.282), Vector3(0.007, 0.026, 0.028), METAL)
	kit.box(Vector3(-0.112, 1.003, -0.258), Vector3(0.010, 0.038, 0.026), YELLOW)
	kit.pipe([Vector3(-0.112, 0.99, -0.262), Vector3(-0.107, 0.95, -0.258), Vector3(-0.115, 0.915, -0.262)], 0.0035, RED, false, 6)
	_key = _hold_piece(kit.single(cabin, null, "Key"))
	kit.pipe([Vector3(-0.107, 0.975, -0.305), Vector3(-0.097, 0.93, -0.285), Vector3(-0.132, 0.90, -0.29), Vector3(-0.122, 0.86, -0.30)], 0.0045, RED, false, 6)
	kit.pipe([Vector3(-0.119, 0.975, -0.305), Vector3(-0.142, 0.93, -0.28), Vector3(-0.107, 0.89, -0.285), Vector3(-0.112, 0.85, -0.29)], 0.0045, YELLOW, false, 6)
	kit.pipe([Vector3(-0.127, 0.978, -0.305), Vector3(-0.157, 0.94, -0.29), Vector3(-0.147, 0.90, -0.29)], 0.0045, WIRE, false, 6)
	_wires = _hold_piece(kit.single(cabin, null, "Wires"))
	for part: MeshInstance3D in [_key, _wires]:
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _build_lamps() -> void:
	var kit := Shapes.new()
	_draw_lenses(kit)
	_lenses = kit.single(hub, _lens, "HeadlightLenses")
	_draw_tail(kit)
	kit.single(hub, _tail, "Taillights")
	_marker_paint.vertex_color_use_as_albedo = true
	_marker_paint.vertex_color_is_srgb = true
	_marker_paint.roughness = 0.9
	_markers = _piece(hub, "Markers")
	_markers.material_override = _marker_paint
	_markers.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_brake_glow.position = tail_at  # Low and behind, so it lights the road and not the paint.
	_brake_glow.light_color = Color("FF2A2A")
	_brake_glow.light_energy = 0.0
	_brake_glow.visible = false
	_brake_glow.light_specular = 0.0
	_brake_glow.omni_range = 3.2
	_brake_glow.distance_fade_enabled = true
	_brake_glow.distance_fade_begin = 45.0
	_brake_glow.distance_fade_length = 10.0
	kit.box(Vector3(0.05, 1.066, -0.2965), Vector3(0.15, 0.030, 0.004), Color.WHITE, Basis(Vector3.RIGHT, -DIAL_LEAN))
	_screen = kit.single(cabin, _radio, "RadioScreen")
	_screen.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for lamp in lamps:
		var beam := SpotLight3D.new()
		beam.position = lamp + Vector3(0, 0, -0.08)
		beam.rotation = Vector3(-0.055, -signf(lamp.x) * 0.05, 0)
		beam.light_color = Color("FFE9B0")
		beam.light_energy = 7.0
		beam.spot_range = 46.0
		beam.spot_angle = 33.0
		beam.spot_attenuation = 0.35
		beam.spot_angle_attenuation = 1.3
		beam.light_specular = 0.1
		beam.distance_fade_enabled = true
		beam.distance_fade_begin = 90.0
		beam.distance_fade_length = 20.0
		hub.add_child(beam)
		_beams.append(beam)


func _build_wheels() -> void:
	var kit := Shapes.new()
	for i in wheels.size():
		var wheel := Node3D.new()
		add_child(wheel)
		_wheels.append(wheel)
		var turning := _piece(wheel, "Tyre")
		turning.material_override = _paint
		_tyres.append(turning)
		if wheels[i].x < 0.0:
			turning.rotation.y = PI
	for z: float in [-0.14, 0.14]:
		kit.tube(Vector3(0, 0, z), Vector3(0, 1, z * 0.25), 0.022, TRIM, 8)
	var arm := kit.single(self, _paint, "Arm")
	for i in 9:
		var y := 0.18 + i * 0.075
		kit.turned(Vector3.ZERO, [[y, 0.030], [y + 0.018, 0.048], [y + 0.036, 0.030]], YELLOW, 12)
	kit.turned(Vector3.ZERO, [[0.0, 0.020], [0.55, 0.020], [0.56, 0.028], [1.0, 0.028]], METAL, 10)
	var spring := kit.single(self, _paint, "Spring")
	for i in wheels.size():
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


# Shapes that several classes use

## The dashboard and both seats, where this class has them.
func _draw_cockpit(kit: Shapes) -> void:
	kit.frame = cockpit
	_dash(kit)
	kit.frame = seating
	for seat in SEATS:
		_seat(kit, seat.x)
	kit.frame = Transform3D.IDENTITY


## A height or a width that changes smoothly along a body. Points are [z, value], front to back.
static func _along(points: Array, z: float) -> float:
	if z <= points[0][0]:
		return points[0][1]
	for i in range(1, points.size()):
		if z <= points[i][0]:
			var a: Array = points[i - 1]
			var b: Array = points[i]
			var before: Array = points[maxi(0, i - 2)]
			var after: Array = points[mini(points.size() - 1, i + 1)]
			return cubic_interpolate(a[1], b[1], before[1], after[1], (z - a[0]) / (b[0] - a[0]))
	return points[-1][1]


## A painted band lying on a deck, between two distances from its middle.
func _band(kit: Shapes, stops: Array, from: float, to: float, color: Color, lift := 0.005) -> void:
	for i in stops.size() - 1:
		var a: Array = stops[i]
		var b: Array = stops[i + 1]
		var spot := func(stop: Array, x: float) -> Vector3:
			return Vector3(x, stop[2] + stop[3] * (1.0 - pow(minf(1.0, absf(x) / stop[1]), 2.4)) + lift, stop[0])
		for part in 3:
			var left := lerpf(from, to, part / 3.0)
			var right := lerpf(from, to, (part + 1) / 3.0)
			kit.quad(spot.call(a, left), spot.call(a, right), spot.call(b, right), spot.call(b, left), Vector3.UP, color)


## A raised lip round a wheel arch, between two angles measured from the front.
func _lip(kit: Shapes, at: Vector3, radius: float, half: float, thick: float, color: Color, from := 0.02, to := PI - 0.02) -> void:
	var rows: Array[PackedVector3Array] = []
	for i in 19:
		var turn := lerpf(from, to, i / 18.0)
		var out := Vector3(0, sin(turn), -cos(turn))
		rows.append(Shapes.outline(at + out * radius, Vector3.RIGHT, out, Vector2(half, thick), 4.0, 16))
	kit.loft(rows, color)


## A car tyre on a dished wheel. The tread is cut into blocks: two rows, set at a slant.
func _road_wheel(kit: Shapes, r: float, half: float, inner: float, blocks: int, depth: float, spokes: int) -> void:
	kit.turned(Vector3.ZERO, [[-half * 0.80, r * inner], [-half, r * lerpf(inner, 1.0, 0.45)], [-half * 0.97, r * 0.92], [-half * 0.74, r * 0.985 - depth], [half * 0.74, r * 0.985 - depth], [half * 0.97, r * 0.92], [half, r * lerpf(inner, 1.0, 0.45)], [half * 0.80, r * inner]], RUBBER, 36)
	for i in blocks:
		for side: float in [-1.0, 1.0]:
			var turn := Basis(Vector3.RIGHT, TAU * (i + (0.5 if side > 0.0 else 0.0)) / blocks)
			var size := Vector3(half * 0.92, depth + r * 0.03, TAU * r / blocks * 0.56)
			kit.box(turn * Vector3(side * half * 0.47, r - size.y * 0.5, 0), size, RUBBER.lightened(0.05), turn * Basis(Vector3.UP, side * 0.30), 0.0)
	var face := half * 0.86
	kit.turned(Vector3.ZERO, [[face * 0.25, 0.02], [face * 0.25, r * inner * 0.86], [face, r * inner * 0.93], [face * 1.08, r * inner * 1.02], [face * 0.8, r * inner * 1.05], [-face, r * inner * 1.04]], _look["rim"], 36)
	for i in spokes:
		var turn := Basis(Vector3.RIGHT, TAU * i / spokes)
		kit.box(turn * Vector3(face * 0.62, r * inner * 0.52, 0), Vector3(face * 0.55, r * inner * 0.84, r * 1.05 / spokes), _look["spoke"], turn, 0.016)
	kit.turned(Vector3.ZERO, [[face * 0.4, r * 0.17], [face * 0.98, r * 0.15], [face * 1.12, r * 0.10], [face * 1.14, 0.004]], _look["cap"], 18)

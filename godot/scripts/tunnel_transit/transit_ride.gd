extends SubViewport
## The ride as it is seen from the pod: its front window, and the lit tube rushing by. This is a
## small world of its own, so the weather and the time of day never get in, and it only exists
## from when a board is opened until the doors open again.

const Kit := preload("res://scripts/map_kit.gd")
const Surface := preload("res://scripts/world_gen/surfaces/surface_pbr.gd")

const RADIUS := 2.5
const AXIS := 1.35  # The middle of the tube over the pod's floor.
const RING := 4.0  # Metres of tube in one piece.
const RINGS := 30
const FACETS := 14
const TOP_SPEED := 52.0
const PICK_UP := 1.1  # Seconds to get there.
const LAMP_EVERY := 3  # Rings between the lights that sweep through the pod.
const MOST := Vector2i(1600, 900)

const LINING := Color("B4B6B2")
const STEEL := Color("5F6B75")
const DARK := Color("272E35")
const SHELL := Color("E4E8EA")
const CYAN := Color("7FE0E6")
const AMBER := Color("E2A92A")

var _tube: Node3D
var _cabin: Node3D
var _eye: Camera3D
var _sign: Label3D
var _age := 0.0
var _far := 0.0
var _going := false


func _init() -> void:
	name = "TransitRide"
	own_world_3d = true
	msaa_3d = Viewport.MSAA_2X
	render_target_update_mode = SubViewport.UPDATE_ALWAYS
	handle_input_locally = false


func _ready() -> void:
	size = Vector2i(get_tree().root.size).min(MOST).max(Vector2i(320, 180))
	var air := WorldEnvironment.new()
	air.environment = Environment.new()
	air.environment.background_mode = Environment.BG_COLOR
	air.environment.background_color = Color("0B1216")
	air.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	air.environment.ambient_light_color = Color("9DB4BE")
	air.environment.ambient_light_energy = 0.55
	air.environment.fog_enabled = true
	air.environment.fog_mode = Environment.FOG_MODE_DEPTH
	air.environment.fog_light_color = Color("14252C")
	air.environment.fog_depth_begin = 20.0
	air.environment.fog_depth_end = 105.0
	add_child(air)
	_build_tube()
	_build_cabin()
	_eye = Camera3D.new()
	_eye.position = Vector3(0.0, 1.42, 0.75)
	_eye.fov = 74.0
	_eye.near = 0.05
	_eye.far = 130.0
	add_child(_eye)
	_eye.make_current()


func leave_for(dest: String) -> void:
	_sign.text = dest.to_upper()
	_sign.pixel_size = minf(0.0021, 0.96 / (_sign.text.length() * 44.0))  # Within the screen.
	_age = 0.0
	_going = true


func _process(delta: float) -> void:
	if not _going:
		return
	_age += delta
	var pace := smoothstep(0.0, PICK_UP, _age)
	_far += TOP_SPEED * pace * delta
	_tube.position.z = fposmod(_far, RING * LAMP_EVERY)
	var shake := pace * 0.006
	_cabin.position = Vector3(sin(_age * 23.0) * shake, sin(_age * 31.0) * shake, 0.0)
	_cabin.rotation.z = sin(_age * 3.1) * 0.008 * pace
	_eye.fov = 74.0 + 6.0 * pace


func _build_tube() -> void:
	_tube = Node3D.new()
	add_child(_tube)
	var kit := Kit.new()
	kit.ground_shade = false
	var stone := Surface.marked(LINING, Surface.Kind.AGED)
	var steel := Surface.marked(STEEL, Surface.Kind.STEEL)
	var middle := Vector3(0, AXIS, 0)
	for k in FACETS:
		var a := TAU * k / FACETS
		var b := TAU * (k + 1) / FACETS
		var one := middle + Vector3(cos(a), sin(a), 0) * RADIUS
		var two := middle + Vector3(cos(b), sin(b), 0) * RADIUS
		var back := Vector3(0, 0, -RING)
		kit.quad(one, two, two + back, one + back, middle - (one + two) * 0.5, stone.darkened(0.06 * (k % 2)))
		# A steel rib where two pieces of lining meet.
		var turn := Basis(Vector3.BACK, (a + b) * 0.5)
		kit.box(middle + turn * Vector3(RADIUS - 0.06, 0, -0.12), Vector3(0.16, one.distance_to(two) + 0.04, 0.24), steel, turn, 0.0)
	kit.box(Vector3(0, AXIS - RADIUS + 0.3, -RING * 0.5), Vector3(2.0, 0.24, RING), Surface.marked(DARK, Surface.Kind.PLAIN), Basis.IDENTITY, 0.0)
	for side: float in [-1.0, 1.0]:
		kit.box(Vector3(side * 0.7, AXIS - RADIUS + 0.48, -RING * 0.5), Vector3(0.12, 0.12, RING), steel.lightened(0.25), Basis.IDENTITY, 0.0)
		kit.tube(Vector3(side * 2.2, AXIS - 0.75, 0), Vector3(side * 2.2, AXIS - 0.75, -RING), 0.07, Color("9A5A34") if side > 0.0 else DARK, 8, -1.0, false)
		kit.box(Vector3(side * 2.28, AXIS - 0.3, -RING * 0.5), Vector3(0.06, 0.1, RING), AMBER.darkened(0.2), Basis.IDENTITY, 0.0)
		kit.batch = "lit"
		kit.box(Vector3(side * 1.72, AXIS + 1.66, -RING * 0.5), Vector3(0.1, 0.1, 2.3), CYAN.lightened(0.55), Basis(Vector3.BACK, side * -0.75), 0.0)
		kit.batch = "main"
	var holder := Node3D.new()
	var made := kit.commit(holder, null)
	for batch: String in made:
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.mesh = (made[batch] as MeshInstance3D).mesh
		many.instance_count = RINGS
		for i in RINGS:
			many.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(0, 0, RING * 3.0 - i * RING)))
		var vis := MultiMeshInstance3D.new()
		vis.multimesh = many
		vis.material_override = Kit.glowing(1.5) if batch == "lit" else Surface.painted()
		_tube.add_child(vis)
	holder.free()
	for i in 4:
		var lamp := OmniLight3D.new()
		lamp.position = Vector3(0, AXIS + 1.5, RING * LAMP_EVERY * (0.5 - i))
		lamp.light_color = Color("D8F2F5")
		lamp.light_energy = 2.4
		lamp.omni_range = 13.0
		_tube.add_child(lamp)


func _build_cabin() -> void:
	_cabin = Node3D.new()
	add_child(_cabin)
	var kit := Kit.new()
	kit.ground_shade = false
	var dark := Surface.marked(DARK, Surface.Kind.PLAIN)
	var steel := Surface.marked(STEEL, Surface.Kind.STEEL)
	# The nose: a round window frame, narrower than the shell behind it.
	var middle := Vector3(0, 1.32, 0)
	for k in 20:
		var a := TAU * k / 20.0
		var b := TAU * (k + 1) / 20.0
		var rim := func(angle: float, wide: float, tall: float, z: float) -> Vector3: return middle + Vector3(cos(angle) * wide, sin(angle) * tall, z)
		var inward := -(Vector3(cos((a + b) * 0.5), sin((a + b) * 0.5), 0))
		kit.quad(rim.call(a, 1.16, 0.82, -1.25), rim.call(b, 1.16, 0.82, -1.25), rim.call(b, 1.32, 0.98, -1.0), rim.call(a, 1.32, 0.98, -1.0), inward + Vector3.BACK, dark)
		kit.quad(rim.call(a, 1.32, 0.98, -1.0), rim.call(b, 1.32, 0.98, -1.0), rim.call(b, 1.62, 1.34, -0.7), rim.call(a, 1.62, 1.34, -0.7), inward + Vector3.BACK, SHELL)
		kit.quad(rim.call(a, 1.12, 0.78, -1.25), rim.call(b, 1.12, 0.78, -1.25), rim.call(b, 1.16, 0.82, -1.25), rim.call(a, 1.16, 0.82, -1.25), Vector3.BACK, steel)
		# The shell goes back past the seats, with a long window down each side.
		var up := sin((a + b) * 0.5)
		if absf(up) < 0.36:
			continue
		kit.quad(rim.call(a, 1.62, 1.34, -0.7), rim.call(b, 1.62, 1.34, -0.7), rim.call(b, 1.62, 1.34, 1.6), rim.call(a, 1.62, 1.34, 1.6), inward, SHELL.darkened(0.08) if up > 0.0 else dark)
	for side: float in [-1.0, 1.0]:
		for y: float in [-0.5, 0.5]:
			kit.box(middle + Vector3(side * 1.52, y, 0.4), Vector3(0.09, 0.08, 2.3), steel, Basis.IDENTITY, 0.0)
		kit.tube(Vector3(side * 0.95, 2.2, -0.6), Vector3(side * 0.95, 2.2, 1.5), 0.025, AMBER, 8, -1.0, false)
		kit.batch = "lit"
		kit.box(Vector3(side * 0.62, 2.5, 0.2), Vector3(0.08, 0.03, 1.7), Color("FFF1D6"), Basis(Vector3.BACK, side * -0.35), 0.0)
		kit.batch = "main"
	# The console, with the name of the stop on it.
	kit.box(Vector3(0, 0.62, -0.72), Vector3(1.9, 0.36, 0.6), dark, Basis(Vector3.RIGHT, 0.0), 0.08)
	kit.box(Vector3(0, 0.86, -0.72), Vector3(1.24, 0.34, 0.08), steel, Basis(Vector3.RIGHT, -0.5), 0.02)
	for k in 6:
		kit.box(Vector3(-0.8 + (k % 3) * 0.09 + (1.42 if k > 2 else 0.0), 0.81, -0.6), Vector3(0.06, 0.03, 0.06), [AMBER, CYAN, Color("C8443A")][k % 3], Basis.IDENTITY, 0.0)
	kit.batch = "lit"
	kit.box(Vector3(0, 0.875, -0.675), Vector3(1.14, 0.26, 0.012), Color("123B44"), Basis(Vector3.RIGHT, -0.5), 0.0)
	kit.batch = "main"
	var made := kit.commit(_cabin, Surface.painted())
	(made["lit"] as MeshInstance3D).material_override = Kit.glowing(1.2)
	_sign = Label3D.new()
	_sign.font_size = 64
	_sign.pixel_size = 0.0021
	_sign.outline_size = 0
	_sign.modulate = CYAN
	_sign.position = Vector3(0, 0.885, -0.655)
	_sign.rotation.x = -0.5
	_cabin.add_child(_sign)
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(0, 2.2, 0.5)
	lamp.light_color = Color("FFE7C4")
	lamp.light_energy = 0.8
	lamp.omni_range = 3.2
	_cabin.add_child(lamp)

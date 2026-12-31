extends Node3D
## A panel with a row of levers, each with its name under it and a lamp over it, on two legs of its
## own. +z looks at whoever works it, and the ground is at y = 0. It only shows what it is told:
## which levers are down, and whether all of it runs. Any place can have one.

const Kit := preload("res://scripts/map_kit.gd")
const Glass := preload("res://scripts/hud/glass.gd")
const UiKit := preload("res://scripts/hud/ui_kit.gd")

const APART := 0.27
const HIGH := 1.18  # Where the levers turn.
const UP := deg_to_rad(-38.0)
const DOWN := deg_to_rad(42.0)
const SWING := 9.0
const CASE := Color("4F6158")
const EDGE := Color("33403A")
const PLATE := Color("C9C2AE")
const GRIP := Color("A32D22")
const STEEL := Color("8E979C")
const DARK := Color("23272A")
const LIT := Color("7BE08A")
const TRIPPED := Color("E0523A")
const DEAD := Color("2F3833")

var levers: Array[Node3D] = []
var down: Array = []
var running := false

var _targets: Array[float] = []
var _lamps: Array[StandardMaterial3D] = []
var _tripped := 0.0


func setup(names: Array) -> void:
	var paint := WorldStyle.loose(0.55, 0.1)
	var wide := APART * names.size() + 0.16
	_piece(self, func(kit: Kit) -> void: _draw_case(kit, wide, names.size()), paint)
	for i in names.size():
		var x := (i - (names.size() - 1) * 0.5) * APART
		var lever := Node3D.new()
		lever.name = "Lever%d" % i
		lever.position = Vector3(x, HIGH, 0.1)
		lever.rotation.x = UP
		add_child(lever)
		_piece(lever, _draw_lever, paint)
		levers.append(lever)
		_targets.append(UP)
		var lamp := StandardMaterial3D.new()
		lamp.albedo_color = DEAD
		_lamps.append(lamp)
		var glass := MeshInstance3D.new()
		var ball := SphereMesh.new()
		ball.radius = 0.024
		ball.height = 0.04
		ball.radial_segments = 12
		ball.rings = 6
		glass.mesh = ball
		glass.material_override = lamp
		glass.position = Vector3(x, HIGH + 0.27, 0.105)
		glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(glass)
		var label := Label3D.new()
		label.text = String(names[i]).to_upper()
		label.font = UiKit.far_font()
		label.font_size = 52
		label.pixel_size = 0.0009
		label.outline_size = 0
		label.modulate = Color("14181A")
		label.shaded = true
		label.double_sided = false
		label.position = Vector3(x, HIGH - 0.29, 0.1035)
		label.visibility_range_end = 14.0
		add_child(label)
	var body := StaticBody3D.new()
	body.set_meta(&"surface", "metal")
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(wide, 1.6, 0.22)
	shape.shape = box
	shape.position = Vector3(0, 0.8, 0)
	body.add_child(shape)
	add_child(body)


## Shows it as it is now. True if a lever has just gone over, for whoever makes the noise.
func show_state(which: Array, on: bool) -> bool:
	var moved := which != down or on != running
	down = which.duplicate()
	running = on
	for i in levers.size():
		_targets[i] = DOWN if on or i in which else UP
	_light()
	return moved


## All of them fly back.
func trip() -> void:
	_tripped = 1.6
	show_state([], false)


func _light() -> void:
	for i in _lamps.size():
		var tint := TRIPPED if _tripped > 0.0 else LIT if running or i in down else DEAD
		_lamps[i].albedo_color = tint
		_lamps[i].emission_enabled = tint != DEAD
		_lamps[i].emission = tint
		_lamps[i].emission_energy_multiplier = 1.6


func _process(delta: float) -> void:
	for i in levers.size():
		levers[i].rotation.x = lerpf(levers[i].rotation.x, _targets[i], 1.0 - exp(-SWING * delta))
	if _tripped > 0.0:
		_tripped -= delta
		if _tripped <= 0.0:
			_light()


## The box in this node's space that a look has to be on for one of the levers.
func reach_of(i: int) -> AABB:
	return AABB(Vector3(levers[i].position.x - APART * 0.48, HIGH - 0.33, 0.06), Vector3(APART * 0.96, 0.64, 0.26))


static func _piece(into: Node3D, draw: Callable, paint: Material) -> void:
	var kit := Kit.new()
	kit.ground_shade = false
	draw.call(kit)
	kit.commit(into, paint)


static func _draw_case(kit: Kit, wide: float, many: int) -> void:
	for x: float in [-wide * 0.5 + 0.07, wide * 0.5 - 0.07]:
		kit.box(Vector3(x, 0.42, -0.02), Vector3(0.06, 0.84, 0.06), EDGE, Basis.IDENTITY, 0.006)
		kit.box(Vector3(x, 0.02, 0.0), Vector3(0.12, 0.04, 0.4), EDGE, Basis.IDENTITY, 0.006)
	kit.box(Vector3(0, 1.18, 0), Vector3(wide, 0.78, 0.17), CASE, Basis.IDENTITY, 0.014)
	kit.box(Vector3(0, 1.585, 0.03), Vector3(wide + 0.06, 0.025, 0.3), EDGE, Basis(Vector3.RIGHT, 0.12), 0.004)
	kit.box(Vector3(0, 1.18, 0.088), Vector3(wide - 0.06, 0.7, 0.012), CASE.lightened(0.07), Basis.IDENTITY, 0.004)
	for i in many:
		var x := (i - (many - 1) * 0.5) * APART
		kit.box(Vector3(x, HIGH, 0.1), Vector3(0.05, 0.36, 0.014), DARK, Basis.IDENTITY, 0.0)
		kit.box(Vector3(x, HIGH - 0.29, 0.097), Vector3(0.22, 0.07, 0.01), PLATE, Basis.IDENTITY, 0.003)
		kit.tube(Vector3(x, HIGH + 0.27, 0.09), Vector3(x, HIGH + 0.27, 0.105), 0.032, DARK, 12)
	for x: float in [-1.0, 1.0]:
		for y: float in [0.85, 1.51]:
			kit.tube(Vector3(x * (wide * 0.5 - 0.05), y, 0.092), Vector3(x * (wide * 0.5 - 0.05), y, 0.1), 0.011, STEEL, 6)
	# The cables go into the ground behind it.
	for x: float in [-0.12, 0.0, 0.12]:
		kit.tube(Vector3(x, 0.8, -0.03), Vector3(x, 0.0, -0.06), 0.019, DARK, 8)


## Turns at its foot, and stands out to +z.
static func _draw_lever(kit: Kit) -> void:
	kit.tube(Vector3(-0.03, 0, 0), Vector3(0.03, 0, 0), 0.03, STEEL, 10)
	kit.box(Vector3(0, 0, 0.08), Vector3(0.022, 0.03, 0.17), STEEL, Basis.IDENTITY, 0.004)
	kit.tube(Vector3(-0.055, 0, 0.18), Vector3(0.055, 0, 0.18), 0.021, GRIP, 10)

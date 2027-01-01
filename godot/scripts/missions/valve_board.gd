extends "res://scripts/missions/switch_board.gd"
## A manifold: three pipes out of one, each with a wheel, and over each wheel a gauge with a green
## mark where its needle should stand. A wheel opens its own pipe and takes from the one before it.
## It goes a quarter of the way at a time, and after the last quarter it is shut again.

const TURNS := 4  # Quarters, shut included.
const GAP := 0.56
const WHEEL_HIGH := 1.0
const GAUGE_HIGH := 1.53
const LOW := -3.0  # What a gauge can show, from
const HIGH_MOST := 6.0  # to.
const SWEEP := deg_to_rad(120.0)  # To each side of straight up.
const PIPE := Color("3E6C86")
const WHEEL := Color("B5402E")
const FACE := Color("E9E4D2")
const GOOD := Color("2F9A55")

var _needles: Array[Node3D] = []
var _points: Array[float] = []
var _sets: Array = []
var _shakes := 0.0


## What the gauge of pipe `i` shows with the wheels like this.
static func pressure(wheels: Array, i: int) -> int:
	return 2 * int(wheels[i]) - int(wheels[(i + 1) % wheels.size()])


## How the needle of pipe `i` stands to its green mark, in words.
static func says(wheels: Array, goal: Array, i: int) -> String:
	var gap := pressure(wheels, i) - pressure(goal, i)
	return "Needle on the green" if gap == 0 else "Needle below the green" if gap < 0 else "Needle above the green"


static func angle_of(shows: float) -> float:
	return lerpf(SWEEP, -SWEEP, (shows - LOW) / (HIGH_MOST - LOW))


static func place_of(i: int, many: int) -> float:
	return (i - (many - 1) * 0.5) * GAP


## `goal` is how the wheels have to stand.
func setup_valves(names: Array, goal: Array) -> void:
	_sets = goal
	down = goal.map(func(_each: int) -> int: return 0)
	var paint := WorldStyle.loose(0.5, 0.25)
	_piece(self, func(kit: Kit) -> void: _draw_pipes(kit, names.size()), paint)
	for i in names.size():
		var x := place_of(i, names.size())
		var wheel := Node3D.new()
		wheel.name = "Wheel%d" % i
		wheel.position = Vector3(x, WHEEL_HIGH, 0.27)
		add_child(wheel)
		_piece(wheel, _draw_wheel, paint)
		levers.append(wheel)
		_targets.append(0.0)
		var green := angle_of(pressure(goal, i))
		_piece(self, func(kit: Kit) -> void: _draw_gauge(kit, Vector3(x, GAUGE_HIGH, 0.1), green), paint)
		var needle := Node3D.new()
		needle.position = Vector3(x, GAUGE_HIGH, 0.155)
		add_child(needle)
		_piece(needle, func(kit: Kit) -> void:
			kit.box(Vector3(0, 0.065, 0), Vector3(0.016, 0.2, 0.004), DARK, Basis.IDENTITY, 0.0)
			kit.tube(Vector3(0, 0, -0.004), Vector3(0, 0, 0.008), 0.016, DARK, 10), paint)
		_needles.append(needle)
		_points.append(angle_of(0))
		needle.rotation.z = _points[i]
		var label := Label3D.new()
		label.text = String(names[i]).to_upper()
		label.font = UiKit.far_font()
		label.font_size = 52
		label.pixel_size = 0.0009
		label.outline_size = 0
		label.modulate = Color("14181A")
		label.shaded = true
		label.double_sided = false
		label.position = Vector3(x, 0.62, 0.188)
		label.visibility_range_end = 14.0
		add_child(label)
	var body := StaticBody3D.new()
	body.set_meta(&"surface", "metal")
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(GAP * names.size() + 0.1, 1.75, 0.4)
	shape.shape = box
	shape.position = Vector3(0, 0.875, 0)
	body.add_child(shape)
	add_child(body)


func show_state(which: Array, on: bool) -> bool:
	var now: Array = _sets if on else which if which.size() == _sets.size() else _sets.map(func(_each: int) -> int: return 0)
	var moved := now != down or on != running
	for i in levers.size():
		# It always goes the same way round, also when it is shut again.
		_targets[i] -= posmod(int(now[i]) - int(down[i]), TURNS) * PI * 0.5
		_points[i] = angle_of(pressure(now, i))
	down = now.duplicate()
	running = on
	return moved


func _process(delta: float) -> void:
	_shakes += delta
	for i in levers.size():
		levers[i].rotation.z = lerpf(levers[i].rotation.z, _targets[i], 1.0 - exp(-5.0 * delta))
		var flutter := sin(_shakes * 31.0 + i * 2.0) * (0.02 if running else 0.006)
		_needles[i].rotation.z = lerp_angle(_needles[i].rotation.z, _points[i] + flutter, 1.0 - exp(-3.2 * delta))


func reach_of(i: int) -> AABB:
	return AABB(Vector3(levers[i].position.x - GAP * 0.48, 0.55, 0.05), Vector3(GAP * 0.96, 1.15, 0.36))


static func _draw_pipes(kit: Kit, many: int) -> void:
	var wide := GAP * many
	# The main along the ground, and where it comes out of the wall.
	kit.tube(Vector3(-wide * 0.5 - 0.35, 0.24, 0), Vector3(wide * 0.5 + 0.35, 0.24, 0), 0.17, PIPE, 18)
	for x: float in [-1.0, 1.0]:
		kit.tube(Vector3(x * (wide * 0.5 + 0.2), 0.24, 0), Vector3(x * (wide * 0.5 + 0.26), 0.24, 0), 0.23, PIPE.darkened(0.2), 18)
		kit.tube(Vector3(x * (wide * 0.5 + 0.28), 0.24, 0), Vector3(x * (wide * 0.5 + 0.34), 0.24, 0), 0.23, PIPE.darkened(0.2), 18)
		kit.box(Vector3(x * wide * 0.36, 0.06, 0), Vector3(0.12, 0.12, 0.36), EDGE, Basis.IDENTITY, 0.01)
		for i in 8:
			var out := Vector3(0, sin(TAU * i / 8.0), cos(TAU * i / 8.0)) * 0.2
			kit.tube(Vector3(x * (wide * 0.5 + 0.18), 0.24, 0) + out, Vector3(x * (wide * 0.5 + 0.36), 0.24, 0) + out, 0.015, STEEL, 6)
	for i in many:
		var x := place_of(i, many)
		kit.tube(Vector3(x, 0.3, 0), Vector3(x, 1.95, 0), 0.1, PIPE, 16)
		for y: float in [0.5, 0.8, 1.2, 1.9]:
			kit.tube(Vector3(x, y - 0.025, 0), Vector3(x, y + 0.025, 0), 0.145, PIPE.darkened(0.18), 16)
		# The valve, and its stem.
		kit.tube(Vector3(x, 0.84, 0), Vector3(x, 1.16, 0), 0.135, PIPE.lightened(0.08), 16)
		kit.tube(Vector3(x, WHEEL_HIGH, 0.1), Vector3(x, WHEEL_HIGH, 0.19), 0.07, PIPE.darkened(0.1), 12)
		kit.tube(Vector3(x, WHEEL_HIGH, 0.19), Vector3(x, WHEEL_HIGH, 0.33), 0.022, STEEL, 10)
		kit.box(Vector3(x, 0.62, 0.16), Vector3(0.36, 0.09, 0.05), PLATE, Basis.IDENTITY, 0.004)
		kit.box(Vector3(x, 0.62, 0.11), Vector3(0.08, 0.06, 0.08), DARK, Basis.IDENTITY, 0.0)
	# They all go up into one again, over the head.
	kit.tube(Vector3(-wide * 0.5 - 0.1, 2.02, 0), Vector3(wide * 0.5 + 0.1, 2.02, 0), 0.13, PIPE, 16)


static func _draw_wheel(kit: Kit) -> void:
	for i in 20:
		var a := TAU * i / 20.0
		var b := TAU * (i + 1) / 20.0
		kit.tube(Vector3(cos(a), sin(a), 0) * 0.165, Vector3(cos(b), sin(b), 0) * 0.165, 0.017, WHEEL, 7, -1.0, false)
	for i in 4:
		var out := Vector3(cos(TAU * i / 4.0), sin(TAU * i / 4.0), 0)
		kit.tube(out * 0.02, out * 0.165, 0.012, WHEEL.darkened(0.1), 7)
	# One spoke has a knob, and shows how far it has gone.
	kit.tube(Vector3(0, 0.165, 0), Vector3(0, 0.165, 0.07), 0.02, FACE, 10)
	kit.tube(Vector3(0, 0, -0.03), Vector3(0, 0, 0.03), 0.04, WHEEL.darkened(0.2), 12)


static func _draw_gauge(kit: Kit, at: Vector3, green: float) -> void:
	kit.tube(at, at + Vector3(0, 0, 0.045), 0.215, DARK, 30)
	kit.tube(at + Vector3(0, 0, 0.045), at + Vector3(0, 0, 0.048), 0.198, FACE, 30)
	# Wide enough to be seen from where one stands, and not so wide that two readings are in it.
	for i in 7:
		var turn := Basis(Vector3.BACK, green + (i - 3) * 0.062)
		kit.box(at + turn * Vector3(0, 0.15, 0.0495), Vector3(0.012, 0.09, 0.003), GOOD, turn, 0.0)
	for shows in range(int(LOW), int(HIGH_MOST) + 1):
		var turn := Basis(Vector3.BACK, angle_of(shows))
		kit.box(at + turn * Vector3(0, 0.178, 0.0515), Vector3(0.008, 0.03, 0.002), DARK, turn, 0.0)
	kit.tube(at + Vector3(0, -0.17, 0.02), at + Vector3(0, -0.34, -0.06), 0.014, Color("9C6B3C"), 7)

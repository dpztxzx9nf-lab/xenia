extends Node3D
## The recon quadcopter: a shell on four arms, motors with turning blades, skids to stand on, a
## battery, two aerials and a camera in a gimbal under the nose. It faces -z.

const Weld := preload("res://scripts/aerial_gear/gear_weld.gd")

const ORANGE := Color("F56B1A")
const SLATE := Color("39424F")
const DARK := Color("20252D")
const CREAM := Color("FFF1D8")
const GREEN := Color("38F06A")
const RED := Color("FF2E2E")
const CYAN := Color("35D6FF")
const LED_GLOW := 3.2
const LENS_GLOW := 2.4
const MOTORS: Array[Vector3] = [Vector3(-0.31, 0.03, -0.27), Vector3(0.31, 0.03, -0.27), Vector3(-0.31, 0.03, 0.27), Vector3(0.31, 0.03, 0.27)]
const SPIN := 46.0  # Radians a second in a hover.
const EYE := Vector3(0.0, -0.105, -0.19)

var props: Array[Node3D] = []
var gimbal: Node3D
var green: StandardMaterial3D
var red: StandardMaterial3D
var lens: StandardMaterial3D
var spin_rate := 0.0

var _clock := 0.0


func _init() -> void:
	name = "Model"
	_build_frame()
	_build_props()
	_build_gimbal()


func _build_frame() -> void:
	var orange := Weld.paint(ORANGE)
	var slate := Weld.paint(SLATE)
	var dark := Weld.paint(DARK)
	var cream := Weld.paint(CREAM)
	green = Weld.paint(GREEN, LED_GLOW)
	red = Weld.paint(RED, LED_GLOW)
	var weld := Weld.new()
	weld.box(slate, Vector3(0.20, 0.07, 0.36), Vector3.ZERO)
	weld.box(orange, Vector3(0.17, 0.045, 0.27), Vector3(0, 0.055, -0.02))
	weld.box(orange, Vector3(0.12, 0.05, 0.09), Vector3(0, 0.03, -0.20), Basis(Vector3.RIGHT, 0.35))
	weld.box(cream, Vector3(0.05, 0.006, 0.20), Vector3(0, 0.080, -0.02))
	weld.box(dark, Vector3(0.13, 0.06, 0.12), Vector3(0, 0.035, 0.17))  # The battery.
	weld.box(cream, Vector3(0.09, 0.012, 0.004), Vector3(0, 0.045, 0.232))
	for at in MOTORS:
		var root := Vector3(signf(at.x) * 0.07, 0.0, signf(at.z) * 0.10)
		weld.strut(slate, root, at - Vector3(0, 0.03, 0), 0.020, 8)
		weld.tube(dark, 0.036, 0.06, at)
		weld.tube(orange, 0.037, 0.012, at + Vector3(0, 0.006, 0))
		# Front lamps are green and rear ones red, so anyone can see which way it faces.
		weld.box(green if at.z < 0.0 else red, Vector3(0.034, 0.014, 0.020), at + Vector3(0, -0.036, signf(at.z) * 0.012))
	for side: float in [-1.0, 1.0]:
		weld.strut(dark, Vector3(side * 0.08, -0.02, -0.10), Vector3(side * 0.14, -0.19, -0.12), 0.009)
		weld.strut(dark, Vector3(side * 0.08, -0.02, 0.10), Vector3(side * 0.14, -0.19, 0.12), 0.009)
		weld.strut(dark, Vector3(side * 0.14, -0.19, -0.19), Vector3(side * 0.14, -0.19, 0.19), 0.011)
		weld.strut(dark, Vector3(side * 0.05, 0.05, 0.20), Vector3(side * 0.09, 0.20, 0.24), 0.005)
		weld.tube(orange, 0.009, 0.02, Vector3(side * 0.09, 0.205, 0.241))
	weld.box(red, Vector3(0.022, 0.010, 0.022), Vector3(0, 0.072, 0.17))
	add_child(weld.done("Frame"))


func _build_props() -> void:
	var blade := Weld.paint(DARK)
	var tip := Weld.paint(ORANGE)
	var blur := Weld.paint(Color(0.75, 0.80, 0.86, 0.16))
	blur.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	blur.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	blur.cull_mode = BaseMaterial3D.CULL_DISABLED
	for i in MOTORS.size():
		var way := 1.0 if i in [0, 3] else -1.0
		var weld := Weld.new()
		weld.tube(blade, 0.014, 0.022, Vector3.ZERO)
		for side: float in [-1.0, 1.0]:
			weld.box(blade, Vector3(0.125, 0.004, 0.024), Vector3(side * 0.070, 0.004, 0), Basis(Vector3.RIGHT, side * way * 0.22))
			weld.box(tip, Vector3(0.026, 0.005, 0.022), Vector3(side * 0.142, 0.004, 0), Basis(Vector3.RIGHT, side * way * 0.22))
		weld.tube(blur, 0.156, 0.001, Vector3(0, 0.004, 0), Basis.IDENTITY, -1.0, 20)
		var prop := weld.done("Prop%d" % i)
		prop.position = MOTORS[i] + Vector3(0, 0.042, 0)
		prop.set_meta(&"way", way)
		prop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(prop)
		props.append(prop)


func _build_gimbal() -> void:
	var slate := Weld.paint(SLATE)
	var dark := Weld.paint(DARK)
	lens = Weld.paint(CYAN, LENS_GLOW, 0.2)
	var mount := Weld.new()
	mount.box(slate, Vector3(0.12, 0.012, 0.05), Vector3(0, -0.048, -0.13))
	for side: float in [-1.0, 1.0]:
		mount.box(slate, Vector3(0.010, 0.075, 0.034), Vector3(side * 0.055, -0.085, -0.13))
	add_child(mount.done("Yoke"))
	gimbal = Node3D.new()
	gimbal.name = "Gimbal"
	gimbal.position = Vector3(0, -0.105, -0.13)
	add_child(gimbal)
	var eye := Weld.new()
	var ball := SphereMesh.new()
	ball.radius = 0.042
	ball.height = 0.084
	ball.radial_segments = 16
	ball.rings = 8
	eye.add(ball, dark)
	var ahead := Basis(Vector3.RIGHT, PI * 0.5)
	eye.tube(slate, 0.031, 0.030, Vector3(0, 0, -0.036), ahead, -1.0, 16)
	eye.tube(lens, 0.022, 0.006, Vector3(0, 0, -0.052), ahead, -1.0, 16)
	gimbal.add_child(eye.done("Eye"))


## `power` is 0 with the motors off and 1 in a hover.
func turn(delta: float, power: float) -> void:
	_clock += delta
	spin_rate = lerpf(spin_rate, SPIN * power, 1.0 - exp(-7.0 * delta))
	for prop in props:
		prop.rotate_y(float(prop.get_meta(&"way")) * spin_rate * delta)


## Low on battery or out of signal, the red lamps blink. They never go under the glow of a lit lamp.
func warn(worried: bool) -> void:
	var beat := 0.5 + 0.5 * sin(_clock * 9.0)
	red.emission_energy_multiplier = lerpf(1.3, LED_GLOW * 1.4, beat) if worried else LED_GLOW


## What the pilot holds: a handset with two sticks, a lit screen and an aerial. It faces -z.
static func handset() -> MeshInstance3D:
	var slate := Weld.paint(SLATE)
	var dark := Weld.paint(DARK)
	var orange := Weld.paint(ORANGE)
	var weld := Weld.new()
	weld.box(slate, Vector3(0.21, 0.030, 0.11), Vector3.ZERO)
	for side: float in [-1.0, 1.0]:
		weld.box(orange, Vector3(0.020, 0.034, 0.112), Vector3(side * 0.105, 0, 0))
		weld.tube(dark, 0.005, 0.030, Vector3(side * 0.070, 0.028, 0.012))
		weld.tube(orange, 0.011, 0.007, Vector3(side * 0.070, 0.045, 0.012))
	weld.box(dark, Vector3(0.098, 0.008, 0.074), Vector3(0, 0.026, -0.045), Basis(Vector3.RIGHT, 0.55))
	weld.box(Weld.paint(CYAN, 1.6), Vector3(0.086, 0.004, 0.062), Vector3(0, 0.0315, -0.042), Basis(Vector3.RIGHT, 0.55))
	weld.strut(dark, Vector3(0.05, 0.01, -0.055), Vector3(0.05, 0.12, -0.085), 0.004)
	var held := weld.done("Handset")
	held.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return held

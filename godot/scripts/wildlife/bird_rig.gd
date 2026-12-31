extends "res://scripts/wildlife/wildlife_rig.gd"
## How a bird that is worth hunting moves. On the ground it steps with its head held still in the air
## between two steps, pecks, and looks about; in the air it beats or holds its wings; on the water it
## rides low without its legs. Its mind only says what it wants.

const Bird := preload("res://scripts/wildlife/bird_body.gd")
const SEEN := 150.0

var fly := 0.0
var float_low := 0.0  # Sitting on the water.
var peck := 0.0
var beat := 1.0  # 0 glides.
var bank := 0.0
var strut := 0.0  # Puffed up, with the tail in a fan.
var rate := 3.0  # Wing beats a second.

var _soft := {"fly": 0.0, "float_low": 0.0, "peck": 0.0, "beat": 1.0, "bank": 0.0, "strut": 0.0}
var _bird := ""
var _trunk := MeshInstance3D.new()
var _neck := MeshInstance3D.new()
var _legs: Array[MeshInstance3D] = []
var _wings: Array[Node3D] = []
var _tips: Array[Node3D] = []
var _open := false
var _stroke := randf()


func setup(coat: String) -> void:
	name = "Rig"
	_bird = coat
	plan = Bird.plan(coat)
	shown = _trunk
	skeleton.free()
	skeleton = null
	rate = clampf(1.7 / float(plan["span"]), 1.8, 9.0)
	add_child(_trunk)
	_trunk.mesh = Bird.mesh(coat, &"folded")
	_neck.mesh = Bird.mesh(coat, &"neck")
	_neck.position = plan["neck_at"]
	_trunk.add_child(_neck)
	for side: float in [-1.0, 1.0]:
		var leg := MeshInstance3D.new()
		leg.mesh = Bird.mesh(coat, &"leg")
		leg.position = (plan["hip"] as Vector3) * Vector3(side, 1, 1)
		add_child(leg)
		_legs.append(leg)
		var wing := MeshInstance3D.new()
		wing.mesh = Bird.mesh(coat, &"inner")
		wing.position = (plan["wing_at"] as Vector3) * Vector3(side, 1, 1)
		wing.visible = false
		var tip := MeshInstance3D.new()
		tip.mesh = Bird.mesh(coat, &"outer")
		tip.position.x = float(plan["span"]) * 0.46
		wing.add_child(tip)
		_trunk.add_child(wing)
		_wings.append(wing)
		_tips.append(tip)
	for part: MeshInstance3D in _parts():
		part.material_override = Builder.paint()
		part.visibility_range_end = SEEN if plan["span"] < 0.7 else 420.0
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_trunk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	pose(0.0)


func _parts() -> Array[MeshInstance3D]:
	var all: Array[MeshInstance3D] = [_trunk, _neck]
	all.append_array(_legs)
	for wing in _wings + _tips:
		all.append(wing as MeshInstance3D)
	return all


func show_for(_away: float) -> void:
	pass


func skull() -> Vector3:
	return transform * (_trunk.transform * (_neck.transform * (Vector3(0, sin(float(plan["up"])), -cos(float(plan["up"]))) * float(plan["neck"]))))


func mouth() -> Vector3:
	return skull()


func foot_height(_which: int) -> float:
	return 0.0


func snap() -> void:
	for key: String in _soft:
		_soft[key] = get(key)
	super()


func pose(delta: float) -> void:
	_clock += delta
	for key: String in _now:
		_now[key] = lerpf(_now[key], get(key), 1.0 - exp(-(5.0 if key == "flat" else 11.0) * delta))
	for key: String in _soft:
		_soft[key] = lerpf(_soft[key], get(key), 1.0 - exp(-(9.0 if key != "bank" else 3.0) * delta))
	var air: float = _soft["fly"]
	var dead: float = _now["flat"]
	var wide := air > 0.5 or dead > 0.35
	if wide != _open:
		_open = wide
		_trunk.mesh = Bird.mesh(_bird, &"trunk" if wide else &"folded")
		for wing in _wings:
			wing.visible = wide
	var going: float = _now["pace"]
	var leg: float = plan["leg"]
	var stride := maxf(0.10, leg * 1.9 + going * 0.10)
	_phase = fposmod(_phase + going * delta / stride, 1.0)
	var moving := smoothstep(0.05, 0.3, going) * (1.0 - air)
	var wave := sin(TAU * _phase)
	var middle: Vector3 = plan["root"]
	var low: float = _soft["float_low"]
	var lean: float = lerpf(float(plan["lean"]) * (1.0 - 0.45 * float(_soft["peck"])) - 0.5 * float(_soft["peck"]) + 0.15 * float(_soft["strut"]), 0.0, maxf(air, low * 0.8))
	_trunk.position = middle + Vector3(0, absf(wave) * leg * 0.05 * moving - low * float(plan["leg"]) * 0.95 - (0.4 * leg * float(_now["crouch"])), 0)
	_trunk.rotation = Vector3(lean + 0.03 * sin(TAU * _phase * 2.0) * moving, 0, wave * 0.05 * moving)
	# The head is thrown forward and then waits for the body.
	var bob := (absf(fposmod(_phase * 2.0, 1.0) - 0.5) * 2.0 - 0.5) * moving
	var up: float = plan["up"]
	var down := (up + 0.95) * float(_soft["peck"]) + 0.10 * float(_soft["peck"]) * sin(_clock * 13.0)
	_neck.position = (plan["neck_at"] as Vector3) + Vector3(0, 0, -bob * float(plan["neck"]) * 0.28)
	_neck.rotation = Vector3(-down - lean + bob * 0.18 - air * (up - 0.12) * 0.7 + 0.25 * float(_now["neck"]) * (1.0 - air) - 0.4 * float(_soft["strut"]), clampf(float(_now["look"]), -1.3, 1.3) * (1.0 - air * 0.6), 0)
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		_legs[i].visible = low < 0.6
		_legs[i].rotation.x = side * wave * 0.65 * moving * (1.0 - air) - air * 1.35 + 0.3 * dead
		_legs[i].position.y = (plan["hip"] as Vector3).y + maxf(0.0, side * cos(TAU * _phase)) * leg * 0.16 * moving
	if _open:
		_stroke = fposmod(_stroke + delta * rate * lerpf(0.75, 1.0, float(_soft["beat"])), 1.0)
		var strong: float = _soft["beat"]
		var turn := TAU * _stroke
		var lift := lerpf(0.12, 0.10 + 0.80 * sin(turn), strong)
		var bend := lerpf(0.10, 0.55 * sin(turn - 1.0) - 0.10, strong)
		if dead > 0.35 and air < 0.5:
			lift = -0.25
			bend = -0.35
		for i in 2:
			var way := -1.0 if i == 0 else 1.0
			_wings[i].rotation.z = lift if way > 0.0 else PI - lift
			_tips[i].rotation.z = bend * way
			_wings[i].rotation.y = 0.0
	rotation.z = 1.35 * dead * (1.0 - air) + float(_soft["bank"]) * air
	position = Vector3(0, lerpf(0.0, float(plan["half"]) * 0.9 - middle.y * cos(1.35 * dead), dead * (1.0 - air)), 0)
	position.x = sin(1.35 * dead) * middle.y * dead * (1.0 - air)


## How far up a wing is, for a check that it really beats.
func wing_angle() -> float:
	return _wings[1].rotation.z

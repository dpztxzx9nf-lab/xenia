extends Node3D
## The current running over someone: a cage of jagged cyan arcs and a flash of light, for a
## quarter of a second.

const Meshes := preload("res://scripts/weapon_mods/weapon_mod_meshes.gd")
const Kit := preload("res://scripts/forge_kit.gd")

const LASTS := 0.28
const SHAPES := 3

static var _shapes: Array[ArrayMesh] = []

var left := 0.0
var fired := 0

var _strands: Array[MeshInstance3D] = []
var _light := OmniLight3D.new()


func _ready() -> void:
	name = "SparkArc"
	for i in SHAPES:
		if _shapes.size() <= i:
			_shapes.append(_shape(i))
		_strands.append(Meshes._hot(self, "Strand%d" % i, _shapes[i], Meshes.CYAN, Meshes.ARC_GLOW, 2, 10.0 + i))
	_light.light_color = Meshes.CYAN
	_light.omni_range = 6.0
	_light.shadow_enabled = false
	_light.position.y = 1.1
	add_child(_light)
	visible = false


func fire(feet: Vector3) -> void:
	fired += 1
	left = LASTS
	global_position = feet
	rotation.y = randf() * TAU
	visible = true
	_glow()


func _process(delta: float) -> void:
	if left <= 0.0:
		return
	left -= delta
	visible = left > 0.0
	_glow()


func _glow() -> void:
	_light.light_energy = 3.2 * maxf(left, 0.0) / LASTS


static func _shape(number: int) -> ArrayMesh:
	var m := Kit.new()
	var dice := RandomNumberGenerator.new()
	dice.seed = 40 + number
	for strand in 3:
		var turn := TAU * (strand + number / 3.0) / 3.0
		var last := Vector3.INF
		for i in 12:
			turn += dice.randf_range(-0.55, 0.75)
			var out := dice.randf_range(0.20, 0.34)
			var at := Vector3(cos(turn) * out, lerpf(0.25, 1.75, i / 11.0) + dice.randf_range(-0.07, 0.07), sin(turn) * out)
			if last.is_finite():
				Meshes._rod(m, last, at, 0.008 * (1.0 - 0.5 * i / 11.0), -1.0, 4)
			last = at
	return m.commit()

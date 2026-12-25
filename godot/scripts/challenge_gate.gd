extends Node3D
## A start arch, checkpoint gate or finish arch. Runners pass through toward -Z; the painted face looks back at them.
## Nothing here is solid: the course decides what counts as passing through.

enum { WAITING, ACTIVE, CLEARED }

const Kit := preload("res://scripts/map_kit.gd")
const TEAL := Color("0FA58C")
const CORAL := Color("EE4B36")
const BLUE := Color("2A63D4")
const NAVY := Color("16264A")
const WHITE := Color("F7F4EA")
const YELLOW := Color("FFC928")
const GO := Color("3DF08E")
const STATE_TINTS := [Color("7F95B8"), Color("FFD21F"), Color("2FA869")]
const LAMP_OFF := Color("33456B")

## "start", "gate" or "finish".
var kind := "gate"
var title := ""
## From the middle to each post's centre, and the open height under the header.
var half := 1.68
var clear_height := 2.62
## Which way the course goes next: -1 left, 0 straight on, 1 right.
var turn := 0
var lamp_count := 3
var _arrows: Array[MeshInstance3D] = []
var _lamps: Array[MeshInstance3D] = []
static var _paints: Dictionary = {}


func _ready() -> void:
	var skin: Color = {"start": TEAL, "finish": CORAL}.get(kind, BLUE)
	var big := kind != "gate"
	var post := 0.44 if big else 0.30
	var tall := 0.86 if big else 0.68
	var kit := Kit.new()
	for s: float in [-1.0, 1.0]:
		var x := s * half
		# Chunky foot, post, white collar and a knee brace up to the header.
		kit.box(Vector3(x + s * 0.06, 0.14, 0), Vector3(post + 0.34, 0.28, post + 0.46), NAVY, Basis.IDENTITY, 0.07)
		kit.box(Vector3(x, clear_height * 0.5, 0), Vector3(post, clear_height, post), skin, Basis.IDENTITY, 0.06)
		kit.box(Vector3(x, 0.94, 0), Vector3(post + 0.07, 0.16, post + 0.07), WHITE, Basis.IDENTITY, 0.03)
		kit.box(Vector3(x, 1.14, 0), Vector3(post + 0.07, 0.10, post + 0.07), YELLOW, Basis.IDENTITY, 0.0)
		kit.box(Vector3(x + s * (post * 0.5 + 0.10), clear_height - 0.34, 0), Vector3(0.18, 1.0, post * 0.62), skin.darkened(0.22), Basis(Vector3.BACK, -s * 0.24), 0.04)
	var middle := clear_height + tall * 0.5
	var span := half * 2.0 + post + 0.30
	kit.box(Vector3(0, middle, 0), Vector3(span, tall, post + 0.10), skin, Basis.IDENTITY, 0.10)
	kit.box(Vector3(0, middle, 0.02), Vector3(span - 0.34, tall - 0.20, post + 0.14), NAVY, Basis.IDENTITY, 0.0)
	var face := post * 0.5 + 0.10
	if kind == "finish":
		for side: float in [-1.0, 1.0]:
			for i in 6:
				for k in 2:
					var x0 := side * (half - 0.30) + (i - 3) * 0.13
					kit.quad(Vector3(x0, middle - 0.13 + k * 0.13, face), Vector3(x0 + 0.13, middle - 0.13 + k * 0.13, face), Vector3(x0 + 0.13, middle + k * 0.13, face), Vector3(x0, middle + k * 0.13, face), Vector3.BACK, WHITE if (i + k) % 2 else NAVY)
	# A housing on top carries the status lamps.
	if lamp_count > 0:
		var top := clear_height + tall
		kit.box(Vector3(0, top + 0.19, 0), Vector3(lamp_count * 0.42 + 0.24, 0.42, post), NAVY, Basis.IDENTITY, 0.08)
		for i in lamp_count:
			var lamp := MeshInstance3D.new()
			var disc := CylinderMesh.new()
			disc.top_radius = 0.145
			disc.bottom_radius = 0.145
			disc.height = 0.06
			disc.radial_segments = 24
			lamp.mesh = disc
			lamp.rotation.x = PI * 0.5
			lamp.position = Vector3((i - (lamp_count - 1) * 0.5) * 0.42, top + 0.19, post * 0.5 + 0.03)
			lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(lamp)
			_lamps.append(lamp)
	kit.commit(self, Kit.painted())
	if big:
		_word(title, Vector3(0, middle, face + 0.01), 108, WHITE)
	else:
		_word(title, Vector3(-turn * (half - 0.32) if turn != 0 else -half + 0.32, middle, face + 0.01), 92, WHITE)
		# Chevrons point at the next gate.
		var arrows := Kit.new()
		arrows.ground_shade = false
		for i in 4:
			var at := Vector3((i - 1.5) * 0.46 + turn * 0.26, middle, face + 0.01) if turn != 0 else Vector3((i - 1.5) * 0.46 + 0.26, middle, face + 0.01)
			chevron(arrows, at, Vector3(turn, 0, 0) if turn != 0 else Vector3.UP, Vector3.BACK, 0.20, 0.17)
		add_arrows(arrows.commit(self, tint(STATE_TINTS[WAITING]), ["main"]))
	light(0, LAMP_OFF)
	set_state(WAITING)


## A chunky flat chevron at a point, for signs and floors.
static func chevron(kit: Kit, at: Vector3, way: Vector3, facing: Vector3, reach: float, thick: float) -> void:
	var across := way.cross(facing).normalized()
	for s: float in [-1.0, 1.0]:
		var tip := at + way * reach * 0.5
		var tail := at - way * reach * 0.5 + across * s * reach * 1.1
		kit.quad(tip, tail, tail - way * thick, tip - way * thick, facing, Color.WHITE)


## Meshes from a Kit commit that should follow this gate's colour, such as its floor arrows.
func add_arrows(made: Dictionary) -> void:
	for mesh: MeshInstance3D in made.values():
		_arrows.append(mesh)


func set_state(state: int) -> void:
	for mesh in _arrows:
		mesh.material_override = tint(STATE_TINTS[state])
	if kind == "gate":
		light(_lamps.size(), STATE_TINTS[state])


## Lights the first few lamps and leaves the others dark.
func light(count: int, color: Color) -> void:
	for i in _lamps.size():
		_lamps[i].material_override = tint(color if i < count else LAMP_OFF)


static func tint(color: Color) -> StandardMaterial3D:
	if not _paints.has(color):
		_paints[color] = Boot.unshaded(color)
	return _paints[color]


func _word(value: String, at: Vector3, size: int, color: Color) -> void:
	var word := Label3D.new()
	word.text = value
	word.font_size = size
	word.pixel_size = 0.005
	word.modulate = color
	word.outline_size = 0
	word.double_sided = false
	word.position = at
	add_child(word)

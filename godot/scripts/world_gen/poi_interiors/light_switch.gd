extends Node3D
## A wall switch. It works every light on its circuit, and any other switch on the same
## circuit does too. A small amber pip shows where it is in the dark, while there is power.

const Shapes := preload("res://scripts/world_gen/poi_interiors/interior_meshes.gd")
const Break := preload("res://scripts/world_gen/no_fake_props/break_meshes.gd")

const REACH := 1.8
const TIP := 0.2
const FAR := 40.0

var circuit: Node3D

var _rocker: MeshInstance3D
var _pip: MeshInstance3D

static var _amber: StandardMaterial3D


## `at` is on the face of the wall, and +z looks out from it.
func setup(on: Node3D, at: Vector3, facing: float) -> void:
	name = "LightSwitch"
	circuit = on
	position = at
	rotation.y = facing
	_piece(Shapes.switch_plate(), Break.metal())
	_rocker = _piece(Shapes.switch_rocker(), Break.metal())
	if _amber == null:
		_amber = StandardMaterial3D.new()
		_amber.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_amber.albedo_color = Color("ff9a2e")
	var dot := BoxMesh.new()
	dot.size = Vector3(0.022, 0.022, 0.01)
	_pip = _piece(dot, _amber)
	_pip.position = Vector3(0, -0.1, 0.022)
	show_state(false, true)


func _piece(mesh: Mesh, coat: Material) -> MeshInstance3D:
	var shown := MeshInstance3D.new()
	shown.mesh = mesh
	shown.material_override = coat
	shown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shown.visibility_range_end = FAR
	shown.set_meta(&"lod", &"switch")
	add_child(shown)
	return shown


func show_state(on: bool, powered: bool) -> void:
	_rocker.rotation.x = -TIP if on else TIP
	_pip.visible = powered and not on


func words() -> String:
	return circuit.words()


func flip() -> void:
	circuit.flip()

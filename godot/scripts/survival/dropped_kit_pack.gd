extends Node3D
## A grounded tactical duffel left where a survivor fell. Shared matte paint, one thin locator
## beam, and a small solid so the pack sits on the ground. No textures.

const Camp := preload("res://scripts/world_gen/props/camp_shapes.gd")

const REACH := 2.4
const BEAM_TALL := 7.4
const LOCKED := Color("3EC8D8")
const OPEN := Color("E0A04A")

enum Phase { OWNER_CLAN_LOCKED, PUBLIC_OPEN, EXPIRED }

var kit_id := ""
var owner_id := ""
var owner_peer := 0
var clan := ""
var died_unix := 0
var kit: Dictionary = {}
var phase := Phase.OWNER_CLAN_LOCKED

var _beam: MeshInstance3D
var _beam_paint: ShaderMaterial
var _body: StaticBody3D


func setup(row: Dictionary) -> void:
	kit_id = String(row.get("id", ""))
	owner_id = String(row.get("owner", ""))
	owner_peer = int(row.get("peer", 0))
	clan = String(row.get("clan", ""))
	died_unix = int(row.get("died", 0))
	kit = row.get("kit", {}) if row.get("kit") is Dictionary else {}
	name = "DroppedKit_%s" % kit_id
	_raise()


func present(next: int) -> void:
	phase = next
	if _beam_paint:
		var tint := OPEN if phase == Phase.PUBLIC_OPEN else LOCKED
		_beam_paint.set_shader_parameter("tint", tint)
	visible = phase != Phase.EXPIRED
	if _body:
		_body.collision_layer = 1 if phase != Phase.EXPIRED else 0


func gap_to(spot: Vector3) -> float:
	return global_position.distance_to(spot)


func _raise() -> void:
	_body = StaticBody3D.new()
	_body.collision_layer = 1
	_body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.74, 0.30, 0.40)
	shape.shape = box
	shape.position = Vector3(0.0, 0.15, 0.0)
	_body.add_child(shape)
	add_child(_body)
	add_child(Camp.duffel())
	# The same light as over a supply crate: gone close up, so it never covers the view.
	_beam_paint = ShaderMaterial.new()
	_beam_paint.shader = load("res://shaders/supply_beacon.gdshader")
	_beam_paint.set_shader_parameter("height", BEAM_TALL)
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.035
	cyl.bottom_radius = 0.055
	cyl.height = BEAM_TALL
	cyl.radial_segments = 8
	cyl.cap_top = false
	cyl.cap_bottom = false
	_beam = MeshInstance3D.new()
	_beam.mesh = cyl
	_beam.material_override = _beam_paint
	_beam.position = Vector3(0.0, BEAM_TALL * 0.5 + 0.2, 0.0)
	_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_beam)
	present(Phase.OWNER_CLAN_LOCKED)

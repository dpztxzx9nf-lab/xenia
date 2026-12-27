extends Node3D
## A grounded tactical duffel left where a survivor fell. Shared matte paint, one thin locator
## beam, and a small solid so the pack sits on the ground. No textures.

const REACH := 2.4
const BEAM_TALL := 7.4
const LOCKED := Color("3EC8D8")
const OPEN := Color("E0A04A")
const CLOTH := Color("3A4034")
const CLOTH_DARK := Color("2A2E26")
const STRAP := Color("1C1E1A")
const BUCKLE := Color("8A8474")

enum Phase { OWNER_CLAN_LOCKED, PUBLIC_OPEN, EXPIRED }

var kit_id := ""
var owner_id := ""
var owner_peer := 0
var clan := ""
var died_unix := 0
var kit: Dictionary = {}
var phase := Phase.OWNER_CLAN_LOCKED

var _beam: MeshInstance3D
var _beam_paint: StandardMaterial3D
var _body: StaticBody3D

static var _cloth: StandardMaterial3D
static var _dark: StandardMaterial3D
static var _strap: StandardMaterial3D
static var _buckle: StandardMaterial3D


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
		_beam_paint.albedo_color = Color(tint, 0.55)
		_beam_paint.emission = tint
	visible = phase != Phase.EXPIRED
	if _body:
		_body.collision_layer = 1 if phase != Phase.EXPIRED else 0


func gap_to(spot: Vector3) -> float:
	return global_position.distance_to(spot)


func _raise() -> void:
	_cloth = _cloth if _cloth else Boot.matte(CLOTH)
	_dark = _dark if _dark else Boot.matte(CLOTH_DARK)
	_strap = _strap if _strap else Boot.matte(STRAP)
	_buckle = _buckle if _buckle else Boot.matte(BUCKLE)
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
	_piece(Vector3(0.70, 0.24, 0.36), Vector3(0.0, 0.14, 0.0), _cloth)
	_piece(Vector3(0.72, 0.06, 0.38), Vector3(0.0, 0.27, 0.0), _dark)
	_piece(Vector3(0.08, 0.26, 0.38), Vector3(-0.18, 0.15, 0.0), _strap)
	_piece(Vector3(0.08, 0.26, 0.38), Vector3(0.18, 0.15, 0.0), _strap)
	_piece(Vector3(0.10, 0.04, 0.06), Vector3(-0.18, 0.28, 0.16), _buckle)
	_piece(Vector3(0.10, 0.04, 0.06), Vector3(0.18, 0.28, 0.16), _buckle)
	_piece(Vector3(0.22, 0.05, 0.05), Vector3(0.0, 0.34, 0.0), _strap)
	_beam_paint = StandardMaterial3D.new()
	_beam_paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_beam_paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_beam_paint.emission_enabled = true
	_beam_paint.emission_energy_multiplier = 1.6
	_beam_paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.035
	cyl.bottom_radius = 0.055
	cyl.height = BEAM_TALL
	cyl.radial_segments = 8
	_beam = MeshInstance3D.new()
	_beam.mesh = cyl
	_beam.material_override = _beam_paint
	_beam.position = Vector3(0.0, BEAM_TALL * 0.5 + 0.2, 0.0)
	_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_beam)
	present(Phase.OWNER_CLAN_LOCKED)


func _piece(size: Vector3, at: Vector3, paint: Material) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = paint
	node.position = at
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)

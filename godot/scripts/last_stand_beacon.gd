extends Node3D
## Last Stand's visible relay. The match owns integrity, combat and collision.

const RADIUS := 2.0
const GOLD := Color("D69933")
const STEEL := Color("303A47")
const RUBBER := Color("1C232C")
const CYAN := Color("66E7E7")
const AMBER := Color("FFB84A")
const RED := Color("FF6559")

var _status: StandardMaterial3D
var _ring: StandardMaterial3D
var _dark: StandardMaterial3D
var _integrity_label: Label3D
var _ratio := 1.0
var _bars: Array[MeshInstance3D] = []


func _ready() -> void:
	_dark = _paint(RUBBER)
	var structure := _paint(STEEL)
	var casing := _paint(GOLD)
	var trim := _paint(Color("FFCB68"))
	_status = _paint(CYAN)
	_status.emission_enabled = true
	_status.emission_energy_multiplier = 0.45
	_ring = _paint(CYAN)
	_ring.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	var halo := TorusMesh.new()
	halo.inner_radius = RADIUS - 0.065
	halo.outer_radius = RADIUS + 0.012
	halo.rings = 48
	halo.ring_segments = 6
	var painted_ring := _mesh(halo, Vector3(0, 0.038, 0), _ring)
	painted_ring.scale.y = 0.16
	painted_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_drum(0.66, 0.74, 0.16, 0.08, structure)
	_drum(0.56, 0.64, 0.08, 0.20, trim)
	_drum(0.43, 0.52, 0.69, 0.57, casing)
	_drum(0.48, 0.43, 0.09, 0.96, structure)
	_drum(0.34, 0.48, 0.12, 1.06, casing)
	_drum(0.23, 0.31, 0.09, 1.16, structure)
	_drum(0.18, 0.18, 0.10, 1.25, _status)
	_drum(0.20, 0.20, 0.04, 1.32, structure)

	# Four readable faces, plus a low asymmetrical aerial.
	for side in 4:
		var yaw := float(side) * PI * 0.5
		var front := Vector3.BACK.rotated(Vector3.UP, yaw)
		var right := Vector3.RIGHT.rotated(Vector3.UP, yaw)
		_box(Vector3(0.48, 0.48, 0.065), front * 0.43 + Vector3.UP * 0.64, structure, yaw)
		_box(Vector3(0.38, 0.10, 0.02), front * 0.474 + Vector3.UP * 0.77, _status, yaw)
		for bar in 4:
			var offset := (float(bar) - 1.5) * 0.085
			_bars.append(_box(
				Vector3(0.068, 0.06, 0.02),
				front * 0.474 + Vector3.UP * 0.55 + right * offset,
				_status,
				yaw
			))
		for edge: float in [-0.21, 0.21]:
			_box(Vector3(0.045, 0.35, 0.03), front * 0.47 + Vector3.UP * 0.63 + right * edge, trim, yaw)
		var foot := _box(Vector3(0.16, 0.13, 0.27), front * 0.63 + Vector3.UP * 0.08, _dark, yaw)
		foot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_box(Vector3(0.06, 0.23, 0.06), Vector3(-0.18, 1.40, 0.04), structure)
	_box(Vector3(0.08, 0.065, 0.08), Vector3(-0.18, 1.54, 0.04), _status)

	_integrity_label = Label3D.new()
	_integrity_label.position = Vector3(0, 1.70, 0)
	_integrity_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_integrity_label.font_size = 52
	_integrity_label.pixel_size = 0.0048
	_integrity_label.outline_size = 8
	_integrity_label.outline_modulate = Color("192128")
	add_child(_integrity_label)
	set_integrity(_ratio)


func set_integrity(ratio: float) -> void:
	_ratio = clampf(ratio, 0.0, 1.0)
	if not is_instance_valid(_status):
		return
	var tint := CYAN if _ratio > 0.65 else (AMBER if _ratio > 0.3 else RED)
	_status.albedo_color = tint
	_status.emission = tint
	_status.emission_energy_multiplier = 0.45 if _ratio > 0.0 else 0.0
	_ring.albedo_color = tint.darkened(0.13 if _ratio > 0.0 else 0.35)
	var filled := ceili(_ratio * 4.0)
	for i in _bars.size():
		_bars[i].material_override = _status if i % 4 < filled else _dark
	_integrity_label.modulate = tint
	_integrity_label.text = "RELAY  %d%%" % roundi(_ratio * 100.0) if _ratio > 0.0 else "RELAY OFFLINE"


func _paint(tint: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = tint
	material.roughness = 0.85
	return material


func _mesh(model: Mesh, at: Vector3, material: Material) -> MeshInstance3D:
	var item := MeshInstance3D.new()
	item.mesh = model
	item.material_override = material
	item.position = at
	add_child(item)
	return item


func _drum(top: float, bottom: float, height: float, y: float, material: Material) -> void:
	var drum := CylinderMesh.new()
	drum.top_radius = top
	drum.bottom_radius = bottom
	drum.height = height
	drum.radial_segments = 8
	drum.rings = 1
	_mesh(drum, Vector3(0, y, 0), material).rotation.y = PI / 8.0


func _box(size: Vector3, at: Vector3, material: Material, yaw := 0.0) -> MeshInstance3D:
	var model := BoxMesh.new()
	model.size = size
	var item := _mesh(model, at, material)
	item.rotation.y = yaw
	return item

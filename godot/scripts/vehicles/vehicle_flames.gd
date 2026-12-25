extends Node3D
## The boost burning out of the exhausts: a few flat, bright cones inside each other. Everything is
## made once, with the vehicle, and only stretched while it burns.

const LAYERS: Array[Color] = [Color("FF6A1A"), Color("FFC02E"), Color("DDF6FF")]
const WIDE: Array[float] = [1.0, 0.72, 0.44]
const LONG: Array[float] = [1.0, 0.70, 0.42]
const MOST := 4  # Pipes on any class.
const FAR := 140.0

static var _cone: CylinderMesh
static var _paints: Array[StandardMaterial3D] = []

var burn := 0.0  # 0 is out, 1 is steady, and it flares past that as it lights.
var _jets: Array[Node3D] = []
var _count := 0
var _radius := 0.05
var _length := 0.6
var _lit := false
var _flare := 0.0
var _clock := 0.0
var _light := OmniLight3D.new()


func _init() -> void:
	if _cone == null:
		_cone = CylinderMesh.new()
		_cone.top_radius = 0.0
		_cone.bottom_radius = 1.0
		_cone.height = 1.0
		_cone.radial_segments = 10
		_cone.rings = 1
		_cone.cap_bottom = false
		for k in LAYERS.size():
			var paint := StandardMaterial3D.new()
			paint.albedo_color = WorldGrade.hot(LAYERS[k], 1.3)
			# The outer cones only show their far side, so the brighter ones inside are seen.
			if k < LAYERS.size() - 1:
				paint.cull_mode = BaseMaterial3D.CULL_FRONT
			paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			paint.disable_fog = true
			_paints.append(paint)
	for i in MOST:
		var jet := Node3D.new()
		for k in LAYERS.size():
			var part := MeshInstance3D.new()
			part.mesh = _cone
			part.material_override = _paints[k]
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			part.visibility_range_end = FAR
			# The cone points up. Lay it backwards, its open end at the pipe.
			part.transform = Transform3D(Basis(Vector3.RIGHT, PI * 0.5) * Basis.from_scale(Vector3(WIDE[k], LONG[k], WIDE[k])), Vector3(0, 0, LONG[k] * 0.5))
			jet.add_child(part)
		add_child(jet)
		_jets.append(jet)
	_light.light_color = Color("FF9A3C")
	_light.light_specular = 0.0
	_light.omni_range = 3.6
	_light.distance_fade_enabled = true
	_light.distance_fade_begin = 45.0
	_light.distance_fade_length = 10.0
	add_child(_light)
	visible = false


## Moves the jets to the pipes of a class. The flame is [radius, length].
func fit(tips: Array, flame: Array) -> void:
	_count = mini(tips.size(), MOST)
	_radius = flame[0]
	_length = flame[1]
	var middle := Vector3.ZERO
	for i in MOST:
		_jets[i].visible = i < _count
		if i < _count:
			_jets[i].position = tips[i]
			middle += (tips[i] as Vector3) / _count
	_light.position = middle + Vector3(0, 0.05, 0.55)


func follow(boosting: bool, delta: float) -> void:
	if boosting and not _lit:
		_flare = 1.0
	_lit = boosting
	burn = move_toward(burn, 1.0 if boosting else 0.0, delta * (14.0 if boosting else 7.0))
	_flare = move_toward(_flare, 0.0, delta * 4.0)
	if burn <= 0.0:
		visible = false
		return
	visible = true
	_clock += delta
	var steady: bool = Settings.get_value("reduced_flashes")
	for i in _count:
		var flicker := 0.0 if steady else 0.13 * sin(_clock * 83.0 + i * 2.1) + 0.09 * sin(_clock * 131.0 + i * 4.7)
		var wide := _radius * (0.55 + 0.45 * burn + 0.35 * _flare)
		_jets[i].scale = Vector3(wide, wide, maxf(0.02, _length * burn * (1.0 + 0.55 * _flare + flicker)))
	_light.light_energy = 1.3 * burn * (1.0 if steady else 1.0 + 0.8 * _flare)

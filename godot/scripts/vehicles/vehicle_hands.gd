extends Node3D
## The driver's own hands on the steering wheel, for the view from the seat. It lives on the
## body of the buggy and uses the same hands and clothes as the first-person weapon view.

const Crew := preload("res://scripts/crew_skin.gd")
const Pace := preload("res://scripts/pace_skin.gd")
const PAINT := preload("res://scripts/vehicles/vehicle_paint.gdshader")
const HANDS := "res://mockup_assets/view_hands/"
## Where the middle of the rim sits in each fist: right, then left.
const FIST: Array[Vector3] = [Vector3(-0.040, 0.068, 0.0), Vector3(0.045, 0.072, 0.0)]
const REST: Array[float] = [0.10, PI - 0.10]
const BAND_BACK := 0.004
const BAND := Color("241C33")
const ELBOW := Vector3(0.31, -0.20, 0.36)  # From the middle of the wheel, right side.

var model: Node3D
var _hands: Array[MeshInstance3D] = []
var _arms: Array[MeshInstance3D] = []
var _sleeves: Array[MeshInstance3D] = []
var _bands: Array[MeshInstance3D] = []  # A cuff or wristband. It covers the join between hand and forearm.
var _gap := 0.02  # From the wrist to where the sleeve starts.


func _ready() -> void:
	var skin := ShaderMaterial.new()
	skin.shader = PAINT
	var cloth := skin.duplicate() as ShaderMaterial
	var wrap := skin.duplicate() as ShaderMaterial
	_match_outfit(skin, cloth, wrap)
	for i in 2:
		_hands.append(_piece(load(HANDS + ["grip_r", "wrap_l"][i] + ".res"), skin))
		_arms.append(_piece(load(HANDS + ["forearm_r", "forearm_l"][i] + ".res"), skin))
		_arms[i].visible = _gap > 0.1  # Long sleeves cover all of it.
		var sleeve := CylinderMesh.new()
		sleeve.top_radius = 0.054
		sleeve.bottom_radius = 0.072
		sleeve.height = 1.0
		sleeve.radial_segments = 18
		sleeve.rings = 1
		_sleeves.append(_piece(sleeve, cloth))
		var band := CylinderMesh.new()
		band.top_radius = 0.049
		band.bottom_radius = 0.056
		band.height = 0.05
		band.radial_segments = 20
		band.rings = 1
		_bands.append(_piece(band, wrap))


func follow() -> void:
	for i in 2:
		var side := 1.0 if i == 0 else -1.0
		var grip: Transform3D = model.rim_point(REST[i])
		# Fingers point away from the driver and thumbs along the rim, upwards.
		var turn := Basis(grip.basis.x * side, -grip.basis.z, grip.basis.y * side)
		var wrist := Transform3D(turn, grip.origin - turn * FIST[i])
		var elbow: Vector3 = model.rim_centre() + Vector3(ELBOW.x * side, ELBOW.y, ELBOW.z)
		var along := (wrist.origin - elbow).normalized()
		var across := turn.x.slide(along).normalized()
		var arm := Basis(across, along, across.cross(along))
		_hands[i].transform = wrist
		_arms[i].transform = Transform3D(arm, wrist.origin)
		_bands[i].transform = Transform3D(arm, wrist.origin - along * BAND_BACK)
		var cuff := wrist.origin - along * _gap
		var long := cuff.distance_to(elbow)
		_sleeves[i].transform = Transform3D(Basis(across, along * long, arm.z), (cuff + elbow) * 0.5)


func _piece(mesh: Mesh, paint: ShaderMaterial) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	piece.mesh = mesh
	piece.material_override = paint.duplicate()
	piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(piece)
	model.hold_also(piece)
	return piece


func _match_outfit(skin: ShaderMaterial, cloth: ShaderMaterial, wrap: ShaderMaterial) -> void:
	var tone := Boot.SKIN
	var sleeve := Boot.player_shirt
	var bare := true
	if Boot.player_skin == "pace":
		tone = Pace.SKIN
	elif Boot.player_skin == "drift":
		var person := Crew.member(Boot.player_tint)
		tone = person["skin"]
		sleeve = person["sleeve"]
		bare = person.get("bare", false)
	if bare:
		_gap = 0.125
	if Boot.player_skin == "pace" or (bare and Boot.player_skin == "drift"):
		sleeve = tone
	wrap.set_shader_parameter("tint", BAND if sleeve == tone or bare else sleeve.darkened(0.42))
	skin.set_shader_parameter("tint", tone.darkened(0.10))
	cloth.set_shader_parameter("tint", sleeve.darkened(0.10 if sleeve == tone else 0.16))

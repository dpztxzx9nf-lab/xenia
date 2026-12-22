extends Node3D

# The weapon models. X runs along the barrel, Y is up, and the origin sits in the pistol grip.
# Each weapon is one mesh with a baked mask, and they all share one material shader.
# Magazines that move during a reload are separate meshes in the same space.

const FOLDER := "res://mockup_assets/weapons/"
const SHADER := preload("res://shaders/weapon.gdshader")
const GRAIN := preload("res://mockup_assets/weapons/detail_grain.webp")
const STIPPLE := preload("res://mockup_assets/weapons/detail_stipple.webp")
const WOOD := preload("res://mockup_assets/weapons/detail_wood.webp")

const LONG_GRIP := Vector3(0.0, 0.02, -0.02)
const PISTOL_GRIP := Vector3(0.0, -0.02, -0.02)
# Pistols have no fore-end: the left hand wraps over the right hand on the same grip.
const PISTOL_SUPPORT := Vector3(0.012, -0.018, 0.024)

# Where the muzzle, the left hand, and the right hand belong on each weapon.
const POINTS := {
	"ak": [Vector3(0.577, 0.066, 0.0), Vector3(0.294, 0.041, 0.04), Vector3(0.0, -0.03, -0.025)],
	"m4": [Vector3(0.669, 0.172, 0.0), Vector3(0.38, 0.12, 0.03), LONG_GRIP],
	"scar": [Vector3(0.678, 0.188, 0.0), Vector3(0.323, 0.145, 0.03), LONG_GRIP],
	"tavor": [Vector3(0.481, 0.110, 0.0), Vector3(0.232, 0.055, 0.03), LONG_GRIP],
	"rattler": [Vector3(0.457, 0.127, 0.0), Vector3(0.295, 0.090, 0.03), LONG_GRIP],
	"uzi": [Vector3(0.448, 0.144, 0.0), Vector3(0.210, 0.095, 0.03), LONG_GRIP],
	"rpg": [Vector3(0.526, 0.097, 0.0), Vector3(-0.128, 0.018, 0.03), Vector3(0.0, -0.01, -0.02)],
	"glock": [Vector3(0.353, 0.183, 0.0), PISTOL_SUPPORT, PISTOL_GRIP],
	"mpx": [Vector3(0.431, 0.180, 0.0), Vector3(0.22, 0.10, 0.03), LONG_GRIP],
	"m18": [Vector3(0.299, 0.179, 0.0), PISTOL_SUPPORT, PISTOL_GRIP],
	"deagle": [Vector3(0.429, 0.212, 0.0), PISTOL_SUPPORT, PISTOL_GRIP],
	# The HTI's hands are posed by the sniper hold, so it carries only a muzzle.
	"hti": [Vector3(0.284, 0.050, 0.0)],
	"m99": [Vector3(0.993, 0.130, 0.0), Vector3(0.289, 0.074, 0.03), LONG_GRIP],
	"xm500": [Vector3(0.851, 0.125, 0.0), Vector3(0.223, 0.093, 0.03), LONG_GRIP],
	"svch": [Vector3(0.795, 0.099, 0.0), Vector3(0.219, 0.076, 0.03), LONG_GRIP],
	"ballista": [Vector3(0.874, 0.111, 0.0), Vector3(0.391, 0.106, 0.03), LONG_GRIP],
	"bolt": [Vector3(0.767, 0.053, 0.0), Vector3(0.280, -0.012, 0.03), LONG_GRIP],
	"lmg_tan": [Vector3(0.848, 0.143, 0.0), Vector3(0.200, 0.016, 0.03), LONG_GRIP],
	"lmg_black": [Vector3(0.816, 0.108, 0.0), Vector3(0.230, -0.020, 0.03), LONG_GRIP],
	"mossberg": [Vector3(0.740, 0.053, 0.0), Vector3(0.330, -0.010, 0.03), LONG_GRIP],
	"gauge12": [Vector3(0.813, 0.101, 0.0), Vector3(0.560, 0.020, 0.03), LONG_GRIP],
	"mac1014": [Vector3(0.820, 0.128, 0.0), Vector3(0.405, 0.090, 0.03), LONG_GRIP],
	"sawed_off": [Vector3(0.678, 0.065, 0.0), Vector3(0.467, 0.030, 0.03), LONG_GRIP],
	"chainsaw": [Vector3(0.770, 0.005, 0.0), Vector3(0.255, 0.193, 0.03), LONG_GRIP],
	"cal50": [Vector3(0.945, 0.101, 0.0), Vector3(0.355, 0.052, 0.03), LONG_GRIP],
}

# Magazine base, and the direction the magazine slides into the grip.
const PISTOL_MAGS := {
	"glock": [Vector3(-0.038, -0.083, 0.0), Vector3(0.281, 0.960, 0.0)],
	"m18": [Vector3(-0.066, -0.151, 0.0), Vector3(0.236, 0.972, 0.0)],
	"deagle": [Vector3(0.0, -0.087, 0.0), Vector3(0.122, 0.993, 0.0)],
}
# Top of the iron sights, for lining them up with the eye.
const GLOCK_SIGHT_TOP := 0.2155

const HTI_MAG_SEAT := Vector3(-0.666, -0.046, 0.0)

static var _materials := {}

## The body rig holds weapons in a mirrored frame. This flips the model back so
## the ejection port and bolt stay on the weapon's right side.
var mirrored := false

var _kind := ""
var _mag: MeshInstance3D
var _round: MeshInstance3D


func show_kind(kind: String) -> void:
	_kind = kind
	_mag = null
	_round = null
	for child in get_children():
		child.free()
	visible = POINTS.has(kind)
	if not visible:
		return
	var model := Node3D.new()
	model.name = "Model"
	if mirrored:
		model.scale.z = -1.0
	add_child(model)
	_add_part(model, "Body", kind)
	if kind == "hti" or PISTOL_MAGS.has(kind):
		_mag = _add_part(model, "Magazine", kind + "_mag")
	if kind == "m99":
		# A cosmetic cartridge for the single-shot reload; no gameplay state.
		_round = _add_part(model, "LooseRound", "m99_round")
		_round.hide()
	var points: Array = POINTS[kind]
	for i in 3:
		var key: String = ["muzzle_local", "support_local", "grip_hand_local"][i]
		if i < points.size():
			set_meta(key, points[i])
		elif has_meta(key):
			remove_meta(key)
	if PISTOL_MAGS.has(kind):
		set_meta("pistol_mag_socket", PISTOL_MAGS[kind][0])


func _add_part(model: Node3D, title: String, file: String) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.name = title
	part.mesh = load(FOLDER + file + ".res") as Mesh
	part.material_override = _material(_kind)
	if part.mesh == null:
		push_error("Weapon model failed to load: " + file)
	model.add_child(part)
	return part


static func _material(kind: String) -> ShaderMaterial:
	if not _materials.has(kind):
		var material := ShaderMaterial.new()
		material.shader = SHADER
		material.set_shader_parameter("mask", load(FOLDER + kind + "_mask.webp"))
		material.set_shader_parameter("grain", GRAIN)
		material.set_shader_parameter("stipple", STIPPLE)
		material.set_shader_parameter("wood", WOOD)
		_materials[kind] = material
	return _materials[kind]


## Move whatever leaves the weapon during a reload. A phase below zero seats it.
func pose_reload(phase: float) -> void:
	if _kind == "hti":
		pose_hti_magazine(phase)
	elif _kind == "m99":
		pose_m99_reload(phase)
	else:
		pose_pistol_magazine(phase)


func _pistol_mag_insert_amount(phase: float) -> float:
	return smoothstep(0.63, Weapons.GLOCK_MAG_SEATED if _kind == "glock" else 0.81, phase)


func pistol_mag_offset(phase: float) -> Vector3:
	if not PISTOL_MAGS.has(_kind):
		return Vector3.ZERO
	var slide: Vector3 = PISTOL_MAGS[_kind][1]
	if phase < 0.44:
		return slide * (-0.25 * smoothstep(0.12, 0.34, phase))
	var gap := 1.0 - _pistol_mag_insert_amount(phase)
	var approach := smoothstep(0.50, 0.63, phase)
	# The new magazine is briefly visible below the grip, then moves up into its
	# seat. It is in line with the grip before its top reaches the opening.
	var aside := smoothstep(0.62, 1.0, gap)
	var lateral := 0.12 if _kind == "glock" else 0.067
	return slide * (-(0.34 - 0.05 * approach) * gap) + Vector3(-0.05 * (1.0 - approach), 0.0, lateral) * aside


func pose_pistol_magazine(phase: float) -> void:
	if not is_instance_valid(_mag):
		return
	_mag.visible = phase < 0.38 or phase > 0.56
	if phase < 0.0 or phase > 0.99:
		_mag.transform = Transform3D.IDENTITY
		return
	var tilt := 0.0 if phase < 0.44 else -0.24 * smoothstep(0.62, 1.0, 1.0 - _pistol_mag_insert_amount(phase))
	_place_magazine(get_meta("pistol_mag_socket"), pistol_mag_offset(phase), tilt)


# Magazine meshes sit in weapon space, so turn them about their seat.
func _place_magazine(seat: Vector3, offset: Vector3, tilt: float) -> void:
	if mirrored:
		offset.z = -offset.z
	var turn := Basis(Vector3.BACK, tilt)
	_mag.transform = Transform3D(turn, seat + offset - turn * seat)


func _hti_mag_pose(phase: float) -> Vector3:
	if phase < 0.44:
		return HTI_MAG_SEAT + Vector3.DOWN * (0.19 * smoothstep(0.12, 0.33, phase))
	var gap := 1.0 - smoothstep(0.64, 0.81, phase)
	return HTI_MAG_SEAT + Vector3(0.025, -0.22, 0.04) * gap


func hti_mag_hand(phase: float) -> Vector3:
	return _hti_mag_pose(phase) + Vector3(-0.015, -0.054, 0.087)


func pose_hti_magazine(phase: float) -> void:
	if not is_instance_valid(_mag):
		return
	_mag.visible = phase < 0.37 or phase > 0.56
	var tilt := -0.14 * (1.0 - smoothstep(0.64, 0.81, phase)) if phase > 0.56 else 0.0
	_place_magazine(HTI_MAG_SEAT, _hti_mag_pose(phase) - HTI_MAG_SEAT, tilt)


func _m99_round_position(phase: float) -> Vector3:
	var settle := smoothstep(0.49, 0.68, phase)
	return Vector3(0.136, lerpf(0.14, 0.095, settle), lerpf(0.19, 0.026, settle))


func m99_reload_hand(phase: float) -> Vector3:
	return _m99_round_position(phase) + Vector3(-0.056, -0.031, 0.038)


func pose_m99_reload(phase: float) -> void:
	if not is_instance_valid(_round):
		return
	_round.visible = phase > 0.42 and phase < 0.68
	if _round.visible:
		_round.position = _m99_round_position(phase)
		if mirrored:
			_round.position.z = -_round.position.z

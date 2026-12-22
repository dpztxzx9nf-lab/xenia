extends Node3D
## Camera-only display of the already equipped game asset. Owns no input or gameplay state.

const WeaponModel = preload("res://scripts/rifle_mockup.gd")
const Avatar = preload("res://scripts/mockup_human.gd")
const PISTOLS := ["glock", "m18", "deagle"]
# The character's own hands, posed and cut out by tools/bake_view_hands.gd. The wrist
# is the origin, +Y runs along the fingers, and each palm faces the way it does on the body.
const HANDS := "res://mockup_assets/view_hands/"
const SHOULDERS: Array[Vector3] = [Vector3(0.30, -0.50, -0.02), Vector3(-0.12, -0.52, -0.10)]
# The height on each model that is brought to the middle of the screen when aiming: the top of
# the iron sights, or just over the scope, which has no see-through glass.
const SIGHTS := {
	"m4": 0.221, "ak": 0.117, "scar": 0.286, "tavor": 0.192, "rattler": 0.194, "uzi": 0.225, "mpx": 0.248,
	"m18": 0.2155, "deagle": 0.2635, "hti": 0.182, "m99": 0.182, "xm500": 0.246, "svch": 0.167, "ballista": 0.236,
	"bolt": 0.098, "cal50": 0.213, "lmg_tan": 0.263, "lmg_black": 0.202, "mossberg": 0.097, "gauge12": 0.123,
	"mac1014": 0.179, "sawed_off": 0.085, "rpg": 0.186,
}
# How each kind of reload is held up to the eye: offset, then roll, turn and pitch.
const RELOAD_VIEW := {
	"mag": [Vector3(-0.05, 0.08, -0.04), Vector3(0.42, 0.10, 0.24)],
	"drum": [Vector3(-0.05, 0.10, -0.04), Vector3(0.30, 0.10, 0.22)],
	"belt": [Vector3(-0.08, 0.05, -0.04), Vector3(0.05, 0.14, 0.05)],
	"held_mag": [Vector3(-0.05, 0.08, -0.04), Vector3(0.40, 0.10, 0.20)],
	"shells": [Vector3(-0.08, 0.10, -0.02), Vector3(0.70, 0.14, 0.24)],
	"rounds": [Vector3(-0.10, 0.06, 0.02), Vector3(-0.05, 0.14, 0.02)],
	"single": [Vector3(-0.10, 0.04, -0.10), Vector3(-0.10, 0.14, 0.02)],
	"rocket": [Vector3(-0.06, 0.05, 0.16), Vector3(0.0, 0.22, 0.10)],
	"cord": [Vector3(-0.04, 0.06, 0.0), Vector3(0.15, 0.05, 0.10)],
	"pistol": [Vector3(-0.09, 0.08, 0.02), Vector3(0.35, 0.10, 0.30)],
}
const RELOAD_POUCH := Vector3(-0.06, -0.50, -0.36)

var _model := WeaponModel.new()
var _kind := ""
var _clock := 0.0
var _facing := PI * 0.5
var _steady := 0.0
var _arms: Array[MeshInstance3D] = []
var _cuffs: Array[MeshInstance3D] = []
var _cuff_mat: StandardMaterial3D
var _glock_aim := 0.0
var _glock_run := 0.0
var _show_sight := false
var _shots_seen := 0
var _resting := 0.0
var _hands: Array[MeshInstance3D] = []
var _hand_meshes := {}


func _ready() -> void:
	add_child(_model)
	_model.hide()
	var skin := Boot.matte(Boot.SKIN.darkened(0.16))
	_cuff_mat = Boot.matte(Boot.player_shirt)
	for title: String in ["grip_r", "wrap_l", "cradle_l", "grasp_l", "forearm_r", "forearm_l"]:
		_hand_meshes[title] = load(HANDS + title + ".res")
	for i in 2:
		_arms.append(_new_piece(_hand_meshes[["forearm_r", "forearm_l"][i]], skin))
		_hands.append(_new_piece(_hand_meshes[["grip_r", "cradle_l"][i]], skin))
		var cuff := CylinderMesh.new()
		cuff.top_radius = 0.056
		cuff.bottom_radius = 0.078
		cuff.height = 1.0
		cuff.radial_segments = 18
		cuff.rings = 1
		_cuffs.append(_new_piece(cuff, _cuff_mat))


func _new_piece(mesh: Mesh, material: Material) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	piece.mesh = mesh
	piece.material_override = material
	piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(piece)
	piece.hide()
	return piece


func _place_arm(index: int, wrist: Transform3D, shoulder: Vector3) -> void:
	var direction := (wrist.origin - shoulder).normalized()
	_hands[index].transform = wrist
	# The forearm points at the elbow and keeps the hand's roll, so the wrist is not wrung.
	var across := (wrist.basis.x - direction * wrist.basis.x.dot(direction)).normalized()
	_arms[index].transform = Transform3D(Basis(across, direction, across.cross(direction)), wrist.origin)
	var sleeve := wrist.origin - direction * 0.125
	var length := sleeve.distance_to(shoulder)
	_cuffs[index].visible = length > 0.06
	_cuffs[index].transform = Transform3D(Basis(across, direction * length, across.cross(direction)), (sleeve + shoulder) * 0.5)


## The gun's own directions: right, forward along the barrel, and up.
func _gun_axes() -> Basis:
	var gun := _model.transform.basis.orthonormalized()
	return Basis(gun.z, gun.x, gun.y)


# The body rig keeps its gun in a mirrored frame, so its hand points swap sides here.
func _from_rig(point: Vector3) -> Vector3:
	return _model.transform * Vector3(point.x, point.y, -point.z)


func _firing_hand() -> Transform3D:
	var axes := _gun_axes()
	if _kind in PISTOLS:
		return Transform3D(axes, _model.position - axes * (Avatar.PISTOL_GRIP_R[_kind] as Vector3))
	if _kind == "hti":
		return Transform3D(axes, _from_rig(Avatar.HTI_WRIST_R))
	if _kind == "m99":
		return Transform3D(axes, _from_rig(Avatar.M99_WRIST_R))
	var grip: Vector2 = Avatar.LONG_GUNS[_kind][1]
	return Transform3D(axes, _from_rig(Vector3(grip.x, grip.y, 0.0) + Avatar.GRIP_TO_WRIST / _model.scale.x))


func _support_hand() -> Transform3D:
	var axes := _gun_axes()
	var cradle := Basis(axes.z, axes.y, -axes.x) * Basis(Vector3.RIGHT, -0.55)
	if _kind in PISTOLS:
		var width: float = Avatar.PISTOL_SUPPORT_WIDTH[_kind]
		var wrap := axes * Basis(Vector3.RIGHT, -0.26) * Basis(Vector3.UP, -0.86) * Basis(Vector3.BACK, -0.35)
		return Transform3D(wrap, _model.position + axes * Vector3(-width, -0.046, -0.025))
	if _kind == "hti":
		return Transform3D(cradle, _from_rig(Avatar.HTI_WRIST_L))
	if _kind == "m99":
		return Transform3D(cradle, _from_rig(Avatar.M99_READY_WRIST_L))
	var size := _model.scale.x
	var hold: Vector2 = Avatar.LONG_GUNS[_kind][2]
	var at := Vector3(hold.x, hold.y, 0.0)
	if _kind == "rpg":
		var wrist: Vector3 = Avatar.GRIP_TO_WRIST / size
		return Transform3D(axes, _from_rig(at + Vector3(wrist.x, wrist.y, -wrist.z)))
	if _kind == "chainsaw":
		return Transform3D(Basis(-axes.z, axes.y, axes.x), _from_rig(at + Vector3(-0.075, 0.030, 0.02)))
	return Transform3D(cradle, _from_rig(at + _model.pump_offset() + Vector3(0.0, 0.0, Avatar.SUPPORT_SIDE / size)))


## Take the support hand off the weapon to work the reload. The old magazine
## leaves with the hand, and the new one comes back up with it.
func _reload_support(resting: Transform3D, phase: float) -> Transform3D:
	if _kind not in PISTOLS and _kind != "hti":
		var move: Array = _model.left_hand()
		return _place_of(move[0], resting).interpolate_with(_place_of(move[1], resting), move[2])
	var axes := _gun_axes()
	var carried: Vector3
	if _kind in PISTOLS:
		carried = _model.transform * ((_model.get_meta("pistol_mag_socket") as Vector3) + _model.pistol_mag_offset(phase)) + axes * Vector3(-0.030, -0.045, -0.055)
	else:
		carried = _from_rig(_model.hti_mag_hand(phase))
	var away := smoothstep(0.30, 0.42, phase) * (1.0 - smoothstep(0.46, 0.58, phase))
	var busy := smoothstep(0.03, 0.12, phase) * (1.0 - smoothstep(0.82, 0.97, phase))
	var palm := Basis(axes.z, axes.y, -axes.x)
	var place := resting.interpolate_with(Transform3D(palm, carried.lerp(RELOAD_POUCH, away)), busy)
	if WeaponHandling.DEFS[_kind].has("rack"):
		var racking := smoothstep(0.80, 0.86, phase) * (1.0 - smoothstep(0.93, 0.99, phase))
		var over := Transform3D(Basis(-axes.z, axes.y, axes.x), _model.transform * _model.slide_point() + axes * Vector3(-0.020, -0.085, 0.030))
		place = place.interpolate_with(over, racking)
	return place


func _place_of(spot: Variant, resting: Transform3D) -> Transform3D:
	var axes := _gun_axes()
	if spot is Vector3:
		# Cup low things from underneath and take high things from the side.
		var side := smoothstep(-0.02, 0.10, (spot as Vector3).y)
		var palm := Basis(axes.z, axes.y, -axes.x).slerp(axes, side)
		var offset := Vector3(-0.060, -0.048, 0.030).lerp(Vector3(-0.085, -0.004, 0.036), side) / _model.scale.x
		return Transform3D(palm, _from_rig(Vector3(spot.x, spot.y, -spot.z) + offset))
	return Transform3D(axes, RELOAD_POUCH) if spot == "belt" else resting


func _working_grip(grip: Transform3D) -> Transform3D:
	var move: Array = _model.right_hand()
	var ends: Array[Vector3] = [grip.origin, grip.origin]
	for i in 2:
		if move[i] is Vector3:
			ends[i] = _from_rig(Vector3(move[i].x, move[i].y, -move[i].z) + Vector3(-0.088, -0.020, -0.030) / _model.scale.x)
	return Transform3D(grip.basis, ends[0].lerp(ends[1], move[2]))


func _reload_phase_of(player: CharacterBody3D) -> float:
	if not bool(player.get("_reloading")):
		return -1.0
	var duration := float(Weapons.spec(_kind).get("reload", 1.0))
	return clampf(1.0 - float(player.get("_reload_left")) / maxf(duration, 0.01), 0.0, 1.0)


## Bring the gun up and roll it so the player can see the magazine, port or breech being worked.
func _lift_to_reload(phase: float, delta: float) -> void:
	var goal := WeaponHandling.reload_weight(phase)
	_resting = lerpf(_resting, goal, 1.0 - exp(-24.0 * delta))
	if _resting < 0.001:
		return
	var lift: Array = RELOAD_VIEW.get(String(WeaponHandling.DEFS[_kind]["style"]), RELOAD_VIEW["mag"])
	_model.position += (lift[0] as Vector3) * _resting
	_model.rotation += (lift[1] as Vector3) * _resting


func gun_point(point: Vector3) -> Vector3:
	return _model.global_transform * point


func is_sight_picture_active() -> bool:
	return is_visible_in_tree() and _show_sight


func _present_glock(player: CharacterBody3D, aim: bool, tactical: bool, movement: float, delta: float) -> void:
	var reloading := bool(player.get("_reloading"))
	var running := (bool(player.get("net_sprinting")) or tactical) and not aim and not reloading
	var blend := 1.0 - exp(-21.0 * delta)
	_glock_aim = lerpf(_glock_aim, 1.0 if aim and not reloading else 0.0, blend)
	_glock_run = lerpf(_glock_run, 1.0 if running else 0.0, blend)
	var size := _model.scale.x
	var hip := Vector3(0.205, -0.285, -0.50)
	var sight := Vector3(0.0, -WeaponModel.GLOCK_SIGHT_TOP * size, -0.46)
	var amount := (1.0 - _glock_aim) * (0.002 + 0.008 * movement)
	var sway := Vector3(sin(_clock) * amount, sin(_clock * 1.7) * amount * 0.65, 0.0)
	_model.position = hip.lerp(sight, _glock_aim) + sway + Vector3(0.095, -0.10, 0.050) * _glock_run
	_model.rotation = Vector3(-0.04 * (1.0 - _glock_aim) - 0.28 * _glock_run, _facing + 0.14 * _glock_run, -0.10 * (1.0 - _glock_aim) - 0.22 * _glock_run)
	_lift_to_reload(_reload_phase_of(player), delta)
	_show_sight = _glock_aim >= 0.985 and not reloading and _resting < 0.01


func present(player: CharacterBody3D, aim: bool, tactical: bool, delta: float) -> void:
	var equipped := String(player.get("weapon"))
	if equipped != _kind:
		_kind = equipped
		_glock_aim = 0.0
		_glock_run = 0.0
		_model.show_kind(_kind)
		_shots_seen = int(player.get("shots_fired"))
		_resting = 0.0
		_model.scale = Vector3.ONE * float(Avatar.WEAPON_SCALE.get(_kind, 1.0))
		var tip: Vector3 = _model.get_meta("muzzle_local", Vector3.RIGHT)
		_facing = PI * 0.5 if tip.x >= 0.0 else -PI * 0.5
		for mesh: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_show_sight = false
	_model.visible = not _kind.is_empty() and not bool(player.get("dying"))
	_cuff_mat.albedo_color = Boot.player_shirt.darkened(0.22)
	for i in 2:
		_arms[i].visible = _model.visible
		_hands[i].visible = _model.visible
		_cuffs[i].visible = _model.visible
	if not _model.visible:
		return
	var reload_phase := _reload_phase_of(player)
	var shots := int(player.get("shots_fired"))
	if shots != _shots_seen:
		_shots_seen = shots
		_model.fire()
	var empty: bool = int(player.call("_mag")) <= 0
	_model.dry = empty
	_model.loaded = not empty
	var sawing: bool = _kind == "chainsaw" and bool(player.humanoid.get("_saw_running"))
	_model.animate(delta, reload_phase, sawing)
	_steady = lerpf(_steady, 1.0 if aim else 0.0, 1.0 - exp(-18.0 * delta))
	var pistol := _kind in PISTOLS
	var movement := clampf(float(player.get("net_speed")) * 0.14, 0.0, 1.0)
	_clock += delta * (2.5 + movement * 8.0)
	if _kind == "glock":
		_present_glock(player, aim, tactical, movement, delta)
	else:
		var move_amount := lerpf(0.0025, 0.015, movement) * (1.0 - _steady * 0.85)
		var sway := Vector3(sin(_clock) * move_amount, sin(_clock * 2.0) * move_amount * 0.6, 0.0)
		var position_base := Vector3(0.22, -0.28, -0.48 if pistol else -0.63)
		if _kind == "hti":
			# This model's origin is far ahead of its grip, so push it out to where the hands are.
			position_base.z -= 0.40
		# This only places the picture. Where a shot goes is decided by the camera.
		var raised := _steady * (1.0 - _resting)
		var sighted := Vector3(0.055, -0.16, position_base.z)
		if SIGHTS.has(_kind):
			# Close to the eye, so the stock runs back under the view instead of standing in it.
			sighted = Vector3(0.0, -float(SIGHTS[_kind]) * _model.scale.x, position_base.z + (0.02 if pistol else (0.14 if _kind == "tavor" else 0.28)))
		position_base = position_base.lerp(sighted, raised)
		_model.position = position_base + sway + (Vector3(0.035, -0.07, 0.0) if tactical else Vector3.ZERO)
		_model.rotation = Vector3(0.0, _facing, -0.06 + _steady * 0.06)
		_lift_to_reload(reload_phase, delta)
	# Recoil: straight back, then the muzzle climbs. Aiming steadies it.
	var shove: Vector3 = _model.recoil()
	var held := 1.0 - 0.45 * maxf(_steady, _glock_aim)
	_model.position += Vector3(0.0, -shove.y * 0.06, shove.x * 1.25) * held
	_model.rotation += Vector3(shove.z, 0.0, shove.y) * held
	if sawing:
		_model.position += Vector3(sin(_clock * 71.0), sin(_clock * 93.0), 0.0) * 0.0016
	var support := _support_hand()
	var working := false
	if reload_phase >= 0.0:
		support = _reload_support(support, reload_phase)
		var move: Array = _model.left_hand()
		working = move[int(float(move[2]) > 0.5)] is Vector3 or (_kind == "hti" and reload_phase > 0.08 and reload_phase < 0.9)
	var rest_mesh := "wrap_l" if pistol or _kind in ["rpg", "chainsaw"] else "cradle_l"
	_hands[1].mesh = _hand_meshes["grasp_l" if working else rest_mesh]
	_place_arm(0, _working_grip(_firing_hand()), SHOULDERS[0])
	_place_arm(1, support, SHOULDERS[1])

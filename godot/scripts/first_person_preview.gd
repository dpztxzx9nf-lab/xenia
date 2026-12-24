extends Node3D
## Camera-only display of the already equipped game asset. Owns no input or gameplay state.

const WeaponModel = preload("res://scripts/rifle_mockup.gd")
const Crew = preload("res://scripts/crew_skin.gd")
const Pace = preload("res://scripts/pace_skin.gd")
const Avatar = preload("res://scripts/mockup_human.gd")
const Melee := preload("res://scripts/melee.gd")
const PISTOLS := ["glock", "deagle", "revolver"]
# The character's own hands, posed and cut out by tools/bake_view_hands.gd. The wrist
# is the origin, +Y runs along the fingers, and each palm faces the way it does on the body.
const HANDS := "res://mockup_assets/view_hands/"
const SHOULDERS: Array[Vector3] = [Vector3(0.30, -0.50, -0.02), Vector3(-0.12, -0.52, -0.10)]
# How each kind of reload is held up to the eye: offset, then roll, turn and pitch.
const RELOAD_VIEW := {
	"mag": [Vector3(-0.05, 0.08, -0.04), Vector3(0.42, 0.10, 0.24)],
	"belt": [Vector3(-0.08, 0.05, -0.04), Vector3(0.05, 0.14, 0.05)],
	"shells": [Vector3(-0.08, 0.10, -0.02), Vector3(0.70, 0.14, 0.24)],
	"rounds": [Vector3(-0.10, 0.06, 0.02), Vector3(-0.05, 0.14, 0.02)],
	"rocket": [Vector3(-0.06, 0.05, 0.16), Vector3(0.0, 0.22, 0.10)],
	"cord": [Vector3(-0.04, 0.06, 0.0), Vector3(0.15, 0.05, 0.10)],
	"pistol": [Vector3(-0.09, 0.08, 0.02), Vector3(0.35, 0.10, 0.30)],
	"cylinder": [Vector3(-0.10, 0.09, 0.05), Vector3(-0.30, 0.30, 0.26)],
	"crossbow": [Vector3(-0.10, 0.02, -0.02), Vector3(0.10, 0.16, -0.12)],
}
const RELOAD_POUCH := Vector3(-0.06, -0.50, -0.36)

const BARE_FOREARM := 0.125
const LONG_SLEEVE := 0.045

var _model := WeaponModel.new()
var _kind := ""
var _build_rev := -1
var _clock := 0.0
var _facing := PI * 0.5
var _raise := 0.0  # how far through bringing the sights up, in even steps
var _steady := 0.0  # the same, eased
var _arms: Array[MeshInstance3D] = []
var _cuffs: Array[MeshInstance3D] = []
var _cuff_mat: StandardMaterial3D
var _skin_mat: StandardMaterial3D
var _sleeve_gap := BARE_FOREARM  # from the wrist to where the sleeve starts
var _run := 0.0
var _scope: CanvasLayer
var _scope_glass: ColorRect
var _shots_seen := 0
var _resting := 0.0
var _hands: Array[MeshInstance3D] = []
var _hand_meshes := {}
static var _detailed := {}
var _pieces: Array[MeshInstance3D] = []


func _ready() -> void:
	_model.use_saved_build = true
	add_child(_model)
	_model.hide()
	_skin_mat = Boot.matte(Boot.SKIN.darkened(0.16))
	_cuff_mat = Boot.matte(Boot.player_shirt)
	for title: String in ["grip_r", "wrap_l", "cradle_l", "grasp_l", "forearm_r", "forearm_l", "fist_r", "fist_l"]:
		_hand_meshes[title] = load(HANDS + title + ".res")
	for i in 2:
		_arms.append(_new_piece(_hand_meshes[["forearm_r", "forearm_l"][i]], _skin_mat))
		_hands.append(_new_piece(_hand_meshes[["grip_r", "cradle_l"][i]], _skin_mat))
		var cuff := CylinderMesh.new()
		cuff.top_radius = 0.056
		cuff.bottom_radius = 0.078
		cuff.height = 1.0
		cuff.radial_segments = 18
		cuff.rings = 1
		_cuffs.append(_new_piece(cuff, _cuff_mat))


func _match_outfit() -> void:
	var skin := Boot.SKIN
	var sleeve := Boot.player_shirt
	_sleeve_gap = BARE_FOREARM
	if Boot.player_skin == "pace":
		# Short sleeves, so the forearm stays bare.
		skin = Pace.SKIN
		sleeve = skin
	elif Boot.player_skin == "drift":
		var person := Crew.member(Boot.player_tint)
		skin = person["skin"]
		sleeve = person["sleeve"]
		_sleeve_gap = LONG_SLEEVE
		if person.get("bare", false):
			sleeve = skin
			_sleeve_gap = BARE_FOREARM
	_skin_mat.albedo_color = skin.darkened(0.16)
	_cuff_mat.albedo_color = sleeve.darkened(0.16 if sleeve == skin else 0.22)


func _new_piece(mesh: Mesh, material: Material) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	piece.mesh = mesh
	piece.material_override = material
	piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(piece)
	piece.hide()
	return piece


## Tell each piece where it is in front of the camera, without going through world positions.
func _hold_exactly() -> void:
	for piece in _pieces:
		var place := piece.transform
		var above := piece.get_parent() as Node3D
		while above != self:
			place = above.transform * place
			above = above.get_parent() as Node3D
		if piece.material_override is ShaderMaterial:
			(piece.material_override as ShaderMaterial).set_shader_parameter("held_place", Projection(transform * place))


## The weapon is held right up to the eye, so it never uses the simpler versions made for distance.
func _full_detail(mesh: Mesh) -> Mesh:
	if not mesh is ArrayMesh:
		return mesh
	if not _detailed.has(mesh):
		var whole := ArrayMesh.new()
		for i in mesh.get_surface_count():
			whole.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, mesh.surface_get_arrays(i))
		_detailed[mesh] = whole
	return _detailed[mesh]


func _place_arm(index: int, wrist: Transform3D, shoulder: Vector3) -> void:
	var direction := (wrist.origin - shoulder).normalized()
	_hands[index].transform = wrist
	# The forearm points at the elbow and keeps the hand's roll, so the wrist is not wrung.
	var across := (wrist.basis.x - direction * wrist.basis.x.dot(direction)).normalized()
	_arms[index].transform = Transform3D(Basis(across, direction, across.cross(direction)), wrist.origin)
	var sleeve := wrist.origin - direction * _sleeve_gap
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
	var grip: Vector2 = Avatar.LONG_GUNS[_kind][1]
	return Transform3D(axes, _from_rig(Vector3(grip.x, grip.y, 0.0) + Avatar.GRIP_TO_WRIST / _model.scale.x))


func _support_hand() -> Transform3D:
	var axes := _gun_axes()
	var cradle := Basis(axes.z, axes.y, -axes.x) * Basis(Vector3.RIGHT, -0.55)
	if _kind in PISTOLS:
		var width: float = Avatar.PISTOL_SUPPORT_WIDTH[_kind]
		var wrap := axes * Basis(Vector3.RIGHT, -0.26) * Basis(Vector3.UP, -0.86) * Basis(Vector3.BACK, -0.35)
		return Transform3D(wrap, _model.position + axes * Vector3(-width, -0.046, -0.025))
	var size := _model.scale.x
	var hold: Vector2 = Avatar.LONG_GUNS[_kind][2]
	var at := Vector3(hold.x, hold.y, 0.0)
	if _kind == "rpg" or _model.has_meta("grip_hold"):
		at = _model.get_meta("grip_hold", at)
		var wrist: Vector3 = Avatar.GRIP_TO_WRIST / size
		return Transform3D(axes, _from_rig(at + Vector3(wrist.x, wrist.y, -wrist.z)))
	if _kind == "chainsaw":
		return Transform3D(Basis(-axes.z, axes.y, axes.x), _from_rig(at + Vector3(-0.075, 0.030, 0.02)))
	if _model.has_meta("grip_rest"):
		at = (_model.get_meta("grip_rest") as Vector3) + Avatar.CRADLE_TO_WRIST / size
	return Transform3D(cradle, _from_rig(at + _model.pump_offset() + Vector3(0.0, 0.0, Avatar.SUPPORT_SIDE / size)))


## Take the support hand off the weapon to work the reload. The old magazine
## leaves with the hand, and the new one comes back up with it.
func _reload_support(resting: Transform3D, phase: float) -> Transform3D:
	if String(WeaponHandling.DEFS[_kind]["style"]) != "pistol":
		var move: Array = _model.left_hand()
		return _place_of(move[0], resting).interpolate_with(_place_of(move[1], resting), move[2])
	var axes := _gun_axes()
	var carried: Vector3 = _model.transform * ((_model.get_meta("pistol_mag_socket") as Vector3) + _model.pistol_mag_offset(phase)) + axes * Vector3(-0.030, -0.045, -0.055)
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


## Bring the gun up and roll it so the player can see the magazine, port or breech being worked.
func _lift_to_reload(phase: float, delta: float) -> void:
	var goal := WeaponHandling.reload_weight(phase)
	_resting = lerpf(_resting, goal, 1.0 - exp(-34.0 * delta))
	if _resting < 0.001:
		return
	var lift: Array = RELOAD_VIEW.get(String(WeaponHandling.DEFS[_kind]["style"]), RELOAD_VIEW["mag"])
	_model.position += (lift[0] as Vector3) * _resting
	_model.rotation += (lift[1] as Vector3) * _resting


func gun_point(point: Vector3) -> Vector3:
	return _model.global_transform * point


## How far the eye is lined up behind the sights, from 0 at the hip to 1.
func sight_amount() -> float:
	if not WeaponSights.has(_kind) or not is_visible_in_tree():
		return 0.0
	return _steady * (1.0 - clampf(_resting * 8.0, 0.0, 1.0))


func is_sight_picture_active() -> bool:
	return sight_amount() > 0.90


## The scope fills the view.
func in_scope() -> bool:
	return WeaponSights.scoped(_kind) and sight_amount() >= WeaponSights.SCOPE_AT


func _show_scope(on: bool) -> void:
	if not on:
		if _scope:
			_scope.hide()
		return
	if _scope == null:
		# Under the game's own HUD, over the world.
		_scope = CanvasLayer.new()
		_scope.layer = 0
		add_child(_scope)
		_scope_glass = ColorRect.new()
		_scope_glass.set_anchors_preset(Control.PRESET_FULL_RECT)
		_scope_glass.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var view := ShaderMaterial.new()
		view.shader = preload("res://shaders/scope_view.gdshader")
		_scope_glass.material = view
		_scope.add_child(_scope_glass)
	var glass := _scope_glass.material as ShaderMaterial
	var shove: Vector3 = _model.recoil()
	glass.set_shader_parameter("screen", _scope_glass.size)
	var look: Array = WeaponSights.SCOPES[WeaponSights.gun(_kind)["scope"]]
	for i in look.size():
		glass.set_shader_parameter(["style", "view", "shade", "tint", "lit"][i], look[i])
	glass.set_shader_parameter("drift", Vector2(sin(_clock * 0.6) * 0.004, sin(_clock * 1.1) * 0.003 + shove.y * 0.35))
	_scope.show()


func _notification(what: int) -> void:
	# The scope is its own layer, so it does not hide along with this view.
	if what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree():
		_show_scope(false)


func _exit_tree() -> void:
	_show_scope(false)


## A hand weapon: the same table that moves the body, held in closed fists.
func _present_melee(player: CharacterBody3D, tactical: bool, delta: float) -> void:
	_show_scope(false)
	var body: Node = player.get("humanoid")
	var at: float = body.swing_phase()
	var gun := Melee.of(_kind)
	var running := at < 0.0 and (bool(player.get("net_sprinting")) or tactical)
	_run = lerpf(_run, 1.0 if running else 0.0, 1.0 - exp(-(12.0 if running else 26.0) * delta))
	var movement := clampf(float(player.get("net_speed")) * 0.14, 0.0, 1.0)
	_clock += delta * (2.5 + movement * 8.0)
	var move_amount := lerpf(0.0025, 0.015, movement) * (0.4 if at >= 0.0 else 1.0)
	var sway := Vector3(sin(_clock), sin(_clock * 2.0) * 0.6, 0.0) * move_amount
	var tool := Melee.place(_kind, at, body.swing_side(), _run)
	var fist := Melee.fist(tool, Melee.grip(_kind, tool, at))
	tool.origin += sway
	fist.origin += sway
	_model.transform = tool
	_hands[0].mesh = _hand_meshes["fist_r"]
	_hands[1].mesh = _hand_meshes["fist_l"]
	_place_arm(0, fist, SHOULDERS[0])
	if gun.has("left"):
		_place_arm(1, Melee.fist(tool, tool * Vector3(float(gun["left"]), 0.0, 0.0), true), SHOULDERS[1])
	elif gun.has("guard"):
		var drop := Vector3(-0.04, -0.22, 0.06) * _run
		_place_arm(1, Transform3D(Melee.GUARD_TURN, (gun["guard"] as Vector3) + drop - sway * 0.7), SHOULDERS[1] + Vector3(-0.06, 0.0, 0.0))
	else:
		_arms[1].hide()
		_hands[1].hide()
		_cuffs[1].hide()
	_hold_exactly()


func present(player: CharacterBody3D, aim: bool, tactical: bool, delta: float) -> void:
	var equipped := String(player.get("weapon"))
	if equipped != _kind or _build_rev != WeaponBuild.revision:
		_kind = equipped
		_build_rev = WeaponBuild.revision
		_raise = 0.0
		_steady = 0.0
		_run = 0.0
		_model.show_kind(_kind)
		_shots_seen = int(player.get("shots_fired"))
		_resting = 0.0
		_model.scale = Vector3.ONE * float(Avatar.WEAPON_SCALE.get(_kind, 1.0))
		var tip: Vector3 = _model.get_meta("muzzle_local", Vector3.RIGHT)
		_facing = PI * 0.5 if tip.x >= 0.0 else -PI * 0.5
		_pieces.clear()
		for mesh: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if mesh.material_override is ShaderMaterial:
				mesh.mesh = _full_detail(mesh.mesh)
				var own := mesh.material_override.duplicate() as ShaderMaterial
				own.set_shader_parameter("held", true)
				mesh.material_override = own
				_pieces.append(mesh)
	_model.visible = not _kind.is_empty() and not bool(player.get("dying"))
	_match_outfit()
	for i in 2:
		_arms[i].visible = _model.visible
		_hands[i].visible = _model.visible
		_cuffs[i].visible = _model.visible
	if not _model.visible:
		_show_scope(false)
		return
	if Melee.has(_kind):
		_present_melee(player, tactical, delta)
		return
	_hands[0].mesh = _hand_meshes["grip_r"]
	var reload_phase: float = player.reload_phase()
	var shots := int(player.get("shots_fired"))
	if shots != _shots_seen:
		_shots_seen = shots
		_model.fire()
	var empty: bool = int(player.call("_mag")) <= 0
	_model.dry = empty
	_model.loaded = not empty
	var sawing: bool = _kind == "chainsaw" and bool(player.humanoid.get("_saw_running"))
	_model.animate(delta, reload_phase, sawing)
	var full := WeaponBuild.mag_size(_kind, int(Weapons.spec(_kind).get("mag", 1)))
	# The fresh magazine that comes up during a reload is full.
	_model.show_rounds(1.0 if reload_phase > 0.40 else float(player.call("_mag")) / maxf(1.0, full))
	var aiming := aim and reload_phase < 0.0 and WeaponSights.has(_kind)
	# Lowering is a little quicker than raising.
	_raise = move_toward(_raise, 1.0 if aiming else 0.0, delta / (WeaponSights.raise_time(_kind) * (1.0 if aiming else 0.8)))
	_steady = smoothstep(0.0, 1.0, _raise)
	var pistol := _kind in PISTOLS
	var movement := clampf(float(player.get("net_speed")) * 0.14, 0.0, 1.0)
	_clock += delta * (2.5 + movement * 8.0)
	var move_amount := lerpf(0.0025, 0.015, movement) * (1.0 - _steady * 0.97)
	var sway := Vector3(sin(_clock) * move_amount, sin(_clock * 2.0) * move_amount * 0.6, 0.0)
	var held_at := Vector3(0.22, -0.28, -0.48 if pistol else -0.63)
	var tilt := Vector3(0.0, _facing, -0.06)
	if _kind == "glock":
		var running := (bool(player.get("net_sprinting")) or tactical) and not aim and reload_phase < 0.0
		_run = lerpf(_run, 1.0 if running else 0.0, 1.0 - exp(-21.0 * delta))
		held_at = Vector3(0.205, -0.285, -0.50) + Vector3(0.095, -0.10, 0.050) * _run
		tilt = Vector3(-0.04 - 0.28 * _run, _facing + 0.14 * _run, -0.10 - 0.22 * _run)
	if tactical and _kind != "glock":
		held_at += Vector3(0.035, -0.07, 0.0)
	if WeaponSights.has(_kind):
		# This only places the picture. Where a shot goes is decided by the camera.
		var sighted := WeaponSights.sighted(_kind, _model.scale.x)
		held_at = held_at.lerp(sighted[0], _steady)
		tilt = tilt.lerp(Vector3(0.0, _facing, sighted[1]), _steady)
	_model.magnify(_steady)
	_model.position = held_at + sway
	_model.rotation = tilt
	_lift_to_reload(reload_phase, delta)
	_show_scope(in_scope())
	# Recoil: straight back, then the muzzle climbs. Aiming steadies it.
	var shove: Vector3 = _model.recoil()
	var held := 1.0 - 0.55 * _steady
	_model.position += Vector3(0.0, -shove.y * 0.06, shove.x * 1.25) * held
	_model.rotation += Vector3(shove.z, 0.0, shove.y) * held
	if sawing:
		_model.position += Vector3(sin(_clock * 71.0), sin(_clock * 93.0), 0.0) * 0.0016
	var support := _support_hand()
	var working := false
	if reload_phase >= 0.0:
		support = _reload_support(support, reload_phase)
		var move: Array = _model.left_hand()
		working = move[int(float(move[2]) > 0.5)] is Vector3
	var rest_mesh := "wrap_l" if pistol or _kind in ["rpg", "chainsaw"] or _model.has_meta("grip_hold") else "cradle_l"
	_hands[1].mesh = _hand_meshes["grasp_l" if working else rest_mesh]
	# The weapon comes back to the eye when aiming, and the elbows go back with it.
	var elbows := Vector3(0.0, -0.05, 0.24) * _steady
	_place_arm(0, _working_grip(_firing_hand()), SHOULDERS[0] + elbows)
	_place_arm(1, support, SHOULDERS[1] + elbows)
	_hold_exactly()
	if _scope and _scope.visible:
		# The eye is behind the glass, so the outside of the weapon is out of sight.
		for piece: Node3D in [_model, _hands[0], _hands[1], _arms[0], _arms[1], _cuffs[0], _cuffs[1]]:
			piece.hide()

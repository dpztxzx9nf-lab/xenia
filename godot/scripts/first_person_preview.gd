extends Node3D
## Camera-only display of the already equipped game asset. Owns no input or gameplay state.

const WeaponModel = preload("res://scripts/rifle_mockup.gd")
const Crew = preload("res://scripts/crew_skin.gd")
const Pace = preload("res://scripts/pace_skin.gd")
const Avatar = preload("res://scripts/mockup_human.gd")
const RunSkills := preload("res://scripts/skill_tree/run_skill_tree.gd")
const Melee := preload("res://scripts/melee.gd")
const KickBoot := preload("res://scripts/kick_boot.gd")
const PISTOLS := ["glock", "deagle", "revolver"]
# The character's own hands, posed and cut out by tools/bake_view_hands.gd. The wrist
# is the origin, +Y runs along the fingers, and each palm faces the way it does on the body.
const HANDS := "res://mockup_assets/view_hands/"
const ARM_SHADER := preload("res://shaders/view_arm.gdshader")
const HAND_SHADER := preload("res://shaders/view_hand.gdshader")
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

# Where a long gun rests: how far right of the eye, how far the barrel is below it, and where
# the butt ends, so the stock runs out of the corner of the view instead of filling it.
const HIP := Vector3(0.150, -0.128, -0.135)
const HIP_TILT := Vector3(-0.09, 0.050, -0.015)  # roll, turn, pitch
# Sprinting: the gun lies across the chest in both hands. Tactical sprint: it is carried
# upright in the firing hand while the other arm pumps. Each is a place, then roll, turn, pitch.
const RUN_LONG := [Vector3(0.115, -0.315, -0.415), Vector3(0.30, 0.98, 0.10)]
const RUN_PISTOL := [Vector3(0.235, -0.335, -0.450), Vector3(-0.32, 0.20, -0.28)]
const TAC_LONG := [Vector3(0.205, -0.300, -0.430), Vector3(-0.10, 0.42, 1.12)]
const TAC_PISTOL := [Vector3(0.200, -0.215, -0.410), Vector3(-0.12, 0.22, 0.98)]
# Seconds into each carry, and out of it. Coming out is quicker than the weapon's own delay.
const RUN_IN := 0.20
const RUN_OUT := 0.12
const TAC_IN := 0.24
const TAC_OUT := 0.17
const STRIDE := 1.17  # radians of stride for each metre run
# The gun trails the view a little as it turns, leans into a strafe and lifts in a fall.
const LAG := 0.20  # share of each turn it is left behind by
const LAG_MOST := 0.055  # radians
const LAG_BACK := 13.0  # how quickly it catches up
const SHOTS_FELT := 6
const JOLT_SPRING := Vector2(TAU * 8.5, 0.42)  # radians per second, and damping
const PUSH_MOST := Vector2(0.130, 0.045)  # metres a kick can bring the gun back: at the hip, and aimed
const DRAW_TIME := 0.24
const RAISE_LEAD := 0.72  # Below 1 the sights leave the hip faster than they arrive.
const PUMP_AT := Vector3(-0.235, -0.300, -0.360)
const PUMP_SHOULDER := Vector3(-0.30, -0.50, 0.02)

var _model := WeaponModel.new()
var _kind := ""
var _build_rev := -1
var _clock := 0.0
var _facing := PI * 0.5
var _raise := 0.0  # how far through bringing the sights up, in even steps
var _steady := 0.0  # the same, eased
var _arms: Array[MeshInstance3D] = []
var _dressed_as := ""  # whose arms these are
var _run := 0.0  # how far into the sprint carry, eased by _carried
var _tac := 0.0  # the same for the tactical sprint
var _stride := 0.0
var _scope: CanvasLayer
var _scope_glass: ColorRect
var _shots_seen := 0
var _resting := 0.0
var _settle_rate := 40.0  # how quickly the reload pose is taken up and let go
var _work_at := Vector3.ZERO  # the heave of a reload, and the lean that goes with it
var _work_turn := Vector3.ZERO
var _hands: Array[MeshInstance3D] = []
var _hand_meshes := {}
var _kicks: Array[Vector2] = []  # age and side of each recent shot
var _jolt := Vector3.ZERO  # roll, lift and push from parts slamming home
var _jolt_speed := Vector3.ZERO
var _phase_seen := -1.0
var _lag := Vector2.ZERO
var _drift := Vector2.ZERO  # strafe lean, and lift while falling
var _eye := Basis.IDENTITY
var _ready_tilt := 0.0
var _drawn := 0.0  # seconds left of bringing a new weapon up
static var _detailed := {}
var _pieces: Array[MeshInstance3D] = []
var _boot: KickBoot
var _strain := 0.0


func _ready() -> void:
	_model.use_saved_build = true
	add_child(_model)
	_model.hide()
	for title: String in ["grip_r", "wrap_l", "cradle_l", "grasp_l", "fist_r", "fist_l"]:
		_hand_meshes[title] = load(HANDS + title + ".res")
	for i in 2:
		_arms.append(_new_piece(null))
		_hands.append(_new_piece(_hand_meshes[["grip_r", "cradle_l"][i]]))
		_hands[i].material_override = ShaderMaterial.new()
		(_hands[i].material_override as ShaderMaterial).shader = HAND_SHADER


## Dress the arms as whoever is being played: their own sleeves, cuffs and skin.
func _match_outfit() -> void:
	var pace: bool = Boot.player_skin == "pace"
	var person := Crew.member("" if pace else Boot.player_tint)
	var who: String = "pace" if pace else person["file"]
	if who == _dressed_as:
		return
	_dressed_as = who
	for i in 2:
		_arms[i].mesh = load(HANDS + "arm_%s_%s.res" % [who, ["r", "l"][i]])
		_arms[i].material_override = Crew.surface(Crew.ART + who, ARM_SHADER)
		for piece: MeshInstance3D in [_arms[i], _hands[i]]:
			(piece.material_override as ShaderMaterial).set_shader_parameter("skin", Pace.SKIN if pace else person["skin"])


func _new_piece(mesh: Mesh) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	piece.mesh = mesh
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
	# The forearm points at the elbow and keeps the hand's roll, so the wrist is not wrung.
	var across := (wrist.basis.x - direction * wrist.basis.x.dot(direction)).normalized()
	var arm := Transform3D(Basis(across, direction, across.cross(direction)), wrist.origin)
	# Both are placed by the forearm, and the shader turns the hand and bends the wrist.
	var turn := (arm.basis.inverse() * wrist.basis).get_rotation_quaternion()
	if turn.w < 0.0:
		turn = -turn  # the same turn, the short way round
	for piece: MeshInstance3D in [_arms[index], _hands[index]]:
		piece.transform = arm
		var paint := piece.material_override as ShaderMaterial
		paint.set_shader_parameter("hand_turn", turn)
		paint.set_shader_parameter("held_place", Projection(transform * arm))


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
	var follow := 1.0 - exp(-_settle_rate * delta)
	_resting = lerpf(_resting, goal, follow)
	# A cancelled reload has no goal left, so this eases out from wherever it had got to.
	var work := WeaponHandling.working(_kind, _model.dry, phase)
	_work_at = _work_at.lerp(work[0], follow)
	_work_turn = _work_turn.lerp(work[1], follow)
	_model.position += _work_at
	_model.rotation += _work_turn
	if _resting < 0.001:
		return
	var lift: Array = RELOAD_VIEW.get(String(WeaponHandling.DEFS[_kind]["style"]), RELOAD_VIEW["mag"])
	_model.position += (lift[0] as Vector3) * _resting
	_model.rotation += (lift[1] as Vector3) * _resting


## Where a long gun rests at the hip. Every barrel sits at the same height below the eye.
func _hip_place() -> Vector3:
	if _kind in ["rpg", "chainsaw"]:
		return Vector3(0.22, -0.28, -0.63)
	var size := _model.scale.x
	var tip: Vector3 = _model.get_meta("muzzle_local", Vector3.RIGHT)
	var butt: Vector2 = Avatar.LONG_GUNS[_kind][0]
	return Vector3(HIP.x, HIP.y - tip.y * size, clampf(HIP.z + butt.x * size, -0.56, -0.40))


## Ease in and out of the two sprint carries. Aiming, firing and reloading all end them.
func _tick_sprint(player: CharacterBody3D, tactical: bool, busy: bool, delta: float) -> void:
	var speed := float(player.get("net_speed"))
	# A wall can stop the feet while the key is still held.
	var running := (bool(player.get("net_sprinting")) or tactical) and not busy and not bool(player.get("net_raising")) and speed > 1.0
	var upright := running and tactical and _kind not in ["rpg", "chainsaw"]
	_run = move_toward(_run, 1.0 if running else 0.0, delta / (RUN_IN if running else RUN_OUT))
	_tac = move_toward(_tac, 1.0 if upright else 0.0, delta / (TAC_IN if upright else TAC_OUT))
	_stride = fposmod(_stride + delta * speed * STRIDE, TAU)


## Carry the weapon between the hip and a sprint, moving with the stride.
func _carried(held_at: Vector3, tilt: Vector3, pistol: bool) -> Array[Vector3]:
	if _run <= 0.0:
		return [held_at, tilt]
	var turn := Vector3(0.0, _facing, 0.0)
	var run := smoothstep(0.0, 1.0, _run)
	var tac := smoothstep(0.0, 1.0, _tac)
	var beat := sin(_stride)  # once for each left and right pair of steps
	var step := sin(_stride * 2.0)  # once for each step
	var across: Array = RUN_PISTOL if pistol else RUN_LONG
	var low := Vector3(0.0, 0.0, 0.0) if pistol else Vector3(0.0, minf(0.0, held_at.y + 0.300) * 0.5, 0.0)
	var at: Vector3 = (across[0] as Vector3) + low + Vector3(beat * 0.022, step * 0.011, -absf(beat) * 0.010)
	var lean: Vector3 = (across[1] as Vector3) + turn + Vector3(beat * 0.055, beat * 0.050, step * 0.028)
	if tac > 0.0:
		var upright: Array = TAC_PISTOL if pistol else TAC_LONG
		var pump := Vector3(beat * 0.012, step * 0.026, cos(_stride) * 0.032)
		at = at.lerp((upright[0] as Vector3) + pump, tac)
		lean = lean.lerp((upright[1] as Vector3) + turn + Vector3(beat * 0.060, beat * 0.035, sin(_stride * 2.0 + 0.7) * 0.065), tac)
	return [held_at.lerp(at, run), tilt.lerp(lean, run)]


## The free arm in a tactical sprint, swinging against the stride.
func _pumping_hand() -> Transform3D:
	var swing := cos(_stride)
	var turn := Basis(Vector3.RIGHT, Vector3.FORWARD, Vector3.UP) * Basis(Vector3.RIGHT, 0.55 + 0.35 * swing) * Basis(Vector3.UP, 1.25)
	return Transform3D(turn, PUMP_AT + Vector3(0.045 * swing, 0.075 * swing, -0.115 * swing))


## Start a shot's kick, and feel the bolt, pump, magazine and bolt handle hit their stops.
func _tick_feel(phase: float, delta: float) -> void:
	for i in range(_kicks.size() - 1, -1, -1):
		var before := _kicks[i].x
		_kicks[i].x += delta
		if i == _kicks.size() - 1:
			for cue: Array in WeaponHandling.cycle_cues(_kind):
				if before < float(cue[0]) and _kicks[i].x >= float(cue[0]):
					_strike(String(cue[1]))
	while _kicks.size() > SHOTS_FELT:
		_kicks.pop_front()
	if phase >= 0.0 and phase > _phase_seen:
		for cue: Array in WeaponHandling.plan(_kind, _model.dry)["cues"]:
			if float(cue[0]) > _phase_seen and float(cue[0]) <= phase:
				_strike(String(cue[1]))
	if phase >= 0.0:
		_settle_rate = 40.0
	elif _phase_seen >= 0.0 and _phase_seen < 0.9:
		_settle_rate = 16.0  # Cut short with the gun still canted: lower it, do not drop it.
	_phase_seen = phase
	# Small steps, so it settles the same at any frame rate.
	var left := minf(delta, 0.1)
	while left > 0.0:
		var step := minf(left, 1.0 / 240.0)
		_jolt_speed -= (_jolt * JOLT_SPRING.x + _jolt_speed * 2.0 * JOLT_SPRING.y) * JOLT_SPRING.x * step
		_jolt += _jolt_speed * step
		left -= step


func _strike(cue: String) -> void:
	# A push that swings out to about the distance in the table.
	_jolt_speed += WeaponHandling.jolt(cue) * float(WeaponHandling.feel(_kind)["jolt"]) * JOLT_SPRING.x * 1.7


## Follow the view and the body: how far the gun trails a turn, leans and floats.
func _tick_drift(player: CharacterBody3D, delta: float) -> void:
	var eye := global_basis.orthonormalized()
	var ahead := (_eye.inverse() * eye) * Vector3.FORWARD
	_eye = eye
	var turned := Vector2(atan2(-ahead.x, -ahead.z), asin(clampf(ahead.y, -1.0, 1.0)))
	if turned.length() < 0.5:  # anything more is a new view, not a turn
		_lag = (_lag - turned * LAG).limit_length(LAG_MOST)
	_lag *= exp(-LAG_BACK * delta)
	var along := player.velocity.dot(eye.x)
	var fall := player.velocity.dot(player.up_direction)
	var goal := Vector2(clampf(-along * 0.007, -0.045, 0.045), clampf(-fall * 0.0045, -0.022, 0.030))
	_drift = _drift.lerp(goal, 1.0 - exp(-11.0 * delta))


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
	var fist := Melee.fist(tool, Melee.grip(_kind, tool, at, body.swing_side()))
	if body.is_winding():
		# Drawn right back, the arms strain against the weight of it.
		sway += Vector3(sin(_strain * 47.0), sin(_strain * 61.0), 0.0) * 0.0022 * float(player.brawl.charge)
		_strain += delta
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
	_hold_exactly()


## The boot comes up in front, and whatever is held dips out of its way.
func _present_kick(player: CharacterBody3D) -> void:
	var brawl: Node = player.get("brawl")
	var phase: float = brawl.kick_phase() if brawl else -1.0
	var heave := smoothstep(0.0, 0.22, phase) * (1.0 - smoothstep(0.55, 1.0, phase)) if phase >= 0.0 else 0.0
	position = Vector3(0.020, -0.060, 0.035) * heave
	rotation = Vector3(-0.10, 0.0, 0.08) * heave
	if phase >= 0.0 and _boot == null:
		_boot = KickBoot.new()
		add_child(_boot)
	if _boot:
		_boot.pose(phase, transform)


func present(player: CharacterBody3D, aim: bool, tactical: bool, delta: float) -> void:
	_present_kick(player)
	var equipped := String(player.get("weapon"))
	if equipped != _kind or _build_rev != WeaponBuild.revision:
		_kind = equipped
		_build_rev = WeaponBuild.revision
		_raise = 0.0
		_steady = 0.0
		_run = 0.0
		_tac = 0.0
		_model.show_kind(_kind)
		_shots_seen = int(player.get("shots_fired"))
		_resting = 0.0
		_work_at = Vector3.ZERO
		_work_turn = Vector3.ZERO
		_kicks.clear()
		_jolt = Vector3.ZERO
		_jolt_speed = Vector3.ZERO
		_phase_seen = -1.0
		_ready_tilt = 0.0
		_drawn = DRAW_TIME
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
		# The gun goes the same way as the view does.
		var side := float(player.get("shot_side"))
		_kicks.append(Vector2(-delta, (-1.0 if side < 0.0 else 1.0) * lerpf(0.45, 1.0, absf(side))))
	var empty: bool = int(player.call("_mag")) <= 0
	_model.dry = empty
	_model.loaded = not empty
	var sawing: bool = _kind == "chainsaw" and bool(player.humanoid.get("_saw_running"))
	_model.animate(delta, reload_phase, sawing)
	_tick_feel(reload_phase, delta)
	_tick_drift(player, delta)
	var full := WeaponBuild.mag_size(_kind, int(Weapons.spec(_kind).get("mag", 1)))
	# The fresh magazine that comes up during a reload is full.
	_model.show_rounds(1.0 if reload_phase > 0.40 else float(player.call("_mag")) / maxf(1.0, full))
	var aiming := aim and reload_phase < 0.0 and WeaponSights.has(_kind)
	# Lowering is a little quicker than raising.
	_raise = move_toward(_raise, 1.0 if aiming else 0.0, delta / (WeaponSights.raise_time(_kind) * (1.0 if aiming else 0.74)))
	# Off the mark at once, and settled softly on the eye line.
	_steady = smoothstep(0.0, 1.0, pow(_raise, RAISE_LEAD))
	var pistol := _kind in PISTOLS
	var movement := clampf(float(player.get("net_speed")) * 0.14, 0.0, 1.0)
	_clock += delta * (2.5 + movement * 8.0)
	var bob := float(Settings.get_value("bob"))
	var loose := 1.0 - _steady * 0.985
	var move_amount := lerpf(0.0032, 0.016, movement * bob) * loose * (1.0 - _run) * (SkillTrees.modifier("ads_sway_mult") * RunSkills.modifier("ads_sway_mult") if aiming else 1.0)
	# Side to side with the stride, with a quick dip as each foot lands.
	var sway := Vector3(sin(_clock) * move_amount, (0.35 - absf(cos(_clock))) * move_amount * 1.1, 0.0)
	# A slow breath while standing still. Behind the sights it stays well under the reticle.
	var breath := sin(_clock * 0.38) * 0.0015 * loose * (1.0 - movement)
	sway.y += breath
	_tick_sprint(player, tactical, aim or reload_phase >= 0.0, delta)
	var held_at := Vector3(0.205, -0.285, -0.50) if _kind == "glock" else Vector3(0.22, -0.28, -0.48)
	var tilt := Vector3(-0.04, _facing, -0.10) if _kind == "glock" else Vector3(0.0, _facing, -0.06)
	if not pistol:
		# A reload is worked further out, where the magazine and both hands are in view.
		held_at = _hip_place().lerp(Vector3(0.22, -0.28, -0.63), _resting)
		tilt = Vector3(0.0, _facing, 0.0) + HIP_TILT.lerp(Vector3(0.0, 0.0, -0.06), _resting)
	tilt.x += sin(_clock) * move_amount * 1.6 + breath * 0.40
	var carried := _carried(held_at, tilt, pistol)
	held_at = carried[0]
	tilt = carried[1]
	if WeaponSights.has(_kind):
		# This only places the picture. Where a shot goes is decided by the camera.
		var sighted := WeaponSights.sighted(_kind, _model.scale.x)
		held_at = held_at.lerp(sighted[0], _steady)
		tilt = tilt.lerp(Vector3(0.0, _facing, sighted[1]), _steady)
	_model.magnify(_steady)
	# Leaving a sprint, the gun is canted in and snaps level as it reaches the shoulder.
	var leaving := _run > 0.0 and (aim or reload_phase >= 0.0 or not bool(player.get("net_sprinting"))) and not tactical
	_ready_tilt = lerpf(_ready_tilt, sin(PI * _run) if leaving else 0.0, 1.0 - exp(-30.0 * delta))
	# The sights come up in a slight arc. It is zero at both ends, so the eye line stays true.
	var arc := sin(PI * _steady)
	held_at += Vector3(0.0, -0.010 * arc, 0.0)
	tilt += Vector3(0.05 * arc + 0.20 * _ready_tilt, 0.0, -0.07 * _ready_tilt)
	_drawn = maxf(0.0, _drawn - delta)
	var low := smoothstep(0.0, 1.0, _drawn / DRAW_TIME) * (1.0 - _steady)
	held_at.y -= 0.20 * low
	tilt.z -= 0.55 * low
	# Trailing the view, leaning and floating. All of it nearly stops behind the sights.
	var trail := _lag * loose * bob
	held_at += Vector3(-trail.x * 0.30, trail.y * 0.30 + _drift.y * loose * bob, 0.0)
	tilt += Vector3(_drift.x * loose * bob, trail.x, trail.y)
	_model.position = held_at + sway
	_model.rotation = tilt
	_lift_to_reload(reload_phase, delta)
	_show_scope(in_scope())
	# Recoil: straight back, then the muzzle climbs and rocks back level. Aiming steadies the
	# climb more than the push, which runs along the eye line. This moves the picture only.
	var own := WeaponHandling.feel(_kind)
	var shove := Vector4.ZERO
	for shot in _kicks:
		shove += WeaponHandling.kick(_kind, shot.x, shot.y, _steady)
	shove *= WeaponBuild.recoil_scale(_kind)
	var held := lerpf(1.0, float(own["aim_climb"]), _steady)
	# Fast fire adds up, but the stock never comes back through the eye.
	var most := lerpf(PUSH_MOST.x, PUSH_MOST.y, _steady)
	var push := shove.x * 1.25 * lerpf(1.0, float(own["aim_push"]), _steady)
	push = most * tanh(push / most)
	_model.position += Vector3(0.0, -shove.y * 0.06 * held, push)
	_model.rotation += Vector3(shove.z, shove.w, shove.y) * held
	var felt := _jolt * (1.0 - 0.90 * _steady)
	_model.position += Vector3(0.0, felt.y, felt.z)
	_model.rotation += Vector3(felt.x * 7.0, 0.0, felt.y * 3.5 + felt.z * 1.5)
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
	var left := SHOULDERS[1] + elbows
	if _tac > 0.0:
		var freed := smoothstep(0.0, 0.75, _tac)
		support = support.interpolate_with(_pumping_hand(), freed)
		left = left.lerp(PUMP_SHOULDER, freed)
		if freed > 0.35:
			_hands[1].mesh = _hand_meshes["fist_l"]
	_place_arm(0, _working_grip(_firing_hand()), SHOULDERS[0] + elbows)
	_place_arm(1, support, left)
	_hold_exactly()
	if _scope and _scope.visible:
		# The eye is behind the glass, so the outside of the weapon is out of sight.
		for piece: Node3D in [_model, _hands[0], _hands[1], _arms[0], _arms[1]]:
			piece.hide()

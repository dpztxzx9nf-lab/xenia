extends Node3D
## Camera-only display of the already equipped game asset. Owns no input or gameplay state.

const WeaponModel = preload("res://scripts/rifle_mockup.gd")
const Crew = preload("res://scripts/crew_skin.gd")
const Pace = preload("res://scripts/pace_skin.gd")
const Avatar = preload("res://scripts/mockup_human.gd")
const GunFeel := preload("res://scripts/gun_feel.gd")
const Melee := preload("res://scripts/melee.gd")
const KickBoot := preload("res://scripts/kick_boot.gd")
const CarryPose := preload("res://scripts/coop/carry_pose.gd")
const PISTOLS := ["glock", "m18", "staccato", "m1911", "deagle", "revolver"]
# The character's own hands, posed and cut out by tools/bake_view_hands.gd. The wrist
# is the origin, +Y runs along the fingers, and each palm faces the way it does on the body.
const HANDS := "res://mockup_assets/view_hands/"
const ARM_SHADER := preload("res://shaders/view_arm.gdshader")
const HAND_SHADER := preload("res://shaders/view_hand.gdshader")
const SHOULDERS: Array[Vector3] = [Vector3(0.30, -0.50, -0.02), Vector3(-0.12, -0.52, -0.10)]
const WRIST_MOST: Array[float] = [1.15, 0.85]  # radians
const ELBOW_DROP := 0.60  # how far a forearm always rises to its hand, of its length
const WORKING_SHOULDER := Vector3(-0.40, -0.46, -0.06)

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
const SHOTS_FELT := 6
const SLEEVE := 0.70  # how much of a sleeve's own width it keeps in this view
const LET_GO := 0.16  # seconds to put the hands back when a reload is cut short
const JOLT_SPRING := Vector2(TAU * 8.5, 0.42)  # radians per second, and damping
const SWING := Vector2(TAU * 5.5, 0.62)  # The same for the whole gun as it is turned about in a reload.
const VIEW_LEAN := 0.036  # how much of the gun's own turn the head follows in a reload
const PUSH_MOST := Vector2(0.130, 0.045)  # metres a kick can bring the gun back: at the hip, and aimed
const DRAW_TIME := 0.24
const LOWER_LEAST := 0.13  # seconds to bring the sights down again, however light the gun
const TURN_BACK := 0.06  # seconds to turn the gun round when aiming stops or starts half way
const RAISE_LEAD := 0.72  # Below 1 the sights leave the hip faster than they arrive.
const TOUCH_REACH := 0.86  # metres from the shoulder to the wrist of a hand that strokes a dog
const PUMP_AT := Vector3(-0.235, -0.300, -0.360)
const PUMP_SHOULDER := Vector3(-0.30, -0.50, 0.02)

var _model := WeaponModel.new()
var _kind := ""
var _build_rev := -1
var _clock := 0.0
var _facing := PI * 0.5
var _raise := 0.0  # how far through bringing the sights up, in even steps
var _pace := 0.0  # how fast that is changing, a second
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
var _worked: ReloadMotion.Moment  # the last moment of the reload under way
var _last_up: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _swing: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]  # how fast it is moving and turning
var view_roll := 0.0  # radians the view leans by, read by orbit_camera.gd
var _letting_go := 0.0  # seconds left of putting the hands back after one cut short
var _hands: Array[MeshInstance3D] = []
var _hand_joints: Array[Array] = []
var _fist := PackedFloat32Array()
var _open_hand := PackedFloat32Array()
## What is carried in both hands, held by its handles at its own middle, or null.
var burden: Node3D
var burden_apart := 0.2
## Or held in some other way: gives where it is, and the right and the left fist.
var burden_pose: Callable
## Where the left hand strokes something, in the scene, or INF. See wildlife/dog_hands.gd.
var touch := Vector3.INF
var _touching := 0.0
var _touch_at := Vector3.ZERO
var _thrown: MeshInstance3D  # What the left hand is about to throw.
var _kicks: Array[Vector2] = []  # age and side of each recent shot
var _jolt := Vector3.ZERO  # roll, lift and push from parts slamming home
var _jolt_speed := Vector3.ZERO
var _phase_seen := -1.0
var _lag := Vector2.ZERO
var _lag_speed := Vector2.ZERO
var _drift := Vector2.ZERO  # strafe lean, and lift while falling
var _eye := Basis.IDENTITY
var _ready_tilt := 0.0
var _drawn := 0.0  # seconds left of bringing a new weapon up
static var _detailed := {}
var _pieces: Array[MeshInstance3D] = []
var _boot: KickBoot
var _strain := 0.0
var _bloody := false  # Arms as red as the poncho, see survival/quick_items.gd.


func _ready() -> void:
	_model.use_saved_build = true
	add_child(_model)
	_model.hide()
	_fist = HandPose.from_curls(Avatar.FIST_FINGERS)
	_open_hand = HandPose.from_curls(Avatar.RELAXED_FINGERS)
	for i in 2:
		var hand: Mesh = load(HANDS + ["hand_r", "hand_l"][i] + ".res")
		_arms.append(_new_piece(null))
		_hands.append(_new_piece(hand))
		_hand_joints.append(hand.get_meta("joints"))
		_hands[i].material_override = ShaderMaterial.new()
		(_hands[i].material_override as ShaderMaterial).shader = HAND_SHADER


func _smear() -> void:
	for piece: MeshInstance3D in _arms + _hands:
		if piece.material_override is ShaderMaterial:
			(piece.material_override as ShaderMaterial).set_shader_parameter("gore", float(_bloody))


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
		var paint := _arms[i].material_override as ShaderMaterial
		paint.set_shader_parameter("slim", 1.0 if pace or person.get("bare", false) else SLEEVE)
		paint.set_shader_parameter("middle", Vector2(-0.010 if i == 0 else 0.010, -0.012))
	_smear()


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


func _place_arm(index: int, wrist: Transform3D, fingers: PackedFloat32Array, shoulder: Vector3) -> void:
	(_hands[index].material_override as ShaderMaterial).set_shader_parameter("joints", HandPose.skin(_hand_joints[index], fingers))
	var direction := (wrist.origin - shoulder).normalized()
	# While the hands work the elbow goes wherever keeps the wrist from folding.
	var along := wrist.basis.y.normalized()
	var fold := direction.angle_to(along)
	var most := lerpf(PI, WRIST_MOST[index], _resting * (1.0 - (_worked.away if _worked and index == 1 else 0.0)))
	if fold > most and fold < PI - 0.01:
		direction = direction.rotated(direction.cross(along).normalized(), fold - most)
		# But never up to the eye: a raised elbow still hangs below the hand.
		if direction.y < ELBOW_DROP:
			direction.y = ELBOW_DROP
			direction = direction.normalized()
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


## The gun's own place, in metres and without its scale. Everything a hand holds is measured in it.
func _gun_place() -> Transform3D:
	return Transform3D(_model.transform.basis.orthonormalized(), _model.position)


## The firing hand on its grip, reaching for the bolt after a shot that needs it.
func _firing_hand() -> ReloadMotion.Grip:
	var grip := ReloadMotion.grip(_kind, "grip")
	var reach: float = _model.bolt_reach()
	if reach <= 0.0:
		var levered: Transform3D = _model.lever_swing()
		if levered == Transform3D.IDENTITY:
			return grip
		var thrown := ReloadMotion.Grip.new()
		thrown.at = levered * grip.at
		thrown.fingers = grip.fingers
		return thrown
	var bolt := ReloadMotion.grip(_kind, "bolt")
	var made := ReloadMotion.Grip.new()
	var end: Transform3D = _model.part_places()["action"] * bolt.at
	made.at = grip.at.interpolate_with(end, reach)
	made.at.origin += Vector3(0.0, 0.0, 0.035) * sin(PI * reach)
	made.fingers = HandPose.mix(grip.fingers, bolt.fingers, reach)
	return made


## The other hand where it steadies the gun, or on a foregrip from the Gunsmith.
func _support_hand() -> ReloadMotion.Grip:
	var made := ReloadMotion.Grip.new()
	var usual := ReloadMotion.grip(_kind, "support")
	var size := _model.scale.x
	if _model.has_meta("grip_hold"):
		# The firing hand's own hold, the other way round.
		var grip := ReloadMotion.grip(_kind, "grip")
		var hold: Vector3 = _model.get_meta("grip_hold")
		var own: Vector2 = Avatar.LONG_GUNS[_kind][1]
		var from := grip.at.origin - Vector3(own.x, own.y, 0.0) * size
		var flip := Basis.from_scale(Vector3(1.0, 1.0, -1.0))
		made.at = Transform3D(flip * grip.at.basis * Basis.from_scale(Vector3(-1.0, 1.0, 1.0)), Vector3(hold.x, hold.y, -hold.z) * size + flip * from)
		made.fingers = grip.fingers.duplicate()
		for f in 5:
			made.fingers[f * HandPose.PER + 1] *= -1.0
			made.fingers[f * HandPose.PER + 2] *= -1.0
		# No trigger here, so the first finger closes with the rest.
		for k in HandPose.PER:
			made.fingers[HandPose.PER + k] = made.fingers[HandPose.PER * 2 + k]
		return made
	made.at = usual.at
	made.fingers = usual.fingers
	if _model.has_meta("grip_rest"):
		var rest: Vector3 = _model.get_meta("grip_rest")
		var usual_hold: Vector2 = Avatar.LONG_GUNS[_kind][2]
		made.at.origin += Vector3(rest.x - usual_hold.x, minf(0.0, rest.y - usual_hold.y), 0.0) * size
	made.at.origin += _model.pump_offset() * size
	return made


## Bring the gun up and roll it so the player can see the magazine, port or breech being worked.
func _lift_to_reload(phase: float, delta: float) -> void:
	var goal := WeaponHandling.reload_weight(phase, _model.reload_seconds())
	_resting = lerpf(_resting, goal, 1.0 - exp(-_settle_rate * delta))
	view_roll = lerpf(view_roll, (_last_up[1].x * 0.35 - _last_up[1].y) * VIEW_LEAN * goal, 1.0 - exp(-14.0 * delta))
	if _resting < 0.001:
		_swing = [Vector3.ZERO, Vector3.ZERO]
		_last_up = ReloadMotion.held_up(_model.plan(), maxf(0.0, phase))
		return
	if phase >= 0.0:
		var goal_up := ReloadMotion.held_up(_model.plan(), phase)
		# It has weight: it trails the hand that turns it, runs on a little and settles.
		var steps := ceili(delta * 240.0)
		for i in steps:
			var step := delta / steps
			for k in 2:
				_swing[k] += ((goal_up[k] - _last_up[k]) * SWING.x - _swing[k] * 2.0 * SWING.y) * SWING.x * step
				_last_up[k] += _swing[k] * step
	var up := _last_up
	_model.position = _model.position.lerp(up[0], _resting)
	_model.rotation = _model.rotation.lerp(up[1] + Vector3(0.0, _facing, 0.0), _resting)


## Where a long gun rests at the hip. Every barrel sits at the same height below the eye.
func _hip_place() -> Vector3:
	if _kind in ["rpg", "chainsaw"]:
		return Vector3(0.22, -0.28, -0.63)
	var size := _model.scale.x
	var tip: Vector3 = _model.get_meta("muzzle_local", Vector3.RIGHT)
	var butt: Vector2 = Avatar.LONG_GUNS[_kind][0]
	if _kind == "flamethrower":  # Its thick stock would fill the corner.
		return Vector3(HIP.x + 0.030, HIP.y - 0.032 - tip.y * size, -0.49)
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
		for cue: Array in _model.plan()["cues"]:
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
	_swing_behind(turned if turned.length() < 0.5 else Vector2.ZERO, delta)  # Anything more is a new view, not a turn.
	var along := player.velocity.dot(eye.x)
	var fall := player.velocity.dot(player.up_direction)
	var goal := Vector2(clampf(-along * 0.007, -0.045, 0.045), clampf(-fall * 0.0045, -0.022, 0.030))
	_drift = _drift.lerp(goal, 1.0 - exp(-11.0 * delta))


## The gun hangs from the hands: a turn leaves it behind, and it swings after, a heavy one further and slower.
func _swing_behind(turned: Vector2, delta: float) -> void:
	var heft: Vector2 = GunFeel.HEFT[WeaponHandling.FEEL_OF.get(_kind, "special")]
	var rate := TAU * heft.y
	_lag -= turned * LAG * 0.8 * heft.x * GunFeel.WEIGHT
	var left := minf(delta, 0.1)
	while left > 0.0:
		var part := minf(left, 1.0 / 240.0)
		_lag_speed -= (_lag * rate + _lag_speed * 2.0 * GunFeel.SWING) * rate * part
		_lag += _lag_speed * part
		left -= part
	var most := LAG_MOST * maxf(1.0, heft.x) * maxf(GunFeel.WEIGHT, 0.2)
	if _lag.length() > most:
		_lag = _lag.limit_length(most)
		_lag_speed *= 0.5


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
	var tool: Transform3D = body.swing_place(_run, _kind)
	var fist := Melee.fist(tool, body.swing_grip(tool, _kind))
	if body.is_winding():
		# Drawn right back, the arms strain against the weight of it.
		sway += Vector3(sin(_strain * 47.0), sin(_strain * 61.0), 0.0) * 0.0022 * float(player.brawl.charge)
		_strain += delta
	tool.origin += sway
	fist.origin += sway
	_model.transform = tool
	_place_arm(0, fist, _fist, SHOULDERS[0])
	if Melee.two_handed(gun):
		_place_arm(1, Melee.fist(tool, tool * Melee.left_place(gun, tool), true), _fist, SHOULDERS[1])
	elif gun.has("guard"):
		var drop := Vector3(-0.04, -0.22, 0.06) * _run
		_place_arm(1, Transform3D(Melee.GUARD_TURN, (gun["guard"] as Vector3) + drop - sway * 0.7), _fist, SHOULDERS[1] + Vector3(-0.06, 0.0, 0.0))
	else:
		_arms[1].hide()
		_hands[1].hide()
	_hold_exactly()


const FISTS_UP := 0.90  # Seconds after a punch until they come down again.

## Bare hands: both fists come up with the first punch, and the left and the right take turns.
func _present_fists(player: CharacterBody3D) -> void:
	var at := float(player.get("punch_age"))
	if at >= FISTS_UP + 0.3 or not player.humanoid:
		return
	var lands: float = player.PUNCH_LANDS
	var down := smoothstep(FISTS_UP, FISTS_UP + 0.3, at)
	var striking := 0 if player.humanoid.punch_side == 0 else 1  # 0 is the right hand.
	var out := smoothstep(0.02, lands, at) * (1.0 - smoothstep(lands + 0.03, 0.34, at))
	for i in 2:
		var side := 1.0 if i == 0 else -1.0
		var far := out if i == striking else 0.0
		var wrist := Vector3(0.17 * side, -0.25, -0.34).lerp(Vector3(0.045 * side, -0.115, -0.60), far)
		wrist += Vector3(0.0, -0.32, 0.06) * down + Vector3(0.0, 0.0, 0.05) * (out - far)
		# Thumbs up while they wait, knuckles flat as one goes out.
		var turn := Basis(Vector3.BACK, 1.05 * side * (1.0 - far)) * Basis(Vector3.RIGHT, 0.50 * (1.0 - far)) * Basis(Vector3.RIGHT, Vector3.FORWARD, Vector3.UP)
		_arms[i].show()
		_hands[i].show()
		_place_arm(i, Transform3D(turn, wrist), _fist, SHOULDERS[i])


## Something heavy in both hands, low in the view. See coop/burden.gd.
func _present_burden(player: CharacterBody3D, delta: float) -> void:
	if burden_pose.is_valid():
		var at: Array[Transform3D] = burden_pose.call(self)
		burden.transform = at[0]
		for i in 2:
			_arms[i].show()
			_hands[i].show()
			_place_arm(i, at[i + 1], _fist, SHOULDERS[i])
		return
	var movement := clampf(float(player.get("net_speed")) * 0.2, 0.0, 1.0)
	_clock += delta * (2.0 + movement * 6.0)
	var sway := Vector3(sin(_clock) * 0.012, absf(cos(_clock)) * 0.014, 0.0) * movement * float(Settings.get_value("bob"))
	burden.transform = Transform3D(Basis(Vector3.RIGHT, 0.12), CarryPose.EYE_HOLD + sway)
	for i in 2:
		_arms[i].show()
		_hands[i].show()
		_place_arm(i, burden.transform * CarryPose.fist_at(Vector3(burden_apart * (1.0 if i == 0 else -1.0), 0.0, 0.0), i == 1), _fist, SHOULDERS[i])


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
	_present(player, aim, tactical, delta)
	_present_touch(delta)
	_present_throw(player)


## The left hand reaches out and strokes, and whatever is held sinks out of its way.
func _present_touch(delta: float) -> void:
	_touching = move_toward(_touching, 1.0 if touch.is_finite() else 0.0, delta / 0.28)
	if _touching <= 0.0:
		return
	if touch.is_finite():
		_touch_at = global_transform.affine_inverse() * touch
	var w := smoothstep(0.0, 1.0, _touching)
	if _model.visible:
		_model.position += Vector3(0.05, -0.16, 0.04) * w
		for piece: MeshInstance3D in [_arms[0], _hands[0]]:
			piece.position += Vector3(0.05, -0.16, 0.04) * w
			(piece.material_override as ShaderMaterial).set_shader_parameter("held_place", Projection(transform * piece.transform))
	var up := (global_basis.inverse() * Vector3.UP).normalized()
	var along := Vector3.FORWARD.slide(up).normalized()
	# The palm down, and the fingers bent a little over what they lie on.
	along = along.rotated(along.cross(up).normalized(), -0.35)
	var turn := Basis(-up.slide(along).normalized(), along, (-up.slide(along).normalized()).cross(along))
	var wrist := _touch_at - along * 0.09 + up * 0.035
	var from := SHOULDERS[1] + Vector3(-0.06, -0.10, 0.0)
	# No further than an arm goes.
	wrist = from + (wrist - from).limit_length(TOUCH_REACH)
	_arms[1].show()
	_hands[1].show()
	_place_arm(1, Transform3D(turn, (from + Vector3(0.0, -0.12, -0.2)).lerp(wrist, w)), HandPose.mix(_fist, _open_hand, 0.9), from)
	_hold_exactly()


## The left hand comes up beside the head with what is thrown, waits there while the key is held,
## and whips forward and down. The gun sinks a little meanwhile.
func _present_throw(player: CharacterBody3D) -> void:
	var hold: Node3D = player.get("throw_hold")
	var at: float = hold.age if hold else -1.0
	if at < 0.0:
		if _thrown:
			_thrown.hide()
		return
	var low := Vector3(-0.30, -0.46, -0.30)
	var back := Vector3(-0.31, -0.10, -0.42)
	var ahead := Vector3(-0.10, -0.03, -0.66)
	var past := Vector3(-0.02, -0.50, -0.58)
	var up := smoothstep(0.0, hold.DRAWN, at)
	var swing := smoothstep(hold.DRAWN, hold.GONE, at)
	var after := smoothstep(hold.GONE, hold.FOLLOW, at)
	var wrist := low.lerp(back, up).lerp(ahead, swing).lerp(past, after)
	# An arm held back is never quite still.
	wrist += Vector3(sin(float(hold.held) * 2.1), sin(float(hold.held) * 3.3), 0.0) * 0.003 * (1.0 - swing)
	var tip := lerpf(lerpf(0.45, -0.75, swing), -1.9, after)
	var turn := Basis(Vector3.RIGHT, tip) * Basis(Vector3.BACK, lerpf(0.75, 0.22, swing)) * Basis(Vector3.FORWARD, Vector3.UP, Vector3.RIGHT)
	var w := up * (1.0 - after)
	if _model.visible:
		_model.position += Vector3(0.03, -0.07, 0.03) * w
		for piece: MeshInstance3D in [_arms[0], _hands[0]]:
			piece.position += Vector3(0.03, -0.07, 0.03) * w
			(piece.material_override as ShaderMaterial).set_shader_parameter("held_place", Projection(transform * piece.transform))
	_arms[1].show()
	_hands[1].show()
	var hand := Transform3D(turn, wrist)
	_place_arm(1, hand, HandPose.mix(_fist, _open_hand, lerpf(0.2, 1.0, swing * swing * swing)), SHOULDERS[1] + Vector3(-0.18, -0.02, 0.06))
	if hold.mesh:
		if _thrown == null:
			_thrown = MeshInstance3D.new()
			_thrown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(_thrown)
		_thrown.mesh = hold.mesh
		_thrown.material_override = hold.coat
		_thrown.transform = hand * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(lerpf(0.04, 0.02, swing), 0.075, 0.0)) * Transform3D(Basis(), -hold.mesh.get_aabb().get_center())
	if _thrown:
		_thrown.visible = hold.mesh != null


func _present(player: CharacterBody3D, aim: bool, tactical: bool, delta: float) -> void:
	_present_kick(player)
	var bloody: bool = player.get_meta(&"masked", false)
	if bloody != _bloody:
		_bloody = bloody
		_smear()
	var equipped := String(player.get("weapon"))
	if equipped != _kind or _build_rev != WeaponBuild.revision:
		_kind = equipped
		_build_rev = WeaponBuild.revision
		_raise = 0.0
		_pace = 0.0
		_steady = 0.0
		_run = 0.0
		_tac = 0.0
		_model.show_kind(_kind)
		_shots_seen = int(player.get("shots_fired"))
		_resting = 0.0
		_worked = null
		_letting_go = 0.0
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
	_model.visible = not _kind.is_empty() and (not bool(player.get("dying")) or player.get("last_stand") == true)
	_match_outfit()
	for i in 2:
		_arms[i].visible = _model.visible
		_hands[i].visible = _model.visible
	if not _model.visible or Melee.has(_kind):
		view_roll = lerpf(view_roll, 0.0, 1.0 - exp(-14.0 * delta))  # left from a reload cut short
	if not _model.visible:
		_show_scope(false)
		if burden and not bool(player.get("dying")):
			_present_burden(player, delta)
		elif _kind == "" and not bool(player.get("dying")):
			_present_fists(player)
		return
	if Melee.has(_kind):
		_present_melee(player, tactical, delta)
		return
	_model.worn = player.gun_look()
	var reload_phase: float = player.shown_reload_phase()
	var shots := int(player.get("shots_fired"))
	if shots != _shots_seen:
		_shots_seen = shots
		_model.fire()
		# The gun goes the same way as the view does.
		var side := float(player.get("shot_side"))
		_kicks.append(Vector2(-delta, (-1.0 if side < 0.0 else 1.0) * lerpf(0.45, 1.0, absf(side))))
	var empty: bool = player.gun_empty()
	_model.rounds = player.reload_rounds()
	_model.dry = empty
	_model.loaded = not empty
	var sawing: bool = _kind == "chainsaw" and bool(player.humanoid.get("_saw_running"))
	_model.animate(delta, reload_phase, sawing)
	_tick_feel(reload_phase, delta)
	_tick_drift(player, delta)
	var full := WeaponBuild.mag_size(_kind, int(Weapons.spec(_kind).get("mag", 1)))
	var aiming := aim and reload_phase < 0.0 and WeaponSights.has(_kind)
	var takes := WeaponSights.raise_time(_kind)
	if not aiming:
		takes = maxf(takes, LOWER_LEAST)
	var pace := (1.0 if aiming else -1.0) / takes
	# At once from rest. Turned back half way, the gun slows down and swings round instead of bouncing.
	_pace = pace if _raise <= 0.0 or _raise >= 1.0 else move_toward(_pace, pace, 2.0 / takes * delta / TURN_BACK)
	_raise = clampf(_raise + _pace * delta, 0.0, 1.0)
	# Off the mark at once, and settled softly on the eye line.
	_steady = smoothstep(0.0, 1.0, pow(_raise, RAISE_LEAD))
	var pistol := _kind in PISTOLS
	var movement := clampf(float(player.get("net_speed")) * 0.14, 0.0, 1.0)
	_clock += delta * (2.5 + movement * 8.0)
	var bob := float(Settings.get_value("bob"))
	var loose := 1.0 - _steady * 0.985
	var move_amount := lerpf(0.0032, 0.016, movement * bob) * loose * (1.0 - _run) * (SkillTrees.modifier("ads_sway_mult") * (0.25 if player.breath_held() else 1.0) if aiming else 1.0)
	# Side to side with the stride, with a quick dip as each foot lands.
	var sway := Vector3(sin(_clock) * move_amount, (0.35 - absf(cos(_clock))) * move_amount * 1.1, 0.0)
	# A slow breath while standing still. Behind the sights it stays well under the reticle.
	var breath := sin(_clock * 0.38) * 0.0015 * loose * (1.0 - movement)
	sway.y += breath
	_tick_sprint(player, tactical, aim or reload_phase >= 0.0, delta)
	var held_at := Vector3(0.205, -0.285, -0.50) if _kind in ["glock", "m18", "staccato", "m1911"] else Vector3(0.22, -0.28, -0.48)
	var tilt := Vector3(-0.04, _facing, -0.10) if _kind in ["glock", "m18", "staccato", "m1911"] else Vector3(0.0, _facing, -0.06)
	if not pistol:
		held_at = _hip_place()
		tilt = Vector3(0.0, _facing, 0.0) + HIP_TILT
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
	var firing := _firing_hand()
	var support := _support_hand()
	var right := firing.at
	var right_fingers := firing.fingers
	var left := support.at
	var left_fingers := support.fingers
	var filled := float(player.call("_mag")) / maxf(1.0, full)
	if reload_phase >= 0.0:
		_worked = ReloadMotion.at(_model.plan(), reload_phase, support, firing, _model.part_places())
		_model.hold_load(_worked)
		if _worked.fresh:
			filled = 1.0  # The one that comes up during a reload is full.
		left = _worked.left
		left_fingers = _worked.left_fingers
		right = _worked.right
		right_fingers = _worked.right_fingers
		_letting_go = LET_GO
	elif _worked:
		# Cut short, the hands go back from wherever they had got to.
		_letting_go -= delta
		var gone := smoothstep(0.0, 1.0, _letting_go / LET_GO)
		left = left.interpolate_with(_worked.left, gone)
		left_fingers = HandPose.mix(left_fingers, _worked.left_fingers, gone)
		right = right.interpolate_with(_worked.right, gone)
		right_fingers = HandPose.mix(right_fingers, _worked.right_fingers, gone)
		if _letting_go <= 0.0:
			_worked = null
	_model.show_rounds(filled)
	var gun := _gun_place()
	left = gun * left
	# The weapon comes back to the eye when aiming, and the elbows go back with it.
	var elbows := Vector3(0.0, -0.05, 0.24) * _steady
	# At work on the gun the elbow comes up and out, so the wrist stays straight.
	var shoulder := (SHOULDERS[1] + elbows).lerp(WORKING_SHOULDER, _resting)
	if _tac > 0.0:
		var freed := smoothstep(0.0, 0.75, _tac)
		left = left.interpolate_with(_pumping_hand(), freed)
		left_fingers = HandPose.mix(left_fingers, _fist, freed)
		shoulder = shoulder.lerp(PUMP_SHOULDER, freed)
	_place_arm(0, gun * right, right_fingers, SHOULDERS[0] + elbows)
	_place_arm(1, left, left_fingers, shoulder)
	_hold_exactly()
	if _scope and _scope.visible:
		# The eye is behind the glass, so the outside of the weapon is out of sight.
		for piece: Node3D in [_model, _hands[0], _hands[1], _arms[0], _arms[1]]:
			piece.hide()

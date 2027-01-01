extends Node3D
## The emergency parachute. Falling with more than 8 m of air below, jump opens it. While it is
## open it is the player's `traversal`, as a ladder or the winch is: the weapon is away and player.gd
## asks `carry` for every step. It hangs from the player, so it needs no telling when the world's
## origin moves.

signal opened
signal closed(how: String)

const Canopy := preload("res://scripts/aerial_gear/parachute_mesh.gd")
const Gear := preload("res://scripts/field_gear/field_gear.gd")
const Sounds := preload("res://scripts/aerial_gear/aerial_gear_audio.gd")

const MIN_HEIGHT := 8.0
const FALLING := 1.5
const REPACK := 1.5
const FILL_TIME := 0.38
const BITE := 70.0  # How hard a full canopy slows a fall, in m/s each second.
const HANG := 1.45  # The shoulders, from the feet.
# How fast ahead, and how fast down.
const GLIDE := Vector2(8.5, 4.2)
const DIVE := Vector2(14.5, 9.0)
const FLARE := Vector2(4.2, 1.9)
const MUSH := Vector2(3.0, 5.4)  # Held back for too long, it stops flying.
const FLARE_TIME := 3.0
const NEAR_GROUND := 3.0  # The last metres are softened by themselves.
const GROUND_SINK := 2.6
const TURN := 1.35  # Radians a second.
const BANK := 0.50
const HARD := 11.0  # survival_kit.gd's hard landing, if it had no time to fill.
const STUCK := 1.6

var player: CharacterBody3D
var is_open := false
## 0 is packed and 1 is full of air.
var fill := 0.0
## Metres of air below the feet, looked at while falling.
var height := 0.0
var bank := 0.0
var pitch := 0.0
var heading := Vector3.FORWARD
## A check can steer here: right, and ahead for a dive or back for a flare.
var steer_override := Vector2.INF

var _manager: Node3D
var _repack := 0.0
var _flare_left := FLARE_TIME
var _stuck := 0.0
var _folding := 0.0
var _canopy: Canopy
var _harness: MeshInstance3D
var _wind := AudioStreamPlayer.new()


func setup(manager: Node3D, who: CharacterBody3D) -> void:
	name = "Parachute"
	_manager = manager
	player = who
	process_physics_priority = 5  # After the player's own step, which may have caught a ledge.
	process_priority = 86  # After mockup_human.gd has posed the body.


func _ready() -> void:
	_canopy = Canopy.new()
	_canopy.position.y = HANG
	add_child(_canopy)
	_harness = Canopy.harness()
	_harness.visible = false
	add_child(_harness)
	_wind.bus = WorldSfx.effects_bus()
	_wind.volume_db = -60.0
	add_child(_wind)
	if not WorldSfx.silent:
		_wind.stream = Sounds.wind_loop()


# Asking

func _hands_free() -> bool:
	return player.is_physics_processing() and not player.dying and player.health > 0.0 and not Boot.map_open \
			and not player.chat_controls_locked and not player.match_controls_locked and not player.overlay_locked \
			and not is_instance_valid(player.ride_vehicle)


## Free, high enough and on the way down.
func can_open() -> bool:
	return not is_open and _repack <= 0.0 and player.traversal == null and _hands_free() and not player.is_on_floor() \
			and not player.movement_tech.climbing() and player.velocity.dot(player.up_direction) < -FALLING and height > MIN_HEIGHT \
			and Gear.has(_manager.get("world"), Gear.CHUTE)


func prompt() -> String:
	var pad := Controller.in_hand()
	if can_open():
		return "[%s] Deploy Parachute" % _key("jump", pad)
	return ""


func hint() -> String:
	var pad := Controller.in_hand()
	return "[%s] Cut Away" % _key("crouch", pad) if is_open else ""


static func _key(action: String, pad: bool) -> String:
	return Settings.pad_binding_label(action, Settings.values) if pad else Settings.binding_label(action, Settings.values)


# Opening and closing

func open() -> bool:
	if not can_open():
		return false
	player.movement_tech.reset()
	if not player.hold_to(self):
		return false
	is_open = true
	fill = 0.0
	bank = 0.0
	pitch = 0.0
	_folding = 0.0
	_flare_left = FLARE_TIME
	_stuck = 0.0
	var up := player.up_direction
	var ahead: Vector3 = player.cam_forward.slide(up)
	heading = ahead.normalized() if ahead.length() > 0.05 else (-player.global_basis.z).slide(up).normalized()
	Sounds.play("canopy", player.global_position + up * 3.0, -4.0, 70.0)
	if player.camera_rig:
		player.camera_rig.add_shake(0.022, 0.008, 7.0)
	opened.emit()
	return true


## Lets the canopy go in the air. What is left of the way down is a fall like any other.
func cut_away() -> void:
	if not is_open:
		return
	# The same press must not also crouch.
	if Input.is_action_pressed("crouch") and not player._modal_held_actions.has(&"crouch"):
		player._modal_held_actions.append(&"crouch")
	Sounds.play("release", player.global_position + player.up_direction * HANG, -6.0)
	_close("cut", player.velocity)


func _close(how: String, push: Vector3) -> void:
	is_open = false
	_folding = 1.0
	_repack = REPACK
	if player.camera_rig:
		player.camera_rig.set_move_tech(0.0, 0.0)
	if player.traversal == self:
		player.let_go(push)
	closed.emit(how)


func _touch_down(fall: float) -> void:
	var up := player.up_direction
	if fall >= HARD and player.survival and player.survival.has_method("on_land"):
		player.survival.on_land(fall)  # It had no time to fill.
	WorldSfx.play_land(player.global_position, minf(fall, 6.0), WorldSfx.surface_under(player))
	WorldStimuli.jumped(player.global_position, player)
	Sounds.play("collapse", player.global_position + up * 1.5, -9.0)
	if player.camera_rig:
		player.camera_rig.land(clampf(fall / 9.0, 0.15, 1.0), false)
	_close("landed", player.velocity.slide(up).limit_length(3.0))


# Every physics step

func _physics_process(delta: float) -> void:
	if player == null:
		return
	_repack = maxf(0.0, _repack - delta)
	if is_open and player.traversal != self:
		# Death, a teleport or a vehicle took them out of it.
		_close("lost", Vector3.ZERO)
	var dropping := not player.is_on_floor() and player.velocity.dot(player.up_direction) < -FALLING
	height = _manager.height_over_ground(player.global_position + player.up_direction * 0.2, player) if is_open or dropping else 0.0
	if not is_open and dropping and Input.is_action_just_pressed("jump") and not player._modal_held_actions.has(&"jump"):
		open()


## Asked by the player while they hang from this. Returns the way they face.
func carry(delta: float) -> Vector3:
	var up := player.up_direction
	var steer := _steer()
	if _hands_free() and Input.is_action_just_pressed("crouch"):
		cut_away()
		return heading
	fill = minf(1.0, fill + delta / FILL_TIME)
	# In a dive it answers a little slower.
	heading = heading.slide(up).normalized().rotated(up, -steer.x * TURN * lerpf(1.0, 0.8, maxf(0.0, steer.y)) * fill * delta)
	bank = lerpf(bank, steer.x * BANK * fill, 1.0 - exp(-3.6 * delta))
	pitch = lerpf(pitch, -steer.y * 0.30, 1.0 - exp(-4.0 * delta))
	var plan := _plan(steer.y, delta)
	# A turn costs height.
	var sink := plan.y * (1.0 + 0.35 * absf(bank) / BANK)
	if height < NEAR_GROUND:
		sink = minf(sink, lerpf(GROUND_SINK * 0.8, maxf(GROUND_SINK, sink), clampf(height / NEAR_GROUND, 0.0, 1.0)))
	var down := -player.velocity.dot(up)
	down += player.GRAVITY * (1.0 - fill) * delta
	down = move_toward(down, sink, (BITE * fill if down > sink else 14.0) * delta)
	var flat := player.velocity.slide(up).move_toward(heading * plan.x, 16.0 * fill * delta)
	player.velocity = flat - up * down
	var before := player.global_position
	player.move_and_slide()
	if player.is_on_floor():
		_touch_down(down)
		return heading
	# Hung up on a ledge or a wire, it is let go.
	_stuck = _stuck + delta if player.global_position.distance_to(before) < 0.4 * delta else 0.0
	if _stuck > STUCK:
		_close("cut", Vector3.ZERO)
	if player.camera_rig:
		player.camera_rig.set_move_tech(0.0, -bank * 0.16)
	return heading


func _plan(ask: float, delta: float) -> Vector2:
	if ask >= 0.0:
		_flare_left = minf(FLARE_TIME, _flare_left + delta * 0.8)
		return GLIDE.lerp(DIVE, ask)
	_flare_left = maxf(0.0, _flare_left + ask * delta)
	return GLIDE.lerp(MUSH.lerp(FLARE, smoothstep(0.0, 0.6, _flare_left)), -ask)


func _steer() -> Vector2:
	if steer_override.is_finite():
		return steer_override
	if not _hands_free():
		return Vector2.ZERO
	return Vector2(Input.get_axis("move_left", "move_right"), Input.get_axis("move_back", "move_forward"))


## For player.gd: nobody's feet are on anything.
func footed() -> bool:
	return false


# What it looks and sounds like

func _process(delta: float) -> void:
	if player == null:
		return
	if is_open:
		_canopy.show_open(fill)
		# A canopy that fills overshoots a little and settles.
		_canopy.rotation = Vector3(pitch + sin(fill * PI) * 0.18, 0.0, -bank)
		player.humanoid.rotation.z = -bank * 0.45
		_hold_risers()
	elif _folding > 0.0:
		_folding = maxf(0.0, _folding - delta / 0.55)
		_canopy.show_open(fill * _folding)
		_canopy.rotation.x = lerpf(1.25, 0.0, _folding)  # Down behind them, and in.
		player.humanoid.rotation.z = 0.0
	_harness.visible = player.humanoid.visible and (is_open or _folding > 0.0 or can_open())
	if _harness.visible:
		_strap_on()
	_blow(delta)


func _hold_risers() -> void:
	hold_risers(player, player.humanoid, _canopy, pitch)


## The hands of a body on the risers of the canopy over it, also for friends.
static func hold_risers(body: Node3D, human: Node3D, over: Canopy, pitch: float) -> void:
	if not human.visible or not human.has_method("_reach_arm") or human.get("_dst") == null:
		return
	for side: float in [-1.0, 1.0]:
		var letter := "l" if side < 0.0 else "r"
		var grip := over.to_global(Vector3(0.27 * side, 0.52 - maxf(0.0, pitch) * 0.7, -0.05))
		var elbow := body.to_global(Vector3(0.75 * side, 1.35, 0.15))
		human._reach_arm("upperarm_" + letter, "lowerarm_" + letter, "hand_" + letter, grip, elbow)


func _strap_on() -> void:
	strap_on(_harness, player, player.humanoid, player.up_direction)


static func strap_on(straps: Node3D, body: Node3D, human: Node3D, up: Vector3) -> void:
	var bones: Variant = human.get("_dst")
	var at := body.global_position + up * HANG
	if bones is Skeleton3D:
		var chest := (bones as Skeleton3D).find_bone("neck_01")
		if chest >= 0:
			at = bones.global_transform * bones.get_bone_global_pose(chest).origin - up * 0.04
	straps.global_transform = Transform3D(human.global_basis.orthonormalized(), at)


func _blow(delta: float) -> void:
	if WorldSfx.silent:
		return
	var speed := player.velocity.length() if is_open or (height > MIN_HEIGHT and not player.is_on_floor()) else 0.0
	var loud := clampf((speed - 2.0) / 16.0, 0.0, 1.0)
	var goal := lerpf(-34.0, -9.0, sqrt(loud)) if loud > 0.0 else -60.0
	_wind.volume_db = move_toward(_wind.volume_db, goal, delta * 70.0)
	_wind.pitch_scale = lerpf(_wind.pitch_scale, 0.75 + loud * 0.65, 1.0 - exp(-5.0 * delta))
	if loud > 0.0 and not _wind.playing:
		_wind.play()
	elif _wind.volume_db <= -59.0 and _wind.playing:
		_wind.stop()

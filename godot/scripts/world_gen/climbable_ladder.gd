extends Node3D
## A steel ladder that is really climbed. It stands at its foot: +y runs up the rails, +z is
## the climber's side and the wall is behind it at -z. It may lean, as on a listing ship.
##
## While it has hold of a player (`player.traversal`) it moves them itself, once a physics
## step. Forward and back climb, sprint hurries, jump lets go. At the top they step over onto
## the landing, and from the landing the same key starts the way down.
##
## Places are kept in this ladder's own space, so a move of the world's origin changes nothing.

const Sounds := preload("res://scripts/world_gen/loot_sounds.gd")

const RUNG := 0.3
const HALF_WIDE := 0.3
const STAND_OFF := 0.44  # From the rungs to the middle of the climber.
const HANDRAIL := 1.05  # The rails go on this far over the landing.
const REACH := 1.25
const CLIMB_SPEED := 2.7
const FAST := 1.55
const DOWN_SPEED := 3.3
const SETTLE_TIME := 0.18
const STEP_OVER_TIME := 0.5
const JUMP_OFF := Vector3(0, 3.4, 6.4)  # Strong, because the air brakes it within a metre.
const RUNGS_A_SOUND := 2
const MOVED_BY_OTHERS := 1.0
const SEEN_FROM := 190.0
const STEEL := Color("aab4bc")
const GRIP := Color("f2b632")
const CLANG := {"long": 0.34,
	"tones": [[0.0, 318.0, 17.0, 0.3], [0.0, 871.0, 21.0, 0.2], [0.004, 1693.0, 30.0, 0.1], [0.008, 2710.0, 44.0, 0.05]],
	"clicks": [[0.0, 85.0, 0.4, 0.62]]}

enum Phase { IDLE, SETTLE, CLIMB, STEP_OVER }

var height := 3.0
## Where the climber stands after the top, in here. Its y may be lower than the top: a roof
## behind a parapet.
var landing := Vector3(0, 3, -0.9)
var phase := Phase.IDLE
var climbed := 0.0
## Rungs heard since the world was made.
var rungs_rung := 0

var _player: CharacterBody3D
var _from := Vector3.ZERO
var _part := 0.0
var _left_at := Vector3.ZERO
var _last_sound := 0
var _voice: AudioStreamPlayer3D
static var _clang: AudioStreamWAV


## `foot` is in the parent's space.
func setup(foot: Transform3D, tall: float, land: Vector3) -> void:
	transform = foot
	height = tall
	landing = land
	# After the climber's own body has been posed, so the hands reach for the real rungs.
	process_priority = 20
	set_process(false)
	_build()


func _build() -> void:
	var b := PoiBuilder.new(null, {"x": 0.0, "z": 0.0, "height": 0.0})
	for way: float in [-1.0, 1.0]:
		var x := way * HALF_WIDE
		b.block(Vector3(x, height * 0.5, 0), Vector3(0.07, height, 0.09), STEEL)
		# Over the top the rails lean apart, so there is room to walk through.
		var over := Vector3(way * 0.46, height + HANDRAIL, -0.08)
		b.bar(Vector3(x, height, 0), over, 0.07, 0.07, GRIP)
		b.bar(over, Vector3(way * 0.46, height + HANDRAIL - 0.12, -0.5), 0.07, 0.07, GRIP)
		b.bar(Vector3(way * 0.46, height + HANDRAIL - 0.12, -0.5), Vector3(way * 0.46, height, -0.5), 0.07, 0.07, GRIP)
		for k in maxi(roundi(height / 2.4), 1):
			b.box(Vector3(x, minf(0.8 + k * 2.4, height - 0.2), -0.17), Vector3(0.05, 0.07, 0.34), STEEL.darkened(0.2))
	for k in range(1, floori(height / RUNG) + 1):
		b.box(Vector3(0, k * RUNG, 0), Vector3(HALF_WIDE * 2.0, 0.045, 0.05), STEEL.lightened(0.1))
	b.solid_box(Vector3(0, height * 0.5, -0.06), Vector3(HALF_WIDE * 2.0 + 0.07, height, 0.12))
	var drawn := PoiStreamer._make_tier(b, PoiBuilder.DRAW_SHELL)
	for piece: MeshInstance3D in drawn.get_children():
		piece.visibility_range_end = SEEN_FROM
	add_child(drawn)
	var solids := PoiStreamer._make_solids(b)
	for body: Node in solids.get_children():
		body.name = "Ladder"
		body.add_to_group(&"step_metal")
	add_child(solids)


func _ready() -> void:
	if WorldSfx.silent:
		return
	if _clang == null:
		_clang = Sounds._make(CLANG)
	_voice = AudioStreamPlayer3D.new()
	_voice.stream = _clang
	_voice.bus = WorldSfx.effects_bus()
	_voice.max_distance = 30.0
	_voice.unit_size = 6.0
	_voice.max_polyphony = 3
	add_child(_voice)


# Getting on

func title() -> String:
	return "Climb Ladder"


## Metres from this player to the ladder, or INF out of reach. They may start at its foot,
## anywhere up its side, or on the landing.
func gap_to(player: Node3D) -> float:
	var spot := global_transform.affine_inverse() * player.global_position
	var best := INF
	if spot.z > -0.2 and spot.y > -1.0 and spot.y < height + 0.2:
		best = Vector2(spot.x, spot.z - STAND_OFF).length()
	if absf(spot.y - landing.y) < 0.9:
		best = minf(best, Vector2(spot.x - landing.x, spot.z - landing.z).length())
	return best if best < REACH else INF


## Walking into the rungs with forward held takes hold, the same as the key.
## The landing is the far side of the rails, so walking off the roof stays a walk.
func try_walk_up(player: CharacterBody3D) -> bool:
	if player.traversal or gap_to(player) > 0.58:
		return false
	var spot := global_transform.affine_inverse() * player.global_position
	if spot.z < 0.12:
		return false
	if not Input.is_action_pressed("move_forward"):
		return false
	var toward := -global_basis.z
	if player.velocity.slide(Vector3.UP).dot(toward) < 0.35:
		return false
	return attach(player)


func attach(player: CharacterBody3D) -> bool:
	if gap_to(player) == INF or not player.hold_to(self):
		return false
	_player = player
	_from = global_transform.affine_inverse() * player.global_position
	_part = 0.0
	if absf(_from.y - landing.y) < 0.9 and _from.z < 0.0:
		# From the landing: back out over the edge, then down.
		phase = Phase.STEP_OVER
		climbed = -1.0
	else:
		phase = Phase.SETTLE
		climbed = clampf(_from.y, 0.0, height)
	_last_sound = floori(climbed / (RUNG * RUNGS_A_SOUND))
	_left_at = player.global_position - global_position
	set_process(true)
	return true


func holds(player: Node3D) -> bool:
	return phase != Phase.IDLE and player == _player and player.traversal == self


# Every physics step, from the player

## Move whoever is held. Returns the way they face.
func carry(delta: float) -> Vector3:
	var facing := -global_basis.z
	# A server's correction, a fast travel or a respawn: they are no longer here.
	if (_player.global_position - global_position).distance_to(_left_at) > MOVED_BY_OTHERS:
		_finish(Vector3.ZERO)
		return facing
	var before := _player.global_position
	var free: bool = not _player.chat_controls_locked
	if free and phase != Phase.STEP_OVER and Input.is_action_just_pressed("jump") and not _player._modal_held_actions.has(&"jump"):
		WorldSfx.play_jump(_player.global_position)
		_finish(global_basis * JUMP_OFF)
		return facing
	match phase:
		Phase.SETTLE:
			_part = minf(_part + delta / SETTLE_TIME, 1.0)
			_put(_from.lerp(_on_rungs(climbed), smoothstep(0.0, 1.0, _part)))
			if _part >= 1.0:
				phase = Phase.CLIMB
		Phase.CLIMB:
			_climb(delta, Input.get_axis("move_back", "move_forward") if free else 0.0)
		Phase.STEP_OVER:
			_step_over(delta)
	if phase != Phase.IDLE:
		_player.velocity = (_player.global_position - before) / maxf(delta, 0.0001)
		_left_at = _player.global_position - global_position
	return facing


func _on_rungs(at: float) -> Vector3:
	return Vector3(0, at, STAND_OFF)


func _put(spot: Vector3) -> void:
	_player.global_position = global_transform * spot


func _climb(delta: float, push: float) -> void:
	if absf(push) > 0.1:
		var speed := (CLIMB_SPEED if push > 0.0 else DOWN_SPEED) * push
		if Input.is_action_pressed("sprint"):
			speed *= FAST
		climbed += speed * delta
	if climbed >= height:
		climbed = height
		phase = Phase.STEP_OVER
		_from = _on_rungs(height)
		_part = 0.0
		return
	if climbed <= 0.0:
		climbed = 0.0
		_put(_on_rungs(0.0) + Vector3.UP * 0.02)
		if push < -0.1:
			_finish(Vector3.ZERO)
		return
	_put(_on_rungs(climbed))
	var sound := floori(climbed / (RUNG * RUNGS_A_SOUND))
	if sound != _last_sound:
		_last_sound = sound
		_ring()


## Over the top, up and then across, or the same way back.
func _step_over(delta: float) -> void:
	_part = minf(_part + delta / STEP_OVER_TIME, 1.0)
	var down := climbed < 0.0
	var outer := _on_rungs(height)
	var over := Vector3(landing.x, maxf(height, landing.y) + 0.12, landing.z)
	if down:
		_put(_bend(_from, Vector3(over.x, over.y, _from.z), outer + Vector3.UP * 0.12, outer, _part))
	else:
		_put(_bend(_from, outer + Vector3.UP * 0.12, over, landing + Vector3.UP * 0.03, _part))
	if _part < 1.0:
		return
	_ring()
	if down:
		climbed = height - 0.01
		_last_sound = floori(climbed / (RUNG * RUNGS_A_SOUND))
		phase = Phase.CLIMB
	else:
		_finish(Vector3.ZERO)


static func _bend(a: Vector3, b: Vector3, c: Vector3, d: Vector3, part: float) -> Vector3:
	if part < 0.25:
		return a.lerp(b, part / 0.25)
	if part < 0.75:
		return b.lerp(c, (part - 0.25) / 0.5)
	return c.lerp(d, (part - 0.75) / 0.25)


func _finish(push: Vector3) -> void:
	phase = Phase.IDLE
	set_process(false)
	if _player and _player.traversal == self:
		_player.let_go(push)
	_player = null


func _ring() -> void:
	rungs_rung += 1
	if _voice:
		_voice.position = Vector3(0, clampf(climbed, 0.0, height), 0)
		_voice.pitch_scale = randf_range(0.92, 1.1)
		_voice.volume_db = randf_range(-11.0, -8.0)
		_voice.play()


# The climber's own hands and feet

func footed() -> bool:
	return true


func _process(_delta: float) -> void:
	if not is_instance_valid(_player) or _player.traversal != self:
		# They went down, or something else took them.
		phase = Phase.IDLE
		_player = null
		set_process(false)
		return
	var body: Node3D = _player.humanoid
	if phase != Phase.CLIMB or body == null or not body.visible or not body.has_method("_reach_arm"):
		return
	# Hands and feet go up by turns, each two rungs at a time.
	for side in 2:
		var tag := "l" if side == 0 else "r"
		var x := -0.17 if side == 0 else 0.17
		var hand := _hand_rung(side)
		var foot := _foot_rung(side)
		var middle := global_transform * Vector3(x * 2.4, climbed + 1.0, STAND_OFF)
		if is_finite(hand):
			body._reach_arm("upperarm_" + tag, "lowerarm_" + tag, "hand_" + tag, global_transform * Vector3(x, hand, 0.07), middle)
		body._reach_arm("thigh_" + tag, "calf_" + tag, "foot_" + tag, global_transform * Vector3(x * 0.7, foot + 0.09, 0.13),
			global_transform * Vector3(x * 1.6, climbed + 0.8, -0.2))


## How high up the rails a hand holds, or INF if there is nothing there to hold.
func _hand_rung(side: int) -> float:
	return _rung_near(climbed + 1.42, side)


func _foot_rung(side: int) -> float:
	return _rung_near(climbed + 0.22, 1 - side)


## The even or the odd rungs around this height, with a short swing from one to the next.
func _rung_near(at: float, odd: int) -> float:
	var steps := at / (RUNG * 2.0) + odd * 0.5
	var whole := floorf(steps)
	return (whole - odd * 0.5 + smoothstep(0.55, 1.0, steps - whole)) * RUNG * 2.0

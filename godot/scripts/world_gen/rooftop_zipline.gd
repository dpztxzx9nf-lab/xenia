extends Node3D
## A steel cable from high ground to low ground, with a portal at each end and a trolley to
## hang from. It works one way: from the start, down.
##
## While it has hold of a player (`player.traversal`) it moves them itself, once a physics
## step. Jump lets go early. At the end they are set down with a little of their speed left.
##
## The parent's space is world metres. This node stays at its middle, and places in here are
## small, so the ride is smooth however far out the cable hangs.

const Climb := preload("res://scripts/anim_climb.gd")
const HANG := 2.5  # From the cable down to the feet.
const CABLE_OVER := 2.72  # The cable over the floor at both portals.
const AHEAD := 1.0  # The rider starts this far down the cable,
const SHORT := 3.2  # and is let go this far from its end.
const REACH := 2.8
const SETTLE_TIME := 0.16
const PICK_UP := 8.0
const BRAKE := 9.0
const START_SPEED := 2.5
const END_SPEED := 5.5
const SLOWEST := 11.0
const FASTEST := 21.0
const RELEASE_UP := 1.4
const MOVED_BY_OTHERS := 1.5
const POST_HALF := 1.05
const STEEL := Color("6d7985")
const CABLE := Color("353c48")
const MARK := Color("f2b632")
const RATE := 22050

var title_to := ""
var length := 0.0
var travelled := 0.0
var speed := 0.0
var top_speed := FASTEST
## How the last ride ended: "", "end" or "early".
var last_end := ""

var _player: CharacterBody3D
var _start := Vector3.ZERO  # The two ends of the cable, in here.
var _end := Vector3.ZERO
var _way := Vector3.FORWARD
var _from := Vector3.ZERO
var _part := 1.0
var _left_at := Vector3.ZERO
var _trolley: Node3D
var _whirr: AudioStreamPlayer3D
var _wind: AudioStreamPlayer3D
static var _whirr_wave: AudioStreamWAV
static var _wind_wave: AudioStreamWAV


## Both are floors to stand on at a portal, in the parent's space.
func setup(from_floor: Vector3, to_floor: Vector3, where_to: String) -> void:
	title_to = where_to
	position = (from_floor + to_floor) * 0.5
	_start = from_floor - position + Vector3.UP * CABLE_OVER
	_end = to_floor - position + Vector3.UP * CABLE_OVER
	length = _start.distance_to(_end)
	_way = (_end - _start) / length
	top_speed = clampf(SLOWEST + maxf(-_way.y, 0.0) * 32.0, SLOWEST, FASTEST)
	process_priority = 20  # Before the rider's body is posed.
	set_process(false)
	_build()


func _build() -> void:
	var b := PoiBuilder.new(null, {"x": 0.0, "z": 0.0, "height": 0.0})
	var level := Vector3(_way.x, 0, _way.z).normalized()
	var turn := Basis(level.cross(Vector3.UP), Vector3.UP, -level)
	b.group(&"Pylons")
	b.tier = PoiBuilder.Tier.SKYLINE
	b.bar(_start, _end, 0.09, 0.09, CABLE)
	b.tier = PoiBuilder.Tier.SHELL
	for end: Vector3 in [_start, _end]:
		var back := 1.0 if end == _start else -1.0
		b.at = Transform3D(turn, end)
		b.box(Vector3(0, 0.1, 0), Vector3(POST_HALF * 2.0 + 0.3, 0.26, 0.26), MARK)
		b.box(Vector3(0, 0.0, 0), Vector3(0.34, 0.44, 0.42), STEEL.darkened(0.25))
		for way: float in [-1.0, 1.0]:
			b.block(Vector3(way * POST_HALF, -CABLE_OVER * 0.5, 0), Vector3(0.2, CABLE_OVER + 0.2, 0.2), STEEL)
			b.box(Vector3(way * POST_HALF, -CABLE_OVER + 0.08, 0), Vector3(0.46, 0.16, 0.46), STEEL.darkened(0.25))
			# A stay behind each post takes the pull of the cable.
			b.bar(Vector3(way * POST_HALF, 0, 0), Vector3(way * POST_HALF, -CABLE_OVER, back * 1.0), 0.1, 0.1, STEEL)
	for part in [PoiBuilder.DRAW_SKYLINE, PoiBuilder.DRAW_SHELL]:
		add_child(PoiStreamer._make_tier(b, part))
	var solids := PoiStreamer._make_solids(b)
	for body: Node in solids.get_children():
		body.add_to_group(&"step_metal")
	add_child(solids)
	# The trolley: two wheels on the cable, a hanger and a bar for the hands.
	var t := PoiBuilder.new(null, {"x": 0.0, "z": 0.0, "height": 0.0})
	for z: float in [-0.16, 0.16]:
		t.turned([Vector2(0, -0.05), Vector2(0.11, -0.05), Vector2(0.11, 0.05), Vector2(0, 0.05)], 12, [MARK], Vector3(0, 0.1, z), Basis(Vector3.BACK, PI * 0.5))
	t.box(Vector3(0.08, -0.06, 0), Vector3(0.04, 0.34, 0.46), STEEL)
	t.box(Vector3(-0.08, -0.06, 0), Vector3(0.04, 0.34, 0.46), STEEL)
	t.box(Vector3(0, -0.28, 0), Vector3(0.07, 0.24, 0.07), STEEL)
	t.box(Vector3(0, -0.4, 0), Vector3(0.62, 0.06, 0.06), CABLE)
	_trolley = PoiStreamer._make_tier(t, PoiBuilder.DRAW_SHELL)
	_trolley.name = "Trolley"
	_trolley.basis = turn
	add_child(_trolley)
	_rest_trolley()


func _ready() -> void:
	if WorldSfx.silent:
		return
	if _whirr_wave == null:
		_whirr_wave = _loop(true)
		_wind_wave = _loop(false)
	_whirr = _speaker(_whirr_wave)
	_wind = _speaker(_wind_wave)


func _speaker(wave: AudioStreamWAV) -> AudioStreamPlayer3D:
	var voice := AudioStreamPlayer3D.new()
	voice.stream = wave
	voice.bus = WorldSfx.effects_bus()
	voice.max_distance = 60.0
	voice.unit_size = 9.0
	_trolley.add_child(voice)
	return voice


# Getting on

func title() -> String:
	return "Ride Zipline"


func start_spot() -> Vector3:
	return _start + _way * AHEAD + Vector3.DOWN * HANG


func end_spot() -> Vector3:
	return _start + _way * (length - SHORT) + Vector3.DOWN * HANG


## For aim_use.gd: the trolley with its bar, and the posts beside it.
func weigh(look: RefCounted, player: Node3D) -> void:
	if gap_to(player) < INF:
		look.place(self, global_position + _start + _way * AHEAD * 0.5 + Vector3.DOWN * 0.5, 0.8, look.REACH, self)


func gap_to(player: Node3D) -> float:
	if phase_busy():
		return INF
	var off := player.global_position - global_position - start_spot()
	var gap := Vector2(off.x, off.z).length()
	return gap if gap < REACH and absf(off.y) < 1.2 else INF


func phase_busy() -> bool:
	return is_instance_valid(_player) and _player.traversal == self


func attach(player: CharacterBody3D) -> bool:
	if gap_to(player) == INF or not player.hold_to(self):
		return false
	_player = player
	_from = player.global_position - global_position
	_part = 0.0
	travelled = AHEAD
	speed = START_SPEED
	last_end = ""
	_left_at = _from
	if player.camera_rig:
		# Look down the cable, once. After that the view is the rider's own.
		player.camera_rig.yaw = atan2(-_way.x, -_way.z)
		player.look_yaw = player.camera_rig.yaw
	for voice: AudioStreamPlayer3D in [_whirr, _wind]:
		if voice:
			voice.volume_db = -40.0
			voice.play()
	set_process(true)
	return true


func holds(player: Node3D) -> bool:
	return phase_busy() and player == _player


# Every physics step, from the player

## Move whoever is held. Returns the way they face.
func carry(delta: float) -> Vector3:
	if (_player.global_position - global_position).distance_to(_left_at) > MOVED_BY_OTHERS:
		_finish(Vector3.ZERO, "early")
		return _way
	if not _player.chat_controls_locked and Input.is_action_just_pressed("jump") and not _player._modal_held_actions.has(&"jump"):
		_finish(_way * speed * 0.7 + Vector3.UP * RELEASE_UP, "early")
		return _way
	var left := length - SHORT - travelled
	# Never faster than the brake can bring back to a landing speed by the end.
	var allowed := minf(top_speed, sqrt(END_SPEED * END_SPEED + 2.0 * BRAKE * maxf(left, 0.0)))
	speed = minf(speed + PICK_UP * delta, allowed)
	travelled = minf(travelled + speed * delta, length - SHORT)
	_part = minf(_part + delta / SETTLE_TIME, 1.0)
	var spot := _start + _way * travelled + Vector3.DOWN * HANG
	_player.global_position = global_position + (_player_from(spot) if _part < 1.0 else spot)
	_player.velocity = _way * speed
	_left_at = _player.global_position - global_position
	_trolley.position = _start + _way * travelled
	if travelled >= length - SHORT:
		_finish(_way.slide(Vector3.UP).normalized() * END_SPEED, "end")
	return _way


func _player_from(spot: Vector3) -> Vector3:
	return _from.lerp(spot, smoothstep(0.0, 1.0, _part))


func _finish(push: Vector3, how: String) -> void:
	last_end = how
	if is_instance_valid(_player) and _player.traversal == self:
		_player.let_go(push)
	_stop()


func _stop() -> void:
	_player = null
	speed = 0.0
	set_process(false)
	for voice: AudioStreamPlayer3D in [_whirr, _wind]:
		if voice:
			voice.stop()
	_rest_trolley()


func _rest_trolley() -> void:
	_trolley.position = _start + _way * 0.45


# The rider's own hands, and the sound of the ride

func footed() -> bool:
	return false


func _process(delta: float) -> void:
	if not phase_busy():
		# They went down, or something else took them.
		_stop()
		return
	var fast := clampf(speed / FASTEST, 0.0, 1.0)
	if _whirr:
		var ease_in := 1.0 - exp(-9.0 * delta)
		_whirr.pitch_scale = lerpf(0.55, 1.5, fast)
		_whirr.volume_db = lerpf(_whirr.volume_db, lerpf(-20.0, -7.0, fast), ease_in)
		_wind.pitch_scale = lerpf(0.7, 1.35, fast)
		_wind.volume_db = lerpf(_wind.volume_db, lerpf(-30.0, -9.0, fast), ease_in)
	if _player.humanoid:
		_player.humanoid.hold_on("zip", fast)


## What other players' games need to show the same hold.
func net_pose() -> Dictionary:
	return {"mt": "zip", "mw": 1.0, "mp": snappedf(clampf(speed / FASTEST, 0.0, 1.0), 0.01)}


## A second of the pulley running, or of wind, that joins up with its own beginning.
static func _loop(pulley: bool) -> AudioStreamWAV:
	var count := RATE
	var blend := RATE / 8
	var dice := RandomNumberGenerator.new()
	dice.seed = 19 if pulley else 23
	var wave := PackedFloat32Array()
	wave.resize(count + blend)
	var held := 0.0
	var slow := 0.0
	for i in count + blend:
		var t := float(i) / RATE
		var hiss := dice.randf_range(-1.0, 1.0)
		if pulley:
			held = lerpf(hiss, held, 0.62)
			# Whole numbers of turns each second, so the tones meet at the seam by themselves.
			var turn := 0.5 + 0.5 * sin(TAU * 27.0 * t)
			wave[i] = held * (0.12 + 0.3 * turn * turn) + sin(TAU * 412.0 * t) * 0.1 + sin(TAU * 1236.0 * t + sin(TAU * 27.0 * t)) * 0.05
		else:
			held = lerpf(hiss, held, 0.93)
			slow = lerpf(held, slow, 0.6)
			wave[i] = slow * 2.1 * (0.8 + 0.2 * sin(TAU * 2.0 * t))
	var bytes := PackedByteArray()
	bytes.resize(count * 2)
	for i in count:
		var sample := wave[i]
		if i < blend:
			sample = lerpf(wave[count + i], sample, float(i) / blend)
		bytes.encode_s16(i * 2, int(clampf(sample, -1.0, 1.0) * 30000.0))
	var made := AudioStreamWAV.new()
	made.format = AudioStreamWAV.FORMAT_16_BITS
	made.mix_rate = RATE
	made.loop_mode = AudioStreamWAV.LOOP_FORWARD
	made.loop_end = count
	made.data = bytes
	return made

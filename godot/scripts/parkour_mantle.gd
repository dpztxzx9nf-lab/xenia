extends Node
## Hands on a ledge: finds what can be climbed or vaulted, and moves the body over it.
##
## player_movement_tech.gd decides when to look and owns the state. This only reads the world,
## then carries the player along the way it found, one physics step at a time:
##   vault   over something waist-high, at the speed they came with, down on the far side
##   mantle  a grab and a hoist up the face, then a step up onto the top

const VAULT_MIN := 0.55
const VAULT_MAX := 1.25
const MANTLE_MAX := 2.25
const LEEWAY := 0.02  # The body rests a hair over or into the ground.
const REACH := 0.95
const LOOK_AHEAD := 0.11  # Seconds of running added to the reach, so a vault starts in stride.
const RUNNING := 5.0
const OVER_DEEP := 1.25  # The deepest thing cleared in one go from a walk or a standing jump,
const OVER_DEEP_RUN := 2.2  # and at a run: a car's hood.
const FAR_SIDE := 0.44
const FLAT := 0.62  # A top this level can be stood on.
const STAND := 1.8
const TUCKED := 1.1
const SLIM := 0.29
const FEELERS: Array[float] = [0.45, 0.85, 1.2, 1.6, 1.95, 2.18]
const VAULT_FEELERS: Array[float] = [0.4, 0.65, 0.95]
const HOIST_PART := 0.55  # Of a mantle's time. The rest is the step up.
const ARMS_UP := 0.95  # The feet under the top with the arms straight down on it.
const HANG := 1.75  # And with the arms straight up to it. A higher edge is jumped for first.
const EXIT_LEAST := 3.2
const MOVED_BY_OTHERS := 0.05
const RATE := 22050

var body: CharacterBody3D
var active := false
## "vault", "mantle" or "". Stays after the move, for whoever asks what happened.
var last_kind := ""
## True if the last move ended on the far side instead of on top.
var last_over := false
var camera_drop := 0.0
var camera_roll := 0.0

var _age := 0.0
var _step := 0.0  # Seconds the last physics step took.
var _time := 0.3
var _from := Vector3.ZERO
var _face := Vector3.ZERO  # The near edge of the top.
var _land := Vector3.ZERO
var _way := Vector3.FORWARD
var _up := Vector3.UP
var _top := 0.0  # Heights over `_from`.
var _far := 0.0  # Metres along `_way` from the face to the far edge.
var _exit := 0.0
var _phase := 0
var _put_at := Vector3.ZERO
var _voice: AudioStreamPlayer3D
static var _waves: Dictionary = {}


func setup(player: CharacterBody3D) -> void:
	body = player
	name = "ParkourMantle"
	process_priority = 85  # The hands go on after mockup_human.gd has posed the body.
	if WorldSfx.silent:
		return
	if _waves.is_empty():
		for kind: String in ["grab", "rustle", "plant"]:
			_waves[kind] = make_wave(kind)
	_voice = AudioStreamPlayer3D.new()
	_voice.bus = WorldSfx.effects_bus()
	_voice.volume_db = -5.0
	_voice.max_distance = 26.0
	_voice.unit_size = 6.0
	add_child(_voice)


# Finding it

## What is ahead, or {} for nothing usable. Has "kind", "height", "land", "top", "face", "way",
## "over" and "far". With `over_only`, just what a runner clears without breaking stride.
func probe(up: Vector3, forward: Vector3, speed := 0.0, over_only := false, reach := REACH) -> Dictionary:
	if body == null:
		return {}
	forward = forward.slide(up)
	if forward.length_squared() < 0.01:
		return {}
	forward = forward.normalized()
	var feet := body.global_position
	var wall := _find_face(feet, up, forward, reach + (speed * LOOK_AHEAD if over_only else 0.0), VAULT_FEELERS if over_only else FEELERS)
	if wall.is_empty():
		return {}
	var into := -(wall["normal"] as Vector3).slide(up).normalized()
	if into.dot(forward) < (0.65 if over_only else 0.35):
		return {}
	var at: Vector3 = wall["position"]
	var foot := at - up * (at - feet).dot(up)
	var top := _find_top(foot, up, into)
	if top.is_empty():
		return {}
	var height := ((top["position"] as Vector3) - feet).dot(up)
	# The edge itself may stand out past the wall under it, as eaves do.
	var under := feet + up * (height - 0.06)
	var edge := _ray(under, under + forward * ((at - feet).dot(forward) - 0.04))
	if not edge.is_empty() and (edge["normal"] as Vector3).dot(up) < 0.5 and _holds(edge["collider"]):
		foot = (edge["position"] as Vector3) - up * (height - 0.06)
		top = _find_top(foot, up, into)
		if top.is_empty():
			return {}
		height = ((top["position"] as Vector3) - feet).dot(up)
	if height < VAULT_MIN - LEEWAY or height > MANTLE_MAX + LEEWAY:
		return {}
	var found := {"height": height, "top": top["position"], "face": foot + up * height}
	if height <= VAULT_MAX:
		var past := _find_far_side(found["face"], up, forward, height, speed)
		if not past.is_empty():
			found.merge(past)
			found.merge({"kind": "vault", "over": true, "way": forward})
			return found
	if over_only:
		return {}
	var land := _find_stand(found["face"], up, into, height)
	if land.is_empty():
		return {}
	# Straight up beside the face, then in over the edge.
	var beside: Vector3 = foot - into * (SLIM + 0.06)
	if not _clear_way(beside + up * 0.14, up * (height - 0.08), up) \
			or not _clear_way(beside + up * (height + 0.06), into * (0.35 + float(land["in"])), up):
		return {}
	found.merge({"kind": "vault" if height <= VAULT_MAX else "mantle", "over": false, "way": into, "land": land["at"], "far": 0.0})
	return found


func _find_top(foot: Vector3, up: Vector3, into: Vector3) -> Dictionary:
	for deep: float in [0.05, 0.14, 0.28]:
		var over := foot + into * deep
		var top := _ray(over + up * (MANTLE_MAX + 0.35), over + up * (VAULT_MIN - 0.05))
		if not top.is_empty() and (top["normal"] as Vector3).dot(up) >= FLAT and _holds(top["collider"]):
			return top
	return {}


func _find_face(feet: Vector3, up: Vector3, forward: Vector3, reach: float, heights: Array[float]) -> Dictionary:
	var nearest := {}
	var least := INF
	for high in heights:
		var from := feet + up * high
		var hit := _ray(from, from + forward * reach)
		if hit.is_empty() or absf((hit["normal"] as Vector3).dot(up)) > 0.5 or not _holds(hit["collider"]):
			continue
		var gap := ((hit["position"] as Vector3) - from).dot(forward)
		# A hair nearer is the same wall. The lowest feeler has it.
		if gap < least - 0.02:
			least = gap
			nearest = hit
	return nearest


## The ground past a low obstacle, when there is a clear way over it and room to come down.
func _find_far_side(face: Vector3, up: Vector3, forward: Vector3, height: float, speed: float) -> Dictionary:
	var deepest := OVER_DEEP_RUN if speed >= RUNNING else OVER_DEEP
	var far := 0.0
	var step := 0.12
	while step <= deepest + 0.12:
		var spot := face + forward * step
		var under := _ray(spot + up * 0.5, spot - up * 0.3)
		if under.is_empty():
			far = step
			break
		if ((under["position"] as Vector3) - face).dot(up) > 0.2:
			return {}
		step += 0.12
	if far == 0.0:
		return {}
	var down := face + forward * (far + FAR_SIDE)
	var ground := _ray(down + up * 0.3, down - up * (height + 1.0))
	if ground.is_empty() or (ground["normal"] as Vector3).dot(up) < FLAT:
		return {}
	var land: Vector3 = ground["position"] + up * 0.03
	if not _fits(land + up * 0.09, up):
		return {}
	if not _clear_way(face - forward * (SLIM + 0.06) + up * 0.08, forward * (far + FAR_SIDE + SLIM + 0.06), up):
		return {}
	return {"land": land, "far": far}


## Where to stand on top: a floor with room for the whole body, standing. Behind a railing the
## floor may be a little lower than the rail.
func _find_stand(face: Vector3, up: Vector3, into: Vector3, height: float) -> Dictionary:
	for deep: float in [0.46, 0.34, 0.22, 0.7]:
		var spot := face + into * deep
		var ground := _ray(spot + up * 0.5, spot - up * minf(1.3, maxf(height - 0.4, 0.35)))
		if ground.is_empty() or (ground["normal"] as Vector3).dot(up) < FLAT:
			continue
		# Right on a level top. A round body needs some room over a slope.
		var land: Vector3 = ground["position"] + up * (0.015 if (ground["normal"] as Vector3).dot(up) > 0.98 else 0.05)
		if _fits(land + up * 0.055, up):
			return {"at": land, "in": deep}
	return {}


## Nothing that lives or is on the move is a handhold.
static func _holds(what: Object) -> bool:
	if not is_instance_valid(what) or what is CharacterBody3D or what is not Node:
		return false
	if (what as Node).is_in_group("region_bounds"):
		return false
	for pace: StringName in [&"linear_velocity", &"velocity"]:
		var moving: Variant = what.get(pace)
		if moving is Vector3 and moving.length() > 0.6:
			return false
	return true


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, to, 1, [body.get_rid()])
	return body.get_world_3d().direct_space_state.intersect_ray(query)


func _capsule(at: Vector3, up: Vector3, tall: float) -> PhysicsShapeQueryParameters3D:
	var shape := CapsuleShape3D.new()
	shape.radius = SLIM
	shape.height = tall
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = Transform3D(Basis(Quaternion(Vector3.UP, up)), at + up * tall * 0.5)
	query.collision_mask = 1
	query.exclude = [body.get_rid()]
	return query


func _fits(at: Vector3, up: Vector3) -> bool:
	return body.get_world_3d().direct_space_state.intersect_shape(_capsule(at, up, STAND), 1).is_empty()


func _clear_way(from: Vector3, motion: Vector3, up: Vector3) -> bool:
	var query := _capsule(from, up, TUCKED)
	query.motion = motion
	var space := body.get_world_3d().direct_space_state
	# A sweep does not see what it starts inside of.
	return space.cast_motion(query)[0] >= 0.999 and space.intersect_shape(query, 1).is_empty()


# Going over it

func begin(ledge: Dictionary, up: Vector3) -> void:
	_up = up
	_from = body.global_position
	_put_at = _from
	_face = ledge["face"]
	_land = ledge["land"]
	_way = ledge["way"]
	_top = float(ledge["height"])
	_far = float(ledge["far"])
	_age = 0.0
	_step = 0.0
	_phase = 0
	last_kind = String(ledge["kind"])
	last_over = bool(ledge["over"])
	var speed := maxf(body.velocity.dot(_way), 0.0)
	if last_over:
		_exit = clampf(speed, EXIT_LEAST, float(body.TAC_SPRINT_SPEED))
		_time = clampf((_land - _from).dot(_way) / maxf(_exit, 4.6), 0.26, 0.62) / maxf(SkillTrees.modifier("mantle_speed_mult"), 0.05)
	else:
		# From a run there is a stride left on top. From a hang there is not.
		_exit = minf(speed, 3.0) if last_kind == "vault" else 0.8
		_time = (0.36 if last_kind == "vault" else clampf(0.36 + _top * 0.13, 0.5, 0.64)) / maxf(SkillTrees.modifier("mantle_speed_mult"), 0.05)
	active = true
	_play("plant" if last_over else "grab")


func stop() -> void:
	active = false
	camera_drop = 0.0
	camera_roll = 0.0


## One physics step. Returns the velocity to carry on with. `active` is false after the last.
func advance(delta: float) -> Vector3:
	if body.global_position.distance_to(_put_at) > MOVED_BY_OTHERS:
		stop()  # Seated, respawned or sent somewhere else. That stands.
		return Vector3.ZERO
	_age += delta
	_step = delta
	var t := clampf(_age / _time, 0.0, 1.0)
	var before := _put_at
	_put_at = _vault_at(t) if last_over else _mantle_at(t)
	body.global_position = _put_at
	if last_over:
		camera_drop = 0.09 * sin(t * PI)
		camera_roll = deg_to_rad(2.2) * sin(t * PI)
	else:
		# The weight comes on the arms, and again as the foot takes over.
		camera_drop = 0.10 * sin(clampf(t / HOIST_PART, 0.0, 1.0) * PI) + 0.07 * sin(clampf((t - HOIST_PART) / (1.0 - HOIST_PART), 0.0, 1.0) * PI)
		camera_roll = deg_to_rad(-1.7) * sin(t * PI)
		if _phase == 0 and t >= HOIST_PART:
			_phase = 1
			_play("rustle")
	if t < 1.0:
		return (_put_at - before) / maxf(delta, 0.0001)
	stop()
	WorldSfx.play_footstep(body.global_position, WorldSfx.surface_under(body), 5.0 if last_over else 3.0, false, last_over)
	return _way * _exit


## Even speed along the ground, with the feet up to the top by its near edge and down past its far one.
func _vault_at(t: float) -> Vector3:
	var whole := maxf((_land - _from).dot(_way), 0.01)
	var near := clampf((_face - _from).dot(_way) / whole, 0.0, 0.9)
	# From close in, the lift needs a moment before the way is clear. It comes late enough for a
	# hand to be planted on the near edge on the way up.
	var rise := maxf(near, 0.34)
	var part := near * t / rise if t < rise else lerpf(near, 1.0, (t - rise) / (1.0 - rise))
	var leave := clampf(near + (_far - 0.1) / whole, near, 0.86)
	var crest := _top + 0.05
	var high := crest
	if t < rise:
		high = crest * smoothstep(0.12, 1.0, t / rise)
	elif part > leave:
		var fall := (part - leave) / (1.0 - leave)
		high = lerpf(crest, (_land - _from).dot(_up), fall * fall)
	return _level(_from.lerp(_land, part)) + _up * high


## Up the face with straight arms, then a knee and a foot onto the top.
func _mantle_at(t: float) -> Vector3:
	var beside := _level(_face - _way * 0.34)
	var chest := maxf(_top - ARMS_UP, 0.0)
	var end := (_land - _from).dot(_up)
	if t < HOIST_PART:
		var pull := t / HOIST_PART
		var hang := clampf(_top - HANG, 0.0, chest)
		var lift := hang * smoothstep(0.0, 0.24, pull) + (chest - hang) * smoothstep(0.2, 1.0, pull)
		var sink := 0.05 * sin(clampf(pull / 0.28, 0.0, 1.0) * PI) if hang == 0.0 else 0.0
		return _from.lerp(beside, smoothstep(0.0, 0.5, pull)) + _up * (lift - sink)
	var step := (t - HOIST_PART) / (1.0 - HOIST_PART)
	var crest := maxf(_top + 0.05, end)
	var high := lerpf(chest, crest, sin(minf(step / 0.62, 1.0) * PI * 0.5))
	if step > 0.62:
		high = lerpf(crest, end, smoothstep(0.62, 1.0, step))
	return beside.lerp(_level(_land), smoothstep(0.18, 1.0, step)) + _up * high


## The same place at the height this started from.
func _level(at: Vector3) -> Vector3:
	return at - _up * (at - _from).dot(_up)


func shift_world(by: Vector3) -> void:
	_from += by
	_face += by
	_land += by
	_put_at += by


# Hands and sound

func _process(_delta: float) -> void:
	if not active or body == null:
		return
	var rig: Node3D = body.humanoid
	if rig == null or not rig.visible or not rig.has_method("warp_climb"):
		return
	rig.warp_climb(ledge(), drawn_progress())


## How far through the move, 0 to 1.
func progress() -> float:
	return clampf(_age / _time, 0.0, 1.0)


## How far the body has got as it is drawn, which is between the last two steps of the physics.
## It is all the way there by the last step, since the pose ends with that one.
func drawn_progress() -> float:
	return clampf((_age - _step * (1.0 - Engine.get_physics_interpolation_fraction())) / maxf(_time - _step, 0.01), 0.0, 1.0)


## What the body is fitted to, and what other players' games are sent: the lip, the way over it,
## whether the move ends past it, how far past the lip the far edge or the place to stand is, and
## how high the lip was from where this began.
func ledge() -> Dictionary:
	return {"lip": _face, "way": _way, "over": last_over, "deep": _far if last_over else (_land - _face).dot(_way), "top": _top}


func _play(kind: String) -> void:
	if _voice == null:
		return
	_voice.stream = _waves[kind]
	_voice.pitch_scale = randf_range(0.94, 1.06)
	_voice.play()


## "grab" is a palm slapping down with cloth behind it, "rustle" cloth alone, "plant" one quick hand.
static func make_wave(kind: String) -> AudioStreamWAV:
	var seconds: float = {"grab": 0.30, "rustle": 0.26, "plant": 0.20}[kind]
	var slap: float = {"grab": 0.62, "rustle": 0.0, "plant": 0.5}[kind]
	var count := int(RATE * seconds)
	var dice := RandomNumberGenerator.new()
	dice.seed = 31 + kind.length()
	var bytes := PackedByteArray()
	bytes.resize(count * 2)
	var soft := 0.0
	var low := 0.0
	for i in count:
		var t := float(i) / RATE
		var part := t / seconds
		var hiss := dice.randf_range(-1.0, 1.0)
		soft = lerpf(hiss, soft, 0.55)
		low = lerpf(hiss, low, 0.93)
		# Folds of cloth catch and let go a few times, unevenly.
		var folds := 0.45 + 0.55 * absf(sin(TAU * (7.0 * t + 9.0 * t * t)))
		var value := soft * 0.34 * folds * sin(sqrt(part) * PI)
		value += (low * 2.4 + sin(TAU * 96.0 * t) * 0.6) * slap * exp(-t * 46.0)
		bytes.encode_s16(i * 2, int(clampf(value, -1.0, 1.0) * 30000.0))
	var made := AudioStreamWAV.new()
	made.format = AudioStreamWAV.FORMAT_16_BITS
	made.mix_rate = RATE
	made.data = bytes
	return made

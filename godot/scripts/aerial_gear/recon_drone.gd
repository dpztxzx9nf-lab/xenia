extends CharacterBody3D
## The recon drone in the air. It is thrown up from the hand, flown from its own camera, and comes
## back by itself when it is told to, when it is out of radio range or when the battery is spent.
## aerial_gear_manager.gd owns it: the battery and the damage are kept there between flights.
##
## It is in the group "breakable", so shots, rockets and blasts reach it as they reach a door.

signal came_home
signal wrecked
signal link_lost(why: String)

const Model := preload("res://scripts/aerial_gear/recon_drone_mesh.gd")
const Sounds := preload("res://scripts/aerial_gear/aerial_gear_audio.gd")

enum Phase { TOSSED, FLYING, RETURNING }

const SPEED := 13.0
const CLIMB := 7.0
const PICK_UP := 24.0
const HOME_SPEED := 22.0
const TETHER := 180.0
const WEAK_FROM := 145.0
const FLIGHT_TIME := 90.0
const HEALTH := 6.0  # In bullets, much as the infected are counted.
const TOSS_TIME := 0.45
const CRASH := 9.0  # Faster than this into a wall costs it something.
const LOOK_LIMIT := 1.5
const ZOOM := Vector2(1.0, 8.0)
const PEEK := 3.0  # What holding aim zooms to, at the least.
const HOME_MOST := 16.0  # Seconds. After that it is simply back in the pack.
const BUZZ_UNDER := 14.0  # Metres over the ground below which it is heard.
const BUZZ_RADIUS := Vector2(18.0, 9.0)  # Right at the ground, and at that height.
const BUZZ_EVERY := 0.4
const LOW := 25.0  # Raiders only shoot at it below this.

var phase := Phase.TOSSED
var piloted := false
var battery := 1.0
var health := HEALTH
var gone := false
## For whoever asks how broad a breakable thing is.
var size := Vector3(0.8, 0.35, 0.75)
var look_yaw := 0.0
var look_pitch := -0.12
var zoom := 1.0
var peeking := false
## What the pilot asks for: right, up and ahead, each from -1 to 1.
var want := Vector3.ZERO
var above_ground := 0.0
var model: Model
var camera := Camera3D.new()

var _manager: Node3D
var _owner: CharacterBody3D
var _clock := 0.0
var _buzz_wait := 0.0
var _crash_wait := 0.0
var _climb_left := 0.0
var _fov := 75.0
var _voice := AudioStreamPlayer3D.new()


func setup(manager: Node3D, who: CharacterBody3D, charge: float, left: float) -> void:
	name = "ReconDrone"
	_manager = manager
	_owner = who
	battery = charge
	health = left


func _ready() -> void:
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	collision_layer = 1  # What a bullet's ray looks for.
	collision_mask = 1
	add_to_group(&"breakable")
	add_to_group(&"recon_drones")
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.78, 0.30, 0.70)
	shape.shape = box
	add_child(shape)
	model = Model.new()
	add_child(model)
	camera.position = Model.EYE
	camera.near = 0.04
	add_child(camera)
	_voice.bus = WorldSfx.effects_bus()
	_voice.volume_db = -17.0
	_voice.unit_size = 5.0
	_voice.max_distance = 70.0
	add_child(_voice)
	if not WorldSfx.silent:
		_voice.stream = Sounds.rotor_loop()
		_voice.play()


## Out of the hand, up and ahead.
func toss(from: Vector3, way: Vector3, push: Vector3) -> void:
	global_position = from
	look_yaw = atan2(-way.x, -way.z)
	velocity = way * 4.5 + Vector3.UP * 5.0 + push * 0.5
	add_collision_exception_with(_owner)
	_point()


# Asking

func range_out() -> float:
	return global_position.distance_to(_owner.global_position)


## 1 with a clean picture and 0 where the link breaks.
func signal_left() -> float:
	return 1.0 - clampf((range_out() - WEAK_FROM) / (TETHER - WEAK_FROM), 0.0, 1.0)


func is_weak() -> bool:
	return range_out() > WEAK_FROM


func seconds_left() -> float:
	return battery * FLIGHT_TIME * SkillTrees.modifier("drone_time_mult")


func magnification() -> float:
	return maxf(zoom, PEEK) if peeking else zoom


func view_dir() -> Vector3:
	return -camera.global_basis.z


func aim_center() -> Vector3:
	return global_position


## Low enough, and out in the open, for someone on the ground to have a go at it.
func is_down() -> bool:
	return gone or above_ground > LOW


# Orders

func look(turn: float, tilt: float) -> void:
	look_yaw = wrapf(look_yaw + turn, -PI, PI)
	look_pitch = clampf(look_pitch + tilt, -LOOK_LIMIT, 0.6)


func zoom_by(steps: float) -> void:
	zoom = clampf(zoom * pow(1.35, steps), ZOOM.x, ZOOM.y)


func go_home(why := "") -> void:
	if phase == Phase.RETURNING or gone:
		return
	phase = Phase.RETURNING
	_clock = 0.0
	want = Vector3.ZERO
	link_lost.emit(why)


func take_over() -> bool:
	if gone or battery <= 0.03 or range_out() > WEAK_FROM:
		return false
	phase = Phase.FLYING
	collision_mask = 1
	return true


# Being hit

func strike(_at: Vector3, way: Vector3, amount: float, _blow: StringName) -> void:
	take_damage(amount, way)


func shot_hit(amount: float) -> void:
	take_damage(amount)


func take_damage(amount: float, way := Vector3.ZERO) -> void:
	if gone or amount <= 0.0:
		return
	health = maxf(0.0, health - amount)
	if not way.is_zero_approx():
		velocity += way.normalized() * minf(amount, 3.0)
	Sounds.play("hit", global_position, -7.0)
	if health <= 0.0:
		gone = true
		remove_from_group(&"breakable")
		remove_from_group(&"recon_drones")
		collision_layer = 0
		wrecked.emit()


# Every physics step

func _physics_process(delta: float) -> void:
	if gone or not is_instance_valid(_owner):
		return
	if not global_position.is_finite() or not velocity.is_finite():
		# Never hand the physics engine a place that is not one. It is simply back in the pack.
		gone = true
		came_home.emit()
		return
	_clock += delta
	_crash_wait = maxf(0.0, _crash_wait - delta)
	above_ground = _manager.height_over_ground(global_position, self, _owner)
	match phase:
		Phase.TOSSED:
			velocity = velocity.move_toward(Vector3.UP * 1.0, 11.0 * delta)
			if _clock >= TOSS_TIME:
				phase = Phase.FLYING
		Phase.FLYING:
			_fly(delta)
		Phase.RETURNING:
			if _come_home(delta):
				return
	var before := velocity
	move_and_slide()
	_feel_walls(before)
	_stay_over_land()
	if phase != Phase.RETURNING:
		battery = maxf(0.0, battery - delta / (FLIGHT_TIME * SkillTrees.modifier("drone_time_mult")))
		if battery <= 0.0:
			go_home("BATTERY EMPTY")
		elif range_out() > TETHER:
			go_home("SIGNAL LOST")
	_buzz(delta)


func _fly(delta: float) -> void:
	var flat := Basis(Vector3.UP, look_yaw)
	var goal := flat * Vector3(want.x, 0.0, -want.z)
	goal = goal.limit_length(1.0) * SPEED + Vector3.UP * want.y * CLIMB
	velocity = velocity.move_toward(goal, PICK_UP * delta)


## True once it has been caught.
func _come_home(delta: float) -> bool:
	var goal := _owner.global_position + Vector3.UP * 1.3
	var off := goal - global_position
	if off.length() < 1.3 or _clock > HOME_MOST or off.length() > TETHER * 2.0:
		gone = true
		came_home.emit()
		return true
	var way := off.normalized()
	# Over whatever is in the way, and through it if that does not help.
	if get_slide_collision_count() > 0:
		_climb_left = 0.9
	_climb_left -= delta
	if _climb_left > 0.0:
		way = (way * 0.35 + Vector3.UP).normalized()
	if _clock > HOME_MOST * 0.6:
		collision_mask = 0
	velocity = velocity.move_toward(way * minf(HOME_SPEED, 3.0 + off.length() * 2.0), PICK_UP * 2.0 * delta)
	var flat := Vector3(velocity.x, 0, velocity.z)
	if flat.length() > 1.0:
		look_yaw = lerp_angle(look_yaw, atan2(-flat.x, -flat.z), 1.0 - exp(-5.0 * delta))
	return false


func _feel_walls(before: Vector3) -> void:
	if phase != Phase.FLYING or _crash_wait > 0.0:
		return
	for i in get_slide_collision_count():
		var closing := -before.dot(get_slide_collision(i).get_normal())
		if closing > CRASH:
			_crash_wait = 0.6
			take_damage((closing - CRASH) * 0.35 + 0.4)
			return


## Past the solid ground around the player only the map knows how high the land and the sea are.
func _stay_over_land() -> void:
	var least: float = _manager.least_height(global_position)
	if global_position.y < least:
		global_position.y = least
		velocity.y = maxf(0.0, velocity.y)


func _buzz(delta: float) -> void:
	_buzz_wait -= delta
	if _buzz_wait > 0.0 or above_ground > BUZZ_UNDER:
		return
	_buzz_wait = BUZZ_EVERY
	WorldStimuli.sound(WorldStimuli.Kind.HUM, global_position, lerpf(BUZZ_RADIUS.x, BUZZ_RADIUS.y, above_ground / BUZZ_UNDER), self)


# Every frame

func _process(delta: float) -> void:
	_point()
	# It leans into where it is going, and the picture stays level.
	var own := global_basis.inverse() * velocity
	model.rotation.x = lerpf(model.rotation.x, clampf(own.z / SPEED, -1.0, 1.0) * 0.36, 1.0 - exp(-8.0 * delta))
	model.rotation.z = lerpf(model.rotation.z, clampf(-own.x / SPEED, -1.0, 1.0) * 0.36, 1.0 - exp(-8.0 * delta))
	model.gimbal.rotation.x = look_pitch - model.rotation.x
	model.turn(delta, 1.0 + velocity.length() / SPEED * 0.4)
	model.warn(battery < 0.2 or is_weak() or health < HEALTH * 0.4)
	_voice.pitch_scale = lerpf(_voice.pitch_scale, 0.94 + velocity.length() / SPEED * 0.22 + clampf(velocity.y / CLIMB, -1.0, 1.0) * 0.08, 1.0 - exp(-6.0 * delta))
	var goal := WeaponSights.zoomed(75.0, magnification())
	_fov = lerpf(_fov, goal, 1.0 - exp(-14.0 * delta))
	camera.fov = _fov


func _point() -> void:
	rotation = Vector3(0.0, look_yaw, 0.0)
	camera.rotation = Vector3(look_pitch, 0.0, 0.0)

extends CharacterBody3D
## A vehicle to drive: the dune buggy, or any other class in vehicle_profiles.gd. Add it to a map,
## place it on the ground, and it is ready:
##
##   var buggy := preload("res://scripts/vehicles/drivable_buggy.gd").new()
##   buggy.set_class("pickup_truck")        # Optional. It is a dune buggy without this.
##   add_child(buggy)
##   buggy.global_position = spot
##   buggy.local_player = player             # Shows the "E DRIVE" prompt nearby. Optional.
##   buggy.sync.go_online("buggy_1", body_of)  # Shares it with other players. Optional.
##
## Players are the game's own player or remote player nodes. While seated they are carried by the
## vehicle with walking, shooting and collision off, and everything is put back when they leave.
##
## vehicle_physics.gd works out the motion from one ray for each wheel. This file casts the rays,
## moves the body and looks after seats, controls and the engine.

signal seated(player: Node3D, seat: int)
signal left(player: Node3D, seat: int)
## A person or zombie was knocked aside. The map decides what that does to them.
signal bumped(body: Node3D, speed: float)
signal crashed(speed: float)
signal brushed(body: Node3D, speed: float)  # As bumped, by one that is driven in another game.

const Aim := preload("res://scripts/aim_use.gd")
const Profiles := preload("res://scripts/vehicles/vehicle_profiles.gd")
const Physics := preload("res://scripts/vehicles/vehicle_physics.gd")
const Model := preload("res://scripts/vehicles/vehicle_model.gd")
const MODELS := {
	"dune_buggy": preload("res://scripts/vehicles/buggy_model.gd"),
	"pickup_truck": preload("res://scripts/vehicles/pickup_model.gd"),
	"muscle_car": preload("res://scripts/vehicles/muscle_model.gd"),
	"dirt_bike": preload("res://scripts/vehicles/dirt_bike_model.gd"),
}
const NOSE_ROUND := 0.5  # How far a wall that is leant on turns the nose away.
const SETTLE := 0.34  # Seconds for the hands and feet to find the wheel and the pedals.
const HOP := 4.0  # Metres. From further off the body is simply there.
const View := preload("res://scripts/vehicles/vehicle_camera.gd")
const Hud := preload("res://scripts/vehicles/vehicle_hud.gd")
const Sound := preload("res://scripts/vehicles/vehicle_audio.gd")
const Dust := preload("res://scripts/vehicles/vehicle_dust.gd")
const Flames := preload("res://scripts/vehicles/vehicle_flames.gd")
const Stations := preload("res://scripts/radio/radio_stations.gd")
const Sync := preload("res://scripts/vehicles/vehicle_sync.gd")
const Headlights := preload("res://scripts/vehicles/vehicle_headlights.gd")
const Condition := preload("res://scripts/vehicles/vehicle_condition.gd")
const Trunk := preload("res://scripts/vehicles/vehicle_trunk.gd")
const DamageFx := preload("res://scripts/vehicles/vehicle_damage_fx.gd")
const Tires := preload("res://scripts/vehicles/vehicle_tires.gd")
const Wrench := preload("res://scripts/vehicles/vehicle_wrench.gd")
const Parts := preload("res://scripts/vehicle_gear/car_parts.gd")
const PartLook := preload("res://scripts/vehicle_gear/car_part_meshes.gd")
const Rider := preload("res://scripts/vehicles/bike_rider.gd")
const Passenger := preload("res://scripts/vehicles/passenger_combat.gd")

const MPH := 2.23694
const DRIVER := 0
const PASSENGER := 1
const GUN := 2  # Not a seat of its own: the passenger, up at the gun.
enum Engine_ { OFF, HOTWIRING, STARTING, ON }

## The default buggy's steering, for whoever plans a line for it. Each class has its own in Profiles.
const LOCK_ANGLE: float = Profiles.PROFILES["dune_buggy"]["lock"]
const TURN_GRIP := 12.0  # How hard the buggy can turn on a road, in m/s2, for whoever plans its way.
const RIM_LOCK := 1.25  # Radians at the steering wheel.
const STICK_PACE := 11.0  # How fast the steering follows a stick, which is already a hand's own movement.
const BOOST_TIME := 1.8  # Seconds from full to empty.
const BOOST_REFILL := 7.0
const BOOST_LEAST := 0.25  # It needs this much to start again.
const BOOST_REST := 0.35  # Seconds before it starts to fill again.
const BOOST_SPENT := 0.9  # The same after running it dry.
const HORN_TIME := 0.45
const BARS_SHOWN := 0.10  # Radians. Fast, a bike's bars hardly turn, so they are shown turned a little more.
const LAND_HEARD := 2.5  # Metres a second downwards before a bike's landing thuds and throws up dirt.

const HOTWIRE_TIME := 2.6
const START_TIME := 0.7
const REACH := 2.0
const STEP_OUT_SPEED := 4.0
const REST_AFTER := 0.8
const PARKED_EVERY := 0.2  # How often a vehicle that nobody uses and that stands still is looked at.
const GEAR_NAMES: Array[String] = ["1", "2", "3", "4", "5", "6"]
## What each kind of regional ground is made of. See vehicle_profiles.gd.
const SOIL := {"town_patrol": "grass", "mountain_trail": "dirt", "desert_baja": "sand", "harbor_utility": "sand"}
## Damage shows on the dashboard, as steam and smoke, and on the lamps. A wrecked engine stops
## giving power until a repair kit, a field wrench or a gas station mends it.
const DENT_FROM := 5.0  # Metres a second into something solid.
const DENT := 2.2  # Percent for each metre a second above that.
const HEALTH_LEAST := Condition.HEALTH_LEAST
const CRASH_LOST := 4.5  # m/s within 0.2 s.
const AHEAD := 0.16
const SHOT_DENT := 0.8  # Percent for each point of a bullet's damage.
const CARGO_REACH := 1.45  # How far behind the tail someone can stand and work the trunk.

## Setup, before or after adding it to the map.
var local_player: Node3D
var flat_ground := false  # As in player.gd: up is Vector3.UP, not away from the planet.
var has_key := true
## What the places it sends have over the ones in this scene. The live world's origin floats.
var frame := Vector3.ZERO
## Called with a global position, returns true on a paved road. Without it, ground in the
## group "offroad", or that WorldSfx would call grass or dirt by group, is not paved.
var is_paved: Callable
## Set by a map that picks the variant or the class itself; states from other games then leave
## it alone.
var variant_fixed := false
var class_fixed := false
## Optional. Called with a global position, returns the variant whose region's ground that is,
## for the dust and the grip. Without it the ground suits this buggy's own variant.
var ground_like: Callable
## Optional. Called with a global position, how steep it is there (0 is level) and whether is_paved
## says so, returns what a tyre stands on: one of Profiles.SURFACES. It may be slow; each wheel asks
## now and then.
var tyre_ground: Callable
## Optional. Returns how wet the roads are here, from 0 to 1.
var road_wet: Callable
## Optional. Returns true after dark, so the headlights come on for a driver who gets in.
var is_dark: Callable
## How far down the seat card sits. Leave room for a minimap above it.
var seat_card_top := 24.0

var engine := Engine_.OFF
var fuel := 100.0
var fuel_max := 100.0
var health_max := 100.0
var damage_scale := 1.0
var ram_power := 1.0
var front_keep := 1.0  # Of any damage while something takes the knocks in front.
var noise := 1.0  # How far the engine is heard, as a share of a stock one.
var parts := 0  # What is bolted on, as a build of car_parts.gd.
var own_parts := 0  # What this player bolted on. Online somebody else may have been here since.
var lights_on := false
var high_beam := false
var boost := 1.0  # What is left, from 0 to 1.
var boosting := false
var boost_wait := 0.0  # Seconds until it starts to fill again.
var health := 100.0  # Of the engine.
var tire_hp: Array[float] = []
var repair_progress := 0.0  # 0 to 1 while a field wrench is working.
var condition := Condition.new()
var trunk := Trunk.new()
## Set where someone answers the key at the tail. Without it the whole vehicle is for getting in.
var rear_is_cargo := false
var front_is_work := false  # A can or a kit in the pack is for it, so nobody gets in over the bumper.
var locked := false
var radio_on := false
## Which station, as a place in radio_stations.gd. A parked vehicle was left on one of them.
var station := 0
var hotwired := false
var key_holder := 0  # Who may still get in while it is locked.
var gear := "P"
var rpm := 0.0
var speed := 0.0  # Metres a second along the nose; negative in reverse.
var slip := 0.0  # Sideways, for skid noise.
var throttle := 0.0
var brake := 0.0
var handbrake := false
var steer := 0.0  # -1 left to 1 right.
var yaw_rate := 0.0
var wheel_heights: Array[float] = [0.0, 0.0, 0.0, 0.0]  # Above where each wheel rests.
var wheels_down := 4
var lean := Vector2.ZERO  # Of the body on its springs: nose up, and to the right.
var paved := true
var sync: Sync
var model: Model
var vehicle_class := ""
var profile: Dictionary
var body := Physics.new()
var view: View
var hud: Hud
## Someone else's game is driving; this one only follows.
var following := false
## When set, these controls are used instead of the keyboard: [throttle, brake, steer, handbrake],
## and optionally boost.
var autopilot: Array = []
## Optional. Returns bodies the buggy should strike even when they do not share its collision layer.
var hunt: Callable

var _sound: Sound
var _dust := Dust.new()
var _flames := Flames.new()
var _seats: Array[Dictionary] = [{}, {}]
var _spins: Array[float] = [0.0, 0.0, 0.0, 0.0]
var _drift := 0.0
var _engine_left := 0.0
var _rest := 0.0
var _coast := false
var _bob := 0.0
var _lost := Vector3.ZERO  # Movement too small for a position this far from the origin.
var _hull: Array[CollisionShape3D] = []
var _before := Transform3D.IDENTITY
var _now := Transform3D.IDENTITY
var _clock := 0.0
var _ray := PhysicsRayQueryParameters3D.new()
var _soil: Array[String] = ["", "", "", ""]  # What each wheel was last told it stands on.
var _hard: Array[bool] = [false, false, false, false]
var _spared: Dictionary = {}  # body -> seconds left before it can be hit again
var _tail_state := -1
var _parked_step := 0.0  # Time a parked vehicle has yet to live through.
var _parked_frame := 0.0
var _drawn := Transform3D()
var _boost_ready := true  # The button has been let go since the last burst.
var _horn_left := 0.0
var _horn_heard := false
var _pace_then := Vector3.ZERO  # How it went between 0.1 and 0.2 s ago, in another game.
var _pace_since := Vector3.ZERO
var _pace_wait := 0.0
var _crash_left := 0.0
var _blocked := 0  # Ticks in a row that something has held it still.
var _stalled := false  # It ran dry, and starts by itself once there is fuel.
var _damage := DamageFx.new()
var _tires := Tires.new()
var _wrench := Wrench.new()
var _wrenching := false
var _lamp_flicker := 0.0
var _hurt_miss := 0.0
var _want: Array = [0.0, 0.0, 0.0, false, false]  # The controls when nobody is at them.
var _push := Vector3.ZERO  # Smoothed acceleration in the body's own axes.
var _old_velocity := Vector3.ZERO
var _falling := 0.0  # How fast it was coming down when it was last in the air.
var _sway := Vector3.ZERO  # The body over its springs: nose up, to the left, and down.
var _sway_rate := Vector3.ZERO
var _rider := Rider.new()  # Only a bike moves its rider about.
var _glow := 0.0
var _fuel_warned := false
var _hurt_warned := false


func _init() -> void:
	sync = Sync.new()
	sync.name = "VehicleSync"
	sync.buggy = self
	set_class(Profiles.DEFAULT)


func _ready() -> void:
	add_to_group("vehicles")
	motion_mode = MOTION_MODE_FLOATING
	safe_margin = 0.015
	wall_min_slide_angle = 0.0
	collision_layer = 1
	collision_mask = 1
	_ray.collision_mask = collision_mask
	_ray.exclude = [get_rid()]
	_build_hull()
	_sound = Sound.new()
	_show_model()
	PartLook.wear(self, parts)
	add_child(sync)
	var headlights := Headlights.new()
	headlights.buggy = self
	add_child(headlights)
	var late := Late.new()
	late.buggy = self
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(late)
	settle()


func _exit_tree() -> void:
	for i in 2:
		_release(i)


## Starts again from where it stands now. This happens by itself when a map moves the buggy.
func settle() -> void:
	_before = global_transform.orthonormalized()
	_now = _before
	_rest = 0.0
	velocity = Vector3.ZERO
	body.rest()
	wheel_heights.fill(0.0)
	lean = Vector2.ZERO
	yaw_rate = 0.0
	_lost = Vector3.ZERO
	_push = Vector3.ZERO
	_old_velocity = Vector3.ZERO
	_falling = 0.0
	_sway = Vector3.ZERO
	_sway_rate = Vector3.ZERO
	_rider.rest()
	model.global_transform = _now


## The floating origin moved. The same drive goes on, at the same speed, somewhere else.
func shift_world(by: Vector3) -> void:
	global_position += by
	_before.origin += by
	_now.origin += by
	model.global_position += by
	force_update_transform()
	for i in 2:
		var who := occupant(i)
		if who:
			who.global_transform = _seat_place(i)
			who.force_update_transform()


## Dusk and dawn work the switch. After that it is the driver's again.
func set_lights(on: bool) -> void:
	if lights_on == on:
		return
	lights_on = on
	high_beam = false
	model.show_lights(on, false)
	_tail_state = -1


func set_variant(wanted: String) -> void:
	model.dress(wanted)


## Turns it into another class, with its own shape, seats and handling. Unknown names are refused.
func set_class(kind: String) -> bool:
	if not Profiles.known(kind):
		return false
	if kind == vehicle_class:
		return true
	for i in 2:
		if not _seats[i].is_empty():
			_release(i, _way_out(occupant(i), i) if occupant(i) and is_inside_tree() else Vector3.INF)
	vehicle_class = kind
	profile = Profiles.of(kind)
	body.setup(kind)
	_reset_tires()
	var old := model
	model = MODELS[kind].new()
	model.kind = kind
	if old:
		model.variant = old.variant
		if view:
			view.queue_free()
			view = null
		for part: Node3D in [_sound, _dust, _flames, _damage, _tires, _wrench]:
			if part and part.get_parent():
				part.get_parent().remove_child(part)
	if is_node_ready():
		_build_hull()
		_show_model()
		_tail_state = -1
		settle()
	fit_own(own_parts)
	if old:
		if old.is_inside_tree():
			old.queue_free()
		else:
			old.free()
	return true


## The name for the screen.
func class_title() -> String:
	return profile["title"]


func seat_count() -> int:
	return profile["seats"]


func _build_hull() -> void:
	for shape in _hull:
		shape.queue_free()
	_hull.clear()
	for part: Array in profile["hull"]:
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = part[0]
		shape.shape = box
		shape.position = part[1]
		add_child(shape)
		_hull.append(shape)


func _show_model() -> void:
	# The looks move on their own between physics steps, so driving is smooth at any frame rate.
	model.top_level = true
	add_child(model)
	_sound.position = Vector3(0, 0.8, 0.8)
	model.add_child(_sound)
	model.add_child(_dust)
	model.hub.add_child(_flames)
	_flames.fit(profile["exhausts"], profile["flame"])
	_damage.position = profile["engine_at"]
	model.hub.add_child(_damage)
	_tires.setup(body.count)
	model.add_child(_tires)
	model.add_child(_wrench)


## Which region's ground is under the wheels.
func ground_kind() -> String:
	return str(ground_like.call(global_position)) if ground_like.is_valid() else model.variant


func drifting() -> bool:
	return _drift > 0.35 and absf(slip) > 1.5 and grounded()


## How hard everyone on board is thrown, in m/s2 along the body's own axes.
func shove() -> Vector3:
	return _push


## How far the tail has let go, from 0 to 1.
func drift_amount() -> float:
	return _drift


func gear_count() -> int:
	return (profile["gears"] as Array).size()


## Asked for now, the boost would start.
func boost_ready() -> bool:
	return boost >= BOOST_LEAST and boost_wait <= 0.0


## At least half of the wheels carry weight.
func grounded() -> bool:
	return wheels_down * 2 >= body.count


# Seats

func occupant(seat: int) -> Node3D:
	var who: Variant = _seats[seat].get("player")
	return who if is_instance_valid(who) else null


func seat_of(player: Node3D) -> int:
	for i in 2:
		if player != null and occupant(i) == player:
			return i
	return -1


## Whoever is playing on this computer, if they are on board.
func local_seat() -> int:
	if _seats[0].is_empty() and _seats[1].is_empty():
		return -1  # Most vehicles stand empty, and this is asked of all of them many times a frame.
	for i in 2:
		if _seats[i].get("local", false) and occupant(i):
			return i
	return -1


func seat_free(seat: int) -> bool:
	return seat >= 0 and seat < seat_count() and occupant(seat) == null and int(_seats[seat].get("id", 0)) == 0


func can_enter(player: Node3D, seat: int) -> bool:
	if seat == GUN:
		seat = PASSENGER if model.mount else -1
	if player == null or not seat_free(seat) or seat_of(player) >= 0:
		return false
	if player.get("dying") == true:
		return false
	return not locked or key_holder == sync.id_of(player)


## Sits a player down. Seat 0 drives and seat 1 rides. GUN is seat 1 too, up at the gun. Returns
## false if they cannot.
func enter_seat(player: Node3D, seat_index: int) -> bool:
	if not can_enter(player, seat_index):
		return false
	if seat_index == GUN:
		return enter_seat(player, PASSENGER) and man_gun(player)
	_take(player, seat_index, sync.id_of(player))
	if _seats[seat_index]["local"]:
		sync.sat_down(seat_index)
	return true


## Lets a player out beside their seat. Returns false if they were not on board.
func exit_vehicle(player: Node3D) -> bool:
	var seat := seat_of(player)
	if seat < 0:
		return false
	var spot := _way_out(player, seat)
	var mine: bool = _seats[seat]["local"]
	_release(seat, spot)
	if mine:
		sync.got_up()
	return true


## Whoever works the gun, or null.
func gunner() -> Node3D:
	return occupant(PASSENGER) if _seats[PASSENGER].get("post", false) else null


## The local player stands up to the gun. From the wheel they go across first, if nobody rides.
func man_gun(player: Node3D) -> bool:
	if model.mount == null or gunner() != null or seat_of(player) < 0:
		return false
	if seat_of(player) == DRIVER and not swap_seat(player):
		return false
	var record := _seats[PASSENGER]
	if not record.get("local", false):
		return false
	_stow(player, record)
	_stand_up(player, record)
	view.stand(true)
	hud.show_seat(GUN)
	return true


## And sits down again.
func leave_gun(player: Node3D) -> void:
	if gunner() != player or player == null:
		return
	var record := _seats[PASSENGER]
	_sit_down(record)
	_pose_player(player, PASSENGER)
	if record.get("local", false):
		Passenger.hold_weapon(player, String(record.get("weapon", "")))
		view.stand(false)
		hud.show_seat(PASSENGER)


func _stand_up(player: Node3D, record: Dictionary) -> void:
	record["post"] = true
	model.mount.take(player, bool(record.get("local", false)))
	_pose_player(player, PASSENGER)
	_wake()


func _sit_down(record: Dictionary) -> void:
	if record.get("post", false):
		record["post"] = false
		model.mount.let_go()


## What another player's own state says: at the gun or not, and where it points.
func _follow_gunner(delta: float) -> void:
	var record := _seats[PASSENGER]
	var who := occupant(PASSENGER)
	if who == null or record.get("local", false) or not who.has_method("at_gun"):
		return
	who.tick_seated()
	var said: Array = who.at_gun()
	if said.is_empty() == bool(record.get("post", false)):
		if said.is_empty():
			_sit_down(record)
			_pose_player(who, PASSENGER)
		else:
			_stand_up(who, record)
	if not said.is_empty():
		model.mount.follow(said[0], said[1], delta)
		var into := float(said[2])
		model.mount.reloading = (1.0 - into) * float(model.mount.gun["reload"]) if into > 0.0 else 0.0


## Moves a player to the other seat, if it is empty.
func swap_seat(player: Node3D) -> bool:
	var from := seat_of(player)
	if from < 0 or not seat_free(1 - from):
		return false
	var record := _seats[from]
	if record.get("post", false):
		_sit_down(record)
		if view and record["local"]:
			view.stand(false)
	_seats[from] = {}
	_seats[1 - from] = record
	if from == DRIVER:
		_coast = true
		_stop_working_ignition()
	_wake()
	_pose_player(player, 1 - from)
	_apply_seat_role(player, 1 - from, record)
	if record["local"]:
		view.seat = 1 - from
		view.driving = from != DRIVER
		sync.sat_down(1 - from)
		hud.show_seat(1 - from)
	left.emit(player, from)
	seated.emit(player, 1 - from)
	return true


## Drivers stay locked and unarmed. Passengers keep the gun and can fire from the window.
func _apply_seat_role(player: Node3D, seat: int, record: Dictionary) -> void:
	if Passenger.is_passenger(seat):
		Passenger.hold_weapon(player, String(record.get("weapon", "")))
		Passenger.arm(player, self)
		record["passenger"] = true
	else:
		_stow(player, record)
		Passenger.lock_driver(player)
		record["passenger"] = false


## Their gun goes away. It is the one they get back, also when they picked another since they got in.
func _stow(player: Node3D, record: Dictionary) -> void:
	var held := Passenger.holster(player)
	if held != "":
		record["weapon"] = held


func _take(player: Node3D, seat: int, id: int) -> void:
	var is_local := sync.is_local(player)
	var record := {"player": player, "id": id, "local": is_local, "layer": 0, "mask": 0, "weapon": "", "was_locked": false, "interp": player.physics_interpolation_mode}
	# Vehicles interpolate their own model in _process; disabling interpolation on the seated player
	# avoids a 1-tick interpolation phase fight that twitches and clips the character at high speed.
	player.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	player.reset_physics_interpolation()
	if player is CollisionObject3D:
		record["layer"] = player.collision_layer
		record["mask"] = player.collision_mask
		player.collision_layer = 0
		player.collision_mask = 0
	if player is CharacterBody3D:
		player.velocity = Vector3.ZERO
	record["weapon"] = String(player.get("weapon")) if player.get("weapon") != null else ""
	if player.get("match_controls_locked") != null:
		record["was_locked"] = player.match_controls_locked
	if Passenger.is_passenger(seat):
		Passenger.hold_weapon(player, record["weapon"])
		Passenger.arm(player, self)
		record["passenger"] = true
		if not is_local:
			player.set_process(false)
	else:
		Passenger.holster(player)
		if player.get("match_controls_locked") != null:
			player.match_controls_locked = true
		# The local player walks in physics steps; a remote one follows its messages every frame, and
		# its own physics step sees to it that the body is still posed in the seat.
		if is_local:
			player.set_physics_process(false)
		else:
			player.set_process(false)
		record["passenger"] = false
	for stale: String in ["net_speed", "net_sprinting", "net_tactical", "net_crouching", "net_raising"]:
		if player.get(stale) != null:
			player.set(stale, 0.0 if stale == "net_speed" else false)
	_seats[seat] = record
	_wake()
	if seat == DRIVER:
		_coast = false
	_pose_player(player, seat)
	if is_local:
		_open_view(player, seat)
	seated.emit(player, seat)


func _release(seat: int, spot := Vector3.INF) -> void:
	var record := _seats[seat]
	_seats[seat] = {}
	if seat == DRIVER:
		_coast = false
		_stop_working_ignition()
	if record.is_empty():
		return
	_wake()
	_sit_down(record)
	if record.get("local", false):
		_close_view()
	var who: Variant = record.get("player")
	if not is_instance_valid(who):
		return
	var player: Node3D = who
	Passenger.disarm(player)
	player.physics_interpolation_mode = int(record.get("interp", Node.PHYSICS_INTERPOLATION_MODE_INHERIT))
	player.set_physics_process(true)
	player.set_process(true)
	if player.get("match_controls_locked") != null:
		player.match_controls_locked = record["was_locked"]
	if spot.is_finite() and player.is_inside_tree():
		player.global_position = spot
		if player is CharacterBody3D:
			player.velocity = Vector3.ZERO
		Boot.face_direction(player, up_way(), -global_basis.z)
		player.force_update_transform()
		player.reset_physics_interpolation()
	if player is CollisionObject3D:
		player.collision_layer = record["layer"]
		player.collision_mask = record["mask"]
		if player is PhysicsBody3D and player.is_inside_tree() and is_inside_tree():
			_spare(player)
	var human: Variant = player.get("humanoid")
	if is_instance_valid(human):
		human.visible = true
		human.transform = Transform3D.IDENTITY
		human.pose_clip = ""
		human.force_clip("Idle_Loop", 0.0)
	if player.get("weapon") is String and player.get("weapon") == "" and String(record["weapon"]) != "" and player.has_method("_set_weapon"):
		player._set_weapon(record["weapon"])
	if record["local"]:
		View.hand_back(player, -global_basis.z)
	left.emit(player, seat)


## Somewhere beside the buggy with room to stand.
func _way_out(player: Node3D, seat: int) -> Vector3:
	var up := up_way()
	var person := CapsuleShape3D.new()
	person.radius = 0.32
	person.height = 1.7
	var room := PhysicsShapeQueryParameters3D.new()
	room.shape = person
	room.collision_mask = 1
	room.exclude = [get_rid(), player.get_rid()] if player is CollisionObject3D else [get_rid()]
	var space := get_world_3d().direct_space_state
	var side := -1.0 if seat == DRIVER else 1.0
	var out: float = profile["door"]
	var nose: float = profile["nose"]
	var tail: float = profile["tail"]
	for spot: Vector3 in [
		Vector3(side * out, 0, 0.1), Vector3(-side * out, 0, 0.1), Vector3(side * out, 0, 1.2),
		Vector3(-side * out, 0, 1.2), Vector3(side * (out + 0.45), 0, -0.8), Vector3(-side * (out + 0.45), 0, -0.8),
		Vector3(0, 0, tail + 0.7), Vector3(0, 0, -nose - 0.65), Vector3(side * (out + 0.85), 0, 0.4), Vector3(0, 0, tail + 1.6),
	]:
		var at := global_transform * spot
		var down := PhysicsRayQueryParameters3D.create(at + up * 1.6, at - up * 2.5, 1, room.exclude)
		var ground := space.intersect_ray(down)
		if ground.is_empty():
			continue
		at = ground["position"] + up * 0.06
		room.transform = Transform3D(global_basis, at + up * 0.95)
		# Something solid between the seat and the spot, such as a wall, rules it out.
		var way := PhysicsRayQueryParameters3D.create(global_position + global_basis.y * 1.2, at + up * 1.0, 1, room.exclude)
		if space.intersect_shape(room, 1).is_empty() and space.intersect_ray(way).is_empty():
			return at
	return global_position + up * 2.1


# The dashboard

## What the dashboard menu offers right now. Each row is [action, title, choice, usable].
func dash_options(seat: int) -> Array[Array]:
	var ignition := "Turn On"
	if engine == Engine_.ON:
		ignition = "Turn Off"
	elif engine == Engine_.STARTING:
		ignition = "Starting"
	elif engine == Engine_.HOTWIRING:
		ignition = "Hotwiring"
	elif not has_key and not hotwired:
		ignition = "Hotwire"
	return [
		["ignition", "Ignition", ignition if seat == DRIVER else "Driver only", seat == DRIVER and engine in [Engine_.OFF, Engine_.ON]],
		["lights", "Headlights", "Turn Off" if lights_on else "Turn On", true],
		["lock", "Doors", "Unlock Doors" if locked else "Lock Doors", true] if seat_count() > 1 else ["lock", "Fork Lock", "Unlock" if locked else "Lock", true],
		["radio", "Radio", "Turn Off" if radio_on else "Turn On", true],
		["tune%d" % (posmod(station + 1, Stations.LIST.size()) if radio_on else station), "Station", Stations.label(station), true],
	]


## Works one of the dashboard controls. Returns a short note to show, or "".
func use_dash(action: String, player: Node3D) -> String:
	var seat := seat_of(player)
	if seat < 0:
		return ""
	if following and action != "ignition":
		sync.ask(action)
		return ""
	return work(action, sync.id_of(player))


## The song on the radio and who made it, or nothing while it is off.
func now_playing() -> Array[String]:
	var nothing: Array[String] = []
	return _sound.radio.now_playing() if radio_on and _sound.radio.is_on() else nothing


## The control itself, for whoever runs this buggy.
func work(action: String, who: int) -> String:
	_wake()
	match action:
		"ignition":
			if engine == Engine_.ON:
				engine = Engine_.OFF
				_sound.click()
				return "ENGINE OFF"
			if engine != Engine_.OFF:
				return ""
			if fuel <= 0.0:
				_sound.click()
				return "OUT OF FUEL"
			if has_key or hotwired:
				engine = Engine_.STARTING
				_engine_left = START_TIME
				_sound.crank()
			else:
				engine = Engine_.HOTWIRING
				_engine_left = HOTWIRE_TIME
		"lights":
			lights_on = not lights_on
			high_beam = false
			_sound.click()
		"lock":
			locked = not locked
			# Whoever locks it can get back in.
			key_holder = who if locked else 0
			_sound.latch()
			var what := "DOORS" if seat_count() > 1 else "FORKS"
			return what + (" LOCKED" if locked else " UNLOCKED")
		"radio":
			radio_on = not radio_on
			_sound.click()
		_:
			if action.begins_with("tune") and Stations.known(int(action.substr(4))):
				station = int(action.substr(4))
				radio_on = true
				_sound.click()
	return ""


## The light key: low beam, high beam, off. A passenger can only turn them on and off.
func cycle_lights(player: Node3D) -> void:
	if following or not lights_on or high_beam:
		use_dash("lights", player)
	elif seat_of(player) >= 0:
		high_beam = true
		_sound.click()


## Sounds the horn, here and in every game that follows this one.
func honk() -> void:
	if following or _horn_left > 0.0:
		return
	_wake()
	_horn_left = HORN_TIME
	_sound.honk()


func hotwire_progress() -> float:
	return 1.0 - _engine_left / HOTWIRE_TIME if engine == Engine_.HOTWIRING else 0.0


func refuel(percent: float) -> void:
	add_fuel(percent)


# Fuel, wear and the trunk

func get_fuel_pct() -> float:
	return fuel


## Pours in some percent of a tank. Returns how much went in.
func add_fuel(amount: float) -> float:
	var had := fuel
	fuel = clampf(fuel + maxf(0.0, amount), 0.0, fuel_max)
	if not is_fuel_low():
		_fuel_warned = false
	if fuel > 0.0 and _stalled and not following:
		_stalled = false
		if engine == Engine_.OFF and occupant(DRIVER):
			work("ignition", int(_seats[DRIVER].get("id", 0)))
	return fuel - had


func is_fuel_full() -> bool:
	return fuel >= fuel_max - (100.0 - Condition.FULL)


func is_fuel_empty() -> bool:
	return fuel <= 0.0


func is_fuel_low() -> bool:
	return fuel < Condition.LOW * fuel_max / 100.0


func get_engine_health_pct() -> float:
	return health


## Percent of engine health. No single hit takes more than Condition.HIT_MOST.
func apply_vehicle_damage(amount: float) -> void:
	if not following:
		health = Condition.worn(health, amount * damage_scale * (front_keep if _goes_ahead() else 1.0))
		_warn_care()
		if Condition.dead(health):
			_kill_engine()


func repair_vehicle(amount: float) -> float:
	var had := health
	health = clampf(health + maxf(0.0, amount) * SkillTrees.modifier("repair_mult"), 0.0, health_max)
	if health >= Condition.SMOKES:
		_hurt_warned = false
	_mend_tires()
	if _stalled and health > Condition.DEAD and fuel > 0.0 and occupant(DRIVER) != null:
		engine = Engine_.ON
		_stalled = false
	return health - had


## Whether duct tape has anything to hold here: a flat tire or a leaking tank.
func tape_helps() -> bool:
	return _tires.any() or health < Condition.TAPE_MOST - 3.0  # Others know it to a seventh.


## One flat tire, or with none the engine and its tank. Says which: "tire" or "leak".
func tape_up() -> String:
	if _tires.any():
		var flat := _tires.mask()
		_tires.apply_mask(flat & (flat - 1))
		for i in tire_hp.size():
			if flat & 1 << i and not _tires.popped[i]:
				tire_hp[i] = Tires.TAPED_HP
		_fit_tires()
		return "tire"
	health = maxf(health, minf(Condition.TAPE_MOST, health + Condition.TAPE))
	return "leak"


## A bullet that met the bodywork. `at` is the world hit, used to pick a tyre.
func shot_hit(amount: float, at: Vector3 = Vector3.INF) -> void:
	apply_vehicle_damage(amount * SHOT_DENT)
	if at.is_finite():
		hurt_tire_at(at, amount * Tires.SHOT)


## A blast near the body. Nearby tyres take the worst of it.
func blast_hit(amount: float, at: Vector3) -> void:
	apply_vehicle_damage(amount)
	if following:
		return
	for i in body.count:
		var gap := _wheel_world(i).distance_to(at)
		if gap < 2.4:
			hurt_tire(i, Tires.BLAST * (1.0 - gap / 2.4) + amount * 0.35)


func hurt_tire_at(at: Vector3, amount: float) -> void:
	var best := -1
	var least := 0.52
	for i in body.count:
		var gap := _wheel_world(i).distance_to(at)
		if gap < least:
			least = gap
			best = i
	if best >= 0:
		hurt_tire(best, amount)


func hurt_tire(index: int, amount: float) -> void:
	if following or index < 0 or index >= tire_hp.size() or _tires.popped[index]:
		return
	tire_hp[index] = maxf(0.0, tire_hp[index] - maxf(0.0, amount))
	if tire_hp[index] <= 0.0:
		_pop_tire(index)


func tires_mask() -> int:
	return _tires.mask()


## The flat ones in the low four bits, and in the next four those that hold by a strip of tape.
func tires_told() -> int:
	var bits := _tires.mask()
	for i in tire_hp.size():
		if not _tires.popped[i] and tire_hp[i] <= Tires.TAPED_HP:
			bits |= 16 << i
	return bits


func apply_tires_mask(bits: int) -> void:
	_tires.apply_mask(bits & 15)
	for i in tire_hp.size():
		tire_hp[i] = 0.0 if _tires.popped[i] else (Tires.TAPED_HP if bits & 16 << i else Tires.TIRE_HP)
	_fit_tires()


func needs_care() -> bool:
	return health < Condition.FULL or _tires.any()


## True when the player aims at a hurt hood or a flat tire, so E mends instead of boarding.
func care_first(player: Node3D) -> bool:
	if player == null or not needs_care():
		return false
	var look := Aim.at_craft(self, player)
	if look == null:
		return false
	var spot: Vector3 = look.spot_in(global_transform)
	if _is_rear(spot):
		return false
	if health < Condition.FULL and spot.z < -float(profile["nose"]) * 0.45:
		return true
	for i in body.count:
		if _tires.popped[i] and look.spot.distance_to(_wheel_world(i)) < 0.75:
			return true
	return not seat_free(DRIVER) and (seat_count() < 2 or not seat_free(PASSENGER))


func _is_rear(spot: Vector3) -> bool:
	return spot.z > float(profile["tail"]) - 0.35


## The trunk is what this player aims at.
func aims_cargo(player: Node3D) -> bool:
	var look := Aim.at_craft(self, player)
	return look != null and _is_rear(look.spot_in(global_transform))


## Hold-to-mend with a field wrench. Returns 0 to 1 progress. Dedicated servers apply the finish.
func field_repair_step(delta: float) -> float:
	if following or not needs_care():
		repair_progress = 0.0
		_wrenching = false
		return 0.0
	_wrenching = true
	repair_progress = minf(1.0, repair_progress + delta / 2.8)
	health = minf(health_max, health + delta * 28.0 * SkillTrees.modifier("repair_mult"))
	if health >= Condition.SMOKES:
		_hurt_warned = false
	if repair_progress >= 1.0:
		health = health_max
		_mend_tires()
		repair_progress = 0.0
		_wrenching = false
		return 1.0
	if health >= Condition.FULL and _tires.any() and repair_progress > 0.55:
		_mend_tires()
	return repair_progress


func stop_field_repair() -> void:
	_wrenching = false
	repair_progress = 0.0


func status_label() -> String:
	if _tires.any():
		return "FLAT TIRE"
	return condition.status(fuel, health, limps())


## How far someone stands from the bodywork, on the level.
func hull_gap(player: Node3D) -> float:
	var spot := global_transform.affine_inverse() * player.global_position
	if absf(spot.y) > 1.8:
		return INF
	var out := Vector2(absf(spot.x) - float(profile["half_width"]), maxf(spot.z - float(profile["tail"]), -spot.z - float(profile["nose"])))
	return out.max(Vector2.ZERO).length()


## Where a can is held to fill it: beside the back wheel, on the driver's side.
func filler_place() -> Transform3D:
	return global_transform * Transform3D(Basis.IDENTITY, Vector3(-float(profile["half_width"]) - 0.16, 1.12, float(profile["tail"]) * 0.55))


func _stop_working_ignition() -> void:
	if engine in [Engine_.HOTWIRING, Engine_.STARTING]:
		engine = Engine_.OFF


func _tick_engine(delta: float) -> void:
	if engine in [Engine_.HOTWIRING, Engine_.STARTING]:
		_engine_left -= delta
		if _engine_left <= 0.0:
			if engine == Engine_.HOTWIRING:
				hotwired = true
				engine = Engine_.STARTING
				_engine_left = START_TIME
				_sound.crank()
			else:
				engine = Engine_.ON
	elif engine == Engine_.ON:
		# Left running with nobody at the wheel, it costs nothing.
		if occupant(DRIVER) != null or not autopilot.is_empty():
			fuel = maxf(0.0, fuel - Condition.burn(profile, throttle, boosting) * delta / maxf(SkillTrees.modifier("fuel_economy_mult"), 0.05))
			if health < Condition.BURNS:
				fuel = maxf(0.0, fuel - Condition.LEAKS * delta)
				_damage.leak(delta)
			_miss(delta)
			_warn_care()
			if Condition.dead(health) or health < Condition.BURNS:
				_miss_hurt(delta)
		if fuel <= 0.0:
			engine = Engine_.OFF
			_stalled = true
			condition.rest()
			_damage.cough()
			if hud and local_seat() >= 0:
				hud.note("OUT OF FUEL")
		elif Condition.dead(health) and not limps():
			_kill_engine()
			if hud and local_seat() >= 0:
				hud.note("ENGINE DEAD")
	else:
		condition.rest()
		if _stalled and health > Condition.DEAD and fuel > 0.0 and occupant(DRIVER) != null:
			engine = Engine_.ON
			_stalled = false


## Short of fuel, the engine drops a beat. Every game that sees the vehicle works out its own.
func _miss(delta: float) -> void:
	if condition.tick(delta, fuel):
		_damage.cough()


# Sharing

func get_network_state() -> Dictionary:
	var flags := 0
	var bits: Array[bool] = [lights_on, locked, radio_on, hotwired, has_key, brake > 0.05, handbrake, paved]
	for i in bits.size():
		flags |= int(bits[i]) << i
	var state := {
		"v": Sync.VERSION,
		"p": Sync.pack(global_position + frame, 0.001), "q": Sync.pack_turn(global_basis), "l": Sync.pack(velocity, 0.01),
		"st": snappedf(steer, 0.01), "th": snappedf(throttle, 0.01), "g": "4" if gear in ["5", "6"] else gear, "r": roundi(rpm),
		"e": engine, "f": snappedf(fuel, 0.1), "b": flags,
		"k": key_holder, "o": [int(_seats[0].get("id", 0)), int(_seats[1].get("id", 0))],
	}
	var extra := Sync.HORN * int(_horn_left > 0.0) + Sync.BOOST * int(boosting) + Sync.HIGH_BEAM * int(high_beam)
	extra += Sync.FIFTH * int(gear == "5") + Sync.SIXTH * int(gear == "6") + (ceili((100.0 - health) * 0.07 - 0.001) << Sync.DAMAGE_SHIFT)
	if extra != 0:
		state["x"] = extra
	if radio_on:
		state["s"] = station
	var tires := tires_told()
	if tires != 0:
		state["t"] = tires
	if not variant_fixed:
		state["w"] = Sync.VARIANTS.find(model.variant)
	if not class_fixed:
		state["c"] = Profiles.index_of(vehicle_class)
	if parts != 0:
		state["m"] = parts
	return state


## Follows a state from another game. Anything malformed is refused and changes nothing.
func apply_network_state(state: Dictionary) -> bool:
	var clean := Sync.checked(state)
	if clean.is_empty():
		return false
	if not class_fixed and clean.has("c"):
		set_class(Profiles.CLASSES[clean["c"]])
	# The driver keeps the wheel when the server repeats a state that still seats them.
	following = not (local_seat() == DRIVER and int(clean["o"][0]) == sync.my_id()) and not sync.is_hauling()
	_rest = 0.0
	if clean["e"] != engine and clean["e"] == Engine_.STARTING:
		_sound.crank()
	engine = clean["e"]
	fuel = clampf(float(clean["f"]), 0.0, fuel_max)
	key_holder = clean["k"]
	lights_on = clean["b"][0]
	locked = clean["b"][1]
	radio_on = clean["b"][2]
	station = int(clean.get("s", station))
	hotwired = clean["b"][3]
	has_key = clean["b"][4]
	brake = float(clean["b"][5])
	handbrake = clean["b"][6]
	paved = clean["b"][7]
	gear = clean["g"]
	rpm = clean["r"]
	throttle = clean["th"]
	steer = clean["st"]
	if following:
		_hear_extra(int(clean.get("x", 0)) if clean["o"][0] != 0 else int(clean.get("x", 0)) & (Sync.HIGH_BEAM | Sync.DAMAGE))
		# Somebody at the wheel says what is on it. Parked, this player's own parts are there as well.
		var told := int(clean.get("m", 0))
		wear(told if clean["o"][0] != 0 else Parts.over(told, own_parts))
		apply_tires_mask(int(clean.get("t", 0)))
	high_beam = high_beam and lights_on
	if not variant_fixed and clean.has("w") and Sync.VARIANTS[clean["w"]] != model.variant:
		set_variant(Sync.VARIANTS[clean["w"]])
	sync.place(clean)
	_match_seats(clean["o"])
	return true


func _hear_extra(bits: int) -> void:
	var horn := bits & Sync.HORN != 0
	if horn and not _horn_heard:
		_sound.honk()
	_horn_heard = horn
	boosting = bits & Sync.BOOST != 0
	high_beam = bits & Sync.HIGH_BEAM != 0
	health = 100.0 - ((bits & Sync.DAMAGE) >> Sync.DAMAGE_SHIFT) / 0.07
	if gear == "4" and bits & (Sync.FIFTH | Sync.SIXTH) != 0:
		gear = "5" if bits & Sync.FIFTH != 0 else "6"


## This game takes the wheel from here on.
func take_over() -> void:
	if following:
		following = false
		wear(Parts.over(own_parts, parts))
		boosting = false
		body.gear = clampi(int(gear), 1, gear_count()) if gear.is_valid_int() else 1
		body.rpm = rpm
		body.spin = Vector3.ZERO
		_wake()


## Seats remote players as the driving game says. The local player's own seat is settled in
## vehicle_sync.gd, because their own game hears about it last.
func _match_seats(ids: Array) -> void:
	for i in 2:
		var record := _seats[i]
		var has := int(record.get("id", 0))
		if record.get("local", false) or has == ids[i]:
			continue
		if has != 0:
			var who := occupant(i)
			_release(i, _way_out(who, i) if who else Vector3.INF)
		if ids[i] != 0 and ids[i] != sync.my_id():
			var who := sync.body(ids[i])
			if who:
				if seat_of(who) >= 0:
					_release(seat_of(who))
				_take(who, i, ids[i])


# Driving

func up_way() -> Vector3:
	return Vector3.UP if flat_ground else Boot.surface_up(global_position)


func top_speed_share() -> float:
	return clampf(absf(speed) / float(profile["top_speed"]), 0.0, 1.0)


func _wake() -> void:
	_rest = 0.0


## Empty, switched off and standing still. Nothing about it changes by itself, so it is looked
## at a few times a second. Taking a seat, a push, a shift of the origin or news of it moving
## ends this in the same step.
func is_parked() -> bool:
	if not _seats[0].is_empty() or not _seats[1].is_empty() or not autopilot.is_empty() or _coast:
		return false
	if engine != Engine_.OFF or _horn_left > 0.0 or _crash_left > 0.0 or not _spared.is_empty():
		return false
	if following:
		return velocity.length_squared() < 0.0001 and sync.stands_still()
	return _rest > REST_AFTER and global_position.distance_squared_to(_now.origin) <= 0.01


func _physics_process(delta: float) -> void:
	if is_parked():
		_parked_step += delta
		if _parked_step < PARKED_EVERY:
			return
		delta = _parked_step
	_parked_step = 0.0
	_clock += delta
	_horn_left = maxf(0.0, _horn_left - delta)
	_crash_left = maxf(0.0, _crash_left - delta)
	for i in 2:
		var who: Variant = _seats[i].get("player")
		if _seats[i].is_empty():
			continue
		if not is_instance_valid(who):
			_release(i)
		elif who.get("dying") == true:
			exit_vehicle(who)
		elif who.get("hurt_flash") != null:
			# Their own walking step normally fades this.
			who.hurt_flash = maxf(0.0, who.hurt_flash - delta)
		if is_instance_valid(who) and who.get("hit_marker") != null:
			who.hit_marker = maxf(0.0, float(who.hit_marker) - delta)
	_tick_spared(delta)
	if not following and global_position.distance_squared_to(_now.origin) > 0.01:
		# Stand it up on a round world before it is seen.
		if global_basis.y.dot(up_way()) < 0.9:
			Boot.align_to_up(self, up_way())
		settle()
	_before = _now
	if following:
		_follow(delta)
		_feel_push(delta)
		return
	_read_controls(delta)
	_tick_engine(delta)
	# A parked buggy costs almost nothing.
	if _rest > REST_AFTER and engine == Engine_.OFF:
		_push = Vector3.ZERO
		return
	_fit_tires()
	_drive(delta)
	_feel_push(delta)
	_strike_prey()
	_now = global_transform.orthonormalized()
	_tick_bob()
	var still := velocity.length() < 0.05 and body.spin.length() < 0.05 and throttle < 0.01 and occupant(DRIVER) == null
	_rest = _rest + delta if still else 0.0


func _read_controls(delta: float) -> void:
	var want := _want
	want[1] = 0.0
	if not autopilot.is_empty():
		want = autopilot
	elif local_seat() == DRIVER and view.controls_free():
		want = view.read_pedals()
	elif occupant(DRIVER) == null and not _coast:
		want[1] = 0.25  # Left alone, it rolls to a stop and parks.
	throttle = move_toward(throttle, want[0], delta * 6.0)
	brake = move_toward(brake, want[1], delta * 8.0)
	handbrake = want[3]
	_tick_boost(want.size() > 4 and want[4], delta)
	_turn_rim(want[2], want.size() > 5 and want[5], delta)


## A key is all or nothing, so the steering eases towards it: a tap is a small correction, and holding
## it winds the wheel on. Briskly when slow and calmly when fast; let go and it centres. A stick says
## itself how far, so that only loses its jitter.
func _turn_rim(want: float, by_stick: bool, delta: float) -> void:
	var rate := steer_follow_rate()
	if absf(want) < absf(steer) or want * steer < 0.0:
		rate *= float(profile["steer_back"])
	# Catching a slide cannot wait for the steering to come round.
	if _drift > 0.1:
		rate *= 1.0 + (1.0 if want * slip > 0.0 else 0.4) * _drift
	if by_stick:
		rate = maxf(rate, STICK_PACE)
	steer = lerpf(steer, want, 1.0 - exp(-delta * rate * (1.6 if not body.two_wheeled else 1.2)))
	steer = move_toward(steer, want, delta * rate * 0.12)


## How fast the wheel follows the keys, from the class and the speed just now.
func steer_follow_rate() -> float:
	var quick: Array = profile["steer_in"]
	var share := top_speed_share()
	# The first stretch of speed stays lively; the last third calms down faster.
	var ease := smoothstep(0.06, 0.94, share)
	ease = lerpf(ease, ease * ease, 0.35)
	return lerpf(float(quick[0]), float(quick[1]), ease)


func _tick_boost(wanted: bool, delta: float) -> void:
	var able := engine == Engine_.ON and throttle > 0.1 and speed > -0.5
	if not wanted:
		_boost_ready = true
	if boosting:
		boosting = wanted and able and boost > 0.0
	elif wanted and able and _boost_ready and boost_ready() and grounded():
		boosting = true
		_boost_ready = false
		body.spin += global_basis.x * 0.22  # The nose lifts.
		if view:
			view.kick()
	_spend_boost(delta)


func _spend_boost(delta: float) -> void:
	if boosting:
		boost = maxf(0.0, boost - delta / BOOST_TIME)
		boost_wait = BOOST_REST if boost > 0.0 else BOOST_SPENT
	elif boost_wait > 0.0:
		boost_wait = maxf(0.0, boost_wait - delta)
	else:
		boost = minf(1.0, boost + delta / BOOST_REFILL)


func _drive(delta: float) -> void:
	var up := up_way()
	var crewed := occupant(DRIVER) != null or not autopilot.is_empty()
	_feel_ground(up, delta)
	_lift_off_stops()
	if body.two_wheeled:
		_look_for_landing(up)
	var along := velocity.dot(-global_basis.z)
	body.running = engine == Engine_.ON and (not Condition.dead(health) or limps())
	body.throttle = throttle * condition.power() * (Condition.LIMP_POWER if limps() else 1.0)
	body.steer = steer
	_fit_tires()
	body.wet = float(road_wet.call()) if road_wet.is_valid() else 0.0
	body.handbrake = handbrake
	body.boosting = boosting and condition.missing <= 0.0 and not limps()
	body.ridden = crewed
	body.reversing = brake > 0.05 and along <= 0.6 and body.running and crewed and not handbrake
	body.brake = brake
	body.held = absf(along) < 0.35 and throttle < 0.05 and not body.reversing
	body.step(delta, global_basis.orthonormalized(), velocity, up)
	velocity = body.velocity
	global_basis = body.basis
	wheels_down = body.down
	_drift = body.drift
	_move(up, body.moved, delta)
	_read_motion(up)
	rpm = body.rpm
	_name_gear()
	_ease_wheels(delta)
	for i in body.count:
		_spins[i] = wrapf(_spins[i] + body.wheel_spin[i] * delta, 0.0, TAU * 20.0)


func _read_motion(up: Vector3) -> void:
	var ground := body.ground_normal(up)
	var nose := (-global_basis.z).slide(ground).normalized()
	speed = velocity.dot(nose)
	yaw_rate = -body.spin.dot(global_basis.y)
	_read_slip(nose.cross(ground))
	lean = body.balance_lean(global_basis, up) if body.two_wheeled else body.lean(global_basis, up)


## Which way the body is being thrown, and how hard it lands. Followers work it out the same way.
func _feel_push(delta: float) -> void:
	var up := up_way()
	var change := (velocity - _old_velocity) / delta
	_old_velocity = velocity
	var local := (global_basis.inverse() * change).limit_length(25.0) if grounded() else Vector3.ZERO
	_push = _push.lerp(local, 1.0 - exp(-delta * 16.0))
	if wheels_down == 0:
		_falling = maxf(0.0, -velocity.dot(up))
	elif _falling > 0.0:
		if _falling > 1.5:
			_sway_rate.z += minf(_falling, 12.0) * float(profile["sway"][4]) * 10.0
			if view:
				view.land(_falling)
			if body.two_wheeled:
				_rider.land(_falling)
				if _falling > LAND_HEARD:
					_sound.land(_falling)
					_dust.land(_falling)
		_falling = 0.0


func _dent(speed_in: float) -> void:
	apply_vehicle_damage(maxf(0.0, speed_in - DENT_FROM) * DENT)
	if speed_in >= Tires.CRASH:
		_pop_crash_tire()


## Sideways speed at the back axle, where a car that only turns has none.
func _read_slip(right: Vector3) -> void:
	var back: float = profile["wheels"][-1].z - (profile["com"] as Vector3).z
	slip = velocity.dot(right) - yaw_rate * back if grounded() else 0.0


## One ray down through each wheel finds the ground, its slope and what it is made of.
func _feel_ground(up: Vector3, delta: float) -> void:
	var space := get_world_3d().direct_space_state
	var here := global_transform
	var top := here.basis.y.normalized()
	# A falling body looks further down, so its tyres meet the ground part way through a step.
	var further := maxf(0.0, -velocity.dot(top)) * delta + 0.03
	var shake := smoothstep(2.0, 9.0, absf(speed))
	var on_road := 0
	var touching := 0
	for i in body.count:
		var wheel: Vector3 = profile["wheels"][i]
		var contact := body.contacts[i]
		var foot := Vector3(wheel.x, 0, wheel.z)
		_ray.from = here * (foot + Vector3(0, Physics.RAY_TOP, 0))
		_ray.to = here * (foot - Vector3(0, body.droop[i] + further, 0))
		var hit := space.intersect_ray(_ray)
		contact.hit = not hit.is_empty() and (hit["normal"] as Vector3).dot(up) > 0.55
		if not contact.hit:
			contact.height = -body.droop[i]
			continue
		contact.normal = hit["normal"]
		contact.surface = _surface_under(i, hit, up)
		contact.at = (hit["position"] as Vector3) - here.origin - _lost
		if shake > 0.0:
			contact.at += contact.normal * Physics.bump_at(contact.surface, hit["position"].x, hit["position"].z) * shake
		contact.height = (contact.at - here.basis * foot).dot(contact.normal) / maxf(top.dot(contact.normal), 0.3)
		touching += 1
		on_road += int(contact.surface == "asphalt")
	if touching > 0:
		paved = on_road * 2 >= touching


## In the air, where the jump will end: a bike turns its wheels to meet that slope.
func _look_for_landing(up: Vector3) -> void:
	body.landing = up
	body.landing_in = INF
	if wheels_down > 0:
		return
	# The path bends down, so look along where it will be half a second from now.
	var ahead := velocity - up * Physics.GRAVITY * 0.25
	if ahead.dot(up) >= -0.5:
		return
	_ray.from = global_position + global_basis.y.normalized() * 0.4
	_ray.to = _ray.from + ahead * 0.8
	var hit := get_world_3d().direct_space_state.intersect_ray(_ray)
	if hit.is_empty() or (hit["normal"] as Vector3).dot(up) < 0.6:
		return
	body.landing = hit["normal"]
	body.landing_in = _ray.from.distance_to(hit["position"]) / ahead.length()


## The springs are fully squashed and more: lift the body instead.
func _lift_off_stops() -> void:
	var deepest := 0.0
	for i in body.count:
		if body.contacts[i].hit:
			deepest = maxf(deepest, body.contacts[i].height + body.droop[i] - body.travel[i] - 0.10)
	if deepest <= 0.0:
		return
	var rise := global_basis.y.normalized() * deepest
	global_position += rise
	for contact in body.contacts:
		contact.at -= rise
		contact.height -= deepest
	var sink := velocity.dot(global_basis.y)
	if sink < 0.0:
		velocity -= global_basis.y * sink


## The same for one wheel. The map's own answer takes time to work out, so one wheel asks each step,
## and any that has just crossed the edge of the paving.
func _surface_under(i: int, hit: Dictionary, up: Vector3) -> String:
	if not tyre_ground.is_valid() or not is_paved.is_valid():
		return _surface_at(hit, up)
	var hard := bool(is_paved.call(hit["position"]))
	if _soil[i] == "" or hard != _hard[i] or i == Engine.get_physics_frames() % body.count:
		_hard[i] = hard
		_soil[i] = str(tyre_ground.call(hit["position"], 1.0 - (hit["normal"] as Vector3).dot(up), hard))
	return _soil[i]


## What a tyre is standing on: one of Profiles.SURFACES.
func _surface_at(hit: Dictionary, up: Vector3) -> String:
	var soft := ""
	if is_paved.is_valid():
		if bool(is_paved.call(hit["position"])):
			return "asphalt"
	else:
		var node := hit["collider"] as Node
		while node and soft == "":
			if node.is_in_group("step_grass"):
				soft = "grass"
			elif node.is_in_group("step_dirt") or node.is_in_group("offroad"):
				soft = "dirt"
			node = node.get_parent()
		if soft == "":
			return "asphalt"
		return soft
	var region := ground_kind()
	if region in ["mountain_trail", "desert_baja"] and (hit["normal"] as Vector3).dot(up) < 0.93:
		return "rock"
	return SOIL.get(region, "dirt")


func _name_gear() -> void:
	var pace := absf(speed)
	if speed < -0.3:
		gear = "R"
	elif pace < 0.6:
		gear = "D" if engine == Engine_.ON and not handbrake and occupant(DRIVER) else "P"
	else:
		gear = GEAR_NAMES[body.gear - 1]


func _ease_wheels(delta: float) -> void:
	for i in body.count:
		var droop := body.droop[i]
		var stop := body.travel[i] - droop
		var want := clampf(body.height(i), -droop, stop)
		wheel_heights[i] = lerpf(wheel_heights[i], want, 1.0 - exp(-delta * 34.0))


## World zombies sit on another layer, so the slide never sees them. Strike anyone the hunt lists.
## One that is driven elsewhere only shows it. Word of who died comes before the car is seen to get
## there, so it looks `ahead` by some seconds.
func _strike_prey(ahead := 0.0) -> void:
	if not hunt.is_valid():
		return
	var pace := velocity.length()
	if pace < 1.2:
		return
	var found: Variant = hunt.call()
	if typeof(found) != TYPE_ARRAY:
		return
	for item: Variant in found:
		var prey := item as Node3D
		if prey == null or not is_instance_valid(prey) or _spared.has(prey) or prey.get("dead") == true:
			continue
		var local: Vector3 = global_transform.affine_inverse() * prey.global_position
		if absf(local.x) > float(profile["half_width"]) + 0.44 or local.y < -0.5 or local.y > 2.3 or local.z > float(profile["tail"]) - 0.17 or local.z < -float(profile["nose"]) - 0.51 - pace * ahead:
			continue
		if following:
			_spare(prey)
			brushed.emit(prey, pace)
			continue
		bumped.emit(prey, pace)
		velocity *= float(profile["plough"])
		_spare(prey)


## A body went under the bumper: a thud, and a knock through the frame for whoever is on board.
func feel_body(pace: float) -> void:
	_sound.thud(pace)
	if view:
		view.thump(pace)
	_sway_rate.x += minf(pace, 20.0) * 0.012


## Passes through someone for a moment, so they are neither hit again nor pushed along.
func _spare(other: Node3D) -> void:
	add_collision_exception_with(other)
	_spared[other] = 1.0


## A car loses this much speed at once only against something solid. The brakes take a fifth of it.
func _hear_crash(delta: float) -> void:
	_pace_wait -= delta
	var lost := _pace_then.slide(up_way()).length() - velocity.slide(up_way()).length()
	if lost > CRASH_LOST and _crash_left <= 0.0:
		_crash_left = 1.2
		_sound.crash(lost)
		if view:
			view.jolt(lost)
		_pace_wait = 0.0
	if _pace_wait <= 0.0:
		_pace_wait = 0.1
		_pace_then = _pace_since
		_pace_since = velocity


func _tick_spared(delta: float) -> void:
	if _spared.is_empty():
		return
	for other: Variant in _spared.keys():
		_spared[other] -= delta
		if not is_instance_valid(other):
			_spared.erase(other)
		elif _spared[other] <= 0.0:
			remove_collision_exception_with(other)
			_spared.erase(other)


## Goes as far as the springs and tyres said, unless something solid is in the way.
func _move(up: Vector3, way: Vector3, delta: float) -> void:
	var intent := velocity
	var goal := way + _lost
	var from := global_position
	velocity = goal / delta
	move_and_slide()
	velocity = intent
	# At this distance from the origin a position is only kept to a couple of millimetres.
	_lost = (goal - (global_position - from)).limit_length(0.004) if get_slide_collision_count() == 0 else Vector3.ZERO
	var worst := 0.0
	for i in get_slide_collision_count():
		var hit := get_slide_collision(i)
		var normal := hit.get_normal()
		var closing := -intent.dot(normal)
		var other := hit.get_collider() as Node3D
		if other is CharacterBody3D and not other.is_in_group("vehicles"):
			if _spared.has(other):
				continue
			# People and zombies slow it down a little. They do not stop it like a wall.
			if closing > 1.0:
				bumped.emit(other, closing)
				velocity *= float(profile["plough"])
			_spare(other)
			continue
		if velocity.dot(normal) < 0.0:
			velocity = velocity.slide(normal)
		if normal.dot(up) > 0.6 or closing <= worst:
			continue
		worst = closing
		# Scrub along the wall, spring back a touch, and let the nose swing away from it.
		velocity = velocity * (1.0 - clampf(closing / 40.0, 0.0, 0.5)) + normal.slide(up) * minf(closing * 0.16, 3.0)
		var arm := hit.get_position() - global_position
		# Leant on, a wall turns a car along itself, or its tyres would hold the nose in it for good.
		var turns := 0.05 if body.two_wheeled else lerpf(NOSE_ROUND, 0.05, smoothstep(0.5, 5.0, closing))
		body.spin += up * clampf(arm.cross(normal).dot(up) * closing * turns, -1.6, 1.6)
	# Wedged between things it cannot push: it has stopped, whatever the engine wanted.
	var made := (global_position - from) / delta
	if get_slide_collision_count() > 0 and intent.length() > 2.0 and made.length() < intent.length() * 0.2:
		_blocked += 1
		if _blocked > 6:
			velocity = velocity.limit_length(made.length() + 0.5)
	else:
		_blocked = 0
	# The bounce off a wall is not another crash.
	if worst > 3.0 and (_crash_left <= 0.0 or worst > 8.0):
		_crash_left = 1.2
		_sound.crash(worst)
		_dent(worst)
		if view:
			view.jolt(worst)
		crashed.emit(worst)


## Follow someone else's driving. vehicle_sync.gd moves the body; this works out the rest.
func _follow(delta: float) -> void:
	sync.carry(delta)
	_fit_tires()
	if engine == Engine_.ON and occupant(DRIVER) != null:
		_miss(delta)
	else:
		condition.rest()
	_now = global_transform.orthonormalized()
	var turning := yaw_rate
	_feel_ground(up_way(), delta)
	wheels_down = 0
	for i in body.count:
		var squeeze := body.contacts[i].height + body.droop[i]
		body.squash[i] = maxf(0.0, squeeze)
		wheels_down += int(body.contacts[i].hit and squeeze > 0.01)
	_read_motion(up_way())
	yaw_rate = turning
	_read_slip(global_basis.x)
	_drift = lerpf(_drift, Physics.tail_out(speed, slip) if grounded() else 0.0, 1.0 - exp(-delta * 12.0))
	_spend_boost(delta)
	_ease_wheels(delta)
	for i in body.count:
		var turned := 0.0 if handbrake and i * 2 >= body.count else speed / float(profile["wheels"][i].y)
		_spins[i] = wrapf(_spins[i] + turned * delta, 0.0, TAU * 20.0)
	_tick_bob()
	if int(sync.driver()) != 0:
		_strike_prey(AHEAD)
		_hear_crash(delta)
	else:
		_pace_then = Vector3.ZERO
		_pace_since = Vector3.ZERO


## The idle of the engine through the frame.
func _tick_bob() -> void:
	_bob = sin(_clock * 71.0) * 0.0006 if engine == Engine_.ON else 0.0


# Looks

## The prompt beside an empty seat, for whoever is walking on this computer.
func _input(event: InputEvent) -> void:
	if not event.is_action_pressed("interact") or event.is_echo() or not is_instance_valid(local_player):
		return
	var seat := seat_in_reach(local_player)
	if seat < 0 or Boot.map_open or local_player.get("chat_controls_locked") == true or local_player.get("match_controls_locked") == true or local_player.get("overlay_locked") == true:
		return
	if enter_seat(local_player, seat):
		get_viewport().set_input_as_handled()
	elif locked:
		_sound.latch()
		hud.note("DOORS LOCKED")
		get_viewport().set_input_as_handled()


## The body rolls out of bends, squats under power, dives on the brakes and sinks on landing.
func _tick_sway(delta: float) -> void:
	var feel: Array = profile["sway"]
	var goal := Vector3(-_push.z * float(feel[0]), _push.x * float(feel[1]), 0.0)
	# A little extra roll with the turn, so the body sits into a bend even before the shove builds.
	goal.y += yaw_rate * absf(speed) * float(feel[1]) * 0.10
	goal = goal.limit_length(0.085)
	var h := minf(delta, 0.05) * 0.5
	for i in 2:
		_sway_rate += ((goal - _sway) * float(feel[2]) - _sway_rate * float(feel[3])) * h
		_sway += _sway_rate * h
	_sway.z = clampf(_sway.z, -0.05, 0.12)


func _hub_place() -> Transform3D:
	var turn := Basis(Vector3.RIGHT, _sway.x) * Basis(Vector3.BACK, _sway.y)
	var about := Vector3(0, (profile["wheels"][0] as Vector3).y, 0)
	return Transform3D(turn, about - turn * about + Vector3(0, _bob - _sway.z, 0))


func _process(delta: float) -> void:
	# Between two physics steps, show the place in between.
	# Lamps and paint can still be worked from outside, so those are always looked at.
	if _drawn == _now and _tail_state == _tail_now(false) and is_parked() and not needs_care() and not _wrenching:
		_parked_frame += delta
		if _parked_frame < PARKED_EVERY:
			return
		delta = _parked_frame
	_parked_frame = 0.0
	_drawn = _now
	var shown := _before.interpolate_with(_now, Engine.get_physics_interpolation_fraction())
	model.global_transform = shown
	_tick_sway(delta)
	model.hub.transform = _hub_place()
	if body.two_wheeled:
		_rider.follow(delta, model.HIPS, lean.y, absf(speed), _push.z, wheels_down == 0, not paved)
		model.rider = _rider.place
	model.pose_wheels(wheel_heights, _front_angle(), _spins, _flat_shares())
	model.pose_dash(steer * RIM_LOCK + (sin(_clock * 31.0) * 0.02 if engine == Engine_.HOTWIRING else 0.0), absf(speed) * MPH / float(profile["dial_top"]), fuel / maxf(fuel_max, 1.0))
	# Someone has to be pressing the pedal: an empty buggy holds its own brakes with the lamps out.
	var braking := (brake > 0.05 or handbrake or gear == "R") and (occupant(DRIVER) != null or not autopilot.is_empty())
	var tail := _tail_now(braking)
	if tail != _tail_state:
		_tail_state = tail
		model.show_lights(_lamps_lit(), braking, high_beam, _tails_on())
		model.show_radio(radio_on)
		model.show_ignition(has_key, hotwired)
	var press := 0.0
	if braking:
		press = 1.0 if brake > 0.55 or gear == "R" else maxf(brake, 0.8 if handbrake else 0.45)
	_glow = lerpf(_glow, press, 1.0 - exp(-delta * 16.0))
	model.pose_glow(_glow)
	model.show_parked(occupant(DRIVER) == null and absf(speed) < 1.0)
	_sound.follow(self)
	_dust.follow(self)
	_flames.follow(boosting, delta)
	_damage.follow(health, up_way(), delta)
	_tires.follow(_tire_nodes(), speed, delta)
	_wrench.follow(_wrenching, _care_point(), delta)
	_lamp_flicker += delta
	if not _seats[PASSENGER].is_empty() and model.mount:
		_follow_gunner(delta)
	for i in 2:
		var who := occupant(i)
		if who:
			who.global_transform = _seat_place(i)
			who.force_update_transform()
			var human: Variant = who.get("humanoid")
			if is_instance_valid(human):
				human.transform = Transform3D.IDENTITY  # A hit tips a standing body back.
	if hud == null and local_player != null and is_instance_valid(local_player) and _near(local_player):
		_make_hud()


func _tail_now(braking: bool) -> int:
	return int(_lamps_lit()) + 2 * int(braking) + 32 * int(high_beam) + 4 * int(radio_on) + 8 * int(has_key) + 16 * int(hotwired) + 64 * int(_tails_on())


## Where the front wheels point. A follower works it out from how the vehicle turns.
func _front_angle() -> float:
	var lock: float = profile["lock"]
	var angle := body.steer_angle
	if following:
		angle = atan(yaw_rate * float(profile["wheelbase"]) / maxf(absf(speed), 2.5)) * signf(speed) if absf(speed) > 8.0 else steer * lock
		angle = lerpf(angle, steer * 0.3 + atan2(slip, maxf(speed, 2.0)) * 0.8, _drift)
	if body.two_wheeled:
		angle += steer * BARS_SHOWN * smoothstep(4.0, 12.0, absf(speed))
	return clampf(angle, -lock, lock)


func _seat_place(seat: int) -> Transform3D:
	var on_hub: Transform3D = model.mount.stand() if seat == PASSENGER and _seats[PASSENGER].get("post", false) else model.seat_place(seat)
	return model.global_transform * model.hub.transform * on_hub


func _near(player: Node3D) -> bool:
	return player.global_position.distance_to(global_position) < _reach() * 1.6


func _reach() -> float:
	return REACH + maxf(0.0, float(profile["half_width"]) - 0.76)


## The seat that the key gets this player into, or -1.
func seat_in_reach(player: Node3D) -> int:
	var seat := seat_aimed(player)
	return seat if seat >= 0 and Aim.is_for(self, Aim.at_craft(self, player)) else -1


## The same without asking whether something else has the key.
func seat_aimed(player: Node3D) -> int:
	if player == null or not is_instance_valid(player) or seat_of(player) >= 0 or player.get("in_match") == true:
		return -1
	var look := Aim.at_craft(self, player)
	if look == null or rear_is_cargo and aims_cargo(player) or front_is_work and look.spot_in(global_transform).z < -float(profile["nose"]) + 0.3 or care_first(player):
		return -1
	# A dirt bike is too slim to have a side to aim at.
	var side: Vector3 = look.spot_in(global_transform) if float(profile["half_width"]) > 0.6 else to_local(player.global_position)
	# Over the side of a truck's bed there is only the gun.
	if model.mount and profile.has("bed") and side.z > float(profile["bed"]) and seat_free(PASSENGER):
		return GUN
	var first := DRIVER if side.x < 0.0 or seat_count() < 2 else PASSENGER
	return first if seat_free(first) else (1 - first if seat_free(1 - first) else -1)


func _pose_player(player: Node3D, seat: int) -> void:
	var body_was: Variant = player.get("humanoid")
	var stood := player.global_transform
	if is_instance_valid(body_was):
		stood = body_was.global_transform
	player.global_transform = _seat_place(seat)
	_seats[seat]["since"] = 0.0
	_seats[seat]["stood"] = (player.global_transform.affine_inverse() * stood).orthonormalized() if stood.origin.distance_to(player.global_position) < HOP else Transform3D.IDENTITY
	player.force_update_transform()
	var human: Variant = player.get("humanoid")
	if is_instance_valid(human):
		var clip := "Driving_Loop" if seat == DRIVER else ("Idle_Loop" if _seats[seat].get("post", false) else "Sitting_Idle_Loop")
		human.transform = Transform3D.IDENTITY
		human.pose_clip = clip
		human.force_clip(clip, 0.0)


## After the bodies have been animated: hands on the wheel, then the exact close-up view.
func _finish_frame() -> void:
	for seat in _seats.size():
		if occupant(seat) and float(_seats[seat].get("since", SETTLE)) < SETTLE:
			_settle_in(seat)
	var driver := occupant(DRIVER)
	if driver:
		var human: Variant = driver.get("humanoid")
		if is_instance_valid(human) and human.visible and human.has_method("_reach_arm"):
			var hub := model.global_transform * model.hub.transform
			var settled := _settled(DRIVER)
			for limb: Array in model.driver_limbs():
				var hold := hub * (limb[3] as Vector3)
				var elbow := hub * (limb[4] as Vector3)
				if settled < 1.0:
					# Still getting there from how they stood.
					hold = (human._bone_pos(limb[2]) as Vector3).lerp(hold, settled)
					elbow = (human._bone_pos(limb[1]) as Vector3).lerp(elbow, settled)
				human._reach_arm(limb[0], limb[1], limb[2], hold, elbow)
			if body.two_wheeled:
				_rider.look(human, up_way())
	if view and local_seat() >= 0:
		view.finish_frame()
	var shooter := gunner()
	if shooter:
		var human: Variant = shooter.get("humanoid")
		if is_instance_valid(human) and human.visible and human.has_method("_reach_arm"):
			if bool(_seats[PASSENGER].get("local", false)):
				# The view has just turned the gun, so they step round with it.
				shooter.global_transform = _seat_place(PASSENGER)
				shooter.force_update_transform()
			var settled := _settled(PASSENGER)
			for limb: Array in model.mount.limbs():
				human._reach_arm(limb[0], limb[1], limb[2], (human._bone_pos(limb[2]) as Vector3).lerp(limb[3], settled), (human._bone_pos(limb[1]) as Vector3).lerp(limb[4], settled))


## The body goes from where it stood to the seat, over the sill, and not from one to the other at once.
func _settle_in(seat: int) -> void:
	var record: Dictionary = _seats[seat]
	record["since"] = minf(float(record["since"]) + get_process_delta_time(), SETTLE)
	var human: Variant = occupant(seat).get("humanoid")
	if is_instance_valid(human):
		var stood: Transform3D = record["stood"]
		var part := float(record["since"]) / SETTLE
		# The feet come up first, then the body goes across.
		var there := stood.interpolate_with(Transform3D.IDENTITY, smoothstep(0.12, 1.0, part))
		there.origin.y += 0.24 * sin(sqrt(part) * PI) * minf(stood.origin.length(), 1.0)
		human.transform = there


func _settled(seat: int) -> float:
	return smoothstep(0.0, 1.0, float(_seats[seat].get("since", SETTLE)) / SETTLE)


func _open_view(player: Node3D, seat: int) -> void:
	_make_hud()
	if view == null:
		view = View.new()
		view.buggy = self
		add_child(view)
	view.begin(player, seat)
	hud.begin(seat)


func _close_view() -> void:
	if view:
		view.end()
	if hud:
		hud.end()


## What this player bolted on in their garage. The room in the trunk goes by that alone, as the trunk
## is theirs alone.
func fit_own(build: int) -> void:
	own_parts = build
	trunk.capacity = int(profile["trunk"]) + Parts.more_slots(Parts.checked(build, vehicle_class))
	parts = -1
	wear(build)


## Puts a whole build on, and everything that it does.
func wear(build: int) -> void:
	build = Parts.checked(build, vehicle_class)
	if build == parts:
		return
	parts = build
	fuel_max = 100.0 * Parts.scale(build, "fuel")
	damage_scale = Parts.scale(build, "hurt")
	ram_power = Parts.scale(build, "ram")
	front_keep = Parts.scale(build, "keep")
	noise = Parts.scale(build, "noise")
	body.engine_pull = Parts.scale(build, "pull")
	body.engine_top = Parts.scale(build, "top")
	body.parts_grip = Parts.grip_of(build)
	_tires.tough = Parts.flat_of(build)
	_fit_tires()
	fuel = minf(fuel, fuel_max)
	if is_node_ready():
		PartLook.wear(self, build)


## It runs into whatever hurts it, or stands.
func _goes_ahead() -> bool:
	return velocity.length() < 1.2 or velocity.normalized().dot(-global_basis.z) > 0.35


func _make_hud() -> void:
	if hud == null:
		hud = Hud.new()
		hud.buggy = self
		add_child(hud)


func _reset_tires() -> void:
	tire_hp.clear()
	for i in body.count:
		tire_hp.append(Tires.TIRE_HP)
	_tires.setup(body.count)
	_fit_tires()


func _pop_tire(index: int) -> void:
	if index < 0 or index >= _tires.popped.size() or _tires.popped[index]:
		return
	_tires.popped[index] = true
	tire_hp[index] = 0.0
	_tires.burst(index)
	_fit_tires()
	_wake()


func _mend_tires() -> void:
	_tires.mend()
	for i in tire_hp.size():
		tire_hp[i] = Tires.TIRE_HP
	_fit_tires()


func _fit_tires() -> void:
	body.tire_grip.resize(body.count)
	for i in body.count:
		body.tire_grip[i] = _tires.grip_of(i)
	body.tire_speed = _tires.speed_share()
	body.pull = _tires.pull(profile["wheels"])


func _flat_shares() -> Array:
	var flats: Array = []
	for i in body.count:
		flats.append(_tires.flatten(i))
	return flats


func _wheel_world(i: int) -> Vector3:
	var wheel: Vector3 = profile["wheels"][i]
	return global_transform * Vector3(wheel.x, wheel.y, wheel.z)


func _tire_nodes() -> Array[Node3D]:
	var nodes: Array[Node3D] = []
	if model == null:
		return nodes
	for i in body.count:
		if i < model._wheels.size():
			nodes.append(model._wheels[i])
	return nodes


func _lamps_lit() -> bool:
	if not lights_on:
		return false
	if health < Condition.BURNS:
		return false
	if health < Condition.STEAMS:
		return fmod(_lamp_flicker * 7.0, 1.0) > 0.28
	return true


## After dark an occupied vehicle keeps its tail lamps on, even if the driver turns the beams off.
func _tails_on() -> bool:
	if _lamps_lit():
		return true
	if occupant(DRIVER) == null and autopilot.is_empty():
		return false
	return after_dark()


func after_dark() -> bool:
	var lamps := get_node_or_null("VehicleHeadlights")
	if lamps != null and lamps.has_method("after_dark"):
		return bool(lamps.after_dark())
	if is_dark.is_valid():
		return bool(is_dark.call())
	return WorldStimuli.darkness >= 0.45


## One short dash note when the tank or the engine first asks for care. The card already names it.
func _warn_care() -> void:
	if hud == null or local_seat() < 0:
		return
	if is_fuel_low() and not is_fuel_empty() and not _fuel_warned:
		_fuel_warned = true
		hud.note("LOW FUEL")
	elif health < Condition.SMOKES and health > Condition.DEAD and not _hurt_warned:
		_hurt_warned = true
		hud.note("ENGINE DAMAGED")


## A wrecked engine that somebody at the wheel can still coax home, see Limp home in the skill tree.
func limps() -> bool:
	return Condition.dead(health) and local_seat() == DRIVER and SkillTrees.modifier("limp_home_bonus") > 0.0


func _kill_engine() -> void:
	if limps():
		return
	if engine == Engine_.ON or engine == Engine_.STARTING:
		engine = Engine_.OFF
		_stalled = true
		condition.rest()
		_damage.cough()


func _miss_hurt(delta: float) -> void:
	_hurt_miss -= delta
	if _hurt_miss > 0.0:
		return
	_hurt_miss = 0.55 if Condition.dead(health) else 1.4
	condition.missing = Condition.MISS_TIME
	_damage.cough()


func _pop_crash_tire() -> void:
	var nearest := 0
	var least := INF
	var nose := global_transform * Vector3(0.0, 0.3, -float(profile["nose"]))
	for i in body.count:
		var gap := _wheel_world(i).distance_squared_to(nose)
		if gap < least:
			least = gap
			nearest = i
	hurt_tire(nearest, Tires.TIRE_HP)


func _care_point() -> Vector3:
	return global_transform * Vector3(0.0, 0.9, -float(profile["nose"]) * 0.45)


## Runs once a frame after mockup_human.gd (priority 80) has posed everyone.
class Late extends Node:
	var buggy: Node3D

	func _init() -> void:
		process_priority = 90

	func _process(_delta: float) -> void:
		buggy._finish_frame()

extends Node3D
## A five-car diesel freight that runs the 24 km rail loop. Each car sits on
## `plan.rail_transform(metres)` so the consist follows the curves. Players can ride the
## decks, drive from the cab, loot the crates, and the train works the level crossings
## and WorldStimuli as it goes.
##
## This node lies over the zone, so a place in here is a place in world metres.

const Plan := preload("res://scripts/world_gen/density/density_plan.gd")
const Car := preload("res://scripts/train/freight_train_car.gd")
const MeshKit := preload("res://scripts/train/freight_train_mesh.gd")
const Sounds := preload("res://scripts/train/freight_train_audio.gd")
const LootHud := preload("res://scripts/world_gen/loot_hud.gd")

enum Throttle { STOP, SLOW, CRUISE }

const CONSIST: Array[MeshKit.Kind] = [
	MeshKit.Kind.LOCO, MeshKit.Kind.FLATBED, MeshKit.Kind.FLATBED, MeshKit.Kind.BOXCAR, MeshKit.Kind.CABOOSE,
]
const COUPLE := 1.15
const START_METRES := 480.0
const CRUISE := 16.0
const SLOW := 6.0
const ACCEL := 3.4
const BRAKE := 7.5
const EMERGENCY := 14.0
const APPROACH := 210.0
const CLEAR_PAD := 28.0
const ENGINE_EVERY := 0.45
const HORN_HOLD := 1.35
const USE_REACH := 2.6

var world: Node
var zone: Node3D
var player: CharacterBody3D
var plan: Plan
var rail: Node
var cars: Array[AnimatableBody3D] = []
var crates: Array[Dictionary] = []
var hud: LootHud

var head_metres := START_METRES
var speed := CRUISE
var throttle := Throttle.CRUISE
var grid_powered := true
var headlamp := true
var horn_left := 0.0
var lap := 0
## Cargo a later Reclamation Grid haul can load: scrap, cash, ammo, supplies.
var cargo: Dictionary = {"scrap": 0, "cash": 0, "ammo": 0, "supplies": 0}

var dice := RandomNumberGenerator.new()

var _offsets: PackedFloat64Array = PackedFloat64Array()
var _consist_length := 0.0
var _engine_wait := 0.0
var _braking := false
var _held_throttle := Throttle.CRUISE
var _claimed: Dictionary[int, bool] = {}
var _cross_metres: PackedFloat64Array = PackedFloat64Array()
var _highway: Array[int] = []
var _rumble: AudioStreamPlayer3D
var _horn: AudioStreamPlayer3D
var _brake: AudioStreamPlayer3D
var _bell: AudioStreamPlayer3D
var _offer := ""
var _was_head := START_METRES
var _bell_wait := 0.0


static func install(owner_play: Node, world_zone: Node3D, who: Node3D) -> Node3D:
	var made: Node3D = new()
	made.name = "FreightTrain"
	made.world = owner_play
	made.zone = world_zone
	made.player = who
	owner_play.add_child(made)
	return made


func _ready() -> void:
	if zone:
		global_transform = zone.global_transform
	dice.randomize()
	hud = LootHud.new()
	hud.name = "FreightTrainHud"
	add_child(hud)
	_bind_rail()
	_raise_consist()
	_raise_voices()
	_place_consist()
	_set_headlamp(true)


func _exit_tree() -> void:
	if cars.size() > 0:
		WorldStimuli.end_beam(cars[0].get_instance_id())
		WorldStimuli.silence(cars[0])


## The floating origin moved. Stay over the zone; cars are placed in world metres.
func shift_world(_by: Vector3) -> void:
	if zone:
		global_transform = zone.global_transform
		force_update_transform()
	_place_consist()


func _physics_process(delta: float) -> void:
	if plan == null or cars.is_empty():
		_bind_rail()
		if plan == null:
			return
		if cars.is_empty():
			_raise_consist()
			_place_consist()
	_drive(delta)
	_place_consist()
	_carry_riders()
	_work_crossings()
	_stimuli()
	_audio(delta)
	_tick_use()
	_maybe_lap()


# Public hooks for the Reclamation Grid, globe map and Market Dock.

func set_grid_powered(powered: bool) -> void:
	if grid_powered == powered:
		return
	grid_powered = powered
	if not powered:
		_held_throttle = throttle
		throttle = Throttle.STOP
		_braking = true
		_play(_brake, Sounds.cue("brake"))
		if cars.size() > 0:
			WorldStimuli.crash(cars[0].global_position, 42.0, cars[0])
		_post_grid_job()
	else:
		throttle = _held_throttle if _held_throttle != Throttle.STOP else Throttle.CRUISE
		_braking = false


func load_player_cargo(cargo_dict: Dictionary) -> void:
	for key: String in ["scrap", "cash", "ammo", "supplies"]:
		cargo[key] = int(cargo.get(key, 0)) + int(cargo_dict.get(key, 0))


func _post_grid_job() -> void:
	if world == null:
		return
	var hub: Node = world.get_node_or_null(^"SocialHub")
	if hub == null or not hub.has_method("post_system_escort_contract"):
		return
	var origin := get_train_world_pos()
	hub.post_system_escort_contract(origin, origin + Vector3(36.0, 0.0, 18.0), 95)


func get_train_world_pos() -> Vector3:
	if cars.is_empty():
		return Vector3.ZERO
	return to_local(cars[0].global_position)


func set_throttle(mode: Throttle) -> void:
	if not grid_powered and mode != Throttle.STOP:
		return
	throttle = mode
	_braking = mode == Throttle.STOP
	if _braking:
		_play(_brake, Sounds.cue("brake"))
		if cars.size() > 0:
			WorldStimuli.crash(cars[0].global_position, 36.0, cars[0])


func cycle_throttle() -> void:
	match throttle:
		Throttle.CRUISE:
			set_throttle(Throttle.SLOW)
		Throttle.SLOW:
			set_throttle(Throttle.STOP)
		_:
			set_throttle(Throttle.CRUISE)


func emergency_brake() -> void:
	throttle = Throttle.STOP
	_braking = true
	speed = maxf(speed - EMERGENCY * 0.2, 0.0)
	_play(_brake, Sounds.cue("brake"))
	if cars.size() > 0:
		WorldStimuli.crash(cars[0].global_position, 48.0, cars[0])


func sound_horn() -> void:
	if horn_left > 0.0 or cars.is_empty():
		return
	horn_left = HORN_HOLD
	_play(_horn, Sounds.cue("horn"))
	WorldStimuli.horn(cars[0].global_position, cars[0])


func toggle_headlamp() -> void:
	_set_headlamp(not headlamp)


func search_crate(crate: Dictionary) -> Dictionary:
	if crate.is_empty():
		return {}
	var car: AnimatableBody3D = crate.get("car")
	if car == null:
		return {}
	var loot: Dictionary = car.search(crate)
	if loot.is_empty():
		return {}
	_pay(loot)
	if player and player.has_method("act"):
		player.act("loot")
	return loot


func place_at(metres: float) -> void:
	head_metres = metres
	_was_head = metres
	_place_consist()
	_work_crossings()


func consist_length() -> float:
	return _consist_length


func highway_crossings() -> Array[int]:
	return _highway


func crossing_metres(index: int) -> float:
	if index < 0 or index >= _cross_metres.size():
		return 0.0
	return _cross_metres[index]


func rear_metres() -> float:
	if cars.is_empty():
		return head_metres
	return cars[cars.size() - 1].metres


# Setup

func _bind_rail() -> void:
	if world == null:
		return
	var density := world.get_node_or_null("WorldDensity")
	if density == null:
		return
	plan = density.plan
	rail = density.rail
	if plan:
		plan.survey()
		_measure_crossings()


func _measure_crossings() -> void:
	_cross_metres.resize(plan.crossings.size())
	_highway.clear()
	for row in plan.crossings:
		var along: float = (float(row["i"]) + float(row["part"])) * plan.rail_step
		_cross_metres[row["index"]] = along
		if row["kind"] == WorldRoadSplines.Kind.HIGHWAY:
			_highway.append(row["index"])


func _raise_consist() -> void:
	if zone == null or zone.field == null or not cars.is_empty():
		return
	_offsets.resize(CONSIST.size())
	var gone := 0.0
	for i in CONSIST.size():
		var length := MeshKit.length_of(CONSIST[i])
		if i == 0:
			_offsets[i] = 0.0
			gone = length * 0.5
		else:
			gone += COUPLE + length * 0.5
			_offsets[i] = gone
			gone += length * 0.5
	_consist_length = MeshKit.length_of(CONSIST[0]) * 0.5 + gone
	for i in CONSIST.size():
		var car: AnimatableBody3D = Car.new()
		car.setup(CONSIST[i], i, zone.field, dice)
		add_child(car)
		cars.append(car)
		for crate in car.crates:
			crate["car"] = car
			crates.append(crate)


func _raise_voices() -> void:
	_rumble = _voice("Rumble", 90.0, true)
	_horn = _voice("Horn", 140.0, false)
	_brake = _voice("Brake", 80.0, false)
	_bell = _voice("Bell", 70.0, false)
	_rumble.stream = Sounds.rumble()
	if DisplayServer.get_name() != "headless":
		_rumble.play()


func _voice(named: String, reach: float, loop: bool) -> AudioStreamPlayer3D:
	var voice := AudioStreamPlayer3D.new()
	voice.name = named
	voice.max_distance = reach
	voice.unit_size = 12.0
	voice.bus = WorldSfx.effects_bus()
	add_child(voice)
	if loop:
		voice.autoplay = false
	return voice


# Motion

func _drive(delta: float) -> void:
	var want := 0.0
	if grid_powered:
		match throttle:
			Throttle.CRUISE:
				want = CRUISE
			Throttle.SLOW:
				want = SLOW
			_:
				want = 0.0
	var rate := BRAKE if want < speed else ACCEL
	if _braking or not grid_powered:
		rate = EMERGENCY if not grid_powered else BRAKE
	speed = move_toward(speed, want, rate * delta)
	if speed < 0.04:
		speed = 0.0
	_was_head = head_metres
	head_metres = fposmod(head_metres + speed * delta, plan.rail_length())
	horn_left = maxf(horn_left - delta, 0.0)


func _place_consist() -> void:
	if plan == null:
		return
	for i in cars.size():
		var car: AnimatableBody3D = cars[i]
		car.last_xf = car.global_transform
		car.metres = head_metres - _offsets[i]
		car.transform = _pose(car.metres, car.length)
		car.force_update_transform()


## Two rail points, one at each bogie, so a long car follows a curve without clipping.
func _pose(metres: float, length: float) -> Transform3D:
	var half := length * 0.5 - 1.4
	var front: Transform3D = plan.rail_transform(metres + half)
	var back: Transform3D = plan.rail_transform(metres - half)
	var origin := (front.origin + back.origin) * 0.5
	var look := front.origin - back.origin
	if look.length_squared() < 0.0001:
		return plan.rail_transform(metres)
	var basis := Basis.looking_at(look, Vector3.UP)
	return Transform3D(basis, origin)


func _carry_riders() -> void:
	if player == null or not is_instance_valid(player):
		return
	_carry_one(player)
	if world and world.get("remotes"):
		for friend: Variant in world.remotes.values():
			if is_instance_valid(friend):
				_carry_one(friend)


func _carry_one(who: Node3D) -> void:
	for car in cars:
		if not car.on_deck(who.global_position):
			continue
		var local: Vector3 = car.last_xf.affine_inverse() * who.global_position
		who.global_position = car.global_transform * local
		return


func _maybe_lap() -> void:
	if plan == null:
		return
	if head_metres < _was_head - plan.rail_length() * 0.5:
		lap += 1
		for car in cars:
			car.refill()


# Crossings, stimuli, audio

func _work_crossings() -> void:
	if rail == null or plan == null:
		return
	var length := plan.rail_length()
	var ringing := false
	for i in _cross_metres.size():
		var at := _cross_metres[i]
		var ahead := fposmod(at - head_metres, length)
		var behind := fposmod(rear_metres() - at, length)
		var approaching := ahead < APPROACH or fposmod(head_metres - at, length) < _consist_length + CLEAR_PAD
		var cleared := behind < length * 0.5 and behind > CLEAR_PAD and ahead > length * 0.5
		if approaching and not cleared:
			if not rail.is_active(i):
				rail.set_active(i, true)
			_claimed[i] = true
			ringing = true
		elif _claimed.get(i, false) and cleared:
			rail.set_active(i, false)
			_claimed[i] = false
	if ringing:
		_bell_wait -= get_physics_process_delta_time()
		if _bell_wait <= 0.0:
			_bell_wait = 0.55
			_play(_bell, Sounds.cue("bell"))
			if cars.size() > 0:
				WorldStimuli.sound(WorldStimuli.Kind.KLAXON, cars[0].global_position, 55.0, cars[0])


func _stimuli() -> void:
	if cars.is_empty():
		return
	var loco: AnimatableBody3D = cars[0]
	_engine_wait -= get_physics_process_delta_time()
	if speed > 0.4 and _engine_wait <= 0.0:
		_engine_wait = ENGINE_EVERY
		WorldStimuli.engine(loco.global_position, clampf(speed / CRUISE, 0.15, 1.0), loco)
	if headlamp:
		WorldStimuli.beam(loco.get_instance_id(), loco.beam_origin(), loco.beam_ahead(), 72.0, deg_to_rad(28.0), [loco.get_rid()])
	else:
		WorldStimuli.end_beam(loco.get_instance_id())

func _audio(_delta: float) -> void:
	if cars.is_empty() or _rumble == null:
		return
	_rumble.global_position = cars[0].global_position
	_horn.global_position = cars[0].global_position
	_brake.global_position = cars[0].global_position
	_bell.global_position = cars[0].global_position
	_rumble.pitch_scale = lerpf(0.82, 1.18, clampf(speed / CRUISE, 0.0, 1.0))
	_rumble.volume_db = -8.0 if speed > 0.2 else -16.0
	if DisplayServer.get_name() != "headless":
		if speed > 0.15 and not _rumble.playing:
			_rumble.play()
		elif speed <= 0.15 and _rumble.playing:
			_rumble.stop()


func _play(voice: AudioStreamPlayer3D, stream: AudioStream) -> void:
	if voice == null or stream == null:
		return
	voice.stream = stream
	if DisplayServer.get_name() != "headless":
		voice.play()


# Cab, crates, cargo

func _tick_use() -> void:
	if hud == null:
		return
	if player == null or player.dying or Boot.map_open:
		hud.offer("", "")
		_offer = ""
		return
	if cars.size() > 0 and cars[0].in_cab(player.global_position) and _h_just():
		sound_horn()
	var words := _offer_words()
	if words == "":
		hud.offer("", "")
		_offer = ""
		return
	var key := "E"
	hud.offer(key, words)
	_offer = words
	if Input.is_action_just_pressed("interact"):
		_use()


var _h_was := false


func _h_just() -> bool:
	var now := Input.is_physical_key_pressed(KEY_H)
	var just := now and not _h_was
	_h_was = now
	return just


func _offer_words() -> String:
	if cars.size() > 0 and cars[0].in_cab(player.global_position):
		var local: Vector3 = cars[0].to_local(player.global_position)
		if local.z < 4.15:
			if local.x < -0.28:
				return "Throttle  %s" % _throttle_name()
			if local.x < 0.28:
				return "Emergency brake"
			if local.x < 0.72:
				return "Air horn"
			return "Headlamp  %s" % ("on" if headlamp else "off")
		return "Cab  [H] horn"
	var crate := _crate_near()
	if not crate.is_empty():
		return "Search cargo"
	return ""


func _throttle_name() -> String:
	match throttle:
		Throttle.CRUISE:
			return "cruise"
		Throttle.SLOW:
			return "slow"
		_:
			return "stop"


func _crate_near() -> Dictionary:
	var best := {}
	var nearest := USE_REACH
	for crate in crates:
		if crate["taken"]:
			continue
		var gap: float = player.global_position.distance_to((crate["node"] as Node3D).global_position)
		if gap < nearest:
			nearest = gap
			best = crate
	return best


func _use() -> void:
	if cars.size() > 0 and cars[0].in_cab(player.global_position):
		var local: Vector3 = cars[0].to_local(player.global_position)
		if local.z < 4.15:
			if local.x < -0.28:
				cycle_throttle()
			elif local.x < 0.28:
				emergency_brake()
			elif local.x < 0.72:
				sound_horn()
			else:
				toggle_headlamp()
			return
	var crate := _crate_near()
	if not crate.is_empty():
		search_crate(crate)


func _pay(loot: Dictionary) -> void:
	var trading = world.trading if world else null
	if trading:
		if int(loot.get("scrap", 0)) > 0:
			trading.add_scrap(int(loot["scrap"]), "Freight")
		if int(loot.get("cash", 0)) > 0:
			trading.add_cash(int(loot["cash"]), "Freight")
	if player and int(loot.get("ammo", 0)) > 0 and player.has_method("add_ammo"):
		player.add_ammo()
	if player and float(loot.get("heal", 0.0)) > 0.0:
		player.health = minf(player.max_health, player.health + float(loot["heal"]))
	if hud:
		var words := str(loot.get("kind", "cargo")).capitalize()
		if int(loot.get("scrap", 0)) > 0:
			words += "  +%d scrap" % int(loot["scrap"])
		if int(loot.get("cash", 0)) > 0:
			words += "  +$%d" % int(loot["cash"])
		hud.toast(words, Color("F7B317"))


func _set_headlamp(on: bool) -> void:
	headlamp = on
	if cars.size() > 0:
		cars[0].set_headlamp(on)
		if on:
			WorldStimuli.beam(cars[0].get_instance_id(), cars[0].beam_origin(), cars[0].beam_ahead(), 72.0, deg_to_rad(28.0), [cars[0].get_rid()])
		else:
			WorldStimuli.end_beam(cars[0].get_instance_id())

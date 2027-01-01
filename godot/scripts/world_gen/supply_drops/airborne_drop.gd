extends Node3D
## One airborne supply drop: a high flyover, a swaying parachute, a landing thud, then a
## latched crate that opens after a short [E] unlock. A signal canister beside it marks the site: a
## tall smoke column by day, and a flare that lights the smoke by night. Landing draws a short zombie
## siege.

const Places := preload("res://scripts/world_gen/live_places.gd")
const Meshes := preload("res://scripts/world_gen/supply_drops/supply_drop_meshes.gd")
const Sounds := preload("res://scripts/world_gen/supply_drops/supply_drop_sounds.gd")
const Events := preload("res://scripts/world_gen/public_world_events.gd")
const SignalSmoke := preload("res://scripts/world_gen/supply_drops/signal_smoke.gd")
const Cargo := preload("res://scripts/supply_drop.gd")
const Zombie := preload("res://scripts/zombie.gd")

enum Phase { IDLE, FLYOVER, DESCENT, LANDED, UNLOCKING, OPENED }

const ALTITUDE := 168.0
const FLY_SPAN := 420.0
const LURE_RADIUS := 110.0
const SMOKE_RADIUS := 92.0
const GLOW_RADIUS := 78.0
const GUARDS := 5
const TOUGHNESS := {0: 3.0, 1: 2.4, 2: 8.0}
const NIGHT_FROM := 0.45
const SIGNAL_AT := Vector3(1.75, 0, 0.75)  # From the crate. Nothing of the smoke is ever around it.
const SMOKE_TALL := 86.0
const CLOTH_STEPS := 6  # Of the fallen parachute, in each frame.
const SINK := 1.3  # Seconds that the canopy takes to come down over its side.
const LEAN_MOST := 0.35  # Radians. On steeper ground it stands on its lower edge.

var phase := Phase.IDLE
var site := Vector3.ZERO
var fly_seconds := 7.5
var fall_seconds := 12.0
var unlock_seconds := 3.2
var guarded := true  # In a shared world the guards are everybody's, and come from drop_rules.gd.
var hushed := false  # It draws nobody: whoever would have come has just been here.
var asks := false  # And the crate opens once whoever runs that world says so.
var pried := false
var opened := false
var unlocking := 0.0
var landed_thud := false
var smoke_on := false
var beacon_on := false
var stimuli_live := false
var night_mark := false

var guards: Array[CharacterBody3D] = []

var _zone: Node3D
var _plane: Node3D
var _chute: Node3D
var _crate: Node3D
var _signal: SignalSmoke
var _beacon: MeshInstance3D
var _cloth: Node3D
var _cloth_step := 0
var _down_for := 0.0
var _rest := Basis.IDENTITY  # How the crate lies on the slope.
var _body: StaticBody3D
var _clock := 0.0
var _sway := 0.0
var _blink := 0.0
var _beep_wait := 0.0
var _lure_id := 0
var _voice: AudioStreamPlayer3D
var _lot := 0  # Counts up with every lot of guards that comes or goes.
var _next_guard := 9100
var _siege_up := false


func setup(zone: Node3D, at: Vector3) -> void:
	name = "AirborneDrop"
	_zone = zone
	site = at
	if not is_finite(site.y):
		site.y = Places.height_at(site.x, site.z)
	_lure_id = get_instance_id()
	if _voice == null:
		_voice = AudioStreamPlayer3D.new()
		_voice.max_distance = 220.0
		_voice.unit_size = 22.0
		add_child(_voice)


func start() -> void:
	_clear()
	phase = Phase.FLYOVER
	_clock = 0.0
	opened = false
	unlocking = 0.0
	landed_thud = false
	smoke_on = false
	beacon_on = false
	stimuli_live = false
	night_mark = false
	_siege_up = false
	_plane = Meshes.aircraft()
	add_child(_plane)
	_place_plane(0.0)
	_play("flyover", -4.0)
	if not hushed:
		WorldStimuli.sound(WorldStimuli.Kind.ENGINE, _scene_at(site + Vector3(0, ALTITUDE, 0)), 140.0, self)


func tick(delta: float) -> void:
	if phase == Phase.IDLE:
		return
	_clock += delta
	_blink += delta
	match phase:
		Phase.FLYOVER:
			_place_plane(_clock / maxf(fly_seconds, 0.05))
			if _clock >= fly_seconds:
				_begin_descent()
		Phase.DESCENT:
			_tick_descent(delta)
		Phase.LANDED, Phase.UNLOCKING:
			_tick_landed(delta)
		Phase.OPENED:
			_tick_landed(delta)
	if phase >= Phase.LANDED:
		_paint_markers()
		_pulse_stimuli()


func skip_to_landed() -> void:
	if phase == Phase.IDLE:
		start()
	if phase == Phase.FLYOVER:
		_begin_descent()
	if phase == Phase.DESCENT:
		_clock = fall_seconds
		_tick_descent(0.0)
		_land()


## Straight to where it is after this many seconds.
func skip_to(age: float) -> void:
	if age >= fly_seconds + fall_seconds:
		skip_to_landed()
	elif age >= fly_seconds:
		_begin_descent()
		_clock = age - fly_seconds
	else:
		_clock = age


func begin_unlock() -> bool:
	if phase != Phase.LANDED or opened:
		return false
	phase = Phase.UNLOCKING
	pried = false
	unlocking = 0.0
	_beep_wait = 0.0
	_play("hum", -8.0)
	WorldStimuli.sound(WorldStimuli.Kind.HUM, crate_scene(), 22.0, self)
	return true


func cancel_unlock() -> void:
	if phase == Phase.UNLOCKING:
		phase = Phase.LANDED
		pried = false
		unlocking = 0.0


func finish_unlock() -> bool:
	if opened:
		return false
	if phase != Phase.UNLOCKING and phase != Phase.LANDED:
		return false
	phase = Phase.OPENED
	pried = false
	opened = true
	unlocking = unlock_seconds
	Meshes.open_lid(_crate)
	_play("latch", -6.0)
	WorldStimuli.sound(WorldStimuli.Kind.TOOLS, crate_scene(), 16.0, self)
	return true


func unlock_share() -> float:
	if opened:
		return 1.0
	if phase != Phase.UNLOCKING:
		return 0.0
	return clampf(unlocking / maxf(unlock_seconds, 0.05), 0.0, 1.0)


func crate_world() -> Vector3:
	return _scene_at(crate_local())


func crate_scene() -> Vector3:
	return crate_world()


func crate_local() -> Vector3:
	if _crate:
		return _crate.position
	return site


func waits() -> bool:
	return _crate != null and phase in [Phase.LANDED, Phase.UNLOCKING] and not opened


func map_spot() -> Vector2:
	if phase == Phase.IDLE or phase == Phase.OPENED:
		return Vector2.INF
	return Vector2(site.x, site.z)


func glow_energy() -> float:
	var lamp := Meshes.GLOW_BEACON if beacon_on and _beacon else 0.0
	return maxf(lamp, _signal.glow_energy() if _signal else 0.0)


func guard_count() -> int:
	var n := 0
	for zombie in guards:
		if is_instance_valid(zombie):
			n += 1
	return n


func live() -> bool:
	return phase != Phase.IDLE and phase != Phase.OPENED


func night_now() -> bool:
	if WorldStimuli.darkness >= NIGHT_FROM:
		return true
	return Events.get_night_loot_bonus() > 1.0


func clear() -> void:
	_clear()
	phase = Phase.IDLE
	opened = false
	unlocking = 0.0
	landed_thud = false
	smoke_on = false
	beacon_on = false
	stimuli_live = false
	night_mark = false
	_siege_up = false
	pried = false
	guarded = true
	asks = false
	WorldStimuli.drop_lure(_lure_id)
	WorldStimuli.silence(self)


func _begin_descent() -> void:
	phase = Phase.DESCENT
	_clock = 0.0
	if _plane:
		_plane.queue_free()
		_plane = null
	_chute = Meshes.parachute()
	add_child(_chute)
	_crate = Meshes.crate()
	add_child(_crate)
	_beacon = _crate.get_node("BeaconLed")
	_rest = _slope()
	# The cloth lies ready by the time the crate is down. Following the ground takes a while.
	_cloth = Node3D.new()
	_cloth.set_script(Cargo)
	_cloth.name = "FallenChute"
	_cloth.position = site
	_cloth.visible = false
	add_child(_cloth)
	_cloth_step = 0
	_body = StaticBody3D.new()
	_body.name = "CrateSolid"
	var shape := CollisionShape3D.new()
	var block := BoxShape3D.new()
	block.size = Meshes.CRATE_SIZE
	shape.shape = block
	shape.position.y = block.size.y * 0.5
	_body.add_child(shape)
	_body.collision_layer = 0
	add_child(_body)
	_place_fall(0.0)


func _tick_descent(delta: float) -> void:
	_sway += delta
	_lay_cloth(CLOTH_STEPS)
	var t := clampf(_clock / maxf(fall_seconds, 0.05), 0.0, 1.0)
	_place_fall(t)
	if t >= 1.0:
		_land()


func _land() -> void:
	phase = Phase.LANDED
	landed_thud = true
	_place_fall(1.0)
	_down_for = 0.0
	_lay_cloth(Cargo.chute_steps())
	if _body:
		_body.collision_layer = 1
	_raise_beacon()
	_raise_siege()
	_play("thud", -3.0)
	if not hushed:
		WorldStimuli.crash(crate_scene(), 96.0, self)
		WorldStimuli.lure(_lure_id, crate_scene(), LURE_RADIUS, 8.0)
	_pulse_stimuli()


func _tick_landed(delta: float) -> void:
	_beacon.visible = fmod(_blink, 0.9) < 0.5
	_signal.tick(delta)
	_sink_chute(delta)
	if phase == Phase.UNLOCKING:
		unlocking += delta
		_beep_wait -= delta
		if _beep_wait <= 0.0:
			_beep_wait = 0.45
			_play("beep", -10.0)
			WorldStimuli.sound(WorldStimuli.Kind.HUM, crate_scene(), 18.0, self)
		if unlocking >= unlock_seconds:
			if asks:
				pried = true
			else:
				finish_unlock()


func _raise_beacon() -> void:
	smoke_on = true
	beacon_on = true
	_signal = SignalSmoke.new()
	_signal.name = "Smoke"
	_signal.setup(Meshes.SMOKE, SMOKE_TALL, 3.4, _wind())
	var at := site + SIGNAL_AT
	at.y = Places.height_at(at.x, at.z)
	_signal.position = at
	add_child(_signal)
	_play("flare", -8.0)
	_paint_markers()


func _wind() -> Vector3:
	var air: Variant = _zone.get("atmosphere") if _zone else null
	return air.weather.wind() if air and air.weather else Vector3.ZERO


func _paint_markers() -> void:
	night_mark = night_now()
	if _signal and _signal.night != night_mark:
		_signal.set_night(night_mark)


## The canopy loses its air and falls over beside the crate, where the cloth then lies.
func _sink_chute(delta: float) -> void:
	if _chute == null:
		return
	_down_for += delta
	var t := clampf(_down_for / SINK, 0.0, 1.0)
	var fall := t * t
	var small := Cargo.CHUTE_SIZE / Meshes.CANOPY
	var flat := lerpf(1.0, small * 1.1, smoothstep(0.3, 1.0, t))
	_chute.scale = Vector3(flat, lerpf(1.0, 0.09, fall), flat)
	_chute.rotation = Vector3.ZERO
	_chute.position = site + Cargo.CHUTE_AT * Vector3(1, 0, 1) * fall
	if t >= 1.0:
		_chute.queue_free()
		_chute = null
		_cloth.visible = true


func _lay_cloth(steps: int) -> void:
	for i in mini(steps, Cargo.chute_steps() - _cloth_step):
		_cloth.build_chute(_cloth_step, func(at: Vector3) -> float: return Places.height_at(site.x + at.x, site.z + at.z) - site.y)
		_cloth_step += 1


## Turned so that the pallet lies flat on the ground under it.
func _slope() -> Basis:
	var half := Meshes.CRATE_SIZE * 0.5
	var across := Vector3(half.x * 2.0, Places.height_at(site.x + half.x, site.z) - Places.height_at(site.x - half.x, site.z), 0)
	var along := Vector3(0, Places.height_at(site.x, site.z + half.z) - Places.height_at(site.x, site.z - half.z), half.z * 2.0)
	var up := along.cross(across).normalized()
	var angle := Vector3.UP.angle_to(up)
	if angle < 0.005:
		return Basis.IDENTITY
	return Basis(Vector3.UP.cross(up).normalized(), minf(angle, LEAN_MOST))


func _raise_siege() -> void:
	if _siege_up or not guarded:
		return
	_siege_up = true
	_lot += 1
	var lot := _lot
	for i in GUARDS:
		if i > 0:
			await get_tree().physics_frame  # One at a time. All at once would cost a slow frame.
			if lot != _lot:
				return
		var angle := float(i) * TAU / float(GUARDS)
		var local := site + Vector3(cos(angle) * 7.2, 0.08, sin(angle) * 7.2)
		local.y = Places.height_at(local.x, local.z) + 0.08
		var zombie := CharacterBody3D.new()
		zombie.set_script(Zombie)
		zombie.name = "DropGuard%d" % i
		zombie.arena_id = _next_guard
		_next_guard += 1
		zombie.kind = Zombie.Kind.WALKER if i < 3 else Zombie.Kind.RUNNER
		zombie.health = float(TOUGHNESS.get(zombie.kind, 3.0))
		zombie.full_health = zombie.health
		zombie.home = _scene_at(site)
		zombie.home_range = 18.0
		zombie.notice_range = 32.0
		zombie.lose_range = 52.0
		if _zone:
			zombie.nav_map = _zone.nav_map
		zombie.position = local
		add_child(zombie)
		guards.append(zombie)


func _pulse_stimuli() -> void:
	if hushed:
		return
	var at := crate_scene()
	WorldStimuli.lure(_lure_id, at, LURE_RADIUS, 2.6)
	WorldStimuli.sound(WorldStimuli.Kind.FLARE, at, SMOKE_RADIUS, self)
	WorldStimuli.sound(WorldStimuli.Kind.GLOW, at + Vector3.UP * 1.2, GLOW_RADIUS, self)
	stimuli_live = WorldStimuli.count() > 0


func _place_plane(t: float) -> void:
	if _plane == null:
		return
	var along := lerpf(-FLY_SPAN, FLY_SPAN, clampf(t, 0.0, 1.0))
	_plane.position = site + Vector3(along, ALTITUDE, -40.0)
	_plane.rotation.y = PI * 0.5
	Meshes.spin(_plane, 0.9)


func _place_fall(t: float) -> void:
	var y := site.y + ALTITUDE * (1.0 - t)
	var sway := sin(_sway * 1.7) * (1.0 - t) * 3.4
	var drift := cos(_sway * 1.15) * (1.0 - t) * 2.2
	var at := Vector3(site.x + sway, y, site.z + drift)
	# The load and its canopy swing as one, about the canopy.
	var swing := Basis.from_euler(Vector3(cos(_sway * 1.3) * 0.09, 0, sin(_sway * 1.7) * 0.13) * (1.0 - t))
	if _crate:
		_crate.position = at
		_crate.basis = swing.slerp(_rest, smoothstep(0.97, 1.0, t))
	if _chute:
		_chute.position = at
		_chute.basis = swing
		_chute.scale = Vector3.ONE * smoothstep(-0.02, 0.05, t)
	if _body:
		_body.transform = _crate.transform


func _scene_at(local: Vector3) -> Vector3:
	return _zone.to_global(local) if _zone else local


func _play(named: String, db: float) -> void:
	if WorldSfx.silent or _voice == null:
		return
	_voice.stream = Sounds.cue(named)
	_voice.volume_db = db
	_voice.play()


func _clear() -> void:
	for child in get_children():
		if child == _voice:
			continue
		remove_child(child)
		child.free()
	_plane = null
	_chute = null
	_crate = null
	_signal = null
	_beacon = null
	_cloth = null
	_body = null
	guards.clear()
	_lot += 1

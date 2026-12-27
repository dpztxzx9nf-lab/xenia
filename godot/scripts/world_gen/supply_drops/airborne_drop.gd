extends Node3D
## One airborne supply drop: a high flyover, a swaying parachute, a landing thud, then a
## latched crate that opens after a short [E] unlock. Day marks the site with a tall smoke
## column; night swaps that for a pulsing flare. Landing draws a short zombie siege.

const Places := preload("res://scripts/world_gen/live_places.gd")
const Meshes := preload("res://scripts/world_gen/supply_drops/supply_drop_meshes.gd")
const Sounds := preload("res://scripts/world_gen/supply_drops/supply_drop_sounds.gd")
const Events := preload("res://scripts/world_gen/public_world_events.gd")
const Zombie := preload("res://scripts/zombie.gd")

enum Phase { IDLE, FLYOVER, DESCENT, LANDED, UNLOCKING, OPENED }

const ALTITUDE := 168.0
const FLY_SPAN := 420.0
const REACH := 2.8
const LURE_RADIUS := 110.0
const SMOKE_RADIUS := 92.0
const GLOW_RADIUS := 78.0
const GUARDS := 5
const TOUGHNESS := {0: 3.0, 1: 2.4, 2: 8.0}
const NIGHT_FROM := 0.45

var phase := Phase.IDLE
var site := Vector3.ZERO
var fly_seconds := 7.5
var fall_seconds := 12.0
var unlock_seconds := 3.2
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
var _lid: MeshInstance3D
var _smoke: MeshInstance3D
var _beacon: MeshInstance3D
var _sky: MeshInstance3D
var _light: OmniLight3D
var _body: StaticBody3D
var _clock := 0.0
var _sway := 0.0
var _blink := 0.0
var _beep_wait := 0.0
var _lure_id := 0
var _voice: AudioStreamPlayer3D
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


func begin_unlock() -> bool:
	if phase != Phase.LANDED or opened:
		return false
	phase = Phase.UNLOCKING
	unlocking = 0.0
	_beep_wait = 0.0
	_play("hum", -8.0)
	WorldStimuli.sound(WorldStimuli.Kind.HUM, crate_scene(), 22.0, self)
	return true


func cancel_unlock() -> void:
	if phase == Phase.UNLOCKING:
		phase = Phase.LANDED
		unlocking = 0.0


func finish_unlock() -> bool:
	if opened:
		return false
	if phase != Phase.UNLOCKING and phase != Phase.LANDED:
		return false
	phase = Phase.OPENED
	opened = true
	unlocking = unlock_seconds
	if _lid:
		_lid.rotation.x = deg_to_rad(-108.0)
		_lid.position += Vector3(0, 0.12, -0.28)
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


func near(spot: Vector3) -> bool:
	if phase < Phase.LANDED:
		return false
	var here: Vector3 = _zone.to_local(spot) if _zone else spot
	var at := crate_local()
	return Vector2(here.x - at.x, here.z - at.z).length() <= REACH and absf(here.y - at.y) < 3.2


func map_spot() -> Vector2:
	if phase == Phase.IDLE or phase == Phase.OPENED:
		return Vector2.INF
	return Vector2(site.x, site.z)


func glow_energy() -> float:
	var most := 0.0
	if _smoke and _smoke.visible and _smoke.material_override is StandardMaterial3D:
		most = maxf(most, (_smoke.material_override as StandardMaterial3D).emission_energy_multiplier)
	if _beacon and _beacon.material_override is StandardMaterial3D:
		most = maxf(most, (_beacon.material_override as StandardMaterial3D).emission_energy_multiplier)
	if _sky and _sky.visible and _sky.material_override is StandardMaterial3D:
		most = maxf(most, (_sky.material_override as StandardMaterial3D).emission_energy_multiplier)
	return most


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
	_lid = _crate.get_node_or_null("Lid") as MeshInstance3D
	_body = StaticBody3D.new()
	_body.name = "CrateSolid"
	var shape := CollisionShape3D.new()
	var block := BoxShape3D.new()
	block.size = Vector3(1.4, 1.05, 1.12)
	shape.shape = block
	shape.position.y = 0.52
	_body.add_child(shape)
	_body.collision_layer = 0
	add_child(_body)
	_place_fall(0.0)


func _tick_descent(delta: float) -> void:
	_sway += delta
	var t := clampf(_clock / maxf(fall_seconds, 0.05), 0.0, 1.0)
	_place_fall(t)
	if t >= 1.0:
		_land()


func _land() -> void:
	phase = Phase.LANDED
	landed_thud = true
	_place_fall(1.0)
	if _chute:
		_chute.visible = false
	if _body:
		_body.collision_layer = 1
		_body.position = crate_local()
	_raise_beacon()
	_raise_siege()
	_play("thud", -3.0)
	WorldStimuli.crash(crate_scene(), 96.0, self)
	WorldStimuli.lure(_lure_id, crate_scene(), LURE_RADIUS, 8.0)
	_pulse_stimuli()


func _tick_landed(delta: float) -> void:
	if _beacon:
		var on := fmod(_blink, 0.7) < 0.38
		_beacon.visible = on
		if _light:
			_light.light_energy = (7.2 if night_mark else 5.4) if on else 0.6
	if _sky:
		_sky.visible = night_mark and fmod(_blink, 0.55) < 0.4
	if phase == Phase.UNLOCKING:
		unlocking += delta
		_beep_wait -= delta
		if _beep_wait <= 0.0:
			_beep_wait = 0.45
			_play("beep", -10.0)
			WorldStimuli.sound(WorldStimuli.Kind.HUM, crate_scene(), 18.0, self)
		if unlocking >= unlock_seconds:
			finish_unlock()


func _raise_beacon() -> void:
	smoke_on = true
	beacon_on = true
	_smoke = Meshes.smoke_column()
	_smoke.position = site + Vector3(0.15, 0.0, 0.1)
	add_child(_smoke)
	_beacon = Meshes.beacon_lamp()
	_beacon.position = site + Vector3(0, 1.18, 0)
	add_child(_beacon)
	_sky = Meshes.sky_flare(96.0, Meshes.NIGHT_FLARE)
	_sky.position = site
	add_child(_sky)
	_light = OmniLight3D.new()
	_light.light_color = Meshes.BEACON
	_light.omni_range = 34.0
	_light.light_energy = 5.4
	_light.shadow_enabled = false
	_light.position = _beacon.position
	add_child(_light)
	_play("flare", -8.0)
	_paint_markers()


func _paint_markers() -> void:
	night_mark = night_now()
	if _smoke:
		_smoke.visible = smoke_on and not night_mark
	if _sky:
		_sky.visible = beacon_on and night_mark
	if _light:
		_light.light_color = Meshes.NIGHT_FLARE if night_mark else Meshes.BEACON
		_light.omni_range = 42.0 if night_mark else 28.0


func _raise_siege() -> void:
	if _siege_up:
		return
	_siege_up = true
	for i in GUARDS:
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


func _place_fall(t: float) -> void:
	var y := site.y + ALTITUDE * (1.0 - t)
	var sway := sin(_sway * 1.7) * (1.0 - t) * 3.4
	var drift := cos(_sway * 1.15) * (1.0 - t) * 2.2
	var at := Vector3(site.x + sway, y, site.z + drift)
	if _crate:
		_crate.position = at
		_crate.rotation.z = sin(_sway * 1.7) * (1.0 - t) * 0.12
	if _chute:
		_chute.position = at
		_chute.rotation.z = sin(_sway * 1.9) * (1.0 - t) * 0.18
		_chute.rotation.x = cos(_sway * 1.3) * (1.0 - t) * 0.1
	if _body:
		_body.position = at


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
	_lid = null
	_smoke = null
	_beacon = null
	_sky = null
	_light = null
	_body = null
	guards.clear()

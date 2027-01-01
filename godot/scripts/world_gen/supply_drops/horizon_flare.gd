extends Node3D
## A distant distress flare over a POI or road: a burning star that sinks
## under its own parachute, a crackle, a smoking canister on the ground, and a small stash or zombie cluster worth walking toward. One flare lives at a time.

const Beat := preload("res://scripts/beat.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const Meshes := preload("res://scripts/world_gen/supply_drops/supply_drop_meshes.gd")
const Sounds := preload("res://scripts/world_gen/supply_drops/supply_drop_sounds.gd")
const SignalSmoke := preload("res://scripts/world_gen/supply_drops/signal_smoke.gd")
const HUD_PREFS := preload("res://scripts/hud_preferences.gd")
const Zombie := preload("res://scripts/zombie.gd")

const LIFE := 70.0
const STAR_FROM := 128.0  # Metres up when it is fired,
const STAR_TO := 74.0  # and when it burns out.
const SIGNAL_AT := Vector3(1.7, 0, 0.7)  # From the stash, so the smoke is never around it.
const LURE_RADIUS := 74.0
const GUARDS := 3
const TOUGHNESS := {0: 3.0, 1: 2.4}

var _call := Beat.new(0.25)  # What it tells the infected lasts for longer than a second.
var site := Vector3.ZERO
var live := false
var stash_open := false
var stimuli_live := false
var guarded := true  # In a shared world the guards are everybody's, and come from drop_rules.gd.
var kind := "stash"
var life_left := LIFE

var guards: Array[CharacterBody3D] = []

var _zone: Node3D
var _sky: MeshInstance3D
var _signal: SignalSmoke
var _stash: Node3D
var _light: OmniLight3D
var _whole := LIFE
var _blink := 0.0
var _crackle := 0.0
var _lure_id := 0
var _voice: AudioStreamPlayer3D
var _lot := 0  # Counts up with every lot of guards that comes or goes.
var _next_guard := 9300


func setup(zone: Node3D, at: Vector3) -> void:
	name = "HorizonFlare"
	_zone = zone
	site = at
	if not is_finite(site.y):
		site.y = Places.height_at(site.x, site.z)
	_lure_id = get_instance_id()
	if _voice == null:
		_voice = AudioStreamPlayer3D.new()
		_voice.max_distance = 260.0
		_voice.unit_size = 28.0
		add_child(_voice)


func raise(seconds := LIFE, pack := false) -> void:
	clear()
	live = true
	stash_open = false
	kind = "cluster" if pack else "stash"
	life_left = seconds
	var tint := Meshes.NIGHT_FLARE if pack else Meshes.SKY_AMBER
	_sky = Meshes.sky_star(tint)
	add_child(_sky)
	_light = OmniLight3D.new()
	_light.light_color = tint
	_light.omni_range = 150.0
	_light.omni_attenuation = 0.6
	_light.light_energy = 3.0
	_light.shadow_enabled = false
	_sky.add_child(_light)
	_signal = SignalSmoke.new()
	_signal.name = "Smoke"
	_signal.setup(tint.lerp(Color.WHITE, 0.12), 46.0, 2.2)
	var foot := site + SIGNAL_AT
	foot.y = Places.height_at(foot.x, foot.z)
	_signal.position = foot
	add_child(_signal)
	_hang(seconds)
	if not pack:
		_raise_stash()
	elif guarded:
		_raise_cluster()
	_play("crackle", -6.0)
	_pulse()


func tick(delta: float) -> void:
	if not live:
		return
	life_left = maxf(0.0, life_left - delta)
	_blink += delta
	_crackle -= delta
	_hang(_whole)
	_signal.set_night(WorldStimuli.darkness > 0.45)
	_signal.tick(delta)
	if _crackle <= 0.0:
		_crackle = 2.4
		_play("crackle", -11.0)
	if _call.due(delta) > 0.0:
		_pulse()
	if life_left <= 0.0:
		clear()


func waits() -> bool:
	return live and not stash_open and kind == "stash" and _stash != null


func open_stash() -> bool:
	if not live or stash_open or kind != "stash":
		return false
	stash_open = true
	Meshes.open_lid(_stash)
	_play("latch", -7.0)
	WorldStimuli.sound(WorldStimuli.Kind.TOOLS, stash_scene(), 14.0, self)
	return true


## Where the star is by now. It burns unevenly, and dies down in the last few seconds.
func _hang(whole: float) -> void:
	_whole = maxf(whole, 0.1)
	var gone := 1.0 - life_left / _whole
	_sky.position = site + Vector3(-9.0 + 20.0 * gone + sin(_blink * 0.5) * 1.5, lerpf(STAR_FROM, STAR_TO, gone), cos(_blink * 0.4) * 1.5)
	var burn := (0.92 if HUD_PREFS.reduced_flashes() else 0.9 + 0.1 * sin(_blink * 17.0)) * clampf(life_left / 4.0, 0.0, 1.0)
	# By day it is the star that shows, by night what it lights up.
	_light.light_energy = burn * lerpf(0.0, 3.2, clampf(WorldStimuli.darkness * 1.6, 0.0, 1.0))
	(_sky.get_node("Halo") as MeshInstance3D).set_instance_shader_parameter(&"power", burn)


func stash_scene() -> Vector3:
	return _scene_at(site)


func map_spot() -> Vector2:
	if not live:
		return Vector2.INF
	return Vector2(site.x, site.z)


func glow_energy() -> float:
	var most := 0.0
	if _sky and _sky.material_override is StandardMaterial3D:
		most = maxf(most, (_sky.material_override as StandardMaterial3D).emission_energy_multiplier)
	if _signal:
		most = maxf(most, _signal.glow_energy())
	return most


func guard_count() -> int:
	var n := 0
	for zombie in guards:
		if is_instance_valid(zombie):
			n += 1
	return n


func clear() -> void:
	live = false
	stash_open = false
	stimuli_live = false
	life_left = 0.0
	WorldStimuli.drop_lure(_lure_id)
	WorldStimuli.silence(self)
	for child in get_children():
		if child == _voice:
			continue
		remove_child(child)
		child.free()
	_sky = null
	_signal = null
	_stash = null
	_light = null
	guards.clear()
	_lot += 1


func _raise_stash() -> void:
	_stash = Meshes.crate()
	_stash.position = site
	add_child(_stash)
	var body := StaticBody3D.new()
	body.name = "StashSolid"
	var shape := CollisionShape3D.new()
	var block := BoxShape3D.new()
	block.size = Meshes.CRATE_SIZE
	shape.shape = block
	shape.position = site + Vector3(0, block.size.y * 0.5, 0)
	body.add_child(shape)
	add_child(body)


func _raise_cluster() -> void:
	_lot += 1
	var lot := _lot
	for i in GUARDS:
		if i > 0:
			await get_tree().physics_frame  # One at a time. All at once would cost a slow frame.
			if lot != _lot:
				return
		var angle := float(i) * TAU / float(GUARDS)
		var local := site + Vector3(cos(angle) * 5.4, 0.08, sin(angle) * 5.4)
		local.y = Places.height_at(local.x, local.z) + 0.08
		var zombie := CharacterBody3D.new()
		zombie.set_script(Zombie)
		zombie.name = "FlareGuard%d" % i
		zombie.arena_id = _next_guard
		_next_guard += 1
		zombie.kind = Zombie.Kind.WALKER if i < 2 else Zombie.Kind.RUNNER
		zombie.health = float(TOUGHNESS.get(zombie.kind, 3.0))
		zombie.full_health = zombie.health
		zombie.home = _scene_at(site)
		zombie.home_range = 14.0
		zombie.notice_range = 26.0
		zombie.lose_range = 42.0
		if _zone:
			zombie.nav_map = _zone.nav_map
		zombie.position = local
		add_child(zombie)
		guards.append(zombie)


func _pulse() -> void:
	var at := stash_scene()
	WorldStimuli.lure(_lure_id, at, LURE_RADIUS, 2.4)
	WorldStimuli.sound(WorldStimuli.Kind.FLARE, at + Vector3.UP * 6.0, 88.0, self)
	WorldStimuli.sound(WorldStimuli.Kind.GLOW, at + Vector3.UP * 2.0, 70.0, self)
	stimuli_live = WorldStimuli.count() > 0


func _scene_at(local: Vector3) -> Vector3:
	return _zone.to_global(local) if _zone else local


func _play(named: String, db: float) -> void:
	if WorldSfx.silent or _voice == null:
		return
	_voice.stream = Sounds.cue(named)
	_voice.volume_db = db
	_voice.play()

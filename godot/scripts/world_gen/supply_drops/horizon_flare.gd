extends Node3D
## A distant distress flare over a POI or road: a tall sky streak, a crackle, and a small
## stash or zombie cluster worth walking toward. One flare lives at a time.

const Places := preload("res://scripts/world_gen/live_places.gd")
const Meshes := preload("res://scripts/world_gen/supply_drops/supply_drop_meshes.gd")
const Sounds := preload("res://scripts/world_gen/supply_drops/supply_drop_sounds.gd")
const Zombie := preload("res://scripts/zombie.gd")

const REACH := 2.7
const LIFE := 70.0
const LURE_RADIUS := 74.0
const GUARDS := 3
const TOUGHNESS := {0: 3.0, 1: 2.4}

var site := Vector3.ZERO
var live := false
var stash_open := false
var stimuli_live := false
var kind := "stash"
var life_left := LIFE

var guards: Array[CharacterBody3D] = []

var _zone: Node3D
var _sky: MeshInstance3D
var _ember: MeshInstance3D
var _stash: Node3D
var _light: OmniLight3D
var _blink := 0.0
var _crackle := 0.0
var _lure_id := 0
var _voice: AudioStreamPlayer3D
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
	_sky = Meshes.sky_flare(124.0, Meshes.NIGHT_FLARE if pack else Meshes.SKY_AMBER)
	_sky.position = site
	add_child(_sky)
	_ember = Meshes.night_flare()
	_ember.position = site + Vector3(0, 0.55, 0)
	add_child(_ember)
	_light = OmniLight3D.new()
	_light.light_color = Meshes.NIGHT_FLARE if pack else Meshes.SKY_AMBER
	_light.omni_range = 48.0
	_light.light_energy = 6.4
	_light.shadow_enabled = false
	_light.position = site + Vector3(0, 8.0, 0)
	add_child(_light)
	if pack:
		_raise_cluster()
	else:
		_raise_stash()
	_play("crackle", -6.0)
	_pulse()


func tick(delta: float) -> void:
	if not live:
		return
	life_left = maxf(0.0, life_left - delta)
	_blink += delta
	_crackle -= delta
	if _sky:
		_sky.visible = fmod(_blink, 0.62) < 0.46
	if _ember:
		_ember.visible = fmod(_blink, 0.34) < 0.22
	if _light:
		_light.light_energy = 7.0 if fmod(_blink, 0.62) < 0.46 else 1.1
	if _crackle <= 0.0:
		_crackle = 2.4
		_play("crackle", -11.0)
	_pulse()
	if life_left <= 0.0:
		clear()


func near_stash(spot: Vector3) -> bool:
	if not live or stash_open or kind != "stash":
		return false
	var here: Vector3 = _zone.to_local(spot) if _zone else spot
	return Vector2(here.x - site.x, here.z - site.z).length() <= REACH and absf(here.y - site.y) < 3.2


func open_stash() -> bool:
	if not live or stash_open or kind != "stash":
		return false
	stash_open = true
	if _stash:
		var lid := _stash.get_node_or_null("Lid") as MeshInstance3D
		if lid:
			lid.rotation.x = deg_to_rad(-108.0)
			lid.position += Vector3(0, 0.12, -0.28)
	_play("latch", -7.0)
	WorldStimuli.sound(WorldStimuli.Kind.TOOLS, stash_scene(), 14.0, self)
	return true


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
	if _ember and _ember.material_override is StandardMaterial3D:
		most = maxf(most, (_ember.material_override as StandardMaterial3D).emission_energy_multiplier)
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
	_ember = null
	_stash = null
	_light = null
	guards.clear()


func _raise_stash() -> void:
	_stash = Meshes.crate()
	_stash.position = site
	add_child(_stash)
	var body := StaticBody3D.new()
	body.name = "StashSolid"
	var shape := CollisionShape3D.new()
	var block := BoxShape3D.new()
	block.size = Vector3(1.4, 1.05, 1.12)
	shape.shape = block
	shape.position = site + Vector3(0, 0.52, 0)
	body.add_child(shape)
	add_child(body)


func _raise_cluster() -> void:
	for i in GUARDS:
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

extends Node3D
## A roadside convoy ambush: a disabled armored truck, an overturned escort wreck, burning
## flares, exploding fuel drums and a guard pack drawn to the wreckage.

const Beat := preload("res://scripts/beat.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const Meshes := preload("res://scripts/world_gen/supply_drops/supply_drop_meshes.gd")
const Convoy := preload("res://scripts/world_gen/supply_drops/convoy_meshes.gd")
const Sounds := preload("res://scripts/world_gen/supply_drops/supply_drop_sounds.gd")
const Barrel := preload("res://scripts/world_gen/interactive_props/fuel_barrel.gd")
const Zombie := preload("res://scripts/zombie.gd")

const LURE_RADIUS := 88.0
const GUARDS := 5
const WRECK_AT := Vector3(4.4, 0.0, 1.6)
const TOUGHNESS := {0: 3.0, 1: 2.4, 2: 8.0}

var _call := Beat.new(0.25)  # What it tells the infected lasts for longer than a second.
var site := Vector3.ZERO
var yaw := 0.0
var live := false
var truck_searched := false
var wreck_searched := false
var cargo_open := false
var stimuli_live := false
var guarded := true  # In a shared world the guards are everybody's, and come from drop_rules.gd.

var truck: Node3D
var wreck: Node3D
var barrels: Array[Barrel] = []
var flares: Array[Node3D] = []
var guards: Array[CharacterBody3D] = []

var _zone: Node3D
var _lure_id := 0
var _blink := 0.0
var _voice: AudioStreamPlayer3D
var _lot := 0  # Counts up with every lot of guards that comes or goes.
var _next_guard := 8700


func setup(zone: Node3D, at: Vector3, facing: float) -> void:
	name = "ConvoyAmbush"
	_zone = zone
	site = at
	if not is_finite(site.y):
		site.y = Places.height_at(site.x, site.z)
	yaw = facing
	_lure_id = get_instance_id()
	if _voice == null:
		_voice = AudioStreamPlayer3D.new()
		_voice.max_distance = 90.0
		_voice.unit_size = 12.0
		add_child(_voice)


func raise() -> void:
	clear()
	live = true
	truck_searched = false
	wreck_searched = false
	cargo_open = false
	position = site
	rotation.y = yaw
	truck = Convoy.truck()
	truck.transform = _parked(Vector2(0.95, 1.9))
	add_child(truck)
	_solid(truck, Vector3(2.5, 2.3, 4.85), Vector3(0, 1.15, -0.475))
	_solid(truck, Vector3(2.4, 1.3, 1.0), Vector3(0, 0.65, 2.4))
	wreck = Convoy.escort()
	wreck.position = _planted(WRECK_AT)
	add_child(wreck)
	_solid(wreck, Vector3(1.9, 1.3, 4.9), Vector3(0.86, 0.7, 0))
	_solid(wreck, Vector3(1.6, 0.8, 1.8), Vector3(0.86, 1.7, 0.1))
	_raise_flares()
	_raise_barrels()
	if guarded:
		_raise_guards()
	_play("flare", -7.0)
	_pulse()


func tick(delta: float) -> void:
	if not live:
		return
	_blink += delta
	for flare in flares:
		var part := _blink * 23.0 + flare.position.x * 5.0
		var bright := 0.86 + 0.1 * sin(part) + 0.08 * sin(part * 2.7)
		(flare.get_node(^"Ember") as Node3D).scale = Vector3(bright, bright * 1.1, bright)
		(flare.get_node(^"Halo") as GeometryInstance3D).set_instance_shader_parameter(&"power", bright)
		(flare.get_node(^"Light") as OmniLight3D).light_energy = lerpf(0.45, 3.6, WorldStimuli.darkness) * bright
	for barrel in barrels:
		if is_instance_valid(barrel) and not barrel.dead:
			barrel.tick(delta)
	if _call.due(delta) > 0.0:
		_pulse()


func search_truck() -> bool:
	if not live or truck_searched:
		return false
	truck_searched = true
	_play("latch", -8.0)
	WorldStimuli.sound(WorldStimuli.Kind.TOOLS, truck_scene(), 14.0, self)
	return true


func search_wreck() -> bool:
	if not live or wreck_searched:
		return false
	wreck_searched = true
	_play("latch", -8.0)
	WorldStimuli.sound(WorldStimuli.Kind.TOOLS, wreck_scene(), 14.0, self)
	return true


func open_cargo() -> bool:
	if not live or cargo_open:
		return false
	cargo_open = true
	Convoy.open_doors(truck)
	_play("latch", -5.0)
	WorldStimuli.sound(WorldStimuli.Kind.CRASH, cargo_scene(), 28.0, self)
	return true


func blow_barrel(index := 0) -> bool:
	if index < 0 or index >= barrels.size():
		return false
	var barrel := barrels[index]
	if barrel.dead or not barrel.grounded:
		return false
	barrel.light(0.0)
	barrel.tick(0.02)
	WorldStimuli.crash(barrel.global_position, 80.0, barrel)
	return barrel.dead


func truck_local() -> Vector3:
	return site


func wreck_local() -> Vector3:
	return site + Basis(Vector3.UP, yaw) * _planted(WRECK_AT)


func cargo_local() -> Vector3:
	return site + Basis(Vector3.UP, yaw) * Vector3(0, 0, -3.1)


func truck_scene() -> Vector3:
	return _scene_at(truck_local())


func wreck_scene() -> Vector3:
	return _scene_at(wreck_local())


func cargo_scene() -> Vector3:
	return _scene_at(cargo_local())


func map_spot() -> Vector2:
	if not live:
		return Vector2.INF
	return Vector2(site.x, site.z)


func flare_energy() -> float:
	var most := 0.0
	for flare in flares:
		var ember := flare.get_node_or_null("Ember") as MeshInstance3D
		if ember and ember.material_override is StandardMaterial3D:
			most = maxf(most, (ember.material_override as StandardMaterial3D).emission_energy_multiplier)
	return most


func guard_count() -> int:
	var n := 0
	for zombie in guards:
		if is_instance_valid(zombie):
			n += 1
	return n


func clear() -> void:
	live = false
	WorldStimuli.drop_lure(_lure_id)
	WorldStimuli.silence(self)
	for child in get_children():
		if child == _voice:
			continue
		remove_child(child)
		child.free()
	truck = null
	wreck = null
	barrels.clear()
	flares.clear()
	guards.clear()
	_lot += 1


## Where the truck stands with a wheel this far out to each corner, tilted as the ground is.
func _parked(wheel: Vector2) -> Transform3D:
	var corners: Array[Vector3] = []
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		corners.append(_planted(Vector3(corner.x * wheel.x, 0, corner.y * wheel.y)))
	var across := (corners[1] + corners[2] - corners[0] - corners[3]).normalized()
	var along := (corners[2] + corners[3] - corners[0] - corners[1]).normalized()
	var up := along.cross(across).normalized()
	return Transform3D(Basis(across, up, across.cross(up)), (corners[0] + corners[1] + corners[2] + corners[3]) / 4.0)


## A place beside the truck, set down on the ground there.
func _planted(at: Vector3) -> Vector3:
	var there := site + Basis(Vector3.UP, yaw) * at
	return Vector3(at.x, Places.height_at(there.x, there.z) - site.y, at.z)


func _raise_flares() -> void:
	var spots: Array[Vector3] = [
		Vector3(-2.4, 0.0, 2.8), Vector3(2.6, 0.0, 2.2), Vector3(-1.8, 0.0, -3.4), Vector3(3.2, 0.0, -2.6),
	]
	for spot in spots:
		var at := _planted(spot)
		var flare := Meshes.road_flare()
		flare.position = at
		add_child(flare)
		flares.append(flare)
		var light := OmniLight3D.new()
		light.light_color = Meshes.FLARE
		light.omni_range = 9.0
		light.light_energy = 0.45  # tick() turns it up as it gets dark.
		light.shadow_enabled = false
		light.name = "Light"
		light.position = Vector3.UP * 0.5
		flare.add_child(light)


func _raise_barrels() -> void:
	var spots: Array[Vector3] = [Vector3(-3.1, 0.0, -0.6), Vector3(2.8, 0.0, -1.1), Vector3(-2.6, 0.0, -2.8)]
	for i in spots.size():
		var barrel := Barrel.new()
		var local := _planted(spots[i])
		barrel.setup(&"convoy", local, 0.0)
		add_child(barrel)
		barrel.ground(local, Vector3.UP)
		barrel.burst.connect(_on_barrel_burst)
		barrels.append(barrel)


func _raise_guards() -> void:
	_lot += 1
	var lot := _lot
	for i in GUARDS:
		if i > 0:
			await get_tree().physics_frame  # One at a time. All at once would cost a slow frame.
			if lot != _lot:
				return
		var angle := float(i) * TAU / float(GUARDS)
		var local := Vector3(cos(angle) * 6.5, 0.08, sin(angle) * 6.5)
		var zombie := CharacterBody3D.new()
		zombie.set_script(Zombie)
		zombie.name = "ConvoyGuard%d" % i
		zombie.arena_id = _next_guard
		_next_guard += 1
		zombie.kind = Zombie.Kind.WALKER if i < 4 else Zombie.Kind.RUNNER
		zombie.health = float(TOUGHNESS.get(zombie.kind, 3.0))
		zombie.full_health = zombie.health
		zombie.home = _scene_at(site)
		zombie.home_range = 16.0
		zombie.notice_range = 28.0
		zombie.lose_range = 46.0
		if _zone:
			zombie.nav_map = _zone.nav_map
		zombie.position = local
		add_child(zombie)
		guards.append(zombie)


func _on_barrel_burst(barrel: StaticBody3D) -> void:
	WorldStimuli.crash(barrel.global_position, 86.0, barrel)
	_play("thud", -4.0)


func _pulse() -> void:
	var at := truck_scene()
	WorldStimuli.lure(_lure_id, at, LURE_RADIUS, 2.6)
	WorldStimuli.sound(WorldStimuli.Kind.FLARE, at, 70.0, self)
	WorldStimuli.sound(WorldStimuli.Kind.GLOW, at + Vector3.UP * 0.6, 48.0, self)
	stimuli_live = WorldStimuli.count() > 0


func _scene_at(local: Vector3) -> Vector3:
	return _zone.to_global(local) if _zone else local


func _solid(host: Node3D, size: Vector3, at: Vector3) -> void:
	var body := StaticBody3D.new()
	body.name = "Solid"
	var shape := CollisionShape3D.new()
	var block := BoxShape3D.new()
	block.size = size
	shape.shape = block
	shape.position = at
	body.add_child(shape)
	host.add_child(body)


func _play(named: String, db: float) -> void:
	if WorldSfx.silent or _voice == null:
		return
	_voice.stream = Sounds.cue(named)
	_voice.volume_db = db
	_voice.play()

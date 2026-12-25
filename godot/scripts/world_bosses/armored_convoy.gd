extends Node3D
## A live armored raider convoy: lead escort, gun-truck and tail escort rolling a highway.
##
## Tires slow or stop the rig. The glowing radiator takes crit damage and starts to smoke.
## When the convoy is disabled the rear vault doors blow open and a Military Vault Crate drops.

const Places := preload("res://scripts/world_gen/live_places.gd")
const Meshes := preload("res://scripts/world_bosses/boss_mesh.gd")
const Weak := preload("res://scripts/world_bosses/weak_point.gd")
const Loot := preload("res://scripts/world_bosses/boss_loot.gd")

const CRUISE := 11.0
const HULL := 220.0
const TIRE_HP := 28.0
const RAD_HP := 46.0
const TIRE_COUNT := 6
const ENGAGE := 110.0
const FIRE_EVERY := 1.15
const FLOOD_REACH := 42.0
const FLOOD_CONE := 0.38

var live := false
var disabled := false
var vault_open := false
var smoking := false
var burning := false
var stimuli_live := false
var health := HULL
var max_health := HULL
var radiator := RAD_HP
var tires_left := TIRE_COUNT
var speed := CRUISE
var along := 0.0
var route_id: StringName = &"valley_highway"
var waypoints: Array[Vector3] = []
var loot: Loot
var last_hit := ""
var last_mult := 1.0
var just_shot := false
var replica := false

var lead: Node3D
var rig: Node3D
var tail: Node3D
var tires: Array[Weak] = []
var radiator_point: Weak
var hull_point: Weak

var _zone: Node3D
var _door_l: MeshInstance3D
var _door_r: MeshInstance3D
var _smoke: MeshInstance3D
var _fire_wait := 0.0
var _pulse := 0.0
var _beam_id := 0
var _flood: SpotLight3D
var _tire_hp: Array[float] = []
var _span := 0.0


func setup(zone: Node3D, route: Array[Vector3], named: StringName = &"valley_highway") -> void:
	name = "ArmoredConvoy"
	_zone = zone
	route_id = named
	waypoints = route.duplicate()
	_span = _route_length()
	_beam_id = get_instance_id()


func raise() -> void:
	clear()
	if waypoints.size() < 2:
		return
	live = true
	disabled = false
	vault_open = false
	smoking = false
	burning = false
	health = HULL
	radiator = RAD_HP
	tires_left = TIRE_COUNT
	speed = CRUISE
	along = 0.0
	_tire_hp.clear()
	for i in TIRE_COUNT:
		_tire_hp.append(TIRE_HP)
	lead = Meshes.escort_truck()
	lead.name = "LeadEscort"
	add_child(lead)
	rig = Meshes.gun_truck()
	add_child(rig)
	tail = Meshes.escort_truck()
	tail.name = "TailEscort"
	add_child(tail)
	_door_l = rig.get_node_or_null("DoorL") as MeshInstance3D
	_door_r = rig.get_node_or_null("DoorR") as MeshInstance3D
	_raise_points()
	_raise_flood()
	_place_column()
	_pulse_stimuli(0.0)


func tick(delta: float) -> void:
	if not live:
		return
	if not disabled:
		if not replica:
			along = minf(along + speed * delta, _span)
			if along >= _span - 0.4:
				along = 0.0
		_place_column()
		_fire_wait -= delta
		if _fire_wait <= 0.0:
			_fire_wait = FIRE_EVERY
			_gunfire()
	_pulse_stimuli(delta)
	_spin_flood()


func hit_part(part: String, amount: float, _zone_hit: int = 0) -> bool:
	if replica or not live or disabled or amount <= 0.0:
		return false
	last_hit = part
	var dealt := amount
	if part.begins_with("tire"):
		last_mult = 1.35
		dealt = amount * last_mult
		_hurt_tire(part, amount)
		health -= dealt * 0.35
	elif part == "radiator":
		last_mult = 2.4
		dealt = amount * last_mult
		radiator = maxf(0.0, radiator - amount)
		health -= dealt
		smoking = true
		_ensure_smoke()
		if radiator <= 0.0:
			burning = true
	else:
		last_mult = 1.0
		health -= dealt
	if health <= 0.0 or tires_left <= 0:
		disable()
		return true
	_refresh_speed()
	return false


func disable() -> void:
	if disabled:
		return
	disabled = true
	speed = 0.0
	health = maxf(health, 0.0)
	_blow_vault()
	_drop_loot()
	_hush_points()
	WorldStimuli.crash(rig_scene(), 70.0, self)


func search_loot() -> Dictionary:
	if loot == null or loot.searched:
		return {}
	return loot.search()


func map_spot() -> Vector2:
	if not live:
		return Vector2.INF
	var at := rig_local()
	return Vector2(at.x, at.z)


func rig_local() -> Vector3:
	return _sample(along)


func rig_scene() -> Vector3:
	var at := rig_local()
	return _zone.to_global(at) if _zone else at


func phase_name() -> String:
	if disabled:
		return "DISABLED"
	if tires_left <= 2:
		return "CRIPPLED"
	if smoking:
		return "OVERHEATING"
	return "ROLLING"


func glow_energy() -> float:
	return Meshes.GLOW_FLOOD


func scale_ok() -> bool:
	if rig == null:
		return false
	var box := Meshes.mesh_bounds(rig)
	return box.size.x <= 3.2 and box.size.y <= 3.4 and box.size.z <= 8.0 and box.size.z >= 5.0


func clear() -> void:
	live = false
	disabled = false
	stimuli_live = false
	WorldStimuli.silence(self)
	WorldStimuli.end_beam(_beam_id)
	for child in get_children():
		child.queue_free()
	lead = null
	rig = null
	tail = null
	loot = null
	tires.clear()
	radiator_point = null
	hull_point = null
	_flood = null
	_smoke = null
	_door_l = null
	_door_r = null


func _raise_points() -> void:
	hull_point = Weak.new()
	hull_point.setup("hull", 1.6, self)
	hull_point.position = Vector3(0, 1.2, 0)
	rig.add_child(hull_point)
	radiator_point = Weak.new()
	radiator_point.setup("radiator", 0.48, self)
	radiator_point.position = Vector3(0, 1.15, 3.32)
	rig.add_child(radiator_point)
	var zs: Array[float] = [2.15, 0.15, -2.05]
	var n := 0
	for side in [-1.0, 1.0]:
		for z in zs:
			var tire := Weak.new()
			tire.setup("tire%d" % n, 0.5, self)
			tire.position = Vector3(side * 1.22, 0.48, z)
			rig.add_child(tire)
			tires.append(tire)
			n += 1


func _raise_flood() -> void:
	_flood = SpotLight3D.new()
	_flood.name = "Floodlight"
	_flood.light_color = Color("FFE7A8")
	_flood.light_energy = 4.2
	_flood.spot_range = FLOOD_REACH
	_flood.spot_angle = rad_to_deg(FLOOD_CONE)
	_flood.position = Vector3(0, 2.35, 2.9)
	_flood.rotation_degrees = Vector3(-12, 180, 0)
	rig.add_child(_flood)


func _hurt_tire(part: String, amount: float) -> void:
	var index := int(part.trim_prefix("tire"))
	if index < 0 or index >= _tire_hp.size():
		return
	if _tire_hp[index] <= 0.0:
		return
	_tire_hp[index] -= amount
	if _tire_hp[index] <= 0.0:
		_tire_hp[index] = 0.0
		tires_left = maxi(0, tires_left - 1)
		if index < tires.size():
			tires[index].hush()
	_refresh_speed()


func _refresh_speed() -> void:
	if disabled or tires_left <= 0:
		speed = 0.0
		return
	if tires_left >= TIRE_COUNT:
		speed = CRUISE
	elif tires_left >= 5:
		speed = CRUISE * 0.78
	elif tires_left >= 3:
		speed = CRUISE * 0.55
	elif tires_left >= 1:
		speed = CRUISE * 0.22
	else:
		speed = 0.0
	if smoking:
		speed *= 0.82


func _blow_vault() -> void:
	vault_open = true
	if _door_l:
		_door_l.rotation.y = deg_to_rad(-108.0)
		_door_l.position += Vector3(-0.45, 0, -0.2)
	if _door_r:
		_door_r.rotation.y = deg_to_rad(108.0)
		_door_r.position += Vector3(0.45, 0, -0.2)


func _drop_loot() -> void:
	if loot != null:
		return
	loot = Loot.new()
	var at := rig_local() + Vector3(0, 0, -4.4)
	at.y = Places.height_at(at.x, at.z)
	loot.setup(at, {"kind": "vault", "cash": 320, "scrap": 80, "blueprint": "heavy_drum", "gun": "scar"})
	add_child(loot)


func _hush_points() -> void:
	if hull_point:
		hull_point.hush()
	if radiator_point:
		radiator_point.hush()
	for tire in tires:
		tire.hush()


func _place_column() -> void:
	var here := _sample(along)
	var ahead := _sample(minf(along + 1.2, _span))
	var yaw := atan2(ahead.x - here.x, ahead.z - here.z)
	rig.position = here
	rig.rotation.y = yaw
	var lead_at := _sample(minf(along + 9.5, _span))
	lead.position = lead_at
	lead.rotation.y = yaw
	var tail_at := _sample(maxf(along - 9.5, 0.0))
	tail.position = tail_at
	tail.rotation.y = yaw


func muzzle() -> Vector3:
	return rig_scene() + Vector3.UP * 2.5


func pack() -> Dictionary:
	return {
		"live": live,
		"disabled": disabled,
		"vault": vault_open,
		"along": snappedf(along, 0.05),
		"health": snappedf(health, 0.1),
		"radiator": snappedf(radiator, 0.1),
		"tires": tires_left,
		"speed": snappedf(speed, 0.05),
		"smoke": smoking,
		"route": String(route_id),
		"loot": loot != null,
	}


func follow(data: Dictionary) -> void:
	replica = true
	if bool(data.get("live", false)) and not live:
		raise()
	if not live:
		return
	along = float(data.get("along", along))
	health = float(data.get("health", health))
	radiator = float(data.get("radiator", radiator))
	tires_left = int(data.get("tires", tires_left))
	speed = float(data.get("speed", speed))
	smoking = bool(data.get("smoke", smoking))
	if smoking:
		_ensure_smoke()
	_refresh_speed()
	_place_column()
	if bool(data.get("disabled", false)) and not disabled:
		disable()
	elif bool(data.get("loot", false)) and loot == null:
		_drop_loot()


func _gunfire() -> void:
	if rig == null:
		return
	just_shot = true
	WorldStimuli.gunshot("m4", muzzle(), false, self)
	if DisplayServer.get_name() == "headless" or rig == null:
		return
	var shot := Meshes.tracer()
	shot.position = Vector3(0, 2.58, 1.1)
	rig.add_child(shot)
	get_tree().create_timer(0.12).timeout.connect(shot.queue_free)


func _pulse_stimuli(delta: float) -> void:
	_pulse += delta
	if not live or rig == null:
		return
	stimuli_live = true
	var at := rig_scene()
	WorldStimuli.engine(at, 0.85 if not disabled else 0.15, self)
	WorldStimuli.sound(WorldStimuli.Kind.GLOW, at + Vector3.UP * 2.3, 36.0, self)
	if _flood:
		var from := _flood.global_position
		var ahead := -_flood.global_transform.basis.z
		WorldStimuli.beam(_beam_id, from, ahead, FLOOD_REACH, FLOOD_CONE)


func _spin_flood() -> void:
	if _flood:
		_flood.light_energy = 3.6 + 0.6 * sin(Time.get_ticks_msec() * 0.004)


func _ensure_smoke() -> void:
	if _smoke != null or rig == null:
		return
	_smoke = Meshes.smoke_puff()
	_smoke.position = Vector3(0, 1.6, 2.6)
	rig.add_child(_smoke)


func _sample(distance: float) -> Vector3:
	if waypoints.is_empty():
		return Vector3.ZERO
	if waypoints.size() == 1:
		return waypoints[0]
	var left := clampf(distance, 0.0, _span)
	for i in waypoints.size() - 1:
		var a: Vector3 = waypoints[i]
		var b: Vector3 = waypoints[i + 1]
		var step := a.distance_to(b)
		if left <= step or i == waypoints.size() - 2:
			var t := 0.0 if step < 0.001 else clampf(left / step, 0.0, 1.0)
			var at := a.lerp(b, t)
			at.y = Places.height_at(at.x, at.z)
			return at
		left -= step
	return waypoints[waypoints.size() - 1]


func _route_length() -> float:
	var total := 0.0
	for i in waypoints.size() - 1:
		total += waypoints[i].distance_to(waypoints[i + 1])
	return total

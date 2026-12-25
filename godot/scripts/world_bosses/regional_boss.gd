extends Node3D
## One grounded regional world boss: Ironclad Captain, Bastion Rig, or Valkyrie gunship.
##
## Scale stays human or vehicle. Weak points take multiplier damage. Combat runs in three
## phases. Defeat drops a searchable reward crate.

const Places := preload("res://scripts/world_gen/live_places.gd")
const Meshes := preload("res://scripts/world_bosses/boss_mesh.gd")
const Weak := preload("res://scripts/world_bosses/weak_point.gd")
const Loot := preload("res://scripts/world_bosses/boss_loot.gd")

enum Kind { CAPTAIN, BASTION, VALKYRIE }

const TITLES := {
	Kind.CAPTAIN: "IRONCLAD RAIDER CAPTAIN",
	Kind.BASTION: "BASTION RIG",
	Kind.VALKYRIE: "VALKYRIE DRONE-CHOPPER",
}
const HEALTH := {Kind.CAPTAIN: 160.0, Kind.BASTION: 280.0, Kind.VALKYRIE: 210.0}
const WEAK_MULT := {Kind.CAPTAIN: 2.5, Kind.BASTION: 2.35, Kind.VALKYRIE: 2.6}
const ENGAGE := 120.0
const FIRE_EVERY := 1.05

var kind := Kind.CAPTAIN
var live := false
var dead := false
var health := 160.0
var max_health := 160.0
var phase := 1
var site := Vector3.ZERO
var yaw := 0.0
var loot: Loot
var last_hit := ""
var last_mult := 1.0
var smoking := false
var stimuli_live := false
var plates_down := false
var flares_out := false
var just_shot := false
var replica := false

var body: Node3D
var weak: Weak
var hull: Weak

var _zone: Node3D
var _player: Node3D
var _fire_wait := 0.0
var _patrol := 0.0
var _beam_id := 0
var _lamp: SpotLight3D
var _smoke: MeshInstance3D
var _home := Vector3.ZERO


func setup(zone: Node3D, who: Node3D, which: Kind, at: Vector3, facing := 0.0) -> void:
	name = String(TITLES[which]).replace(" ", "")
	_zone = zone
	_player = who
	kind = which
	site = at
	if not is_finite(site.y):
		site.y = Places.height_at(site.x, site.z)
	yaw = facing
	_home = site
	_beam_id = get_instance_id()
	max_health = float(HEALTH[which])
	health = max_health


func raise() -> void:
	clear()
	live = true
	dead = false
	phase = 1
	health = max_health
	smoking = false
	plates_down = false
	flares_out = false
	position = site
	rotation.y = yaw
	match kind:
		Kind.CAPTAIN:
			body = Meshes.captain()
		Kind.BASTION:
			body = Meshes.bastion_rig()
		Kind.VALKYRIE:
			body = Meshes.valkyrie()
			body.position.y = 16.0
	add_child(body)
	_raise_points()
	_raise_lamp()
	_pulse()


func tick(delta: float) -> void:
	if not live or dead:
		return
	_patrol += delta
	if not replica:
		_move(delta)
	_fire_wait -= delta
	if _fire_wait <= 0.0:
		_fire_wait = FIRE_EVERY * (0.72 if phase >= 2 else 1.0)
		_attack()
	_pulse()
	if not replica:
		_face_player()


func hit_part(part: String, amount: float, _zone_hit: int = 0) -> bool:
	if replica or not live or dead or amount <= 0.0:
		return false
	last_hit = part
	var weak_ids := _weak_ids()
	if part in weak_ids:
		last_mult = float(WEAK_MULT[kind])
	elif part.begins_with("plate") and not plates_down:
		last_mult = 0.45
	elif part == "shield" and kind == Kind.CAPTAIN:
		last_mult = 0.4
	else:
		last_mult = 1.0
	health -= amount * last_mult
	_refresh_phase()
	if health <= 0.0:
		defeat()
		return true
	return false


func defeat() -> void:
	if dead:
		return
	dead = true
	health = 0.0
	phase = 3
	smoking = true
	_ensure_smoke()
	if weak:
		weak.hush()
	if hull:
		hull.hush()
	_drop_loot()
	WorldStimuli.crash(scene_at(), 64.0, self)
	WorldStimuli.end_beam(_beam_id)


func search_loot() -> Dictionary:
	if loot == null or loot.searched:
		return {}
	return loot.search()


func title() -> String:
	return String(TITLES[kind])


func phase_name() -> String:
	if dead:
		return "DOWN"
	match phase:
		1:
			return "PHASE 1"
		2:
			return "PHASE 2"
		_:
			return "PHASE 3"


func map_spot() -> Vector2:
	if not live:
		return Vector2.INF
	var at := local_at()
	return Vector2(at.x, at.z)


func local_at() -> Vector3:
	return position if not is_inside_tree() else (_zone.to_local(global_position) if _zone else global_position)


func scene_at() -> Vector3:
	return global_position if is_inside_tree() else site


func scale_ok() -> bool:
	if body == null:
		return false
	var box := Meshes.mesh_bounds(body)
	match kind:
		Kind.CAPTAIN:
			return box.size.y >= 1.55 and box.size.y <= 2.15 and box.size.x <= 1.5
		Kind.BASTION:
			return box.size.z >= 6.0 and box.size.z <= 8.6 and box.size.y <= 3.8 and box.size.x <= 3.4
		Kind.VALKYRIE:
			return box.size.z >= 7.0 and box.size.z <= 13.0 and box.size.x <= 13.5 and box.size.y <= 4.2
	return false


func glow_energy() -> float:
	return Meshes.GLOW_VENT if kind == Kind.CAPTAIN else (Meshes.GLOW_ENGINE if kind == Kind.VALKYRIE else Meshes.GLOW_FLOOD)


func clear() -> void:
	live = false
	stimuli_live = false
	WorldStimuli.silence(self)
	WorldStimuli.end_beam(_beam_id)
	for child in get_children():
		child.queue_free()
	body = null
	weak = null
	hull = null
	loot = null
	_lamp = null
	_smoke = null


func _weak_ids() -> Array[String]:
	match kind:
		Kind.CAPTAIN:
			return ["vents"]
		Kind.BASTION:
			return ["manifold"]
		Kind.VALKYRIE:
			return ["engine_l", "engine_r"]
	return []


func _raise_points() -> void:
	hull = Weak.new()
	hull.setup("hull", 1.1 if kind == Kind.CAPTAIN else 2.0, self)
	hull.position = Vector3(0, 1.2 if kind != Kind.VALKYRIE else 1.6, 0)
	body.add_child(hull)
	weak = Weak.new()
	match kind:
		Kind.CAPTAIN:
			weak.setup("vents", 0.28, self)
			weak.position = Vector3(0, 1.38, -0.32)
			var shield := Weak.new()
			shield.setup("shield", 0.55, self)
			shield.position = Vector3(-0.28, 1.05, 0.38)
			body.add_child(shield)
		Kind.BASTION:
			weak.setup("manifold", 0.42, self)
			weak.position = Vector3(1.28, 1.15, -1.6)
			var plate_l := Weak.new()
			plate_l.setup("plate_l", 0.7, self)
			plate_l.position = Vector3(-1.42, 1.05, -0.2)
			body.add_child(plate_l)
			var plate_r := Weak.new()
			plate_r.setup("plate_r", 0.7, self)
			plate_r.position = Vector3(1.42, 1.05, -0.2)
			body.add_child(plate_r)
		Kind.VALKYRIE:
			weak.setup("engine_l", 0.36, self)
			weak.position = Vector3(-1.15, 1.85, -1.15)
			var engine_r := Weak.new()
			engine_r.setup("engine_r", 0.36, self)
			engine_r.position = Vector3(1.15, 1.85, -1.15)
			body.add_child(engine_r)
	body.add_child(weak)


func _raise_lamp() -> void:
	if kind == Kind.CAPTAIN:
		return
	_lamp = SpotLight3D.new()
	_lamp.name = "Searchlight"
	_lamp.light_color = Color("FFE7A8")
	_lamp.light_energy = 5.0
	_lamp.spot_range = 56.0 if kind == Kind.VALKYRIE else 38.0
	_lamp.spot_angle = 18.0
	if kind == Kind.VALKYRIE:
		_lamp.position = Vector3(0, 1.05, 2.4)
		_lamp.rotation_degrees = Vector3(-55, 180, 0)
	else:
		_lamp.position = Vector3(0, 3.12, -0.3)
		_lamp.rotation_degrees = Vector3(-70, 0, 0)
	body.add_child(_lamp)


func _refresh_phase() -> void:
	var share := health / maxf(max_health, 1.0)
	var next := 1
	if share <= 0.34:
		next = 3
	elif share <= 0.66:
		next = 2
	if next == phase:
		return
	phase = next
	if phase >= 2:
		smoking = true
		_ensure_smoke()
		if kind == Kind.BASTION:
			plates_down = true
			_drop_plates()
		if kind == Kind.VALKYRIE:
			flares_out = true
			_pop_flares()
		if kind == Kind.CAPTAIN:
			_pop_smoke_can()


func _drop_plates() -> void:
	if body == null:
		return
	for named in ["PlateL", "PlateR"]:
		var plate := body.get_node_or_null(named) as MeshInstance3D
		if plate:
			plate.position.y -= 0.55
			plate.rotation.z = deg_to_rad(18.0 if named == "PlateL" else -18.0)


func _pop_flares() -> void:
	if body == null:
		return
	for i in 3:
		var flare := Meshes.box(Vector3(0.08, 0.08, 0.22), Meshes.FLARE, true, Meshes.GLOW_FIRE)
		flare.position = Vector3(-0.4 + 0.4 * float(i), 1.2, -2.2)
		body.add_child(flare)
	WorldStimuli.crash(scene_at(), 48.0, self)


func _pop_smoke_can() -> void:
	WorldStimuli.lure(get_instance_id(), scene_at() + Vector3.UP, 42.0, 8.0)


func _move(delta: float) -> void:
	match kind:
		Kind.CAPTAIN:
			_walk_captain(delta)
		Kind.BASTION:
			_roll_bastion(delta)
		Kind.VALKYRIE:
			_sweep_valkyrie(delta)


func _walk_captain(delta: float) -> void:
	if _player == null:
		return
	var here := local_at()
	var prey: Vector3 = _zone.to_local(_player.global_position) if _zone else _player.global_position
	var gap := Vector2(prey.x - here.x, prey.z - here.z)
	if gap.length() < 4.5 or gap.length() > ENGAGE:
		return
	var step := gap.normalized() * (2.4 if phase == 1 else 3.1) * delta
	var next := here + Vector3(step.x, 0, step.y)
	# The captain holds at the edge of the safe camp instead of following prey inside.
	if _zone and _zone.has_method("in_camp") and _zone.in_camp(_zone.to_global(next)) and not _zone.in_camp(_zone.to_global(here)):
		return
	next.y = Places.height_at(next.x, next.z)
	position = next


func _roll_bastion(delta: float) -> void:
	var next := _home + Vector3(sin(_patrol * 0.18) * 18.0, 0, cos(_patrol * 0.14) * 14.0)
	next.y = Places.height_at(next.x, next.z)
	position = position.lerp(next, clampf(delta * 1.4, 0.0, 1.0))


func _sweep_valkyrie(delta: float) -> void:
	var next := _home + Vector3(sin(_patrol * 0.22) * 36.0, 0, cos(_patrol * 0.17) * 28.0)
	next.y = Places.height_at(next.x, next.z)
	position = position.lerp(next, clampf(delta * 1.1, 0.0, 1.0))
	if body:
		var rotor := body.get_node_or_null("Rotor") as MeshInstance3D
		if rotor:
			rotor.rotation.y += delta * 14.0


func _face_player() -> void:
	if _player == null or kind == Kind.VALKYRIE:
		return
	var prey: Vector3 = _player.global_position
	var look := prey - global_position
	look.y = 0.0
	if look.length() > 0.2:
		rotation.y = atan2(look.x, look.z)


func muzzle() -> Vector3:
	if kind == Kind.VALKYRIE and body:
		return body.global_position + Vector3.UP * 1.15
	return scene_at() + Vector3.UP * (1.3 if kind == Kind.CAPTAIN else 2.6)


func pack() -> Dictionary:
	var at := local_at()
	return {
		"kind": kind,
		"live": live,
		"dead": dead,
		"health": snappedf(health, 0.1),
		"phase": phase,
		"x": snappedf(at.x, 0.05),
		"y": snappedf(at.y, 0.05),
		"z": snappedf(at.z, 0.05),
		"yaw": snappedf(rotation.y, 0.01),
		"loot": loot != null,
		"smoke": smoking,
	}


func follow(data: Dictionary) -> void:
	replica = true
	if bool(data.get("live", false)) and not live:
		raise()
	if not live:
		return
	health = float(data.get("health", health))
	phase = int(data.get("phase", phase))
	smoking = bool(data.get("smoke", smoking))
	if smoking:
		_ensure_smoke()
	position = Vector3(float(data.get("x", position.x)), float(data.get("y", position.y)), float(data.get("z", position.z)))
	rotation.y = float(data.get("yaw", rotation.y))
	if bool(data.get("dead", false)) and not dead:
		defeat()
	elif bool(data.get("loot", false)) and loot == null:
		_drop_loot()


func shot_damage() -> float:
	match kind:
		Kind.CAPTAIN:
			return 9.0 if phase < 3 else 12.0
		Kind.BASTION:
			return 11.0 if phase < 3 else 14.0
		_:
			return 8.0 if phase < 3 else 11.0


func shot_reach() -> float:
	return 78.0 if kind == Kind.CAPTAIN else 110.0


func _attack() -> void:
	just_shot = true
	var at := muzzle()
	WorldStimuli.gunshot("m4" if kind != Kind.BASTION else "lmg_tan", at, false, self)
	if body and DisplayServer.get_name() != "headless":
		var shot := Meshes.tracer()
		shot.position = Vector3(0.2, 1.25 if kind == Kind.CAPTAIN else 2.8, 0.6)
		body.add_child(shot)
		get_tree().create_timer(0.12).timeout.connect(shot.queue_free)
	if kind == Kind.CAPTAIN and phase >= 2:
		WorldStimuli.sound(WorldStimuli.Kind.FLARE, scene_at(), 22.0, self)


func _pulse() -> void:
	if not live or dead:
		return
	stimuli_live = true
	var at := scene_at()
	if kind == Kind.CAPTAIN:
		WorldStimuli.sound(WorldStimuli.Kind.GLOW, at + Vector3.UP * 1.4, 18.0, self)
	else:
		WorldStimuli.engine(at, 0.7, self)
		WorldStimuli.sound(WorldStimuli.Kind.GLOW, at + Vector3.UP * 2.0, 40.0, self)
	if _lamp:
		WorldStimuli.beam(_beam_id, _lamp.global_position, -_lamp.global_transform.basis.z, _lamp.spot_range, deg_to_rad(_lamp.spot_angle))
		if kind == Kind.BASTION:
			_lamp.rotation.y += 0.04


func _ensure_smoke() -> void:
	if _smoke != null or body == null:
		return
	_smoke = Meshes.smoke_puff()
	_smoke.position = Vector3(0, 1.8 if kind != Kind.VALKYRIE else 2.2, 0)
	body.add_child(_smoke)


func _drop_loot() -> void:
	if loot != null:
		return
	loot = Loot.new()
	var pay := {"kind": "boss", "cash": 280, "scrap": 64, "blueprint": "thermal_optic", "gun": "m4"}
	if kind == Kind.BASTION:
		pay = {"kind": "boss", "cash": 360, "scrap": 90, "blueprint": "heavy_drum", "gun": "lmg_tan"}
	elif kind == Kind.VALKYRIE:
		pay = {"kind": "boss", "cash": 340, "scrap": 78, "blueprint": "suppressor_can", "gun": "scar"}
	loot.setup(Vector3(1.6, 0.0, 1.2), pay)
	add_child(loot)

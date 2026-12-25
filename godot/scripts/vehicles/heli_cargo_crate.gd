extends Node3D
## One parachute crate. heli_cargo_drop.gd makes these; this falls, lands and marks itself.

const WorldGrade := preload("res://scripts/world_grade.gd")
const Pickup := preload("res://scripts/world_gen/loot_pickup.gd")
const Drop := preload("res://scripts/vehicles/heli_cargo_drop.gd")

var craft: Node3D
var pack: Array[Dictionary] = []
var landed := false
var flare_lit := false

var _chute := MeshInstance3D.new()
var _box := MeshInstance3D.new()
var _smoke := MeshInstance3D.new()
var _flare := MeshInstance3D.new()
var _light := OmniLight3D.new()
var _age := 0.0
var _flare_left := 0.0
var _speed := 0.0


func setup(heli: Node3D, load: Array[Dictionary]) -> void:
	craft = heli
	pack = load
	var box := BoxMesh.new()
	box.size = Vector3(0.72, 0.48, 0.72)
	_box.mesh = box
	_box.material_override = _paint(Drop.CRATE, 0.7)
	_box.position.y = 0.24
	add_child(_box)
	var canopy := SphereMesh.new()
	canopy.radius = 1.15
	canopy.height = 0.7
	_chute.mesh = canopy
	_chute.material_override = _paint(Drop.CHUTE, 0.55)
	_chute.position.y = 1.55
	_chute.scale = Vector3(0.15, 0.15, 0.15)
	add_child(_chute)
	set_physics_process(true)


func _physics_process(delta: float) -> void:
	_age += delta
	if landed:
		_tick_flare(delta)
		return
	_speed = move_toward(_speed, Drop.FALL if _age > Drop.CHUTE_OPEN else 9.0, delta * 8.0)
	var open := clampf((_age - 0.08) / Drop.CHUTE_OPEN, 0.12, 1.0)
	_chute.scale = Vector3.ONE * open
	global_position.y -= _speed * delta
	var hit := _ground()
	if not hit.is_empty() and global_position.y - (hit["position"] as Vector3).y <= 0.28:
		_touch_down(hit["position"])
	elif craft != null and craft.height_of.is_valid():
		var bed: float = float(craft.height_of.call(global_position))
		if global_position.y - bed <= 0.28:
			_touch_down(Vector3(global_position.x, bed, global_position.z))


func _ground() -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 0.4, global_position + Vector3.DOWN * 2.4, 1)
	var skip: Array[RID] = []
	if craft is CollisionObject3D:
		skip.append(craft.get_rid())
	query.exclude = skip
	return get_world_3d().direct_space_state.intersect_ray(query)


func _touch_down(at: Vector3) -> void:
	landed = true
	global_position = at
	_chute.visible = false
	_speed = 0.0
	_light_flare()
	_spill()


func _light_flare() -> void:
	flare_lit = true
	_flare_left = Drop.FLARE_LIFE
	var stick := CylinderMesh.new()
	stick.top_radius = 0.03
	stick.bottom_radius = 0.035
	stick.height = 0.42
	_flare.mesh = stick
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Drop.FLARE
	glow.emission_enabled = true
	glow.emission = WorldGrade.hot(Drop.FLARE)
	glow.emission_energy_multiplier = 4.2
	_flare.material_override = glow
	_flare.position = Vector3(0.42, 0.28, 0.0)
	add_child(_flare)
	var puff := SphereMesh.new()
	puff.radius = 0.55
	puff.height = 1.4
	_smoke.mesh = puff
	var haze := StandardMaterial3D.new()
	haze.albedo_color = Color(Drop.SMOKE, 0.55)
	haze.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	haze.emission_enabled = true
	haze.emission = WorldGrade.hot(Color("FFB080"), 1.15)
	haze.emission_energy_multiplier = 1.6
	haze.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_smoke.material_override = haze
	_smoke.position = Vector3(0.42, 1.1, 0.0)
	add_child(_smoke)
	_light.light_color = WorldGrade.hot(Drop.FLARE)
	_light.light_energy = 3.4
	_light.omni_range = 14.0
	_light.position = Vector3(0.42, 0.5, 0.0)
	add_child(_light)


func _tick_flare(delta: float) -> void:
	_flare_left = maxf(0.0, _flare_left - delta)
	_smoke.position.y = 1.1 + sin(_age * 1.7) * 0.08
	_smoke.scale = Vector3.ONE * (1.0 + fmod(_age, 2.4) * 0.18)
	if _flare_left <= 0.0:
		_light.light_energy = 0.0
		flare_lit = false


func _spill() -> void:
	var host := get_parent()
	if host == null:
		return
	var i := 0
	for row: Dictionary in pack:
		var kind := String(row.get("id", ""))
		var pickup := Pickup.new()
		host.add_child(pickup)
		var what := Pickup.Kind.MEDKIT
		var gun := String(row.get("weapon", ""))
		match kind:
			"weapon":
				what = Pickup.Kind.WEAPON
				gun = String(row.get("weapon", "m4"))
			"ammo":
				what = Pickup.Kind.AMMO
			"armor":
				what = Pickup.Kind.ARMOR
			_:
				what = Pickup.Kind.MEDKIT
		var offset := Vector3(0.7 * cos(i * 1.7), 0.0, 0.7 * sin(i * 1.7))
		pickup.setup(what, gun, global_position + Vector3.UP * 0.4, global_position + offset + Vector3.UP * 0.9, 0.9, 0.0)
		i += 1


static func _paint(color: Color, rough: float) -> StandardMaterial3D:
	var coat := StandardMaterial3D.new()
	coat.albedo_color = color
	coat.roughness = rough
	return coat

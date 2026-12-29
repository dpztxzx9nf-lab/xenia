extends Node3D
## One parachute crate. heli_cargo_drop.gd makes these; this falls, lands and marks itself.

const Meshes := preload("res://scripts/world_gen/supply_drops/supply_drop_meshes.gd")
const SignalSmoke := preload("res://scripts/world_gen/supply_drops/signal_smoke.gd")
const Pickup := preload("res://scripts/world_gen/loot_pickup.gd")
const Drop := preload("res://scripts/vehicles/heli_cargo_drop.gd")

var craft: Node3D
var pack: Array[Dictionary] = []
var landed := false
var flare_lit := false

const SIZE := 0.5  # Beside a crate from the freighter. It has to fit under a helicopter.
const CANOPY := 0.34
const SMOKE_TALL := 15.0
const SIGNAL_AT := Vector3(0.75, 0, 0.35)

var _chute: Node3D
var _signal: SignalSmoke
var _age := 0.0
var _flare_left := 0.0
var _speed := 0.0


func setup(heli: Node3D, load: Array[Dictionary]) -> void:
	craft = heli
	pack = load
	var box := Meshes.crate()
	box.scale = Vector3.ONE * SIZE
	add_child(box)
	_chute = Meshes.parachute()
	_chute.scale = Vector3.ONE * CANOPY * 0.12
	add_child(_chute)
	set_physics_process(true)


func _physics_process(delta: float) -> void:
	_age += delta
	if landed:
		_tick_flare(delta)
		return
	_speed = move_toward(_speed, Drop.FALL if _age > Drop.CHUTE_OPEN else 9.0, delta * 8.0)
	var open := clampf((_age - 0.08) / Drop.CHUTE_OPEN, 0.12, 1.0)
	_chute.scale = Vector3.ONE * CANOPY * open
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
	var body := StaticBody3D.new()
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var block := BoxShape3D.new()
	block.size = Meshes.CRATE_SIZE * SIZE
	shape.shape = block
	shape.position.y = block.size.y * 0.5
	body.add_child(shape)
	add_child(body)
	_spill()


func _light_flare() -> void:
	flare_lit = true
	_flare_left = Drop.FLARE_LIFE
	_signal = SignalSmoke.new()
	_signal.setup(Drop.SMOKE, SMOKE_TALL, 0.9)
	_signal.position = SIGNAL_AT
	_signal.set_night(WorldStimuli.darkness > 0.45)
	add_child(_signal)


func _tick_flare(delta: float) -> void:
	if _signal == null:
		return
	_flare_left = maxf(0.0, _flare_left - delta)
	_signal.tick(delta)
	if _flare_left <= 0.0:
		_signal.queue_free()
		_signal = null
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

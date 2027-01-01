extends Node3D
## One parachute crate. heli_cargo_drop.gd makes these; this falls, lands and marks itself.

const Meshes := preload("res://scripts/world_gen/supply_drops/supply_drop_meshes.gd")
const SignalSmoke := preload("res://scripts/world_gen/supply_drops/signal_smoke.gd")
const Spill := preload("res://scripts/world_gen/loot_spill.gd")
const Drop := preload("res://scripts/vehicles/heli_cargo_drop.gd")

var craft: Node3D
var pack: Array[Dictionary] = []
var landed := false
var flare_lit := false
## In an online world what was in it is the server's to give out once it lies there. 0 is a crate of this
## game alone.
var number := 0
var told := 0.0  # Seconds in which the server may still give it one after it has landed.
var own := true  # Dropped in this game, which says where it came down.

const SIZE := 0.5  # Beside a crate from the freighter. It has to fit under a helicopter.
const ROUNDS := 200  # Most that the server takes as one find, see clean() in drop_loot.gd.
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
		if told > 0.0:
			told -= delta
			_spill()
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
	WorldSfx.play_3d("heavy_thud", at, -6.0, 60.0, 8.0)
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


## Everything that was loaded, on the ground around it.
func _spill() -> void:
	if not own:
		return
	if number > 0 and craft.sync.shared:
		told = 0.0
		craft.sync.crate_landed(number, global_position)
		return
	if told > 0.0 and craft.sync.shared:
		return  # Its number is on the way.
	told = 0.0
	var aircraft := get_parent()
	while aircraft and aircraft.get("_world") == null:
		aircraft = aircraft.get_parent()
	if aircraft == null:
		return
	Spill.burst(aircraft._world, global_position + Vector3.UP * 0.4, finds(pack), "Stored")


## The load of a trunk as finds of loot_spill.gd.
static func finds(load: Array[Dictionary]) -> Array:
	var rows: Array = []
	for row in load:
		var n := maxi(1, int(row.get("n", 1)))
		match String(row.get("id", "")):
			"weapon": rows.append(["gun", 1, row["weapon"], int(row.get("rarity", 0)), GunParts.in_row(row["weapon"], row)])
			"ammo":
				for from in range(0, n, ROUNDS):
					rows.append(["rounds", mini(ROUNDS, n - from), row.get("weapon", "")])
			"armor":
				for i in n:
					rows.append(["armor", 50])
			var other: rows.append([other, n])
	return rows

extends Node3D
## Burning petrol on the ground. It lies as the floor does and stops at walls, lights the place
## up, draws zombies as a flare does, and hurts those who stand in it. Heavy rain puts it out
## much sooner, unless there is a roof over it.

## Called for every zombie in it, once every BITE seconds.
signal scorched(zombie: Node3D)

const Meshes := preload("res://scripts/throwables/throwables_meshes.gd")
const Sounds := preload("res://scripts/throwables/throwables_sounds.gd")
const PropMeshes := preload("res://scripts/world_gen/interactive_props/prop_meshes.gd")
const Pool := preload("res://scripts/combat_vfx_pool.gd")
const HUD_PREFS := preload("res://scripts/hud_preferences.gd")

const BURN := 11.0
const RADIUS := 2.8
const TONGUES := 22
const SPREAD_TIME := 0.45
const FADE := 1.4  # The last of it, burning low.
const SMOULDER := 3.0
const BITE := 0.5
const HEAVY_RAIN := 0.55  # Rain from here on begins to count...
const DRENCH := 2.6  # ...and a downpour burns it out this many times faster.
const ROOF := 14.0
const LURE_RADIUS := 42.0
const CRACKLE_RADIUS := 24.0
const LIGHT_RANGE := 12.0
const LIGHT_ENERGY := 5.0
const BARREL_COOKS := 1.2

## Seconds of fire left, in dry weather.
var fuel := BURN
## A friend's, whose own game reckons what it burns and tells the zombies of it.
var only_shown := false
var age := 0.0
var sheltered := false
## Optional. Says how hard it rains, from 0 to 1.
var rain: Callable
var light := OmniLight3D.new()
var flames := MultiMeshInstance3D.new()

var _spots: Array[Vector3] = []
var _sizes := PackedFloat32Array()
var _bite_wait := 0.1
var _puff_wait := 0.0
var _out := false
var _soot := MeshInstance3D.new()
var _voice: AudioStreamPlayer3D
var _calm := false
var _barrel_heat: Dictionary[Node3D, float] = {}

static var _scorch: Material


func _init() -> void:
	name = "FirePatch"


## Set it alight at a place on the floor.
func light_up(at: Vector3) -> void:
	global_position = at
	_calm = HUD_PREFS.reduced_flashes()
	_spread_out()
	var sheet := QuadMesh.new()
	sheet.size = Vector2(0.95, 1.5)
	sheet.center_offset = Vector3(0, 0.68, 0)
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = sheet
	many.instance_count = _spots.size()
	many.custom_aabb = AABB(Vector3(-RADIUS - 1.0, -2.5, -RADIUS - 1.0), Vector3(RADIUS * 2.0 + 2.0, 6.0, RADIUS * 2.0 + 2.0))
	flames.multimesh = many
	flames.material_override = Meshes.flame()
	flames.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(flames)
	light.light_color = Color("FF8E36")
	light.omni_range = LIGHT_RANGE
	light.omni_attenuation = 1.1
	light.light_energy = 0.0
	light.shadow_enabled = false
	light.position.y = 1.0
	add_child(light)
	if _scorch == null:
		_scorch = PropMeshes.scorch()
	var stain := PlaneMesh.new()
	stain.size = Vector2.ONE * RADIUS * 2.3
	_soot.mesh = stain
	_soot.material_override = _scorch
	_soot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_soot.position.y = 0.03
	add_child(_soot)
	_voice = Sounds.burning("crackle", -5.0, 45.0)
	if _voice:
		add_child(_voice)
	var up := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.4, at + Vector3.UP * ROOF, 1)
	sheltered = not get_world_3d().direct_space_state.intersect_ray(up).is_empty()
	_draw_flames()
	_call_out()


# A tongue of fire for each spot: around the middle, on the floor there, and never past a wall.
func _spread_out() -> void:
	var space := get_world_3d().direct_space_state
	for i in TONGUES:
		var out := Vector3.FORWARD.rotated(Vector3.UP, i * 2.39996) * RADIUS * 0.92 * sqrt(float(i) / TONGUES)
		var from := global_position + Vector3.UP * 0.35
		var across := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + out, 1))
		if not across.is_empty():
			out = (across["position"] - from) * 0.85
		var down := space.intersect_ray(PhysicsRayQueryParameters3D.create(from + out, from + out + Vector3.DOWN * 2.2, 1))
		_spots.append(to_local(down["position"]) if not down.is_empty() else out)
		_sizes.append(lerpf(1.15, 0.6, float(i) / TONGUES) * randf_range(0.8, 1.2))


func is_burning() -> bool:
	return fuel > 0.0


## How fast it burns down now: 1 when dry, and up to DRENCH in a downpour.
func burn_rate() -> float:
	if sheltered or not rain.is_valid():
		return 1.0
	return lerpf(1.0, DRENCH, smoothstep(HEAVY_RAIN - 0.15, 1.0, float(rain.call())))


## True for a place in the fire that no wall keeps it from.
func covers(at: Vector3) -> bool:
	var gap := at - global_position
	if Vector2(gap.x, gap.z).length() > RADIUS or gap.y < -1.4 or gap.y > 1.3:
		return false
	var ray := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 0.5, at + Vector3.UP * 0.5, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	return hit.is_empty() or hit["collider"] is not StaticBody3D or (hit["collider"] as Node).is_in_group("barrels")


func douse() -> void:
	fuel = minf(fuel, 0.0)


func _physics_process(delta: float) -> void:
	age += delta
	if _out:
		if fuel <= -SMOULDER:
			queue_free()
		fuel -= delta
		return
	fuel -= delta * burn_rate()
	if fuel <= 0.0:
		_go_out()
		return
	_bite_wait -= delta
	if _bite_wait > 0.0:
		return
	_bite_wait += BITE
	_call_out()
	for zombie in get_tree().get_nodes_in_group("zombies"):
		if zombie is Node3D and zombie.get("dead") != true and covers((zombie as Node3D).global_position):
			scorched.emit(zombie)
	if only_shown:
		return
	for barrel: Node3D in get_tree().get_nodes_in_group("barrels"):
		if barrel.has_method("light") and covers(barrel.global_position):
			_barrel_heat[barrel] = _barrel_heat.get(barrel, 0.0) + BITE
			if _barrel_heat[barrel] >= BARREL_COOKS:
				_barrel_heat.erase(barrel)
				barrel.light(0.0)


## The light is a lure, the same as a flare's. The crackle is only a noise, and rain hides it.
func _call_out() -> void:
	if only_shown:
		return
	WorldStimuli.lure(get_instance_id(), global_position + Vector3.UP * 0.5, LURE_RADIUS, maxf(fuel / burn_rate(), 0.1))
	WorldStimuli.sound(WorldStimuli.Kind.ENGINE, global_position, CRACKLE_RADIUS * WorldStimuli.step_scale(), self)


func _go_out() -> void:
	_out = true
	fuel = 0.0
	light.visible = false
	flames.visible = false
	WorldStimuli.drop_lure(get_instance_id())
	if _voice:
		_voice.stop()


func _exit_tree() -> void:
	WorldStimuli.drop_lure(get_instance_id())


## 0 to 1: how high it burns.
func strength() -> float:
	return clampf(age / SPREAD_TIME, 0.0, 1.0) * clampf(fuel / FADE, 0.0, 1.0)


func _process(delta: float) -> void:
	_puff_wait -= delta
	if _puff_wait <= 0.0:
		_puff_wait = 0.09 if not _out else 0.3
		_puff()
	if _out:
		return
	var waver := 0.05 if _calm else 0.17
	light.light_energy = LIGHT_ENERGY * strength() * (1.0 + waver * (0.6 * sin(age * 19.0) + 0.4 * sin(age * 33.0 + 1.1)))
	_draw_flames()
	if _voice:
		_voice.volume_db = -5.0 + linear_to_db(maxf(strength(), 0.01))


func _draw_flames() -> void:
	var many := flames.multimesh
	var high := strength()
	var reach := smoothstep(0.0, 1.0, clampf(age / SPREAD_TIME, 0.0, 1.0))
	for i in _spots.size():
		var lick := 1.0 + 0.24 * sin(age * (8.0 + i % 5) + i * 1.9) + 0.12 * sin(age * 21.0 + i * 3.1)
		var size := maxf(_sizes[i] * high, 0.001)
		many.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(size * (1.15 - 0.15 * lick), size * lick, size)), _spots[i] * reach))


func _puff() -> void:
	var pool := Pool.of(get_parent())
	if pool == null or _spots.is_empty():
		return
	var at: Vector3 = to_global(_spots[randi() % _spots.size()]) + Vector3.UP * (0.9 if not _out else 0.1)
	pool.smoke(at, Vector3(randf_range(-0.2, 0.2), randf_range(1.2, 2.0), randf_range(-0.2, 0.2)), Color("2B2624"), randf_range(0.3, 0.5), 1.3, 0.34 if not _out else 0.2)
	if not _out:
		pool.piece(Pool.Kind.SPARK, at, Vector3(randf_range(-0.8, 0.8), randf_range(1.8, 3.6), randf_range(-0.8, 0.8)), Color("FFB347"), 0.012, randf_range(0.4, 0.9), -0.6, 0.8)

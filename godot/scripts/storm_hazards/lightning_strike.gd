class_name LightningStrike
extends Node3D
## One physical lightning strike: a 1.2 s warning, then a forked AgX bolt, a sky flash
## and a delayed thunderclap. Roofed shelter blocks the hit; open ground does not.

signal lightning_struck(world_pos: Vector3, hit_node: Node)
signal warning_started(world_pos: Vector3)
signal discharged(world_pos: Vector3)

enum Phase { IDLE, WARNING, DISCHARGE, THUNDER, DONE }

const WARNING := 1.2
const HIT_RADIUS := 5.4
const DAMAGE := 48.0
const BOLT_TOP := 52.0
const FLASH_TIME := 0.28
const BOLT_TIME := 0.22
const SOUND_SPEED := 343.0
const GLOW := 3.6  # Above the AgX glow threshold of 1.2.
const GLOW_CALM := 1.6  # Still above AgX when Reduced flashes is on.
const FLASH_PEAK := 18.0
const FLASH_CALM := 4.5
const ION_GLOW := 1.45
const ROOF_REACH := 8.0
const THUNDER_RADIUS := 210.0

var phase := Phase.IDLE
var world_pos := Vector3.ZERO
var hit_node: Node = null
var warning_age := 0.0
var discharged_once := false
var thunder_fired := false
var struck_nodes: Array[Node] = []
var sheltered_nodes: Array[Node] = []
var draws := true
var listener := Vector3.ZERO
var audio: StormHazardAudio

var _bolt: MeshInstance3D
var _flash: OmniLight3D
var _ion: MeshInstance3D
var _ion_light: OmniLight3D
var _flash_age := INF
var _bolt_age := INF
var _thunder_wait := 0.0
var _targets: Array[Node3D] = []


func setup(at: Vector3, show: bool, speaker: StormHazardAudio, hear_from: Vector3) -> void:
	name = "LightningStrike"
	world_pos = at
	global_position = at
	draws = show
	audio = speaker
	listener = hear_from
	if draws:
		_build()


func watch(who: Node3D) -> void:
	if who and who not in _targets:
		_targets.append(who)


## The floating origin moved. The node itself already rode with its parent.
func shift_world(by: Vector3) -> void:
	world_pos += by
	listener += by


func begin() -> void:
	phase = Phase.WARNING
	warning_age = 0.0
	warning_started.emit(world_pos)
	if audio:
		audio.play_crackle()
	if draws:
		_show_ion(true)


func _physics_process(delta: float) -> void:
	advance(delta)


func advance(delta: float) -> void:
	match phase:
		Phase.WARNING:
			warning_age += delta
			if draws:
				_pulse_ion()
			if warning_age >= WARNING:
				_discharge()
		Phase.DISCHARGE:
			_flash_age += delta
			_bolt_age += delta
			_thunder_wait -= delta
			if draws:
				_fade_bolt()
			if _thunder_wait <= 0.0:
				_thunder()
			elif _flash_age >= FLASH_TIME and _bolt_age >= BOLT_TIME:
				phase = Phase.THUNDER
		Phase.THUNDER:
			_flash_age += delta
			_bolt_age += delta
			_thunder_wait -= delta
			if draws:
				_fade_bolt()
			if _thunder_wait <= 0.0:
				_thunder()
		Phase.DONE:
			_flash_age += delta
			_bolt_age += delta
			if draws:
				_fade_bolt()
			if _flash_age > 1.4:
				queue_free()


func under_roof(who: Node3D) -> bool:
	if who == null or not who.is_inside_tree() or who.get_world_3d() == null:
		return false
	var up := Vector3.UP
	if who is CharacterBody3D:
		var body := who as CharacterBody3D
		if body.up_direction.length() > 0.1:
			up = body.up_direction
	var from := who.global_position + up * 1.7
	var query := PhysicsRayQueryParameters3D.create(from, from + up * ROOF_REACH)
	query.collision_mask = 1
	if who is CollisionObject3D:
		query.exclude = [(who as CollisionObject3D).get_rid()]
	return not who.get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func _discharge() -> void:
	phase = Phase.DISCHARGE
	discharged_once = true
	if audio:
		audio.stop_warning()
	hit_node = _pick_hit()
	_hurt_exposed()
	lightning_struck.emit(world_pos, hit_node)
	discharged.emit(world_pos)
	var dist := listener.distance_to(world_pos)
	_thunder_wait = dist / SOUND_SPEED
	_flash_age = 0.0
	_bolt_age = 0.0
	if draws:
		_show_ion(false)
		_show_bolt()
		if _flash:
			_flash.light_energy = flash_peak()
			_flash.visible = true
	if _thunder_wait <= 0.001:
		_thunder()


func _thunder() -> void:
	if thunder_fired:
		phase = Phase.DONE
		return
	thunder_fired = true
	phase = Phase.DONE
	WorldStimuli.crash(world_pos, THUNDER_RADIUS, self)
	WorldStimuli.thunder = maxf(WorldStimuli.thunder, 0.92)
	if audio:
		audio.play_thunder(listener.distance_to(world_pos))


func _hurt_exposed() -> void:
	struck_nodes.clear()
	sheltered_nodes.clear()
	for who in _targets:
		if who == null or not is_instance_valid(who):
			continue
		if who.global_position.distance_to(world_pos) > HIT_RADIUS:
			continue
		if under_roof(who):
			sheltered_nodes.append(who)
			continue
		struck_nodes.append(who)
		if who.has_method("take_damage"):
			who.take_damage(DAMAGE)


func _pick_hit() -> Node:
	if get_world_3d() == null:
		return null
	var from := world_pos + Vector3.UP * BOLT_TOP
	var query := PhysicsRayQueryParameters3D.create(from, world_pos + Vector3.DOWN * 2.0)
	query.collision_mask = 1
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return null
	return hit.get("collider") as Node


func _build() -> void:
	_ion = MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 1.6
	disc.bottom_radius = 1.6
	disc.height = 0.06
	_ion.mesh = disc
	var ion_paint := StandardMaterial3D.new()
	ion_paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ion_paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ion_paint.albedo_color = Color(0.62, 0.78, 1.0, 0.35)
	ion_paint.emission_enabled = true
	ion_paint.emission = Color(0.55, 0.72, 1.0)
	ion_paint.emission_energy_multiplier = ION_GLOW
	_ion.material_override = ion_paint
	_ion.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ion.position = Vector3(0.0, 0.04, 0.0)
	_ion.visible = false
	add_child(_ion)
	_ion_light = OmniLight3D.new()
	_ion_light.light_color = Color(0.62, 0.78, 1.0)
	_ion_light.light_energy = 0.35
	_ion_light.omni_range = 7.0
	_ion_light.shadow_enabled = false
	_ion_light.visible = false
	add_child(_ion_light)
	_flash = OmniLight3D.new()
	_flash.light_color = Color(0.78, 0.86, 1.0)
	_flash.light_energy = 0.0
	_flash.omni_range = 48.0
	_flash.shadow_enabled = false
	_flash.visible = false
	_flash.position = Vector3(0.0, 6.0, 0.0)
	add_child(_flash)
	_bolt = MeshInstance3D.new()
	_bolt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bolt.visible = false
	add_child(_bolt)


func _show_ion(on: bool) -> void:
	if _ion:
		_ion.visible = on
	if _ion_light:
		_ion_light.visible = on


func _pulse_ion() -> void:
	if _ion_light == null:
		return
	var beat := 0.28 + 0.22 * absf(sin(warning_age * 14.0))
	_ion_light.light_energy = beat
	var coat := _ion.material_override as StandardMaterial3D
	if coat:
		coat.albedo_color.a = 0.22 + 0.2 * absf(sin(warning_age * 11.0))


func _show_bolt() -> void:
	if _bolt == null:
		return
	_bolt.mesh = _forked_mesh()
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.albedo_color = Color(0.86, 0.92, 1.0)
	paint.emission_enabled = true
	paint.emission = Color(0.72, 0.84, 1.0)
	paint.emission_energy_multiplier = bolt_glow()
	_bolt.material_override = paint
	_bolt.visible = true


func _fade_bolt() -> void:
	if _bolt and _bolt.visible:
		var coat := _bolt.material_override as StandardMaterial3D
		var left := 1.0 - clampf(_bolt_age / BOLT_TIME, 0.0, 1.0)
		if coat:
			coat.emission_energy_multiplier = bolt_glow() * left
		if left <= 0.0:
			_bolt.visible = false
	if _flash:
		var glow := 1.0 - clampf(_flash_age / FLASH_TIME, 0.0, 1.0)
		_flash.light_energy = flash_peak() * glow
		_flash.visible = glow > 0.02


static func reduced_flashes() -> bool:
	return bool(Settings.get_value("reduced_flashes"))


static func flash_peak() -> float:
	return FLASH_CALM if reduced_flashes() else FLASH_PEAK


static func bolt_glow() -> float:
	return GLOW_CALM if reduced_flashes() else GLOW


func _forked_mesh() -> Mesh:
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(world_pos.x * 13.0 + world_pos.z * 7.0) + 19
	_ribbon(mesh, _path(Vector3(0.0, BOLT_TOP, 0.0), Vector3.ZERO, 11, rng, 1.35), 0.11)
	_ribbon(mesh, _path(Vector3(0.0, BOLT_TOP * 0.62, 0.0), Vector3(rng.randf_range(-6.0, 6.0), BOLT_TOP * 0.18, rng.randf_range(-6.0, 6.0)), 6, rng, 1.8), 0.06)
	_ribbon(mesh, _path(Vector3(0.4, BOLT_TOP * 0.4, -0.2), Vector3(rng.randf_range(-5.0, 5.0), 2.0, rng.randf_range(-5.0, 5.0)), 5, rng, 1.5), 0.05)
	mesh.surface_end()
	return mesh


func _path(from: Vector3, to: Vector3, steps: int, rng: RandomNumberGenerator, sway: float) -> PackedVector3Array:
	var points := PackedVector3Array()
	for i in steps + 1:
		var t := float(i) / float(steps)
		var at := from.lerp(to, t)
		if i > 0 and i < steps:
			at.x += rng.randf_range(-sway, sway)
			at.z += rng.randf_range(-sway, sway)
		points.append(at)
	return points


func _ribbon(mesh: ImmediateMesh, points: PackedVector3Array, width: float) -> void:
	for i in points.size() - 1:
		var a := points[i]
		var b := points[i + 1]
		var along := (b - a).normalized()
		var side := along.cross(Vector3.FORWARD)
		if side.length() < 0.1:
			side = along.cross(Vector3.RIGHT)
		side = side.normalized() * width
		mesh.surface_add_vertex(a - side)
		mesh.surface_add_vertex(a + side)
		mesh.surface_add_vertex(b + side)
		mesh.surface_add_vertex(a - side)
		mesh.surface_add_vertex(b + side)
		mesh.surface_add_vertex(b - side)

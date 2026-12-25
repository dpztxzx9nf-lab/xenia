class_name AcousticsManager
extends Node3D

const BunkerSites := preload("res://scripts/world_gen/bunker_vaults/bunker_sites.gd")
## Listens to the space around the player camera and eases the mix to match.
##
## A few short rays — up, the four walls, then a second look above any roof —
## sort the space into open outdoors, an indoor room, or an underground bunker
## or tunnel. Indoor and underground rooms pick up a little reverb. Outdoor rain,
## wind and storm beds on the Ambient bus lose their top end while the player is
## under a roof, so stepping inside or going down a stair sounds enclosed.

enum Zone { OUTDOOR, INDOOR, UNDERGROUND }

const SAMPLE_EVERY := 0.16
const ROOF_REACH := 9.0
const WALL_REACH := 8.0
const DEPTH_REACH := 16.0
const WALL_HEIGHT := 1.15
const EASE := 3.6
const SOLID_MASK := 1
const ZONE_NAMES := ["outdoor", "indoor", "underground"]

## Reverb wetness, room size, and Ambient low-pass cutoff for each zone.
const WET := [0.0, 0.14, 0.26]
const ROOM := [0.18, 0.48, 0.78]
const CUTOFF := [20500.0, 2400.0, 980.0]
const DAMP := [0.2, 0.42, 0.62]

var world: Node
var player: Node3D
var frame_of: Callable

var zone := Zone.OUTDOOR
var wet := 0.0
var room := 0.18
var cutoff := 20500.0
var roofed := false
var walls := 0
var buried := false

## Checks can pin a zone without a live camera or physics world.
var forced_zone := -1

var _wait := 0.0
var _reverb: AudioEffectReverb
var _lowpass: AudioEffectLowPassFilter
var _reverb_bus := -1
var _reverb_slot := -1
var _lowpass_bus := -1
var _lowpass_slot := -1
var _ready_fx := false


func setup(host: Node, body: Node3D) -> void:
	world = host
	player = body
	name = "AcousticsManager"


func _ready() -> void:
	_ensure_effects()
	_apply_now()


func _exit_tree() -> void:
	_restore_effects()


func _process(delta: float) -> void:
	_wait -= delta
	if _wait <= 0.0:
		_wait = SAMPLE_EVERY
		sample_now()
	_ease(delta)


## Sample once, from the current camera or the player's head.
func sample_now() -> int:
	if forced_zone >= 0:
		_set_zone(forced_zone)
		return zone
	var eye := _eye()
	if not eye.is_finite():
		_set_zone(Zone.OUTDOOR)
		return zone
	_set_zone(classify_at(eye))
	return zone


## Sort a world-space eye point. Safe to call from checks with a built stage.
func classify_at(eye: Vector3) -> int:
	roofed = false
	walls = 0
	buried = false
	var space := _space()
	if space == null:
		return Zone.OUTDOOR
	var up_hit := _ray(space, eye, eye + Vector3.UP * ROOF_REACH)
	roofed = not up_hit.is_empty()
	walls = _wall_hits(space, eye)
	if roofed:
		var lid: Vector3 = up_hit.get("position", eye + Vector3.UP)
		var above := lid + Vector3.UP * 0.4
		buried = not _ray(space, above, above + Vector3.UP * DEPTH_REACH).is_empty()
	if _in_bunker(eye):
		buried = true
		roofed = true
	if buried:
		return Zone.UNDERGROUND
	if roofed and walls >= 2:
		return Zone.INDOOR
	if roofed and walls >= 1 and _in_interior_hint(eye):
		return Zone.INDOOR
	return Zone.OUTDOOR


func zone_name() -> String:
	return ZONE_NAMES[clampi(zone, 0, ZONE_NAMES.size() - 1)]


func snapshot() -> Dictionary:
	return {
		"zone": zone_name(),
		"wet": wet,
		"room": room,
		"cutoff": cutoff,
		"roofed": roofed,
		"walls": walls,
		"buried": buried,
	}


## Jump the eased mix to the current zone. Checks use this after a sample.
func settle() -> void:
	wet = float(WET[zone])
	room = float(ROOM[zone])
	cutoff = float(CUTOFF[zone])
	_apply_now()


func _set_zone(next: int) -> void:
	zone = clampi(next, Zone.OUTDOOR, Zone.UNDERGROUND)


func _ease(delta: float) -> void:
	var blend := 1.0 - exp(-EASE * delta)
	wet = lerpf(wet, float(WET[zone]), blend)
	room = lerpf(room, float(ROOM[zone]), blend)
	cutoff = lerpf(cutoff, float(CUTOFF[zone]), blend)
	_apply_now()


func _apply_now() -> void:
	if not _ready_fx:
		_ensure_effects()
	if _reverb:
		_reverb.wet = clampf(wet, 0.0, 0.4)
		_reverb.room_size = clampf(room, 0.05, 1.0)
		_reverb.damping = float(DAMP[zone])
		_reverb.dry = 1.0
	if _lowpass:
		_lowpass.cutoff_hz = clampf(cutoff, 200.0, 20500.0)
		_lowpass.resonance = 0.5


func _ensure_effects() -> void:
	_reverb_bus = _bus("Effects")
	_lowpass_bus = _bus("Ambient")
	_reverb_slot = _find_reverb(_reverb_bus)
	if _reverb_slot < 0:
		_reverb = AudioEffectReverb.new()
		_reverb.resource_name = "IndoorReverb"
		_reverb.wet = 0.0
		_reverb.dry = 1.0
		_reverb.room_size = 0.18
		_reverb_slot = AudioServer.get_bus_effect_count(_reverb_bus)
		AudioServer.add_bus_effect(_reverb_bus, _reverb)
	else:
		_reverb = AudioServer.get_bus_effect(_reverb_bus, _reverb_slot) as AudioEffectReverb
	_lowpass_slot = _find_lowpass(_lowpass_bus)
	if _lowpass_slot < 0:
		_lowpass = AudioEffectLowPassFilter.new()
		_lowpass.resource_name = "ShelterLowPass"
		_lowpass.cutoff_hz = 20500.0
		_lowpass_slot = AudioServer.get_bus_effect_count(_lowpass_bus)
		AudioServer.add_bus_effect(_lowpass_bus, _lowpass)
	else:
		_lowpass = AudioServer.get_bus_effect(_lowpass_bus, _lowpass_slot) as AudioEffectLowPassFilter
	if _reverb_bus >= 0 and _reverb_slot >= 0:
		AudioServer.set_bus_effect_enabled(_reverb_bus, _reverb_slot, true)
	if _lowpass_bus >= 0 and _lowpass_slot >= 0:
		AudioServer.set_bus_effect_enabled(_lowpass_bus, _lowpass_slot, true)
	_ready_fx = _reverb != null and _lowpass != null


func _restore_effects() -> void:
	if _reverb:
		_reverb.wet = 0.0
		_reverb.room_size = 0.18
		_reverb.dry = 1.0
	if _lowpass:
		_lowpass.cutoff_hz = 20500.0


func _find_reverb(bus: int) -> int:
	if bus < 0:
		return -1
	for i in AudioServer.get_bus_effect_count(bus):
		if AudioServer.get_bus_effect(bus, i) is AudioEffectReverb:
			return i
	return -1


func _find_lowpass(bus: int) -> int:
	if bus < 0:
		return -1
	for i in AudioServer.get_bus_effect_count(bus):
		if AudioServer.get_bus_effect(bus, i) is AudioEffectLowPassFilter:
			return i
	return -1


func _bus(label: String) -> int:
	var index := AudioServer.get_bus_index(label)
	if index >= 0:
		return index
	index = AudioServer.bus_count
	AudioServer.add_bus()
	AudioServer.set_bus_name(index, label)
	AudioServer.set_bus_send(index, "Master")
	return index


func _eye() -> Vector3:
	var cam := get_viewport().get_camera_3d() if get_viewport() else null
	if cam:
		return cam.global_position
	if player and is_instance_valid(player):
		return player.global_position + Vector3.UP * 1.6
	return Vector3.INF


func _space() -> PhysicsDirectSpaceState3D:
	var world_3d := get_world_3d() if is_inside_tree() else null
	return world_3d.direct_space_state if world_3d else null


func _ray(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, to, SOLID_MASK)
	query.collide_with_areas = false
	if player is CollisionObject3D:
		query.exclude = [(player as CollisionObject3D).get_rid()]
	return space.intersect_ray(query)


func _wall_hits(space: PhysicsDirectSpaceState3D, eye: Vector3) -> int:
	var origin := eye
	if player and is_instance_valid(player):
		origin.y = player.global_position.y + WALL_HEIGHT
	var hits := 0
	for dir in [Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK]:
		if not _ray(space, origin, origin + dir * WALL_REACH).is_empty():
			hits += 1
	return hits


func _in_bunker(eye: Vector3) -> bool:
	if world == null or world.get("zone") == null:
		return false
	var shared := eye
	if frame_of.is_valid():
		shared = eye + frame_of.call()
	elif world.get("zone") and "frame" in world.zone:
		shared = eye + world.zone.frame
	return int(BunkerSites.inside(shared)) >= 0


func _in_interior_hint(eye: Vector3) -> bool:
	if world == null:
		return false
	var interiors: Variant = world.get_node_or_null("PoiInteriors") if world.has_method("get_node_or_null") else null
	if interiors == null:
		return false
	var buildings: Variant = interiors.get("buildings")
	if buildings is Array:
		for building in buildings:
			if building is Node3D and (building as Node3D).global_position.distance_to(eye) < 18.0:
				return roofed
	return false

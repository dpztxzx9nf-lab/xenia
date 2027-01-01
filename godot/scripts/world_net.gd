extends RefCounted
class_name WorldNet

# Shared constants for the dedicated online world.

const DEFAULT_HOST := "xenia-play.thinkcore.io"
const DEFAULT_PORT := 7777
const TICK_HZ := 60
const SNAPSHOT_EVERY := 3  # 20 Hz snapshots from a 60 Hz tick
const MAX_PLAYERS := 16
const MAX_PACKET := 8192
const MAX_PACKETS_PER_SEC := 120
const AUTH_TIMEOUT := 4.0
const AUTH_API := "https://xenia-api.thinkcore.io"
const CAMP_RADIUS := 28.0
const STREET_HALF_WIDTH := 7.0
const STREET_LENGTH := 46.0
const SUPPLY_RANGE := 3.2
const REVIVE_RANGE := 2.6
const LIFTED_BLEEDS := 0.5  # How fast somebody bleeds while they are carried.
const LIFT_LOST := 12.0  # Metres in one step that nobody walks. Then they have been left behind.
const REVIVE_TIME := 4.0
const DOWNED_RESPAWN := 25.0
const LAST_STAND_TIME := 10.0  # How long somebody with Last stand has when nobody is near to help them.
const DOWN_WORD := 0.8  # Seconds for word that somebody is down to get there and back.
const LAST_STAND_REST := 300.0  # A kill only gets them back up by themselves this often.
const RESTART_NOTICE := 10  # Seconds of warning before the server restarts for an update.
const RESTART_FILE := "res://restart-warning"
const HELP_RANGE := 120.0  # With nobody standing this close, there is no point in waiting.
const TRAVEL_GRACE_MS := 2500  # After a fast-travel, the next pose may jump this far.
const WAYPOINT_RANGE := 32.0
const INTEREST_RANGE := 92.0
const MAX_SPEED := 13.5
const MAX_POSE_STEP := 4.5
const ZOMBIE_COUNT := 96
const CHANNEL_RELIABLE := 0
const CHANNEL_UNRELIABLE := 1
const CHANNEL_COUNT := 2

const PLANET_RADIUS := 18000.0
const SPAWN_DIR := Vector3(0.044985, 0.998988, 0.0)


static func surface_up(pos: Vector3) -> Vector3:
	if pos.length() < 0.001:
		return Vector3.UP
	return pos.normalized()
const SPAWN_OFFSETS := [
	Vector3(0.0, 0.0, 6.0), Vector3(5.0, 0.0, 4.0), Vector3(-5.0, 0.0, 4.0),
	Vector3(0.0, 0.0, 11.0), Vector3(7.5, 0.0, 3.0), Vector3(-7.5, 0.0, 3.0),
	Vector3(3.0, 0.0, 8.0), Vector3(-3.0, 0.0, 8.0),
]


static func spawn_point(slot: int) -> Vector3:
	var origin := SPAWN_DIR * (PLANET_RADIUS + 0.05)
	if slot <= 0:
		return origin
	var offset: Vector3 = SPAWN_OFFSETS[(slot - 1) % SPAWN_OFFSETS.size()]
	var east := SPAWN_DIR.cross(Vector3.FORWARD).normalized()
	var north := east.cross(SPAWN_DIR).normalized()
	var at := origin + east * offset.x + north * offset.z
	return at.normalized() * (PLANET_RADIUS + 0.05)


static func surface_gap(a: Vector3, b: Vector3) -> float:
	var up := surface_up(a)
	return (a - b).slide(up).length()


static func in_camp(pos: Vector3) -> bool:
	return surface_gap(pos, spawn_point(0)) <= CAMP_RADIUS


static func on_main_street(pos: Vector3) -> bool:
	var camp := spawn_point(0)
	var up := surface_up(camp)
	var east := up.cross(Vector3.FORWARD)
	if east.length() < 0.001:
		east = up.cross(Vector3.RIGHT)
	east = east.normalized()
	var north := east.cross(up).normalized()
	var delta := (pos - camp).slide(up)
	return absf(delta.dot(east)) <= STREET_HALF_WIDTH and delta.dot(north) >= CAMP_RADIUS - 2.0 and delta.dot(north) <= CAMP_RADIUS + STREET_LENGTH


static func in_safe_zone(pos: Vector3) -> bool:
	return in_camp(pos) or on_main_street(pos)


static func supply_point() -> Vector3:
	var camp := spawn_point(0)
	var up := surface_up(camp)
	var east := up.cross(Vector3.FORWARD)
	if east.length() < 0.001:
		east = up.cross(Vector3.RIGHT)
	east = east.normalized()
	return (camp + east * 3.4).normalized() * (PLANET_RADIUS + 0.05)


static func pack(data: Dictionary) -> PackedByteArray:
	return JSON.stringify(data).to_utf8_buffer()


static func unpack(bytes: PackedByteArray) -> Dictionary:
	if bytes.is_empty() or bytes.size() > MAX_PACKET:
		return {}
	var parsed = JSON.parse_string(bytes.get_string_from_utf8())
	return parsed if typeof(parsed) == TYPE_DICTIONARY else {}


static func vec3(a) -> Vector3:
	if typeof(a) != TYPE_ARRAY or a.size() < 3:
		return Vector3.ZERO
	return Vector3(float(a[0]), float(a[1]), float(a[2]))


static func pack_vec3(v: Vector3) -> Array:
	return [snappedf(v.x, 0.01), snappedf(v.y, 0.01), snappedf(v.z, 0.01)]

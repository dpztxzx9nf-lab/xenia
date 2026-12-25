extends RefCounted
## Server-side rules for field supply drops and roaming POI zombie hotspots.
##
## The dedicated server, a keeper on the relay, and a player on their own all run this.
## Games follow the packed state and work out announcements by comparing it with the last
## one they saw.

const Places := preload("res://scripts/world_gen/live_places.gd")

enum DropPhase { IDLE, INCOMING, LANDED, CLAIMED, EXPIRED }

const FIRST_WAIT := 45.0
const WAIT_MIN := 180.0
const WAIT_MAX := 240.0
const FALL_TIME := 22.0
const ALTITUDE := 190.0
const CLAIM_RANGE := 3.4
const LAND_LIFE := 100.0
const HOLD_DONE := 8.0
const SHIELD := 50.0
const DROP_SCORE := 5
const HOTSPOTS := 2
const HOTSPOT_COUNT := 7
const HOTSPOT_SPREAD := 18.0
const HOTSPOT_WAKE := 180.0
const HOTSPOT_SLEEP := 230.0
const HOTSPOT_COOL := 50.0
const HOTSPOT_SCORE := 3
const PACK_BASE_WAKE := 125.0

var drop_id := 0
var drop_phase := DropPhase.IDLE
var drop_poi := 0
var drop_at := Vector3.ZERO  # Ground, in world metres.
var drop_fall := 0.0  # 0 in the air at the start, 1 on the ground.
var drop_left := FIRST_WAIT
var drop_claimer := 0
var drop_name := ""
var _wait := FIRST_WAIT
var _hold := 0.0

var hot_poi: Array[int] = [0, 1]
var hot_cool: Array[float] = [0.0, 0.0]
var hot_cleared: Array[bool] = [false, false]
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	_rng.randomize()
	_pick_hotspots(true)


func poi_id(index: int) -> StringName:
	var ids := Places.poi_ids()
	return ids[clampi(index, 0, ids.size() - 1)]


func poi_title(index: int) -> String:
	return Places.place_name(poi_id(index))


func drop_live() -> bool:
	return drop_phase in [DropPhase.INCOMING, DropPhase.LANDED, DropPhase.CLAIMED, DropPhase.EXPIRED]


func crate_height() -> float:
	return drop_at.y + ALTITUDE * (1.0 - drop_fall)


func crate_spot() -> Vector3:
	return Vector3(drop_at.x, crate_height(), drop_at.z)


## Advance the drop clock. Returns a short event name when the phase just changed.
func tick_drop(delta: float) -> String:
	if drop_phase == DropPhase.IDLE:
		_wait -= delta
		drop_left = maxf(_wait, 0.0)
		if _wait <= 0.0:
			_begin_drop()
			return "incoming"
		return ""
	if drop_phase == DropPhase.INCOMING:
		drop_fall = minf(1.0, drop_fall + delta / FALL_TIME)
		drop_left = (1.0 - drop_fall) * FALL_TIME
		if drop_fall >= 1.0:
			drop_phase = DropPhase.LANDED
			drop_left = LAND_LIFE
			return "landed"
		return ""
	if drop_phase == DropPhase.LANDED:
		drop_left -= delta
		if drop_left <= 0.0:
			drop_phase = DropPhase.EXPIRED
			_hold = HOLD_DONE
			drop_left = HOLD_DONE
			return "expired"
		return ""
	_hold -= delta
	drop_left = maxf(_hold, 0.0)
	if _hold <= 0.0:
		drop_phase = DropPhase.IDLE
		_wait = _rng.randf_range(WAIT_MIN, WAIT_MAX)
		drop_left = _wait
		drop_claimer = 0
		drop_name = ""
		return "idle"
	return ""


func claim(who: int, spot: Vector3, title: String, reach := CLAIM_RANGE) -> bool:
	if drop_phase != DropPhase.LANDED:
		return false
	if Vector2(spot.x - drop_at.x, spot.z - drop_at.z).length() > reach:
		return false
	if absf(spot.y - drop_at.y) > 3.2:
		return false
	drop_phase = DropPhase.CLAIMED
	drop_claimer = who
	drop_name = title
	_hold = HOLD_DONE
	drop_left = HOLD_DONE
	return true


func force_drop(poi := -1) -> void:
	if poi >= 0:
		drop_poi = clampi(poi, 0, Places.poi_ids().size() - 1)
	_begin_drop()
	if poi >= 0:
		drop_poi = clampi(poi, 0, Places.poi_ids().size() - 1)
		drop_at = Places.field_site(poi_id(drop_poi))


func skip_to_landed() -> void:
	if drop_phase == DropPhase.IDLE:
		_begin_drop()
	drop_fall = 1.0
	drop_phase = DropPhase.LANDED
	drop_left = LAND_LIFE


func tick_hotspots(delta: float, packs: Array) -> Array[int]:
	var rotated: Array[int] = []
	for slot in HOTSPOTS:
		if hot_cool[slot] > 0.0:
			hot_cool[slot] = maxf(0.0, hot_cool[slot] - delta)
			if hot_cool[slot] <= 0.0:
				_rotate_hotspot(slot, packs)
				rotated.append(slot)
			continue
		_bind_hotspot(slot, packs)
	return rotated


func note_hotspot_cleared(slot: int, packs: Array) -> bool:
	if slot < 0 or slot >= HOTSPOTS or hot_cool[slot] > 0.0 or hot_cleared[slot]:
		return false
	var pack: Dictionary = packs[_hot_pack(slot, packs)]
	if int(pack.get("left", 0)) > 0 or int(pack.get("due", 0)) > 0:
		return false
	if not pack.get("met", false):
		return false
	hot_cleared[slot] = true
	hot_cool[slot] = HOTSPOT_COOL
	pack["rest"] = HOTSPOT_COOL
	pack["awake"] = false
	return true


func hotspot_slot_of_pack(pack_index: int, pack_count: int) -> int:
	var first := pack_count - HOTSPOTS
	if pack_index < first:
		return -1
	return pack_index - first


func hotspot_pack_index(slot: int, pack_count: int) -> int:
	return pack_count - HOTSPOTS + slot


func hotspot_active(poi_index: int) -> bool:
	for slot in HOTSPOTS:
		if hot_poi[slot] == poi_index and hot_cool[slot] <= 0.0:
			return true
	return false


func append_hotspot_packs(packs: Array) -> void:
	for slot in HOTSPOTS:
		packs.append(_hotspot_pack(slot))


func pack_drop() -> Array:
	return [
		drop_id, drop_phase, drop_poi,
		snappedf(drop_at.x, 0.01), snappedf(drop_at.y, 0.01), snappedf(drop_at.z, 0.01),
		snappedf(drop_fall, 0.001), snappedf(drop_left, 0.1), drop_claimer, drop_name,
	]


func pack_hot() -> Array:
	var rows: Array = []
	for slot in HOTSPOTS:
		rows.append([hot_poi[slot], snappedf(hot_cool[slot], 0.1), int(hot_cleared[slot])])
	return rows


static func unpack_drop(row: Variant) -> Dictionary:
	if typeof(row) != TYPE_ARRAY or row.size() < 9:
		return {}
	for i in 9:
		if i == 8:
			continue
		if typeof(row[i]) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(row[i])):
			return {}
	var title := String(row[9]) if row.size() > 9 else ""
	return {
		"id": maxi(0, int(row[0])),
		"phase": clampi(int(row[1]), DropPhase.IDLE, DropPhase.EXPIRED),
		"poi": clampi(int(row[2]), 0, Places.poi_ids().size() - 1),
		"at": Vector3(float(row[3]), float(row[4]), float(row[5])),
		"fall": clampf(float(row[6]), 0.0, 1.0),
		"left": maxf(0.0, float(row[7])),
		"claimer": int(row[8]),
		"name": title.substr(0, 16),
	}


static func unpack_hot(rows: Variant) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	if typeof(rows) != TYPE_ARRAY:
		return found
	for row: Variant in rows:
		if typeof(row) != TYPE_ARRAY or row.size() < 2:
			continue
		if typeof(row[0]) not in [TYPE_INT, TYPE_FLOAT] or typeof(row[1]) not in [TYPE_INT, TYPE_FLOAT]:
			continue
		found.append({
			"poi": clampi(int(row[0]), 0, Places.poi_ids().size() - 1),
			"cool": maxf(0.0, float(row[1])),
			"cleared": row.size() > 2 and int(row[2]) == 1,
		})
	return found


func adopt_drop(state: Dictionary) -> void:
	if state.is_empty():
		return
	drop_id = state["id"]
	drop_phase = state["phase"]
	drop_poi = state["poi"]
	drop_at = state["at"]
	drop_fall = state["fall"]
	drop_left = state["left"]
	drop_claimer = state["claimer"]
	drop_name = state["name"]


func adopt_hot(rows: Array[Dictionary], packs: Array) -> void:
	for slot in mini(HOTSPOTS, rows.size()):
		hot_poi[slot] = rows[slot]["poi"]
		hot_cool[slot] = rows[slot]["cool"]
		hot_cleared[slot] = rows[slot]["cleared"]
		_bind_hotspot(slot, packs)


func _begin_drop() -> void:
	drop_id += 1
	var count := Places.poi_ids().size()
	drop_poi = _rng.randi() % count if drop_id == 1 else (drop_poi + 1 + _rng.randi() % (count - 1)) % count
	drop_at = Places.field_site(poi_id(drop_poi))
	drop_fall = 0.0
	drop_phase = DropPhase.INCOMING
	drop_left = FALL_TIME
	drop_claimer = 0
	drop_name = ""
	_hold = 0.0


func _pick_hotspots(start: bool) -> void:
	var count := Places.poi_ids().size()
	if start:
		hot_poi[0] = 1  # Trail Camp, a short walk from town.
		hot_poi[1] = 4  # Desert Rose Motel.
		return
	var used := {}
	for slot in HOTSPOTS:
		used[hot_poi[slot]] = true
	for slot in HOTSPOTS:
		var pick := hot_poi[slot]
		for _try in 12:
			pick = _rng.randi() % count
			if not used.has(pick):
				break
		used.erase(hot_poi[slot])
		hot_poi[slot] = pick
		used[pick] = true


func _rotate_hotspot(slot: int, packs: Array) -> void:
	var count := Places.poi_ids().size()
	var taken := {hot_poi[1 - slot]: true}
	var pick := hot_poi[slot]
	for _try in 12:
		pick = _rng.randi() % count
		if not taken.has(pick) and pick != hot_poi[slot]:
			break
	hot_poi[slot] = pick
	hot_cleared[slot] = false
	hot_cool[slot] = 0.0
	_bind_hotspot(slot, packs)
	if packs.size() >= HOTSPOTS:
		var pack: Dictionary = packs[_hot_pack(slot, packs)]
		pack["left"] = 0
		pack["due"] = 0
		pack["awake"] = false
		pack["met"] = false
		pack["rest"] = 0.0


func _bind_hotspot(slot: int, packs: Array) -> void:
	if packs.size() < HOTSPOTS:
		return
	var pack: Dictionary = packs[_hot_pack(slot, packs)]
	var at := Places.field_site(poi_id(hot_poi[slot]))
	pack["at"] = at
	pack["spread"] = HOTSPOT_SPREAD
	pack["count"] = HOTSPOT_COUNT
	pack["wake"] = HOTSPOT_WAKE
	pack["sleep"] = HOTSPOT_SLEEP
	pack["hotspot"] = true
	pack["poi"] = hot_poi[slot]


func _hotspot_pack(slot: int) -> Dictionary:
	var at := Places.field_site(poi_id(hot_poi[slot]))
	return {
		"at": at, "spread": HOTSPOT_SPREAD, "count": HOTSPOT_COUNT, "left": 0, "rest": 0.0,
		"awake": false, "wake": HOTSPOT_WAKE, "sleep": HOTSPOT_SLEEP, "hotspot": true, "poi": hot_poi[slot],
	}


func _hot_pack(slot: int, packs: Array) -> int:
	return packs.size() - HOTSPOTS + slot

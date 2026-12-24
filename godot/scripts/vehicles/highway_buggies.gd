extends RefCounted
## The highway and lodge buggies: where they wait, how fast the world lets a rider move, and
## what a hit does to a zombie. The game, the dedicated server and the tests share this file.
## It does not load the buggy itself, so the server can use it without the driving sounds.

const Sync := preload("res://scripts/vehicles/vehicle_sync.gd")

const Regions := preload("res://scripts/world_regions.gd")

const MPH := 2.23694
## Region -> the look of its buggies and the dust its ground gives off.
const REGION_VARIANTS := {
	Regions.HOME_ID: "town_patrol",
	Regions.PASS_ID: "mountain_trail",
	Regions.DESERT_ID: "desert_baja",
	Regions.HARBOR_ID: "harbor_utility",
}
const IDS: Array[String] = ["gas", "barn", "crossroads", "lodge", "desert_gas", "desert_motel", "desert_hangar", "harbor_gate", "harbor_quay", "harbor_light"]
## Zone space: x, z, and yaw. Forward is (-sin yaw, 0, -cos yaw).
const SPOTS := {
	"gas": {"at": Vector2(-35.0, 128.0), "yaw": 0.0, "label": "GAS"},
	"barn": {"at": Vector2(-67.0, -140.0), "yaw": -PI * 0.5, "label": "BARN"},
	"crossroads": {"at": Vector2(-62.0, 8.2), "yaw": -PI * 0.5, "label": "CROSSROADS"},
	"lodge": {"at": Vector2(52.0, -1024.0), "yaw": PI * 0.5, "label": "LODGE"},
	"desert_gas": {"at": Vector2(848.0, -79.5), "yaw": -PI * 0.5, "label": "DESERT ROSE GAS"},
	"desert_motel": {"at": Vector2(860.3, -126.6), "yaw": PI, "label": "DESERT ROSE MOTEL"},
	"desert_hangar": {"at": Vector2(889.0, 36.0), "yaw": PI, "label": "HANGAR 4"},
	"harbor_gate": {"at": Vector2(-22.0, 892.5), "yaw": -PI * 0.5, "label": "PORT GATE"},
	"harbor_quay": {"at": Vector2(-156.0, 944.0), "yaw": 0.0, "label": "QUAY"},
	"harbor_light": {"at": Vector2(-176.0, 1168.0), "yaw": -PI * 0.5, "label": "KELP HEAD LIGHT"},
}
## About 88 mph, plus room for a drop and a slide.
const TOP_SPEED := 44.0
const POSE_SPEED := 52.0
const SEAT_GRACE_MS := 1600
const ROAD_RANGE := 8.0
const ROAD_COOLDOWN_MS := 700
const SLOW_MPH := 12.0
const KILL_MPH := 15.0
const BRUTE_KILL_MPH := 32.0
const ABANDON_MS := 90000
const HOME_RANGE := 28.0


static func known(id: String) -> bool:
	return id in IDS


static func spot(id: String) -> Vector2:
	return SPOTS[id]["at"]


static func yaw_of(id: String) -> float:
	return float(SPOTS[id]["yaw"])


static func label_of(id: String) -> String:
	return String(SPOTS[id]["label"])


static func variant_at(at: Vector2) -> String:
	return REGION_VARIANTS.get(Regions.region_at(at)["id"], "town_patrol")


## Every game works this out from the id, so it never has to be sent.
static func variant_of(id: String) -> String:
	return variant_at(spot(id))


## World transform for a buggy waiting at its pull-off.
static func place(zone: Node3D, id: String) -> Transform3D:
	var local := spot(id)
	var y: float = zone.height_at(local.x, local.y) + 0.04
	var basis := Basis(Vector3.UP, yaw_of(id))
	return zone.global_transform * Transform3D(basis, Vector3(local.x, y, local.y))


static func parked_state(zone: Node3D, id: String) -> Dictionary:
	var at := place(zone, id)
	var q := at.basis.get_rotation_quaternion()
	return {
		"v": Sync.VERSION,
		"p": Sync.pack(at.origin, 0.001),
		"q": [snappedf(q.x, 0.00001), snappedf(q.y, 0.00001), snappedf(q.z, 0.00001), snappedf(q.w, 0.00001)],
		"l": [0.0, 0.0, 0.0],
		"st": 0.0, "th": 0.0, "g": "P", "r": 0.0,
		"e": 0, "f": 100.0,
		"b": (1 << 4) | (1 << 7),
		"k": 0,
		"o": [0, 0],
	}


## How far a seated rider may move before the next pose, from the time since the last one.
static func pose_limit(elapsed: float, seated: bool) -> float:
	if not seated:
		return WorldNet.MAX_POSE_STEP
	var span := clampf(elapsed, 1.0 / 30.0, 0.45)
	return maxf(WorldNet.MAX_POSE_STEP, POSE_SPEED * span + 1.4)


## kind is Zombie.Kind. Returns damage, whether the hit is a killing blow, and knockback.
static func roadkill(speed_mps: float, kind: int) -> Dictionary:
	var mph := absf(speed_mps) * MPH
	if mph < 4.0:
		return {"damage": 0.0, "kill": false, "knock": 0.0, "heavy": false}
	if mph < SLOW_MPH:
		return {"damage": 0.4, "kill": false, "knock": 3.6, "heavy": false}
	if mph < KILL_MPH:
		return {"damage": 1.1, "kill": false, "knock": 6.0, "heavy": true}
	if kind >= 2 and mph < BRUTE_KILL_MPH:
		return {"damage": 7.0, "kill": false, "knock": 8.5, "heavy": true}
	return {"damage": 40.0, "kill": true, "knock": 11.0, "heavy": true}


static func seat_of(state: Dictionary, player_id: int) -> int:
	var seats: Variant = state.get("o")
	if typeof(seats) != TYPE_ARRAY or seats.size() < 2 or player_id == 0:
		return -1
	if int(seats[0]) == player_id:
		return 0
	if int(seats[1]) == player_id:
		return 1
	return -1


static func occupied(state: Dictionary) -> bool:
	return seat_of(state, int(state.get("o", [0, 0])[0])) == 0 or int(state.get("o", [0, 0])[1]) != 0

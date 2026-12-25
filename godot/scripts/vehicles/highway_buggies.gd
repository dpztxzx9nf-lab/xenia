extends RefCounted
## The vehicles of the open world: which class waits where, how fast the world lets a rider move, and
## what a hit does to a zombie. The game, the dedicated server and the tests share this file.
## It does not load the buggy itself, so the server can use it without the driving sounds.

const Sync := preload("res://scripts/vehicles/vehicle_sync.gd")

const Profiles := preload("res://scripts/vehicles/vehicle_profiles.gd")
const Regions := preload("res://scripts/world_regions.gd")

const MPH := 2.23694
## Region -> the look of its vehicles and the dust its ground gives off.
const REGION_VARIANTS := {
	Regions.HOME_ID: "town_patrol",
	Regions.PASS_ID: "mountain_trail",
	Regions.DESERT_ID: "desert_baja",
	Regions.HARBOR_ID: "harbor_utility",
}
const IDS: Array[String] = ["gas", "barn", "crossroads", "lodge", "desert_gas", "desert_motel", "desert_hangar", "harbor_gate", "harbor_quay", "harbor_light", "town_hub", "pass_outpost", "desert_pad", "harbor_yard"]
## Zone space: x, z, and yaw. Forward is (-sin yaw, 0, -cos yaw).
const SPOTS := {
	"gas": {"class": "muscle_car", "at": Vector2(-35.0, 128.0), "yaw": 0.0, "label": "GAS"},
	"barn": {"class": "pickup_truck", "at": Vector2(-67.0, -140.0), "yaw": -PI * 0.5, "label": "BARN"},
	"crossroads": {"class": "muscle_car", "at": Vector2(-62.0, 6.2), "yaw": -PI * 0.5, "label": "CROSSROADS"},
	"lodge": {"class": "pickup_truck", "at": Vector2(52.0, -1024.0), "yaw": PI * 0.5, "label": "LODGE"},
	"desert_gas": {"class": "dune_buggy", "at": Vector2(848.0, -79.5), "yaw": -PI * 0.5, "label": "DESERT ROSE GAS"},
	"desert_motel": {"class": "dirt_bike", "at": Vector2(860.3, -126.6), "yaw": PI, "label": "DESERT ROSE MOTEL"},
	"desert_hangar": {"class": "dune_buggy", "at": Vector2(889.0, 36.0), "yaw": PI, "label": "HANGAR 4"},
	"harbor_gate": {"class": "pickup_truck", "at": Vector2(-22.0, 892.5), "yaw": -PI * 0.5, "label": "PORT GATE"},
	"harbor_quay": {"class": "dune_buggy", "at": Vector2(-156.0, 944.0), "yaw": 0.0, "label": "QUAY"},
	"town_hub": {"class": "pickup_truck", "at": Vector2(-78.0, 24.0), "yaw": -PI * 0.5, "label": "TOWN HUB"},
	"pass_outpost": {"class": "dirt_bike", "at": Vector2(29.0, -662.0), "yaw": 0.0, "label": "MOUNTAIN OUTPOST"},
	"desert_pad": {"class": "dirt_bike", "at": Vector2(877.0, 58.0), "yaw": -PI * 0.5, "label": "AIRFIELD PAD"},
	"harbor_yard": {"class": "dune_buggy", "at": Vector2(-12.0, 885.0), "yaw": -PI * 0.5, "label": "PORT YARD"},
	"harbor_light": {"class": "pickup_truck", "at": Vector2(-176.0, 1168.0), "yaw": -PI * 0.5, "label": "KELP HEAD LIGHT"},
}
## For a vehicle nobody has named. The others have their own limit; see top_speed().
const TOP_SPEED := 44.0
const POSE_SPEED := 52.0
## Room above a class's own top speed for a drop and a slide.
const SPEED_ROOM := 1.0
const POSE_ROOM := 9.0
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


## The live world parks them at its own places. See live_places.gd.
static func row_of(id: String) -> Dictionary:
	return Regions.Live.VEHICLES[id] if Regions.live else SPOTS[id]


static func spot(id: String) -> Vector2:
	return Regions.Live.flat(row_of(id)["spot"]) if Regions.live else SPOTS[id]["at"]


static func yaw_of(id: String) -> float:
	return float(row_of(id)["yaw"])


static func label_of(id: String) -> String:
	return String(row_of(id)["label"])


static func variant_at(at: Vector2) -> String:
	return REGION_VARIANTS.get(Regions.region_at(at)["id"], "town_patrol")


## Every game works this out from the id, so it never has to be sent.
static func variant_of(id: String) -> String:
	return variant_at(spot(id))


static func class_of(id: String) -> String:
	return String(row_of(id)["class"]) if SPOTS.has(id) else Profiles.DEFAULT


static func seats_of(id: String) -> int:
	return int(Profiles.of(class_of(id))["seats"])


## The fastest the world lets this vehicle go, in metres a second.
static func top_speed(id: String) -> float:
	return Profiles.limit_of(class_of(id)) + SPEED_ROOM if known(id) else TOP_SPEED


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
		"c": Profiles.index_of(class_of(id)),
	}


## How far a seated rider may move before the next pose, from the time since the last one. The id
## of what they ride lets a faster class go further.
static func pose_limit(elapsed: float, seated: bool, id := "") -> float:
	if not seated:
		return WorldNet.MAX_POSE_STEP
	var span := clampf(elapsed, 1.0 / 30.0, 0.45)
	return maxf(WorldNet.MAX_POSE_STEP, maxf(POSE_SPEED, top_speed(id) + POSE_ROOM) * span + 1.4)


## kind is Zombie.Kind. Returns damage, whether the hit is a killing blow, and knockback. A heavy
## vehicle throws them further and needs less speed to finish the big ones.
static func roadkill(speed_mps: float, kind: int, vehicle_class := Profiles.DEFAULT) -> Dictionary:
	var profile := Profiles.of(vehicle_class)
	var blow := _blow(speed_mps, kind, BRUTE_KILL_MPH * float(profile["brute_kill"]))
	blow["knock"] = float(blow["knock"]) * float(profile["knock"])
	return blow


static func _blow(speed_mps: float, kind: int, brute_mph: float) -> Dictionary:
	var mph := absf(speed_mps) * MPH
	if mph < 4.0:
		return {"damage": 0.0, "kill": false, "knock": 0.0, "heavy": false}
	if mph < SLOW_MPH:
		return {"damage": 0.4, "kill": false, "knock": 3.6, "heavy": false}
	if mph < KILL_MPH:
		return {"damage": 1.1, "kill": false, "knock": 6.0, "heavy": true}
	if kind >= 2 and mph < brute_mph:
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

extends RefCounted
## Public stations of the underground pod network. The game, the dedicated server and the
## tests share this file. Player bases are never listed here and never get a terminal.
##
## Surface stations stand at public POIs. The Vault Hub terminal sits in the existing hub.
## The Black Market is a sealed chamber under empty country, away from the hub, the drains
## and every bunker.

const Places := preload("res://scripts/world_gen/live_places.gd")
const Vaults := preload("res://scripts/world_gen/tunnel_vaults/vault_sites.gd")
const Bases := preload("res://scripts/world_gen/clan_base_sites.gd")

const REACH := 1.85
const MARKET := Vector3(1750.0, 40.0, 260.0)
const MARKET_RADIUS := 5.4
const MARKET_RISE := 3.4
## Between two gates: in front of one it would stand in the way out.
const HUB_TERMINAL := Vector3(-3.15, 0.0, 11.5)

## Public stations only. `kind` is hub, surface or market.
const STATIONS: Array[Dictionary] = [
	{"id": "vault_hub", "name": "Tunnel Vault Hub", "kind": "hub"},
	{"id": "town_center", "name": "Town Center", "kind": "surface", "pad": &"main_street", "at": Vector2(40.0, 22.0), "yaw": -90.0},
	{"id": "highway_depot", "name": "Highway Depot", "kind": "surface", "pad": &"main_street", "at": Vector2(22.0, 48.0), "yaw": 180.0},
	{"id": "red_mesa_range", "name": "Red Mesa Range", "kind": "surface", "pad": &"airfield", "at": Vector2(118.0, 70.0), "yaw": 0.0},
	{"id": "canyon_outpost", "name": "Canyon Outpost", "kind": "surface", "pad": &"airfield", "at": Vector2(-208.0, 28.0), "yaw": 90.0},
	{"id": "black_market", "name": "Black Market Station", "kind": "market"},
]


static func ids() -> PackedStringArray:
	var all := PackedStringArray()
	for row in STATIONS:
		all.append(String(row["id"]))
	return all


static func by_id(id: String) -> int:
	for i in STATIONS.size():
		if String(STATIONS[i]["id"]) == id:
			return i
	return -1


static func name_of(i: int) -> String:
	return String(STATIONS[i]["name"])


static func kind_of(i: int) -> String:
	return String(STATIONS[i]["kind"])


## World metres of the terminal a player walks up to.
static func terminal_of(i: int) -> Vector3:
	var row := STATIONS[i]
	match String(row["kind"]):
		"hub":
			return Vaults.HUB + HUB_TERMINAL
		"market":
			return MARKET + Vector3(0.0, 0.0, -2.4)
		_:
			return Places.stand([row["pad"], row["at"].x, row["at"].y])


## Where a rider stands after the doors open, looking out of the station.
static func arrival_of(i: int) -> Vector3:
	var row := STATIONS[i]
	match String(row["kind"]):
		"hub":
			return Vaults.HUB + Vector3(-1.7, 0.05, HUB_TERMINAL.z)
		"market":
			return MARKET + Vector3(0.0, 0.05, 0.4)
		_:
			var stand := terminal_of(i)
			var yaw := deg_to_rad(float(row["yaw"]))
			var out := stand + Vector3(sin(yaw), 0.0, cos(yaw)) * 2.3
			return Vector3(out.x, Places.height_at(out.x, out.z) + 0.05, out.z)


static func look_of(i: int) -> Vector3:
	var row := STATIONS[i]
	match String(row["kind"]):
		"hub":
			return Vector3.RIGHT
		"market":
			return Vector3.BACK
		_:
			var yaw := deg_to_rad(float(row["yaw"]))
			return Vector3(sin(yaw), 0.0, cos(yaw))


static func frame_of(i: int) -> Transform3D:
	var row := STATIONS[i]
	if String(row["kind"]) == "hub":
		return Transform3D(Basis(Vector3.UP, -PI * 0.5), terminal_of(i))
	if String(row["kind"]) == "market":
		return Transform3D(Basis.IDENTITY, MARKET)
	return Transform3D(Basis(Vector3.UP, deg_to_rad(float(row["yaw"]))), terminal_of(i))


static func nearest(spot: Vector3) -> int:
	var best := -1
	var gap := REACH
	for i in STATIONS.size():
		var at := terminal_of(i)
		var flat := Vector2(spot.x - at.x, spot.z - at.z).length()
		if flat < gap and absf(spot.y - at.y) < 2.6:
			gap = flat
			best = i
	return best


static func inside_market(spot: Vector3) -> bool:
	var here := spot - MARKET
	return here.y >= -0.4 and here.y <= MARKET_RISE + 0.4 and Vector2(here.x, here.z).length() <= MARKET_RADIUS + 0.25


static func footing(spot: Vector3) -> Plane:
	return Plane(Vector3.UP, MARKET) if inside_market(spot) else Plane()


static func underground(spot: Vector3) -> bool:
	return inside_market(spot)


## True when this public list would ever name a player or clan base.
static func lists_a_base() -> bool:
	for row in STATIONS:
		var titled := String(row["name"]).to_lower()
		var id := String(row["id"]).to_lower()
		if titled.contains("base") or id.contains("base") or id.contains("clan"):
			return true
		for site in Bases.SITES:
			if titled == String(site["name"]).to_lower() or id == String(site["id"]).to_lower():
				return true
	return false

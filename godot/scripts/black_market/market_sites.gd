extends RefCounted
## Where the stalls stand: one in the Vault Hub, one down in the pods' Black Market station, and
## the rest out where the dead are, at the edge of places worth the risk. tools/qa_black_market.gd checks that each of them
## has clear, level ground.

const Places := preload("res://scripts/world_gen/live_places.gd")
const Vaults := preload("res://scripts/world_gen/tunnel_vaults/vault_sites.gd")
const Transit := preload("res://scripts/tunnel_transit/transit_sites.gd")

## [pad, x, z, which way it looks in degrees]. 0 looks south.
const SURFACE: Array[Array] = [
	[&"desert_rose_motel", 22.0, 18.0, 180.0],
	[&"airfield", 62.0, -34.0, 180.0],
	[&"kelp_bay_port", -46.0, -22.0, 90.0],
	[&"timber_lodge", 34.0, 14.0, -90.0],
]
## In the hub's own space, with its back to the wall between two gates.
const HUB := [Vector3(3.52, 0.0, 6.0), -90.0]
## In that station's own space, along the wall of the platform.
const STATION := [Vector3(4.1, -Transit.DEPTH, 17.3), -90.0]


## Each as {name, at}. `at` is in world metres, and +z looks at whoever is buying.
static func all() -> Array[Dictionary]:
	var made: Array[Dictionary] = [{"name": "Vault Hub", "at": Vaults.stood(Vaults.HUB + HUB[0], HUB[1]), "covered": true},
		{"name": "Black Market Station", "at": Transit.frame_of(Transit.by_id("black_market")) * Vaults.stood(STATION[0], STATION[1]), "covered": true}]
	for row in SURFACE:
		made.append({"name": Places.place_name(row[0]), "at": Vaults.stood(Places.stand(row), row[3]), "covered": false})
	return made

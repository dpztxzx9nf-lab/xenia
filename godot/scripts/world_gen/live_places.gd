extends RefCounted
## Where things are in the live open world: the camp in Main Town Plaza, who waits where, the
## vehicles, the supply drops and the names on the map. The ground itself is WorldField; this
## only says what stands on it. The game, the dedicated server and the tests share this file.
##
## Places are written as [pad, x, z], in metres from that pad's middle, and come out as world
## metres with north towards -z. world_regions.gd, highway_buggies.gd and supply_run.gd hand
## these out while the live world is the one being played.

const Density := preload("res://scripts/world_gen/density/density_plan.gd")
const Mine := preload("res://scripts/world_gen/poi/poi_kit_mine.gd")
const City := preload("res://scripts/world_gen/poi/poi_kit_city.gd")
const Town := preload("res://scripts/world_gen/poi/poi_kit_town.gd")

const HOME := "rural_highway"
const PASS := "rocky_mountain_pass"
const DESERT := "desert_airfield"
const HARBOR := "coastal_harbor"
## In the order of WorldField.biome_weights().
const BIOME_REGIONS: Array[String] = [HOME, PASS, DESERT, HARBOR]

## The hours pass from here when a server or a lone game starts: 09:00.
const FIRST_CLOCK := 1080.0
## The lamps are lit from here on, as WorldAtmosphere.get_light_trigger_factor() counts.
const LAMPS_AT := 0.35

const CAMP_SIZE := 21.0
const CAMP_AT := Vector2(-18.5, 0.0)
const SUPPLIES_AT := Vector2(-24.4, 7.4)
const PIT := [&"main_street", 58.0, -77.0]  # The fight club, see matches/pit_site.gd.
## Clear spots on the paving, off the fountain, the planters and the benches.
const ARRIVALS: Array[Vector2] = [
	Vector2(-12.6, 2.6), Vector2(-13.0, -3.4), Vector2(-12.4, -6.4), Vector2(-19.0, 11.0),
	Vector2(-19.0, 7.0), Vector2(-23.5, 3.0), Vector2(-23.5, -4.0), Vector2(-19.0, -9.0),
]

## The name on the screen, the region it belongs to, and how it looks on the map. A place
## whose name already says where it is leaves "biome" out.
const PLACES: Dictionary[StringName, Dictionary] = {
	&"main_street": {"name": "Main Town", "biome": "Valley", "region": HOME, "icon": "house", "tint": Color("FFF4D6")},
	&"camp": {"name": "Trail Camp", "biome": "Valley", "region": HOME, "icon": "tent", "tint": Color("8FD18A")},
	&"timber_lodge": {"name": "Timber Lodge", "biome": "Rocky Mountains", "region": PASS, "icon": "house", "tint": Color("F2A65A")},
	&"fire_lookout": {"name": "Fire Lookout", "biome": "Rocky Mountains", "region": PASS, "icon": "tower", "tint": Color("FF7A4D")},
	&"desert_rose_motel": {"name": "Desert Rose Motel", "biome": "Red Mesa Desert", "region": DESERT, "icon": "house", "tint": Color("E89A84")},
	&"airfield": {"name": "Red Mesa Airfield", "biome": "", "region": DESERT, "icon": "tower", "tint": Color("F0C987")},
	&"kelp_bay_port": {"name": "Kelp Bay Harbor", "biome": "", "region": HARBOR, "icon": "bridge", "tint": Color("7FD0D8")},
	&"lighthouse": {"name": "Kelp Bay Lighthouse", "biome": "", "region": HARBOR, "icon": "tower", "tint": Color("F4F0E0")},
	&"kelp_bay_city": {"name": "Kelp Bay City", "biome": "", "region": HARBOR, "icon": "tower", "tint": Color("B9A7F2")},
	&"maple_heights": {"name": "Maple Heights", "biome": "", "region": HARBOR, "icon": "house", "tint": Color("A9D37A")},
	&"millbrook": {"name": "Millbrook", "biome": "", "region": HOME, "icon": "house", "tint": Color("F0D060")},
	&"cinder_ridge": {"name": "Cinder Ridge Mine", "biome": "", "region": PASS, "icon": "tower", "tint": Color("E8875A")},
	&"silver_gulch": {"name": "Silver Gulch", "biome": "", "region": DESERT, "icon": "house", "tint": Color("D9B98A")},
	&"gull_cove": {"name": "Gull Cove", "biome": "", "region": HARBOR, "icon": "bridge", "tint": Color("9FD8E8")},
}
## The country between the places, by region.
const COUNTRY := {HOME: "Valley", PASS: "Rocky Mountains", DESERT: "Red Mesa Desert", HARBOR: "Kelp Bay Coast"}

## Paving that stands a little proud of the ground: [pad, area, height over the pad].
const SLABS: Array[Array] = [
	[&"main_street", Rect2(-27.5, -17, 18, 32), 0.1],
	[&"main_street", Rect2(-36, 29.5, 27, 27), 0.1],
	[&"airfield", Rect2(-126, -138, 212, 100), 0.06],
	[&"airfield", Rect2(-300, -187, 600, 34), 0.06],
	[&"kelp_bay_port", Rect2(14, 52, 44, 42), 0.08],
	[&"gull_cove", Rect2(-24, 92, 118, 58), 0.05],  # Its quay.
]
## The quay is built up from the sea floor, so its top is a height over the sea.
const QUAY := Rect2(-72, 266, 134, 66)
const QUAY_TOP := 3.5

## The same fourteen vehicles as ever. Forward is (-sin yaw, 0, -cos yaw).
const VEHICLES := {
	"town_hub": {"class": "pickup_truck", "spot": [&"main_street", -19.5, -20.2], "yaw": -PI * 0.5, "label": "TOWN PLAZA"},
	"gas": {"class": "muscle_car", "spot": [&"main_street", -12.5, 43.0], "yaw": 0.0, "label": "XENIA GAS"},
	"crossroads": {"class": "muscle_car", "spot": [&"main_street", -8.0, 20.0], "yaw": 0.0, "label": "MAIN STREET"},
	"barn": {"class": "pickup_truck", "spot": [&"main_street", 28.0, 50.0], "yaw": PI * 0.5, "label": "DINER LOT"},
	"lodge": {"class": "pickup_truck", "spot": [&"timber_lodge", 10.0, -30.0], "yaw": 0.0, "label": "TIMBER LODGE"},
	"pass_outpost": {"class": "dirt_bike", "spot": [&"timber_lodge", -20.0, -20.0], "yaw": 0.0, "label": "MOUNTAIN PASS"},
	"desert_hangar": {"class": "dune_buggy", "spot": [&"airfield", -68.0, -90.0], "yaw": 0.0, "label": "HANGAR 2"},
	"desert_gas": {"class": "dune_buggy", "spot": [&"airfield", 44.0, -50.0], "yaw": 0.0, "label": "FUEL DEPOT"},
	"desert_motel": {"class": "dirt_bike", "spot": [&"airfield", 14.0, 20.0], "yaw": 0.0, "label": "MESA CAFE"},
	"desert_pad": {"class": "dirt_bike", "spot": [&"airfield", 10.0, -84.0], "yaw": PI * 0.5, "label": "AIRFIELD APRON"},
	"harbor_gate": {"class": "pickup_truck", "spot": [&"kelp_bay_port", 8.0, -10.0], "yaw": 0.0, "label": "PORT GATE"},
	"harbor_yard": {"class": "dune_buggy", "spot": [&"kelp_bay_port", 34.0, 71.0], "yaw": PI * 0.5, "label": "PORT YARD"},
	"harbor_quay": {"class": "dune_buggy", "spot": [&"kelp_bay_port", -20.0, 300.0], "yaw": PI * 0.5, "label": "QUAY"},
	"harbor_light": {"class": "pickup_truck", "spot": [&"kelp_bay_port", -10.0, 30.0], "yaw": 0.0, "label": "HARBOR OFFICE"},
}

## Where the old travel posts stand, in the order of the regions. Only a server from before the
## Vault Hub still has them.
const WAYPOINTS: Array[Dictionary] = [
	{"id": "town_hub", "region": HOME, "name": "HIGHWAY HUB", "spot": [&"main_street", 45.0, 30.0], "yaw": PI * 0.5, "start": true},
	{"id": "pass_outpost", "region": PASS, "name": "TIMBER RIDGE", "spot": [&"timber_lodge", -24.0, 15.0], "yaw": -PI * 0.5, "start": false},
	{"id": "desert_pad", "region": DESERT, "name": "RED MESA AIRFIELD", "spot": [&"airfield", 12.0, -21.0], "yaw": PI, "start": false},
	{"id": "harbor_gate", "region": HARBOR, "name": "KELP BAY HARBOR", "spot": [&"kelp_bay_port", 33.0, -30.0], "yaw": PI * 0.5, "start": false},
	{"id": "trail_camp", "region": HOME, "name": "TRAIL CAMP", "spot": [&"camp", -27.0, 0.0], "yaw": -PI * 0.5, "start": false},
	{"id": "lighthouse_point", "region": HARBOR, "name": "LIGHTHOUSE POINT", "spot": [&"lighthouse", 6.0, 33.0], "yaw": PI, "start": false},
]

## Open ground at each of the landmarks, for a field supply drop or a hotspot pack.
const FIELD_SITES: Dictionary[StringName, Array] = {
	&"main_street": [&"main_street", -30.0, 130.0],
	&"camp": [&"camp", 40.0, 22.0],
	&"timber_lodge": [&"timber_lodge", -52.0, -34.0],
	&"fire_lookout": [&"fire_lookout", 2.0, 18.0],
	&"desert_rose_motel": [&"desert_rose_motel", 10.0, -62.0],
	&"airfield": [&"airfield", 50.0, 56.0],
	&"kelp_bay_port": [&"kelp_bay_port", -40.0, -40.0],
	&"lighthouse": [&"lighthouse", -20.0, 40.0],
	&"kelp_bay_city": [&"kelp_bay_city", 0.0, 0.0],
	&"maple_heights": [&"maple_heights", 62.0, -4.0],
	&"millbrook": [&"millbrook", 38.0, -18.0],
	&"cinder_ridge": [&"cinder_ridge", -84.0, 84.0],
	&"silver_gulch": [&"silver_gulch", -60.0, 44.0],
	&"gull_cove": [&"gull_cove", -70.0, 8.0],
}

## Every drop, town first, then the other three regions, as in supply_run.gd.
const DROPS: Array[Dictionary] = [
	{"spot": [&"main_street", -52.0, 104.0], "region": HOME, "contract": "MAIN TOWN", "cache": "GAS STATION"},
	{"spot": [&"main_street", 114.0, -62.0], "region": HOME, "contract": "MAIN TOWN", "cache": "EAST HOUSES"},
	{"spot": [&"main_street", -124.0, -20.0], "region": HOME, "contract": "MAIN TOWN", "cache": "RIVER MEADOW"},
	{"spot": [&"main_street", 60.0, -92.0], "region": HOME, "contract": "MAIN TOWN", "cache": "POST OFFICE"},
	{"spot": [&"main_street", 70.0, 110.0], "region": HOME, "contract": "MAIN TOWN", "cache": "MOTEL"},
	{"spot": [&"main_street", -30.0, 130.0], "region": HOME, "contract": "MAIN TOWN", "cache": "SOUTH MEADOW"},
	{"spot": [&"main_street", 130.0, 60.0], "region": HOME, "contract": "MAIN TOWN", "cache": "SOUTH HOUSES"},
	{"spot": [&"main_street", -104.0, 92.0], "region": HOME, "contract": "MAIN TOWN", "cache": "WEST HOUSES"},
	{"spot": [&"timber_lodge", -40.0, -20.0], "region": PASS, "contract": "MOUNTAIN PASS", "cache": "TIMBER LODGE"},
	{"spot": [&"timber_lodge", 36.0, -50.0], "region": PASS, "contract": "MOUNTAIN PASS", "cache": "TIMBER RIDGE"},
	{"spot": [&"airfield", -50.0, -92.0], "region": DESERT, "contract": "RED MESA", "cache": "AIRFIELD HANGAR"},
	{"spot": [&"airfield", 24.0, -90.0], "region": DESERT, "contract": "RED MESA", "cache": "CONTROL TOWER"},
	{"spot": [&"kelp_bay_port", -60.0, 20.0], "region": HARBOR, "contract": "KELP BAY", "cache": "KELP BAY PORT"},
	{"spot": [&"kelp_bay_port", -50.0, 290.0], "region": HARBOR, "contract": "KELP BAY", "cache": "PIER CARGO"},
	{"spot": [&"lighthouse", 60.0, 60.0], "region": HARBOR, "contract": "KELP BAY", "cache": "LIGHTHOUSE"},
	# These come last, so that every number before them stays what it was.
	{"spot": [&"camp", 50.0, -20.0], "region": HOME, "contract": "MAIN TOWN", "cache": "TRAIL CAMP"},
	{"spot": [&"desert_rose_motel", 20.0, 62.0], "region": DESERT, "contract": "RED MESA", "cache": "DESERT ROSE MOTEL"},
	{"spot": [&"fire_lookout", 20.0, -10.0], "region": PASS, "contract": "MOUNTAIN PASS", "cache": "FIRE LOOKOUT"},
	{"spot": [&"kelp_bay_city", 22.0, -26.0], "region": HARBOR, "contract": "KELP BAY", "cache": "CITY SQUARE"},
	{"spot": [&"kelp_bay_city", 24.0, 62.0], "region": HARBOR, "contract": "KELP BAY", "cache": "CITY BUILDING SITE"},
	{"spot": [&"maple_heights", 44.0, 34.0], "region": HARBOR, "contract": "KELP BAY", "cache": "MAPLE HEIGHTS PARK"},
	{"spot": [&"maple_heights", -98.0, -8.0], "region": HARBOR, "contract": "KELP BAY", "cache": "MAPLE HEIGHTS SCHOOL"},
	{"spot": [&"millbrook", -48.0, -24.0], "region": HOME, "contract": "MAIN TOWN", "cache": "MILLBROOK ELEVATOR"},
	{"spot": [&"millbrook", 106.0, -34.0], "region": HOME, "contract": "MAIN TOWN", "cache": "MILLBROOK FARMS"},
	{"spot": [&"cinder_ridge", 28.0, -106.0], "region": PASS, "contract": "MOUNTAIN PASS", "cache": "CINDER RIDGE SHAFT"},
	{"spot": [&"cinder_ridge", -72.0, 74.0], "region": PASS, "contract": "MOUNTAIN PASS", "cache": "CINDER RIDGE TIPS"},
	{"spot": [&"silver_gulch", -114.0, 54.0], "region": DESERT, "contract": "RED MESA", "cache": "SILVER GULCH CORRAL"},
	{"spot": [&"silver_gulch", 96.0, -34.0], "region": DESERT, "contract": "RED MESA", "cache": "SILVER GULCH CLAIM"},
	{"spot": [&"gull_cove", -72.0, 62.0], "region": HARBOR, "contract": "KELP BAY", "cache": "GULL COVE DUNES"},
	{"spot": [&"gull_cove", 66.0, 132.0], "region": HARBOR, "contract": "KELP BAY", "cache": "GULL COVE QUAY"},
]

## Zombie packs around the places: [pad, x, z, spread, count].
const PACKS: Array[Array] = [
	[&"main_street", -52.0, 86.0, 8.0, 4], [&"main_street", -30.0, 126.0, 9.0, 3], [&"main_street", 46.0, -52.0, 6.0, 3],
	[&"main_street", 112.0, -62.0, 9.0, 4], [&"main_street", -100.0, -22.0, 9.0, 4], [&"main_street", 60.0, -108.0, 9.0, 3],
	[&"main_street", 74.0, 106.0, 9.0, 4], [&"main_street", 130.0, 58.0, 9.0, 4], [&"main_street", -94.0, 88.0, 9.0, 3],
	[&"main_street", -84.0, -104.0, 9.0, 3], [&"main_street", 20.0, -130.0, 8.0, 4], [&"main_street", 150.0, 12.0, 8.0, 4],
	[&"main_street", 24.0, 146.0, 9.0, 3],
	[&"camp", -30.0, 32.0, 7.0, 4], [&"camp", 40.0, 22.0, 8.0, 4], [&"camp", -28.0, -34.0, 7.0, 3],
	[&"timber_lodge", 46.0, 22.0, 8.0, 4], [&"timber_lodge", -52.0, -34.0, 8.0, 4], [&"timber_lodge", 30.0, -58.0, 8.0, 4],
	[&"fire_lookout", 2.0, 8.0, 6.0, 4],
	[&"desert_rose_motel", 34.0, 34.0, 8.0, 5], [&"desert_rose_motel", -40.0, 26.0, 7.0, 4], [&"desert_rose_motel", 10.0, -62.0, 8.0, 4],
	[&"airfield", -50.0, -108.0, 8.0, 6], [&"airfield", 30.0, -108.0, 9.0, 5], [&"airfield", -104.0, -16.0, 8.0, 4],
	[&"airfield", 96.0, -26.0, 8.0, 4], [&"airfield", 170.0, -170.0, 11.0, 6], [&"airfield", -210.0, -170.0, 11.0, 5],
	[&"airfield", 50.0, 56.0, 8.0, 4],
	[&"kelp_bay_port", -66.0, 16.0, 8.0, 4], [&"kelp_bay_port", 66.0, 40.0, 7.0, 4], [&"kelp_bay_port", -40.0, -40.0, 8.0, 4],
	[&"kelp_bay_port", -52.0, 300.0, 9.0, 5], [&"kelp_bay_port", 10.0, 298.0, 9.0, 5], [&"kelp_bay_port", 34.0, 116.0, 8.0, 4],
	[&"lighthouse", 56.0, 64.0, 8.0, 4], [&"lighthouse", -20.0, 40.0, 8.0, 4],
]
## Those of places that came later. They are numbered after every other pack, so that the ones
## before them keep their numbers. The city's stand in its streets, where people were stopped.
const LATE_PACKS: Array[Array] = [
	[&"kelp_bay_city", 0.0, -58.0, 8.0, 4], [&"kelp_bay_city", 0.0, 60.0, 8.0, 4], [&"kelp_bay_city", -62.0, 0.0, 8.0, 4], [&"kelp_bay_city", 62.0, 0.0, 8.0, 4],
	[&"kelp_bay_city", -54.0, -34.0, 7.0, 4], [&"kelp_bay_city", 56.0, -84.0, 7.0, 4], [&"kelp_bay_city", 84.0, -50.0, 7.0, 3], [&"kelp_bay_city", 84.0, 44.0, 7.0, 3],
	[&"kelp_bay_city", -84.0, 50.0, 7.0, 4], [&"kelp_bay_city", -56.0, 56.0, 7.0, 4], [&"kelp_bay_city", -44.0, 84.0, 7.0, 4], [&"kelp_bay_city", 26.0, 22.0, 5.0, 3],
	# The suburb's: in the crescent, on the dead ends, outside the school and between the parked cars.
	[&"maple_heights", 100.0, 140.0, 6.0, 3], [&"maple_heights", 139.0, 76.0, 6.0, 4], [&"maple_heights", 139.0, 16.0, 6.0, 4], [&"maple_heights", 122.0, -42.0, 6.0, 3],
	[&"maple_heights", 60.0, -97.0, 6.0, 3], [&"maple_heights", -84.0, 122.0, 6.0, 4], [&"maple_heights", 126.0, -138.0, 6.0, 4], [&"maple_heights", -58.0, 10.0, 6.0, 5],
	[&"maple_heights", 27.0, 180.0, 6.0, 4], [&"maple_heights", 60.0, 26.0, 7.0, 3], [&"maple_heights", -76.0, 60.0, 6.0, 4],
	# Millbrook's: along its streets, in the farmyards, and two that nobody sees until they are in the corn.
	[&"millbrook", 0.0, -30.0, 8.0, 4], [&"millbrook", 0.0, 40.0, 8.0, 4], [&"millbrook", -42.0, 0.0, 7.0, 4], [&"millbrook", 38.0, -66.0, 7.0, 4],
	[&"millbrook", 128.0, -94.0, 6.0, 4], [&"millbrook", 112.0, 70.0, 5.0, 4], [&"millbrook", 58.0, -140.0, 12.0, 5], [&"millbrook", 72.0, 134.0, 12.0, 5],
	[&"millbrook", 10.0, 66.0, 6.0, 4], [&"millbrook", -70.0, 12.0, 5.0, 3], [&"millbrook", 152.0, 40.0, 10.0, 4],
	# Cinder Ridge's: the street, the row, the mill, both ways into the tunnels, and down in the pit.
	[&"cinder_ridge", 0.0, 64.0, 8.0, 4], [&"cinder_ridge", 2.0, -26.0, 7.0, 4], [&"cinder_ridge", -56.0, 134.0, 8.0, 4], [&"cinder_ridge", 82.0, 144.0, 6.0, 4],
	[&"cinder_ridge", 104.0, -40.0, 10.0, 6], [&"cinder_ridge", 158.0, -30.0, 4.0, 3], [&"cinder_ridge", -34.0, -75.0, 5.0, 4], [&"cinder_ridge", -117.0, -12.0, 6.0, 4],
	[&"cinder_ridge", 2.0, -106.0, 6.0, 4], [&"cinder_ridge", -140.0, 8.0, 5.0, 4], [&"cinder_ridge", -92.0, 60.0, 7.0, 4],
	# And in the dark under the ridge.
	[&"cinder_ridge", -117.0, -75.0, 9.0, 5], [&"cinder_ridge", -150.0, -75.0, 9.0, 3],
	# Silver Gulch's: down the street, behind the shops, along the lane, at the claim and among the graves.
	[&"silver_gulch", -86.0, 0.0, 7.0, 4], [&"silver_gulch", -40.0, 0.0, 7.0, 5], [&"silver_gulch", -10.0, 4.0, 6.0, 4], [&"silver_gulch", 32.0, 0.0, 7.0, 4],
	[&"silver_gulch", 74.0, -48.0, 6.0, 4], [&"silver_gulch", -138.0, -30.0, 8.0, 3], [&"silver_gulch", -50.0, -40.0, 8.0, 4], [&"silver_gulch", 24.0, -40.0, 7.0, 3],
	[&"silver_gulch", -56.0, 58.0, 7.0, 4], [&"silver_gulch", 40.0, 58.0, 7.0, 4], [&"silver_gulch", 60.0, -80.0, 7.0, 4], [&"silver_gulch", 112.0, 44.0, 9.0, 6],
	# Gull Cove's: down the high street, along both lanes, on the quay, at the boatyard and on the beach.
	[&"gull_cove", 0.0, -92.0, 7.0, 4], [&"gull_cove", 0.0, -56.0, 6.0, 4], [&"gull_cove", 0.0, -12.0, 6.0, 5], [&"gull_cove", 0.0, 44.0, 7.0, 4],
	[&"gull_cove", -56.0, -40.0, 7.0, 4], [&"gull_cove", 48.0, -40.0, 7.0, 4], [&"gull_cove", 60.0, 24.0, 6.0, 4], [&"gull_cove", 28.0, 130.0, 8.0, 5],
	[&"gull_cove", 66.0, 104.0, 7.0, 4], [&"gull_cove", -48.0, 106.0, 8.0, 5], [&"gull_cove", 52.0, -86.0, 6.0, 3], [&"gull_cove", -60.0, 44.0, 8.0, 3],
]
## Roads laid after the first eleven, whose packs come last too.
const LATE_ROADS: Array[StringName] = [&"city_road", &"city_coast_road", &"maple_avenue", &"maple_road", &"millbrook_road", &"cinder_road", &"gulch_road", &"cove_road", &"cove_link"]
## And a few along every road between them.
const ROAD_PACK_EVERY := 1100.0
const ROAD_PACK_ASIDE := 13.0
const ROAD_PACK_CLEAR := 260.0
const STOP_PACK_ASIDE := 41.0

## Where the ambience in region_ambience.gd finds its sounds.
const SOUND_SPOTS := {
	"town": [&"main_street", -24.0, -50.0], "gas": [&"main_street", -20.0, 43.0], "barn": [&"main_street", 40.0, 78.0],
	"millbrook": [&"millbrook", -42.0, -26.0],
	"timber": [&"timber_lodge", -20.0, 6.0], "lookout": [&"fire_lookout", -10.0, -14.0], "cinder": [&"cinder_ridge", -14.0, -58.0],
	"desert_hangar": [&"airfield", -68.0, -58.0], "desert_tower": [&"airfield", 8.0, -58.0],
	"gulch": [&"silver_gulch", -4.0, 38.0],
	"freighter": [&"kelp_bay_port", 4.0, 322.0], "container_port": [&"kelp_bay_port", -20.0, 372.0],
	"shed_4": [&"kelp_bay_port", 34.0, 282.0], "lighthouse": [&"lighthouse", 94.0, 76.0],
	"city": [&"kelp_bay_city", -56.0, -32.0], "maple": [&"maple_heights", -49.2, 4.5], "cove": [&"gull_cove", 32.0, 54.0],
}

static var _field: WorldField
static var _regions: Array[Dictionary] = []
static var _waypoints: Array[Dictionary] = []
static var _drops: Array[Dictionary] = []
static var _camp := Vector3.INF
static var _paved: Array[Array] = []
static var _stood: Dictionary[Vector2, float] = {}  # The ground never changes, and the same places are asked for every frame.


## Its name where a map has no room to mark The Pit apart from the middle of Main Town.
static func map_name(id: StringName) -> String:
	var named: String = PLACES[id]["name"]
	return named + "  ·  The Pit" if id == PIT[0] else named


## The one description of the ground that everything in this process shares.
static func field() -> WorldField:
	if _field == null:
		_field = WorldField.new()
	return _field


# Places

## World x and z of a [pad, x, z] spot.
static func flat(spot: Array) -> Vector2:
	var pad := field().poi(spot[0])
	return Vector2(pad["x"] + spot[1], pad["z"] + spot[2])


## The same, standing on whatever ground or paving is there.
static func stand(spot: Array) -> Vector3:
	var at := flat(spot)
	if not _stood.has(at):
		if _stood.size() > 4096:
			_stood.clear()
		_stood[at] = height_at(at.x, at.y)
	return Vector3(at.x, _stood[at], at.y)


## What a foot or a tyre rests on: the field, or the paving laid over it.
static func height_at(x: float, z: float) -> float:
	var ground := field().height_at(x, z)
	for slab in SLABS:
		var pad := field().poi(slab[0])
		if (slab[1] as Rect2).has_point(Vector2(x - pad["x"], z - pad["z"])):
			return maxf(ground, pad["height"] + slab[2])
	for lot in _lots():
		if (lot[0] as Rect2).has_point(Vector2(x, z)) and Geometry2D.is_point_in_polygon(Vector2(x, z), lot[1]):
			return maxf(ground, lot[2])
	var town := field().poi(&"main_street")
	var beside := Town.paving_at(x - town["x"], z - town["z"])
	if beside > 0.0:
		return maxf(ground, town["height"] + beside)
	var city := field().poi(&"kelp_bay_city")
	var paving := City.paving_at(x - city["x"], z - city["z"])
	if paving > 0.0:
		return maxf(ground, city["height"] + paving)
	var port := field().poi(&"kelp_bay_port")
	if QUAY.has_point(Vector2(x - port["x"], z - port["z"])):
		return maxf(ground, QUAY_TOP)
	return ground


## The paved lots of the smaller places: [bounds, outline, height], in world coordinates.
static func _lots() -> Array[Array]:
	if _paved.is_empty():
		var found: Array[Array] = []
		for place: Array in [[&"desert_rose_motel", PoiKitMesa.ROSE_LOTS], [&"airfield", PoiKitMesa.AIR_LOTS], [&"kelp_bay_port", PoiKitHarbor.LOTS]]:
			var pad := field().poi(place[0])
			for row: Array in place[1]:
				var outline := PackedVector2Array()
				for spot: Vector2 in row[0]:
					outline.append(Vector2(pad["x"], pad["z"]) + spot)
				var bounds := Rect2(outline[0], Vector2.ZERO)
				for spot in outline:
					bounds = bounds.expand(spot)
				found.append([bounds, outline, pad["height"] + Town.LOT])
		_paved = found
	return _paved


static func camp() -> Vector3:
	if not _camp.is_finite():
		_camp = stand([&"main_street", CAMP_AT.x, CAMP_AT.y])
	return _camp


static func supplies() -> Vector3:
	return stand([&"main_street", SUPPLIES_AT.x, SUPPLIES_AT.y])


## Where the carrier of a crate is sent: the plaza's edge on Main Street.
static func gate() -> Vector3:
	return camp() + Vector3(CAMP_SIZE, 0, 0)


static func arrival(slot: int) -> Vector3:
	var step := ARRIVALS[posmod(slot, ARRIVALS.size())]
	return stand([&"main_street", step.x, step.y])


# Regions

static func regions() -> Array[Dictionary]:
	if _regions.is_empty():
		for id: String in BIOME_REGIONS:
			var pois: Array[Dictionary] = []
			for pad: StringName in PLACES:
				var place := PLACES[pad]
				if place["region"] == id:
					pois.append({"id": String(pad), "name": String(place["name"]).to_upper(), "icon": place["icon"], "at": flat([pad, 0.0, 0.0]), "tint": place["tint"]})
			if id == HOME:
				pois.append({"id": "the_pit", "name": "THE PIT", "icon": "house", "at": flat(PIT), "tint": Color("FF8A70")})
			_regions.append({"id": id, "name": COUNTRY[id], "home": id == HOME, "pois": pois})
	return _regions


## The place whose grounds this is, or an empty name out in the country.
static func place_at(x: float, z: float) -> StringName:
	for pad in field().pads:
		if Vector2(x - pad["x"], z - pad["z"]).length() < _grounds(pad) and PLACES.has(pad["id"]):
			return pad["id"]
	return &""


static func _grounds(pad: Dictionary) -> float:
	# The port runs a long way down its harbour road, and the summit is small.
	return 400.0 if pad["id"] == &"kelp_bay_port" else maxf(pad["inner"] * 1.25, 90.0)


static func region_at(spot: Vector2) -> Dictionary:
	var place := place_at(spot.x, spot.y)
	var id: String = PLACES[place]["region"] if place != &"" else BIOME_REGIONS[field().primary_biome(spot.x, spot.y)]
	return regions()[BIOME_REGIONS.find(id)]


## How much of each region is heard at a spot. The shares add up to 1.
static func shares(spot: Vector2) -> Dictionary:
	var weights := field().biome_weights(spot.x, spot.y)
	var place := place_at(spot.x, spot.y)
	var found := {}
	for i in 4:
		found[BIOME_REGIONS[i]] = weights[i] if place == &"" else float(PLACES[place]["region"] == BIOME_REGIONS[i])
	return found


## What the screen calls a spot, such as "Fire Lookout · Rocky Mountains".
static func title_at(x: float, z: float) -> String:
	var place := place_at(x, z)
	if place == &"":
		return COUNTRY[BIOME_REGIONS[field().primary_biome(x, z)]]
	var row := PLACES[place]
	return row["name"] if row["biome"] == "" else "%s · %s" % [row["name"], row["biome"]]


static func waypoints() -> Array[Dictionary]:
	if _waypoints.is_empty():
		for row in WAYPOINTS:
			var point := row.duplicate()
			point["at"] = flat(row["spot"])
			_waypoints.append(point)
	return _waypoints


static func poi_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for id: StringName in PLACES:
		ids.append(id)
	return ids


static func field_site(id: StringName) -> Vector3:
	var spot: Array = FIELD_SITES.get(id, [id, 0.0, 0.0])
	return stand(spot)


static func place_name(id: StringName) -> String:
	return String(PLACES.get(id, {}).get("name", "the wilds"))


static func drops() -> Array[Dictionary]:
	if _drops.is_empty():
		for row in DROPS:
			var drop := row.duplicate()
			# To the centimetre, as it is sent.
			drop["at"] = stand(row["spot"]).snappedf(0.01)
			_drops.append(drop)
	return _drops


static var _pack_count := 0


## How many `packs()` gives. That takes some 20 ms to work out, and never changes.
static func pack_count() -> int:
	if _pack_count == 0:
		_pack_count = packs().size()
	return _pack_count


## [x, y, z, spread, count] for every pack, in the order games number them.
static func packs() -> Array[Array]:
	var found: Array[Array] = []
	for row in PACKS:
		var at := stand([row[0], row[1], row[2]])
		found.append([at.x, at.y, at.z, row[3], row[4]])
	var roads := field().roads
	for line in roads.lines:
		if line["id"] not in LATE_ROADS:
			found.append_array(_road_packs(line))
	# The larger stops along the roads each have some behind the back fence. These come last, so
	# that the packs before them keep their numbers.
	for stop in Density.STOPS:
		if stop[1] < Density.Stop.SCRAPYARD:
			continue
		var i: int = roads.line(stop[3])["first"] + int(stop[4])
		var out := roads.side(i) * (roads.half[i] + STOP_PACK_ASIDE)
		var x := roads.px[i] + out.x
		var z := roads.pz[i] + out.z
		if field().slope_at(x, z) < 0.4 and height_at(x, z) > 1.0:
			found.append([x, height_at(x, z), z, 5.0, 5 if stop[1] == Density.Stop.CHECKPOINT else 4])
	for row in LATE_PACKS:
		var at := stand([row[0], row[1], row[2]])
		found.append([at.x, at.y, at.z, row[3], row[4]])
	for id in LATE_ROADS:
		found.append_array(_road_packs(roads.line(id)))
	_pack_count = found.size()
	return found


## How far over the ground to look down from for a spot where one of a pack can rise: from the open
## sky, but under the ridge of the mine from below its rock. 0 where that rock is solid.
static func rise_from(pack_at: Vector3, x: float, z: float) -> float:
	var mine := field().poi(&"cinder_ridge")
	if not Mine.in_tunnel(pack_at.x - mine["x"], pack_at.z - mine["z"]):
		return 30.0
	return 3.4 if Mine.in_tunnel(x - mine["x"], z - mine["z"]) else 0.0


static func _road_packs(line: Dictionary) -> Array[Array]:
	var found: Array[Array] = []
	var roads := field().roads
	var gone := 0.0
	var side := 1.0
	for i in range(line["first"] + 1, line["first"] + line["count"] - 1):
		gone += WorldRoadSplines.STEP
		if gone < ROAD_PACK_EVERY:
			continue
		var way := roads.side(i)
		var x := roads.px[i] + way.x * side * ROAD_PACK_ASIDE
		var z := roads.pz[i] + way.z * side * ROAD_PACK_ASIDE
		if _near_a_pad(x, z) or field().slope_at(x, z) > 0.4 or height_at(x, z) < 1.0:
			continue
		gone = 0.0
		side = -side
		found.append([x, height_at(x, z), z, 7.0, 3])
	return found


static func _near_a_pad(x: float, z: float) -> bool:
	for pad in field().pads:
		if Vector2(x - pad["x"], z - pad["z"]).length() < pad["inner"] + ROAD_PACK_CLEAR:
			return true
	return false


# The clock

static func lamps_lit(clock: float, day_length: float) -> bool:
	return WorldAtmosphere.light_trigger_at(WorldAtmosphere.compute_time_of_day_from_clock(clock, day_length)) > LAMPS_AT

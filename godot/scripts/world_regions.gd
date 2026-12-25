extends RefCounted
## The regions of the open world. The rural highway is always there; every other entry is
## built by its own script and streamed by region_streamer.gd. To add one, add an entry.
##
## Places are Vector2(x, z) in the zone's space, with north towards -z.

## `live` picks the live world's regions from live_places.gd, laid over WorldField. Without it
## these are the ones built around the old zone, which the region checks still use.
const Live := preload("res://scripts/world_gen/live_places.gd")

const HOME_ID := "rural_highway"
const PASS_ID := "rocky_mountain_pass"
const DESERT_ID := "desert_airfield"
const HARBOR_ID := "coastal_harbor"
## How far either side of a border the sky, the light and the haze change over.
const FADE_OUTSIDE := 60.0
const FADE_INSIDE := 170.0

## Desert west edge sits inside the home zone so Main Street can run onto Highway 66.
const DESERT_ORIGIN := Vector3(768, 0, 0)
const DESERT_HALF := Vector2(420, 310)
const DESERT_BOUNDS := Rect2(DESERT_ORIGIN.x - DESERT_HALF.x, DESERT_ORIGIN.z - DESERT_HALF.y, DESERT_HALF.x * 2.0, DESERT_HALF.y * 2.0)
const DESERT_WEST := Vector2(DESERT_BOUNDS.position.x, 0.0)
## Harbor north edge sits south of the town loop. The coast highway is at local x = 60,
## lined up with the town's north-south road at x = -50.
const HARBOR_ORIGIN := Vector3(-110, 0, 872)
const HARBOR_HALF := 500.0
const HARBOR_WEST := -208.0
const HARBOR_EAST := 300.0
const HARBOR_BOUNDS := Rect2(HARBOR_ORIGIN.x + HARBOR_WEST, HARBOR_ORIGIN.z - HARBOR_HALF, HARBOR_EAST - HARBOR_WEST, HARBOR_HALF * 2.0)
const HARBOR_NORTH := Vector2(-50.0, HARBOR_BOUNDS.position.y)
const SOUTH_LOOP := Vector2(-50.0, 259.483)
const EAST_STREET := Vector2(265.0, 0.0)
## Fast-travel landmarks, one per region. Places are Vector2(x, z) in the zone's space.
const WAYPOINTS: Array[Dictionary] = [
	{"id": "town_hub", "region": HOME_ID, "name": "MAIN TOWN HUB", "at": Vector2(-70, 18), "yaw": 0.0, "start": true},
	{"id": "pass_outpost", "region": PASS_ID, "name": "ROCKY MOUNTAIN OUTPOST", "at": Vector2(28, -668), "yaw": PI, "start": false},
	{"id": "desert_pad", "region": DESERT_ID, "name": "RED MESA AIRFIELD PAD", "at": Vector2(870, 64), "yaw": -PI * 0.5, "start": false},
	{"id": "harbor_gate", "region": HARBOR_ID, "name": "KELP BAY PORT GATE", "at": Vector2(-18, 879), "yaw": -PI * 0.5, "start": false},
]
const WAYPOINT_RANGE := 32.0

const REGIONS: Array[Dictionary] = [
	{
		"id": HOME_ID,
		"name": "Rural Highway",
		"home": true,
		"label_at": Vector2(110, 190),
		"pois": [
			{"id": "camp", "name": "CAMP", "icon": "tent", "at": Vector2(-96, 6), "tint": Color("1AA6B8")},
			{"id": "town", "name": "MAIN STREET", "icon": "house", "at": Vector2(60, 0), "tint": Color("FFF4D6")},
			{"id": "gas", "name": "GAS", "icon": "pump", "at": Vector2(-28, 128), "tint": Color("F7B317")},
			{"id": "barn", "name": "BARN", "icon": "house", "at": Vector2(-90, -140), "tint": Color("E8453C")},
		],
	},
	{
		"id": PASS_ID,
		"name": "Rocky Mountain Pass",
		"home": false,
		"script": "res://scripts/regions/rocky_mountain_pass.gd",
		"bounds": Rect2(-240, -1164, 480, 768),
		"load_radius": 280.0,
		"unload_radius": 360.0,
		"buggy_radius": 130.0,
		"label_at": Vector2(-40, -1110),
		# What the light becomes in here. The home region keeps the world's own settings.
		"atmosphere": {
			"sky_top": Color("1C6CC4"),
			"sky_horizon": Color("D9ECF4"),
			"ground_horizon": Color("B9D0D6"),
			"ambient": Color("B4CBEC"),
			"fog": Color("B4CFE4"),
			"fog_density": 0.00062,
			"sun": Color("FFF7E8"),
			"sun_energy": 1.08,  # Times the world's own.
		},
		"pois": [
			{"id": "gorge", "name": "GORGE BRIDGE", "icon": "bridge", "at": Vector2(20, -718), "tint": Color("D8D2C4")},
			{"id": "lodge", "name": "TIMBER LODGE", "icon": "house", "at": Vector2(62, -1046), "tint": Color("F2A65A")},
			{"id": "lookout", "name": "FIRE LOOKOUT", "icon": "tower", "at": Vector2(150, -1078), "tint": Color("FF7A4D")},
		],
	},
	{
		"id": DESERT_ID,
		"name": "Red Mesa Desert",
		"home": false,
		"kit": "desert",
		"script": "res://scripts/regions/kit_region.gd",
		"origin": DESERT_ORIGIN,
		"bounds": DESERT_BOUNDS,
		"load_radius": 280.0,
		"unload_radius": 360.0,
		"buggy_radius": 140.0,
		"label_at": Vector2(768, -250),
		"join": "west",
		"atmosphere": {
			"sky_top": Color("215CB8"),
			"sky_horizon": Color("EDD1B3"),
			"ground_horizon": Color("C4A07A"),
			"ambient": Color("C9C3D6"),
			"fog": Color("E3C3A2"),
			"fog_density": 0.00038,
			"sun": Color("FFE9C4"),
			"sun_energy": 0.97,
		},
		"pois": [
			{"id": "desert_motel", "name": "DESERT ROSE MOTEL", "icon": "house", "at": Vector2(866, -116), "tint": Color("D98A74")},
			{"id": "desert_diner", "name": "DESERT ROSE DINER", "icon": "house", "at": Vector2(812, -108), "tint": Color("4F8C88")},
			{"id": "desert_hangar", "name": "AIRFIELD HANGAR", "icon": "house", "at": Vector2(888, 34), "tint": Color("8E9088")},
			{"id": "desert_tower", "name": "CONTROL TOWER", "icon": "tower", "at": Vector2(798, 38), "tint": Color("D8D1C0")},
			{"id": "desert_canyon", "name": "REDWALL CANYON", "icon": "bridge", "at": Vector2(553, 34), "tint": Color("C4633B")},
		],
		"arrivals": [
			{"id": "desert_west", "at": Vector2(360, 0), "yaw": -PI * 0.5},
			{"id": "desert_motel", "at": Vector2(860, -120), "yaw": PI},
			{"id": "desert_apron", "at": Vector2(878, 72), "yaw": -PI * 0.5},
		],
	},
	{
		"id": HARBOR_ID,
		"name": "Coastal Harbor",
		"home": false,
		"kit": "harbor",
		"script": "res://scripts/regions/kit_region.gd",
		"origin": HARBOR_ORIGIN,
		"bounds": HARBOR_BOUNDS,
		"load_radius": 300.0,
		"unload_radius": 380.0,
		"buggy_radius": 150.0,
		"label_at": Vector2(-40, 430),
		"join": "north",
		"atmosphere": {
			"sky_top": Color("8A9BA3"),
			"sky_horizon": Color("BBC6C9"),
			"ground_horizon": Color("8FA0A4"),
			"ambient": Color("AEBDCA"),
			"fog": Color("B4C1C6"),
			"fog_density": 0.0007,
			"sun": Color("FFF0DC"),
			"sun_energy": 0.54,
		},
		"pois": [
			{"id": "container_port", "name": "KELP BAY PORT", "icon": "house", "at": Vector2(-126, 884), "tint": Color("C4632C")},
			{"id": "lighthouse", "name": "KELP HEAD LIGHT", "icon": "tower", "at": Vector2(-208, 1164), "tint": Color("D9D7CC")},
			{"id": "freighter", "name": "BRINE QUEEN", "icon": "bridge", "at": Vector2(-86, 1056), "tint": Color("83392C")},
			{"id": "shed_4", "name": "SHED 4", "icon": "house", "at": Vector2(-70, 826), "tint": Color("7F949B")},
			{"id": "overlook", "name": "CLIFF OVERLOOK", "icon": "tower", "at": Vector2(-108, 545), "tint": Color("6F8F78")},
		],
		"arrivals": [
			{"id": "harbor_north", "at": Vector2(-50, 390), "yaw": PI},
			{"id": "harbor_gate", "at": Vector2(-18, 879), "yaw": -PI * 0.5},
			{"id": "harbor_light", "at": Vector2(-186, 1168), "yaw": -PI * 0.5},
		],
	},
]


static var live := false


static func all() -> Array[Dictionary]:
	return Live.regions() if live else REGIONS


static func by_id(id: String) -> Dictionary:
	for region in all():
		if region["id"] == id:
			return region
	return {}


## How far inside a region a spot is. Negative outside it.
static func depth(region: Dictionary, spot: Vector2) -> float:
	var area: Rect2 = region["bounds"]
	var off := (spot - area.get_center()).abs() - area.size * 0.5
	return -(Vector2(maxf(off.x, 0.0), maxf(off.y, 0.0)).length() + minf(maxf(off.x, off.y), 0.0))


static func region_at(spot: Vector2) -> Dictionary:
	if live:
		return Live.region_at(spot)
	for region in REGIONS:
		if not region["home"] and depth(region, spot) > 0.0:
			return region
	return by_id(HOME_ID)


## How far the look of the world has changed to this region's, from 0 to 1.
static func blend_at(region: Dictionary, spot: Vector2) -> float:
	return smoothstep(-FADE_OUTSIDE, FADE_INSIDE, depth(region, spot))


static func kit_bounds() -> Array[Rect2]:
	return [DESERT_BOUNDS, HARBOR_BOUNDS]


static func in_kit(spot: Vector2) -> bool:
	for area in kit_bounds():
		if area.has_point(spot):
			return true
	return false


static func waypoints() -> Array[Dictionary]:
	return Live.waypoints() if live else WAYPOINTS


static func waypoint_by_id(id: String) -> Dictionary:
	for point in waypoints():
		if String(point["id"]) == id:
			return point
	return {}


static func waypoint_for_region(region_id: String) -> Dictionary:
	for point in waypoints():
		if String(point["region"]) == region_id:
			return point
	return {}


## Extra zombie packs in zone space: [x, z, spread, count]. Variants still roll on spawn.
static func extra_packs() -> Array:
	var packs: Array = []
	var desert: Array = [
		[108, -118, 7.0, 6], [116, -88, 6.0, 4], [42, -98, 6.0, 4], [60, 6, 7.0, 5],
		[119, 24, 5.0, 8], [118, 86, 10.0, 6], [42, 42, 5.0, 4], [-30, 78, 6.0, 4],
		[250, 150, 11.0, 6], [10, 150, 11.0, 5], [-20, -100, 6.0, 3],
	]
	for pack: Array in desert:
		packs.append([DESERT_ORIGIN.x + pack[0], DESERT_ORIGIN.z + pack[1], pack[2], pack[3]])
	var harbor: Array = [
		[-24.5, 30.0, 13.0, 5], [-7.6, -14.0, 14.0, 5], [-61.0, -20.0, 13.0, 4], [37.0, -40.0, 8.0, 5],
		[40.0, 72.0, 13.0, 5], [80.0, 13.0, 9.0, 3], [24.0, 184.0, 12.0, 6], [90.0, 164.0, 14.0, 5],
		[4.0, -326.0, 12.0, 4], [-86.0, 290.0, 12.0, 4], [92.0, -410.0, 16.0, 4], [152.0, 196.0, 14.0, 4],
		[92.0, 418.0, 14.0, 4],
	]
	for pack: Array in harbor:
		packs.append([HARBOR_ORIGIN.x + pack[0], HARBOR_ORIGIN.z + pack[1], pack[2], pack[3]])
	return packs

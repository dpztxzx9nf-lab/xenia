extends RefCounted
## The regions of the open world. The rural highway is always there; every other entry is
## built by its own script and streamed by region_streamer.gd. To add one, add an entry.
##
## Places are Vector2(x, z) in the zone's space, with north towards -z.

const HOME_ID := "rural_highway"
const PASS_ID := "rocky_mountain_pass"
## How far either side of a border the sky, the light and the haze change over.
const FADE_OUTSIDE := 60.0
const FADE_INSIDE := 170.0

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
]


static func all() -> Array[Dictionary]:
	return REGIONS


static func by_id(id: String) -> Dictionary:
	for region in REGIONS:
		if region["id"] == id:
			return region
	return {}


## How far inside a region a spot is. Negative outside it.
static func depth(region: Dictionary, spot: Vector2) -> float:
	var area: Rect2 = region["bounds"]
	var off := (spot - area.get_center()).abs() - area.size * 0.5
	return -(Vector2(maxf(off.x, 0.0), maxf(off.y, 0.0)).length() + minf(maxf(off.x, off.y), 0.0))


static func region_at(spot: Vector2) -> Dictionary:
	for region in REGIONS:
		if not region["home"] and depth(region, spot) > 0.0:
			return region
	return by_id(HOME_ID)


## How far the look of the world has changed to this region's, from 0 to 1.
static func blend_at(region: Dictionary, spot: Vector2) -> float:
	return smoothstep(-FADE_OUTSIDE, FADE_INSIDE, depth(region, spot))

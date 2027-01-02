extends RefCounted
## What lies under each place, and why it would be there: storm mains and service tunnels under
## the city, big drains that empty into the open under the suburb, the town, the harbour and the
## airfield, short culverts and storm cellars at the farm town, old workings under the mine and
## the ghost town, and the way the smugglers of the fishing village took from the pub to the shore.
##
## Everything stands at true scale right under its own place. Only the suburb, the city and the
## harbour are near enough to each other for one storm main, and that is as long as the walk is.
##
## Metres from the middle of the area's place, +x east and +z south. "floor" is how far the area's
## walkways lie over the level of its place, and a room's "y" is over that.

const N := Vector2(0, -1)
const E := Vector2(1, 0)
const S := Vector2(0, 1)
const W := Vector2(-1, 0)

const AREAS: Dictionary[StringName, Dictionary] = {
	&"main_street": {"floor": -7.2, "name": "Main Town Storm Drain", "wet": true},
	&"kelp_bay_city": {"floor": -7.6, "name": "Kelp Bay Storm Main", "wet": true},
	&"airfield": {"floor": -7.2, "name": "Airfield Drain", "wet": true},
	&"desert_rose_motel": {"floor": -7.2, "name": "Flood Drain", "wet": true},
	&"camp": {"floor": -7.0, "name": "Hillside Drain", "wet": true},
	&"timber_lodge": {"floor": -7.0, "name": "Hillside Drain", "wet": true},
	&"fire_lookout": {"floor": -3.6, "name": "Lightning Shelter", "wet": false},
	&"lighthouse": {"floor": -7.0, "name": "Keeper's Drain", "wet": true},
	&"millbrook": {"floor": -3.3, "name": "Storm Cellar", "wet": false},
	&"cinder_ridge": {"floor": -9.0, "name": "Old Workings", "wet": false},
	&"silver_gulch": {"floor": -8.5, "name": "Silver Workings", "wet": false},
	&"gull_cove": {"floor": -3.5, "name": "Smugglers' Tunnel", "wet": false},
}

## How a tunnel is shaped: half its width, how far its walls are upright, how high its middle is,
## of how many sides its roof is, and whether water runs in it.
const TUNNELS: Dictionary[StringName, Dictionary] = {
	&"drain": {"half": 2.6, "spring": 2.1, "crown": 3.6, "sides": 8, "trough": true, "slope": 0.46},
	&"service": {"half": 1.7, "spring": 2.7, "crown": 2.7, "sides": 1, "trough": false, "slope": 0.5},
	&"culvert": {"half": 1.5, "spring": 1.3, "crown": 2.2, "sides": 6, "trough": false, "slope": 0.36},
	&"mine": {"half": 1.6, "spring": 2.0, "crown": 2.7, "sides": 4, "trough": false, "slope": 0.5},
	&"rock": {"half": 1.5, "spring": 1.7, "crown": 2.6, "sides": 4, "trough": false, "slope": 0.42},
	&"steps": {"half": 0.95, "spring": 2.2, "crown": 2.2, "sides": 1, "trough": false, "slope": 0.6},
}
## How a room is made: how high its walls are and what its vault rises over them.
const CHAMBERS: Dictionary[StringName, Dictionary] = {
	&"drain": {"tall": 4.0, "dome": 1.5},
	&"basement": {"tall": 3.3, "dome": 0.0},
	&"culvert": {"tall": 2.4, "dome": 0.0},
	&"cellar": {"tall": 2.7, "dome": 0.0},
	&"mine": {"tall": 3.3, "dome": 0.0},
	&"rock": {"tall": 3.0, "dome": 0.0},
}

## id -> {area, at, half, name, made, y}.
const ROOMS: Dictionary[StringName, Dictionary] = {
	# Main Town: a loop round the crossing, with one leg out west and one down to the culvert.
	&"mt_north": {"area": &"main_street", "at": Vector2(4, -16), "half": 5.0, "name": "MAIN STREET NORTH"},
	&"mt_south": {"area": &"main_street", "at": Vector2(4, 16), "half": 5.0, "name": "MAIN STREET SOUTH"},
	&"mt_top": {"area": &"main_street", "at": Vector2(4, -92), "half": 5.0, "name": "NORTH END"},
	&"mt_bend": {"area": &"main_street", "at": Vector2(-50, -92), "half": 5.0, "name": "WEST JUNCTION"},
	&"mt_west": {"area": &"main_street", "at": Vector2(-110, -92), "half": 6.0, "name": "WEST OUTLET"},
	&"mt_east": {"area": &"main_street", "at": Vector2(80, 16), "half": 5.0, "name": "EAST SIDE"},
	&"mt_low": {"area": &"main_street", "at": Vector2(4, 70), "half": 6.0, "name": "SOUTH JUNCTION"},
	&"mt_out": {"area": &"main_street", "at": Vector2(-46, 70), "half": 5.0, "name": "SOUTH CULVERT"},
	# Kelp Bay City: a ring of mains under the avenues, a cross through the middle, and the tunnels
	# that bring pipes and cables to three cellars.
	&"kc_mid": {"area": &"kelp_bay_city", "at": Vector2(0, 0), "half": 7.0, "name": "CENTER STREET"},
	&"kc_n": {"area": &"kelp_bay_city", "at": Vector2(0, -83), "half": 5.0, "name": "NORTH AVENUE"},
	&"kc_e": {"area": &"kelp_bay_city", "at": Vector2(83, 0), "half": 5.0, "name": "EAST AVENUE"},
	&"kc_s": {"area": &"kelp_bay_city", "at": Vector2(0, 83), "half": 5.0, "name": "SOUTH AVENUE"},
	&"kc_w": {"area": &"kelp_bay_city", "at": Vector2(-83, 0), "half": 5.0, "name": "WEST AVENUE"},
	&"kc_ne": {"area": &"kelp_bay_city", "at": Vector2(83, -83), "half": 5.0, "name": "NORTHEAST CORNER"},
	&"kc_se": {"area": &"kelp_bay_city", "at": Vector2(83, 83), "half": 5.0, "name": "SOUTHEAST CORNER"},
	&"kc_sw": {"area": &"kelp_bay_city", "at": Vector2(-83, 83), "half": 5.0, "name": "SOUTHWEST CORNER"},
	&"kc_nw": {"area": &"kelp_bay_city", "at": Vector2(-83, -83), "half": 5.0, "name": "NORTHWEST CORNER"},
	&"kc_valves": {"area": &"kelp_bay_city", "at": Vector2(0, -42), "half": 5.0, "name": "VALVE CHAMBER"},
	&"kc_cables": {"area": &"kelp_bay_city", "at": Vector2(0, 44), "half": 5.0, "name": "CABLE CHAMBER"},
	&"kc_hospital": {"area": &"kelp_bay_city", "at": Vector2(-31, -42), "half": 4.0, "name": "HOSPITAL BASEMENT", "made": &"basement"},
	&"kc_bank": {"area": &"kelp_bay_city", "at": Vector2(55, -42), "half": 4.0, "name": "BANK BASEMENT", "made": &"basement"},
	&"kc_tower": {"area": &"kelp_bay_city", "at": Vector2(38, 44), "half": 4.0, "name": "TOWER BASEMENT", "made": &"basement"},
	# The storm main north to the suburb,
	&"km_n1": {"area": &"kelp_bay_city", "at": Vector2(0, -200), "half": 5.0, "y": 0.8, "name": "STORM MAIN"},
	&"km_n2": {"area": &"kelp_bay_city", "at": Vector2(0, -320), "half": 5.0, "y": 1.5, "name": "CITY ROAD"},
	&"km_n3": {"area": &"kelp_bay_city", "at": Vector2(0, -440), "half": 5.0, "y": 2.1, "name": "STORM MAIN"},
	&"km_n4": {"area": &"kelp_bay_city", "at": Vector2(0, -560), "half": 5.0, "y": 2.6, "name": "ORCHARD FIELD"},
	&"kh_south": {"area": &"kelp_bay_city", "at": Vector2(0, -660), "half": 5.0, "y": 2.9, "name": "MAPLE HEIGHTS SOUTH"},
	&"kh_mid": {"area": &"kelp_bay_city", "at": Vector2(0, -754), "half": 6.0, "y": 2.9, "name": "MAPLE HEIGHTS"},
	&"kh_east": {"area": &"kelp_bay_city", "at": Vector2(39, -754), "half": 5.0, "y": 2.9, "name": "EAST CIRCLE"},
	&"kh_north": {"area": &"kelp_bay_city", "at": Vector2(39, -820), "half": 5.0, "y": 2.9, "name": "MAPLE HEIGHTS NORTH"},
	&"kh_west": {"area": &"kelp_bay_city", "at": Vector2(-40, -754), "half": 5.0, "y": 2.9, "name": "WEST CIRCLE"},
	&"kh_school": {"area": &"kelp_bay_city", "at": Vector2(-120, -754), "half": 6.0, "y": 2.9, "name": "SCHOOL OUTLET"},
	# and south to the harbour.
	&"km_s1": {"area": &"kelp_bay_city", "at": Vector2(0, 200), "half": 5.0, "y": -3.0, "name": "STORM MAIN"},
	&"km_s2": {"area": &"kelp_bay_city", "at": Vector2(0, 320), "half": 5.0, "y": -6.1, "name": "HARBOR ROAD"},
	&"km_s3": {"area": &"kelp_bay_city", "at": Vector2(0, 440), "half": 6.0, "y": -9.1, "name": "THE BEND"},
	&"km_w1": {"area": &"kelp_bay_city", "at": Vector2(-112, 440), "half": 5.0, "y": -9.7, "name": "STORM MAIN"},
	&"km_w2": {"area": &"kelp_bay_city", "at": Vector2(-225, 440), "half": 5.0, "y": -10.3, "name": "LOW FIELD"},
	&"km_w3": {"area": &"kelp_bay_city", "at": Vector2(-337, 440), "half": 5.0, "y": -10.9, "name": "STORM MAIN"},
	&"km_w4": {"area": &"kelp_bay_city", "at": Vector2(-450, 440), "half": 6.0, "y": -11.4, "name": "WEST BEND"},
	&"km_p1": {"area": &"kelp_bay_city", "at": Vector2(-450, 560), "half": 5.0, "y": -12.0, "name": "STORM MAIN"},
	&"km_p2": {"area": &"kelp_bay_city", "at": Vector2(-450, 680), "half": 5.0, "y": -12.6, "name": "PORT ROAD"},
	&"kp_north": {"area": &"kelp_bay_city", "at": Vector2(-450, 800), "half": 5.0, "y": -13.3, "name": "HARBOR NORTH"},
	&"kp_mid": {"area": &"kelp_bay_city", "at": Vector2(-450, 916), "half": 6.0, "y": -13.8, "name": "HARBOR GATE"},
	&"kp_south": {"area": &"kelp_bay_city", "at": Vector2(-450, 1010), "half": 5.0, "y": -13.8, "name": "CONTAINER YARD"},
	&"kp_low": {"area": &"kelp_bay_city", "at": Vector2(-450, 1075), "half": 5.0, "y": -13.8, "name": "SETTLING CHAMBER"},
	&"kp_sea": {"area": &"kelp_bay_city", "at": Vector2(-390, 1075), "half": 6.0, "y": -13.8, "name": "BEACH OUTFALL"},
	# The airfield keeps its runway dry.
	&"af_gate": {"area": &"airfield", "at": Vector2(60, 0), "half": 6.0, "name": "EAST APRON"},
	&"af_east": {"area": &"airfield", "at": Vector2(60, -112), "half": 5.0, "name": "RUNWAY EAST"},
	&"af_mid": {"area": &"airfield", "at": Vector2(-20, -112), "half": 5.0, "name": "RUNWAY MIDDLE"},
	&"af_west": {"area": &"airfield", "at": Vector2(-85, -112), "half": 5.0, "name": "RUNWAY WEST"},
	&"af_yard": {"area": &"airfield", "at": Vector2(-85, -20), "half": 5.0, "name": "HANGAR YARD"},
	# Desert floods come fast.
	&"dr_court": {"area": &"desert_rose_motel", "at": Vector2(8, -36), "half": 6.0, "name": "MOTEL COURT"},
	&"dr_bend": {"area": &"desert_rose_motel", "at": Vector2(64, -36), "half": 5.0, "name": "WASH JUNCTION"},
	&"dr_road": {"area": &"desert_rose_motel", "at": Vector2(64, 12), "half": 5.0, "name": "ROADSIDE"},
	&"cp_drain": {"area": &"camp", "at": Vector2(11, 16), "half": 5.0, "name": "TRAIL CAMP"},
	&"tl_drain": {"area": &"timber_lodge", "at": Vector2(14, -4), "half": 5.0, "name": "TIMBER LODGE"},
	&"lh_drain": {"area": &"lighthouse", "at": Vector2(24, 14), "half": 5.0, "name": "LIGHTHOUSE"},
	&"fl_cellar": {"area": &"fire_lookout", "at": Vector2(8, 8), "half": 2.8, "name": "LIGHTNING SHELTER", "made": &"cellar"},
	# Millbrook has no drains, only what a farm town digs.
	&"mb_north": {"area": &"millbrook", "at": Vector2(-60, -84), "half": 2.8, "name": "STORM CELLAR", "made": &"cellar"},
	&"mb_east": {"area": &"millbrook", "at": Vector2(84, -60), "half": 2.8, "name": "STORM CELLAR", "made": &"cellar"},
	&"mb_south": {"area": &"millbrook", "at": Vector2(92, 60), "half": 2.8, "name": "STORM CELLAR", "made": &"cellar"},
	&"mb_road": {"area": &"millbrook", "at": Vector2(0, -120), "half": 2.2, "name": "ROAD CULVERT", "made": &"culvert"},
	&"mb_lane": {"area": &"millbrook", "at": Vector2(110, 0), "half": 2.2, "name": "ROAD CULVERT", "made": &"culvert"},
	&"cr_shaft": {"area": &"cinder_ridge", "at": Vector2(-24, -160), "half": 4.5, "name": "UPPER SHAFT", "made": &"mine"},
	&"cr_stope": {"area": &"cinder_ridge", "at": Vector2(-24, -60), "half": 6.0, "name": "EMPTY STOPE", "made": &"mine"},
	&"cr_cross": {"area": &"cinder_ridge", "at": Vector2(-24, -8), "half": 4.5, "name": "CROSSCUT", "made": &"mine"},
	&"cr_adit": {"area": &"cinder_ridge", "at": Vector2(-90, -8), "half": 4.5, "name": "WEST ADIT", "made": &"mine"},
	&"sg_frame": {"area": &"silver_gulch", "at": Vector2(62, -108), "half": 4.5, "name": "HEADFRAME SHAFT", "made": &"mine"},
	&"sg_east": {"area": &"silver_gulch", "at": Vector2(62, -50), "half": 4.5, "name": "EAST DRIFT", "made": &"mine"},
	&"sg_mid": {"area": &"silver_gulch", "at": Vector2(-10, -50), "half": 5.5, "name": "SILVER ROOM", "made": &"mine"},
	&"sg_west": {"area": &"silver_gulch", "at": Vector2(-74, -50), "half": 4.5, "name": "WEST DRIFT", "made": &"mine"},
	&"sg_adit": {"area": &"silver_gulch", "at": Vector2(-74, 40), "half": 4.5, "name": "SOUTH ADIT", "made": &"mine"},
	&"gc_pub": {"area": &"gull_cove", "at": Vector2(-16.4, 81), "half": 3.4, "name": "PUB CELLAR", "made": &"cellar"},
	&"gc_cave": {"area": &"gull_cove", "at": Vector2(-74, 81), "half": 4.0, "name": "LANDING CAVE", "made": &"rock"},
}

## Tunnels between two rooms, first to last towards +x or +z. "dark" ones have lamps at their
## ends only. "niches" are [metres along, side].
const LINKS: Array[Dictionary] = [
	{"from": &"mt_top", "to": &"mt_north", "dark": true, "niches": [[31.0, 1.0]]},
	{"from": &"mt_north", "to": &"mt_south"},
	{"from": &"mt_south", "to": &"mt_low"},
	{"from": &"mt_south", "to": &"mt_east", "dark": true, "niches": [[30.0, -1.0]]},
	{"from": &"mt_out", "to": &"mt_low"},
	{"from": &"mt_bend", "to": &"mt_top"},
	{"from": &"mt_west", "to": &"mt_bend", "dark": true},

	{"from": &"kc_nw", "to": &"kc_n"}, {"from": &"kc_n", "to": &"kc_ne", "dark": true, "niches": [[38.0, 1.0]]},
	{"from": &"kc_nw", "to": &"kc_w", "dark": true}, {"from": &"kc_ne", "to": &"kc_e"},
	{"from": &"kc_w", "to": &"kc_sw"}, {"from": &"kc_e", "to": &"kc_se", "dark": true},
	{"from": &"kc_sw", "to": &"kc_s", "dark": true, "niches": [[38.0, -1.0]]}, {"from": &"kc_s", "to": &"kc_se"},
	{"from": &"kc_n", "to": &"kc_valves"}, {"from": &"kc_valves", "to": &"kc_mid"},
	{"from": &"kc_mid", "to": &"kc_cables"}, {"from": &"kc_cables", "to": &"kc_s"},
	{"from": &"kc_w", "to": &"kc_mid", "niches": [[38.0, 1.0]]}, {"from": &"kc_mid", "to": &"kc_e"},
	{"from": &"kc_hospital", "to": &"kc_valves", "made": &"service"},
	{"from": &"kc_valves", "to": &"kc_bank", "made": &"service"},
	{"from": &"kc_cables", "to": &"kc_tower", "made": &"service"},

	{"from": &"km_n1", "to": &"kc_n", "dark": true}, {"from": &"km_n2", "to": &"km_n1", "dark": true},
	{"from": &"km_n3", "to": &"km_n2", "dark": true, "niches": [[55.0, 1.0]]}, {"from": &"km_n4", "to": &"km_n3", "dark": true},
	{"from": &"kh_south", "to": &"km_n4", "dark": true}, {"from": &"kh_mid", "to": &"kh_south"},
	{"from": &"kh_mid", "to": &"kh_east"}, {"from": &"kh_north", "to": &"kh_east", "dark": true, "niches": [[28.0, 1.0]]},
	{"from": &"kh_west", "to": &"kh_mid"}, {"from": &"kh_school", "to": &"kh_west", "dark": true},

	{"from": &"kc_s", "to": &"km_s1", "dark": true}, {"from": &"km_s1", "to": &"km_s2", "dark": true},
	{"from": &"km_s2", "to": &"km_s3", "dark": true, "niches": [[50.0, -1.0]]}, {"from": &"km_w1", "to": &"km_s3", "dark": true},
	{"from": &"km_w2", "to": &"km_w1", "dark": true}, {"from": &"km_w3", "to": &"km_w2", "dark": true, "niches": [[50.0, 1.0]]},
	{"from": &"km_w4", "to": &"km_w3", "dark": true}, {"from": &"km_w4", "to": &"km_p1", "dark": true},
	{"from": &"km_p1", "to": &"km_p2", "dark": true}, {"from": &"km_p2", "to": &"kp_north", "dark": true},
	{"from": &"kp_north", "to": &"kp_mid", "niches": [[52.0, 1.0]]}, {"from": &"kp_mid", "to": &"kp_south"},
	{"from": &"kp_south", "to": &"kp_low", "dark": true}, {"from": &"kp_low", "to": &"kp_sea"},

	{"from": &"af_east", "to": &"af_gate", "dark": true, "niches": [[50.0, 1.0]]},
	# The pod tunnel to the airfield comes through between these two halves.
	{"from": &"af_west", "to": &"af_mid", "dark": true}, {"from": &"af_west", "to": &"af_yard", "niches": [[40.0, -1.0]]},

	{"from": &"dr_court", "to": &"dr_bend", "dark": true, "niches": [[22.0, 1.0]]}, {"from": &"dr_bend", "to": &"dr_road"},

	{"from": &"cr_shaft", "to": &"cr_stope", "made": &"mine", "dark": true}, {"from": &"cr_stope", "to": &"cr_cross", "made": &"mine"},
	{"from": &"cr_adit", "to": &"cr_cross", "made": &"mine", "dark": true},
	{"from": &"sg_frame", "to": &"sg_east", "made": &"mine", "dark": true}, {"from": &"sg_mid", "to": &"sg_east", "made": &"mine"},
	{"from": &"sg_west", "to": &"sg_mid", "made": &"mine", "dark": true}, {"from": &"sg_west", "to": &"sg_adit", "made": &"mine", "dark": true},

	{"from": &"gc_cave", "to": &"gc_pub", "made": &"rock", "dark": true},
]

## The ways in and out. A "lid" is over a ladder that is let into a wall of its room, `shift`
## metres along it, and `lift` over the ground where the paving is thicker. A "mouth" is a tunnel
## that goes level for a while and then up into the open. Ids are kept with what a player found.
const WAYS: Array[Dictionary] = [
	{"id": "main_street_0", "kind": &"lid", "room": &"mt_north", "wall": E, "name": "Main Street North"},
	{"id": "main_street_1", "kind": &"lid", "room": &"mt_south", "wall": W, "name": "Main Street South"},
	{"id": "main_street_2", "kind": &"mouth", "room": &"mt_out", "wall": S, "flat": 26.0, "name": "Main Town Culvert"},
	{"id": "main_street_3", "kind": &"lid", "room": &"mt_top", "wall": N, "name": "Main Town North End"},
	{"id": "main_street_4", "kind": &"mouth", "room": &"mt_west", "wall": W, "flat": 3.0, "name": "Main Town West Outlet"},
	{"id": "main_street_5", "kind": &"lid", "room": &"mt_east", "wall": N, "name": "Main Town East Side"},
	{"id": "main_street_6", "kind": &"lid", "room": &"mt_low", "wall": S, "name": "Main Town South End"},

	{"id": "kelp_bay_city_0", "kind": &"lid", "room": &"kc_mid", "wall": N, "shift": 4.8, "name": "Center Street Manhole"},
	{"id": "kelp_bay_city_1", "kind": &"lid", "room": &"kc_n", "wall": N, "shift": 3.9, "name": "North Avenue Manhole"},
	{"id": "kelp_bay_city_2", "kind": &"lid", "room": &"kc_e", "wall": E, "name": "East Avenue Manhole"},
	{"id": "kelp_bay_city_3", "kind": &"lid", "room": &"kc_s", "wall": S, "shift": 3.9, "name": "South Avenue Manhole"},
	{"id": "kelp_bay_city_4", "kind": &"lid", "room": &"kc_w", "wall": W, "name": "West Avenue Manhole"},
	{"id": "kelp_bay_city_5", "kind": &"lid", "room": &"kc_hospital", "wall": N, "name": "Hospital Floor Hatch"},
	{"id": "kelp_bay_city_6", "kind": &"lid", "room": &"kc_bank", "wall": N, "name": "Bank Floor Hatch"},
	{"id": "kelp_bay_city_7", "kind": &"lid", "room": &"kc_tower", "wall": E, "name": "Tower Floor Hatch"},
	{"id": "kelp_bay_city_8", "kind": &"lid", "room": &"km_n2", "wall": E, "name": "City Road Manhole"},
	{"id": "kelp_bay_city_9", "kind": &"lid", "room": &"km_s2", "wall": E, "name": "Harbor Road Manhole"},
	{"id": "kelp_bay_city_10", "kind": &"lid", "room": &"km_w2", "wall": S, "name": "Low Field Manhole"},
	{"id": "maple_heights_0", "kind": &"lid", "room": &"km_n4", "wall": W, "name": "Orchard Field Manhole"},
	{"id": "maple_heights_1", "kind": &"lid", "room": &"kh_south", "wall": E, "name": "Maple Heights South"},
	{"id": "maple_heights_2", "kind": &"lid", "room": &"kh_north", "wall": N, "name": "Maple Heights North"},
	{"id": "maple_heights_3", "kind": &"lid", "room": &"kh_west", "wall": N, "name": "Maple Heights West"},
	{"id": "maple_heights_4", "kind": &"mouth", "room": &"kh_school", "wall": N, "flat": 4.0, "name": "School Outlet"},
	{"id": "kelp_bay_port_0", "kind": &"lid", "room": &"kp_mid", "wall": E, "name": "Harbor Gate"},
	{"id": "kelp_bay_port_1", "kind": &"mouth", "room": &"kp_sea", "wall": S, "flat": 3.0, "name": "Beach Outfall"},
	{"id": "kelp_bay_port_2", "kind": &"lid", "room": &"km_p2", "wall": E, "name": "Port Road Manhole"},
	{"id": "kelp_bay_port_3", "kind": &"lid", "room": &"kp_south", "wall": W, "name": "Container Yard"},

	{"id": "airfield_0", "kind": &"lid", "room": &"af_gate", "wall": S, "name": "Airfield Apron"},
	{"id": "airfield_1", "kind": &"mouth", "room": &"af_gate", "wall": E, "flat": 3.0, "name": "Airfield Culvert"},
	{"id": "airfield_2", "kind": &"lid", "room": &"af_west", "wall": W, "name": "Runway West"},
	{"id": "airfield_3", "kind": &"lid", "room": &"af_yard", "wall": S, "name": "Hangar Yard"},
	{"id": "desert_rose_motel_0", "kind": &"lid", "room": &"dr_court", "wall": W, "name": "Motel Court"},
	{"id": "desert_rose_motel_1", "kind": &"mouth", "room": &"dr_court", "wall": N, "flat": 3.0, "name": "Motel Culvert"},
	{"id": "desert_rose_motel_2", "kind": &"mouth", "room": &"dr_road", "wall": E, "flat": 3.0, "name": "Roadside Culvert"},
	{"id": "camp_0", "kind": &"lid", "room": &"cp_drain", "wall": N, "name": "Trail Camp"},
	{"id": "camp_1", "kind": &"mouth", "room": &"cp_drain", "wall": S, "flat": 3.0, "name": "Trail Camp Culvert"},
	{"id": "timber_lodge_0", "kind": &"lid", "room": &"tl_drain", "wall": N, "name": "Timber Lodge"},
	{"id": "timber_lodge_1", "kind": &"mouth", "room": &"tl_drain", "wall": E, "flat": 3.0, "name": "Timber Lodge Culvert"},
	{"id": "lighthouse_0", "kind": &"lid", "room": &"lh_drain", "wall": N, "name": "Lighthouse"},
	{"id": "lighthouse_1", "kind": &"mouth", "room": &"lh_drain", "wall": E, "flat": 3.0, "name": "Lighthouse Culvert"},
	{"id": "fire_lookout_0", "kind": &"mouth", "room": &"fl_cellar", "wall": W, "flat": 0.3, "made": &"steps", "name": "Lightning Shelter"},

	{"id": "millbrook_0", "kind": &"mouth", "room": &"mb_north", "wall": S, "flat": 0.3, "made": &"steps", "name": "North Storm Cellar"},
	{"id": "millbrook_1", "kind": &"mouth", "room": &"mb_east", "wall": S, "flat": 0.3, "made": &"steps", "name": "East Storm Cellar"},
	{"id": "millbrook_2", "kind": &"mouth", "room": &"mb_south", "wall": N, "flat": 0.3, "made": &"steps", "name": "South Storm Cellar"},
	{"id": "millbrook_3", "kind": &"mouth", "room": &"mb_road", "wall": W, "flat": 2.5, "made": &"culvert", "name": "North Road Culvert"},
	{"id": "millbrook_4", "kind": &"mouth", "room": &"mb_road", "wall": E, "flat": 2.5, "made": &"culvert", "name": "North Road Culvert"},
	{"id": "millbrook_5", "kind": &"mouth", "room": &"mb_lane", "wall": N, "flat": 2.5, "made": &"culvert", "name": "Farm Lane Culvert"},
	{"id": "millbrook_6", "kind": &"mouth", "room": &"mb_lane", "wall": S, "flat": 2.5, "made": &"culvert", "name": "Farm Lane Culvert"},

	{"id": "cinder_ridge_0", "kind": &"lid", "room": &"cr_shaft", "wall": N, "name": "Upper Shaft"},
	{"id": "cinder_ridge_1", "kind": &"mouth", "room": &"cr_adit", "wall": W, "flat": 6.0, "made": &"mine", "name": "West Adit"},
	{"id": "silver_gulch_0", "kind": &"lid", "room": &"sg_frame", "wall": N, "name": "Headframe Shaft"},
	{"id": "silver_gulch_1", "kind": &"lid", "room": &"sg_mid", "wall": S, "name": "Silver Room Shaft"},
	{"id": "silver_gulch_2", "kind": &"mouth", "room": &"sg_adit", "wall": S, "flat": 6.0, "made": &"mine", "name": "South Adit"},

	{"id": "gull_cove_0", "kind": &"lid", "room": &"gc_pub", "wall": E, "lift": 0.16, "name": "Pub Cellar Hatch"},
	{"id": "gull_cove_1", "kind": &"mouth", "room": &"gc_cave", "wall": S, "flat": 2.0, "made": &"rock", "name": "Smugglers' Landing"},
]

## Where the infected stand: [first room of the tunnel, second, metres along, side, yaw degrees].
const POSTS: Array[Array] = [
	[&"mt_top", &"mt_north", 20.0, 1.0, 20.0], [&"mt_top", &"mt_north", 48.0, -1.0, 200.0], [&"mt_south", &"mt_east", 24.0, -1.0, 70.0], [&"mt_south", &"mt_east", 50.0, 1.0, 310.0], [&"mt_west", &"mt_bend", 24.0, 1.0, 250.0],
	[&"kc_n", &"kc_ne", 22.0, -1.0, 140.0], [&"kc_n", &"kc_ne", 52.0, 1.0, 30.0], [&"kc_nw", &"kc_w", 36.0, 1.0, 250.0], [&"kc_e", &"kc_se", 30.0, -1.0, 30.0], [&"kc_sw", &"kc_s", 20.0, 1.0, 180.0], [&"kc_sw", &"kc_s", 54.0, -1.0, 90.0],
	[&"km_n1", &"kc_n", 60.0, 1.0, 100.0], [&"km_n2", &"km_n1", 55.0, -1.0, 10.0], [&"km_n3", &"km_n2", 40.0, 1.0, 260.0], [&"km_n4", &"km_n3", 66.0, -1.0, 170.0], [&"kh_north", &"kh_east", 24.0, 1.0, 40.0], [&"kh_school", &"kh_west", 34.0, -1.0, 210.0],
	[&"kc_s", &"km_s1", 55.0, 1.0, 100.0], [&"km_s1", &"km_s2", 60.0, -1.0, 10.0], [&"km_s2", &"km_s3", 62.0, 1.0, 130.0], [&"km_w2", &"km_w1", 50.0, -1.0, 0.0], [&"km_w4", &"km_w3", 52.0, 1.0, 200.0], [&"km_p1", &"km_p2", 56.0, -1.0, 300.0], [&"km_p2", &"kp_north", 50.0, 1.0, 60.0], [&"kp_south", &"kp_low", 27.0, -1.0, 20.0],
	[&"af_east", &"af_gate", 34.0, -1.0, 80.0], [&"af_east", &"af_gate", 70.0, 1.0, 270.0], [&"af_west", &"af_mid", 26.0, 1.0, 0.0],
	[&"dr_court", &"dr_bend", 24.0, -1.0, 60.0],
	[&"cr_shaft", &"cr_stope", 36.0, 1.0, 30.0], [&"cr_shaft", &"cr_stope", 62.0, -1.0, 210.0], [&"cr_adit", &"cr_cross", 28.0, 1.0, 120.0],
	[&"sg_frame", &"sg_east", 24.0, -1.0, 45.0], [&"sg_west", &"sg_mid", 26.0, 1.0, 0.0], [&"sg_west", &"sg_adit", 40.0, 1.0, 190.0], [&"sg_west", &"sg_adit", 58.0, -1.0, 20.0],
	[&"gc_cave", &"gc_pub", 24.0, 1.0, 150.0],
]

## What can be searched. A crate stands in a room: [kind, room, x, z, yaw], from its middle. A
## locker stands in a niche: [kind, first room of the tunnel, second].
const CACHES: Array[Array] = [
	[&"crate", &"mt_bend", 3.7, 3.7, 225.0], [&"crate", &"mt_low", -4.7, 4.7, 135.0], [&"locker", &"mt_top", &"mt_north"], [&"locker", &"mt_south", &"mt_east"],
	[&"crate", &"kc_mid", -5.6, -5.6, 45.0], [&"crate", &"kc_nw", -3.7, -3.7, 45.0], [&"crate", &"kc_se", 3.7, 3.7, 225.0], [&"crate", &"kc_hospital", -2.8, 2.8, 135.0], [&"crate", &"kc_bank", 2.8, 2.8, 225.0], [&"crate", &"kc_tower", -2.8, -2.8, 45.0],
	[&"locker", &"kc_n", &"kc_ne"], [&"locker", &"kc_sw", &"kc_s"], [&"locker", &"kc_w", &"kc_mid"],
	[&"locker", &"km_n3", &"km_n2"], [&"crate", &"kh_east", 3.7, 3.7, 225.0], [&"locker", &"kh_north", &"kh_east"],
	[&"locker", &"km_s2", &"km_s3"], [&"locker", &"km_w3", &"km_w2"], [&"crate", &"km_w4", -4.7, -4.7, 45.0], [&"locker", &"kp_north", &"kp_mid"], [&"crate", &"kp_low", -3.7, 3.7, 135.0],
	[&"crate", &"af_mid", -3.7, 3.7, 135.0], [&"locker", &"af_east", &"af_gate"], [&"locker", &"af_west", &"af_yard"],
	[&"crate", &"dr_bend", 3.7, -3.7, 315.0], [&"locker", &"dr_court", &"dr_bend"],
	[&"crate", &"cp_drain", -3.7, 3.7, 135.0], [&"crate", &"tl_drain", -3.7, -3.7, 45.0], [&"crate", &"lh_drain", -3.7, 3.7, 135.0], [&"crate", &"fl_cellar", -1.8, -1.9, 0.0],
	[&"crate", &"mb_north", -1.8, -1.9, 0.0], [&"crate", &"mb_east", 1.8, -1.9, 0.0], [&"crate", &"mb_south", -1.8, 1.9, 180.0],
	[&"crate", &"cr_shaft", 3.2, 3.2, 225.0], [&"crate", &"cr_stope", 4.7, -4.7, 315.0], [&"crate", &"sg_mid", 4.2, 4.2, 225.0], [&"crate", &"sg_adit", -3.2, -3.2, 45.0],
	[&"crate", &"gc_pub", -2.4, 2.4, 135.0], [&"crate", &"gc_cave", -2.8, -2.8, 45.0],
]

## What people and floods have left in the corners, see drain_dress.gd: [room, x, z, thing], the
## corner by the signs of its x and z.
enum Thing { CAMP, SANDBAGS, PIPES, SACKS, TIRES, RUBBLE, BARRIER, SHELVES, BARRELS, BOILER, ORE, BEDS }
const DRESSING: Array[Array] = [
	[&"mt_north", -1, 1, Thing.SACKS], [&"mt_low", 1, 1, Thing.CAMP], [&"mt_bend", -1, 1, Thing.TIRES], [&"mt_top", 1, -1, Thing.PIPES], [&"mt_west", 1, 1, Thing.SANDBAGS], [&"mt_out", -1, -1, Thing.RUBBLE], [&"mt_east", 1, 1, Thing.BARRIER],
	[&"kc_mid", 1, 1, Thing.CAMP], [&"kc_mid", -1, 1, Thing.PIPES], [&"kc_ne", 1, -1, Thing.CAMP], [&"kc_nw", 1, 1, Thing.TIRES], [&"kc_sw", -1, 1, Thing.SANDBAGS], [&"kc_se", -1, 1, Thing.SACKS], [&"kc_valves", 1, 1, Thing.PIPES], [&"kc_cables", -1, 1, Thing.BARRIER], [&"kc_w", -1, 1, Thing.RUBBLE],
	[&"kc_hospital", 1, -1, Thing.SHELVES], [&"kc_hospital", -1, -1, Thing.BOILER], [&"kc_bank", -1, 1, Thing.SHELVES], [&"kc_bank", 1, -1, Thing.BOILER], [&"kc_tower", 1, -1, Thing.SACKS], [&"kc_tower", -1, 1, Thing.PIPES],
	[&"km_n1", 1, 1, Thing.RUBBLE], [&"km_n2", -1, -1, Thing.CAMP], [&"km_n3", -1, 1, Thing.TIRES], [&"km_n4", 1, -1, Thing.SANDBAGS], [&"kh_south", -1, 1, Thing.BARRIER], [&"kh_mid", 1, -1, Thing.PIPES], [&"kh_west", -1, 1, Thing.CAMP], [&"kh_school", 1, 1, Thing.SANDBAGS],
	[&"km_s1", -1, 1, Thing.PIPES], [&"km_s2", -1, -1, Thing.RUBBLE], [&"km_s3", 1, 1, Thing.CAMP], [&"km_w1", 1, 1, Thing.TIRES], [&"km_w2", -1, -1, Thing.SACKS], [&"km_w3", 1, 1, Thing.RUBBLE], [&"km_p1", 1, -1, Thing.SANDBAGS], [&"km_p2", -1, 1, Thing.CAMP],
	[&"kp_mid", -1, 1, Thing.SANDBAGS], [&"kp_south", 1, 1, Thing.TIRES], [&"kp_sea", 1, -1, Thing.PIPES], [&"kp_sea", -1, 1, Thing.RUBBLE],
	[&"af_gate", 1, 1, Thing.PIPES], [&"af_east", 1, -1, Thing.BARRIER], [&"af_west", 1, -1, Thing.TIRES], [&"af_yard", 1, 1, Thing.SACKS],
	[&"dr_court", -1, 1, Thing.CAMP], [&"dr_bend", 1, 1, Thing.SANDBAGS], [&"dr_road", 1, -1, Thing.RUBBLE],
	[&"cp_drain", -1, -1, Thing.CAMP], [&"tl_drain", 1, -1, Thing.SACKS], [&"lh_drain", -1, -1, Thing.RUBBLE], [&"fl_cellar", 1, -1, Thing.BEDS],
	[&"mb_north", 1, -1, Thing.SHELVES], [&"mb_north", 1, 1, Thing.BARRELS], [&"mb_east", -1, -1, Thing.SHELVES], [&"mb_east", 1, 1, Thing.BEDS], [&"mb_south", 1, 1, Thing.SHELVES], [&"mb_south", -1, -1, Thing.BARRELS],
	[&"cr_shaft", -1, 1, Thing.ORE], [&"cr_stope", -1, -1, Thing.ORE], [&"cr_stope", 1, 1, Thing.RUBBLE], [&"cr_cross", 1, 1, Thing.BARRELS], [&"cr_adit", 1, 1, Thing.ORE],
	[&"sg_frame", -1, 1, Thing.ORE], [&"sg_east", 1, 1, Thing.RUBBLE], [&"sg_mid", -1, -1, Thing.ORE], [&"sg_mid", 1, -1, Thing.CAMP], [&"sg_west", -1, -1, Thing.BARRELS], [&"sg_adit", 1, 1, Thing.ORE],
	[&"gc_pub", 1, 1, Thing.BARRELS], [&"gc_pub", -1, -1, Thing.SHELVES], [&"gc_cave", 1, 1, Thing.BARRELS], [&"gc_cave", 1, -1, Thing.SACKS],
]

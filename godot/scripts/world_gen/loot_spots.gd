extends RefCounted
## Where the loot crates stand: two to four at each of the places.
##
## [pad, kind, x, y, z, yaw]: metres from the pad's middle, y only near enough to say which
## floor is meant (the crate finds the floor itself) or NAN for whatever is outdoors there, yaw in degrees with the front to +z at 0.
## Behind each there must be room for the lid; tools/qa_loot_crates.gd checks all of it.

const Meshes := preload("res://scripts/world_gen/loot_crate_mesh.gd")

const SUPPLY := Meshes.Kind.SUPPLY
const MED := Meshes.Kind.MED
const AMMO := Meshes.Kind.AMMO

const SPOTS: Array[Array] = [
	# The plaza behind the bench, the town hall's floor, the food mart at the pumps.
	[&"main_street", SUPPLY, -20.6, 0.1, -15.4, 0.0],
	[&"main_street", MED, -42.0, 0.1, 5.4, 90.0],
	[&"main_street", AMMO, -27.8, 0.1, 47.9, -90.0],
	# Under the shelter, on the store's porch, by the fire.
	[&"camp", SUPPLY, 22.4, 0.1, 12.0, -90.0],
	[&"camp", MED, 18.2, 0.1, -16.4, -90.0],
	[&"camp", AMMO, -1.6, 0.0, 34.6, 135.0],
	# Inside the great lodge, on its deck, beside the helipad.
	[&"timber_lodge", SUPPLY, -34.0, 0.1, -11.6, 0.0],
	[&"timber_lodge", MED, -25.4, 0.1, -2.8, 90.0],
	[&"timber_lodge", AMMO, 38.0, 0.0, 14.0, -90.0],
	# Up on the lookout's deck, by the rangers' door, at the helipad.
	[&"fire_lookout", SUPPLY, 1.6, 13.0, -18.3, 0.0],
	[&"fire_lookout", MED, 33.3, 0.1, 1.1, 135.0],
	[&"fire_lookout", AMMO, 14.0, 0.0, 24.0, -90.0],
	# The motel's upper walkway, the gas station's mart, the shade of the rest stop.
	[&"desert_rose_motel", MED, -40.4, 3.3, -37.8, 90.0],
	[&"desert_rose_motel", SUPPLY, 28.0, 0.0, -30.0, 0.0],
	[&"desert_rose_motel", AMMO, -17.1, 0.1, 34.8, 0.0],
	# Outside hangar 2, the control tower's deck, the fuel depot.
	[&"airfield", SUPPLY, -57.4, 0.1, -40.0, 0.0],
	[&"airfield", AMMO, -55.4, 0.1, -40.0, 0.0],
	[&"airfield", MED, 3.6, 19.2, -62.4, 0.0],
	# The upper yard, the net loft's dock, the quay, the shelter at the end of the pier.
	[&"kelp_bay_port", SUPPLY, 38.0, 0.1, 64.4, 0.0],
	[&"kelp_bay_port", MED, -44.0, 1.1, 58.0, 180.0],
	[&"kelp_bay_port", AMMO, -40.0, NAN, 292.0, 0.0],
	# At the foot of the light, on the keeper's porch, under the picnic shelter.
	[&"lighthouse", SUPPLY, 89.4, 0.1, 80.6, -45.0],
	[&"lighthouse", MED, 27.0, 0.1, 51.0, 210.0],
	[&"lighthouse", AMMO, -0.4, 0.1, 47.8, 10.0],
	# The top of the unfinished tower, the hospital's forecourt, the top deck of the garage.
	[&"kelp_bay_city", SUPPLY, 40.0, 32.6, 50.0, 0.0],
	[&"kelp_bay_city", MED, -66.4, 0.2, -50.6, 0.0],
	[&"kelp_bay_city", AMMO, -99.0, 10.1, -70.6, 0.0],
	# The floor of the school's gym, the roof over its classrooms, and behind the drugstore.
	[&"maple_heights", SUPPLY, -87.6, 0.2, 25.0, 60.0],
	[&"maple_heights", AMMO, -54.9, 4.2, 48.5, 150.0],
	[&"maple_heights", MED, -3.6, 0.2, 180.0, -90.0],
	# The deck over the grain bins, a clearing in the corn, and the box car that stands open.
	[&"millbrook", SUPPLY, -69.6, 14.57, -17.4, 180.0],
	[&"millbrook", AMMO, 68.4, 0.06, -137.6, 0.0],
	[&"millbrook", MED, -90.4, 1.45, -53.6, 0.0],
	# The floor of the pit, the deck under the wheels, the chamber where the tunnels meet and the end of one.
	[&"cinder_ridge", SUPPLY, 121.0, -14.94, -46.0, 40.0],
	[&"cinder_ridge", AMMO, 4.0, 14.41, -138.3, 180.0],
	[&"cinder_ridge", MED, -110.4, 0.06, -68.6, 200.0],
	[&"cinder_ridge", SUPPLY, -160.0, 0.06, -76.6, 90.0],
	# On the balcony of the saloon, in the burnt house and at the far side of the graves.
	[&"silver_gulch", AMMO, -46.4, 4.11, -10.2, 0.0],
	[&"silver_gulch", SUPPLY, -16.6, 0.22, -20.6, 20.0],
	[&"silver_gulch", MED, 125.6, 0.06, 51.6, 200.0],
	# On the deck of a boat, at the end of the pier and behind the light.
	[&"gull_cove", SUPPLY, 58.9, -3.19, 171.4, 0.0],
	[&"gull_cove", AMMO, 21.2, 0.06, 212.6, 180.0],
	[&"gull_cove", MED, 96.4, 0.06, 221.6, 0.0],
]

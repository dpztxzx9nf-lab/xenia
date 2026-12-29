extends RefCounted
## Where the fences and the containers stand. Doors and panes are not here: the building kits
## say where those go, see PoiBuilder.openings.
##
## Everything is written in the frame of a building, front to +z, as the kits draw it.
## tools/qa_no_fake_props.gd checks that nothing here stands in a wall, a road or a doorway.

const P := preload("res://scripts/world_gen/poi/poi_materials.gd")
const Searchable := preload("res://scripts/world_gen/no_fake_props/loot_container.gd")

const LOCKER := Searchable.Kind.LOCKER
const TOOLBOX := Searchable.Kind.TOOLBOX
const DUMPSTER := Searchable.Kind.DUMPSTER
const RED := P.RED
const GREY := P.STEEL_DARK

## The pad, then x, z and yaw in degrees from its middle, as the kits push them.
const BUILDINGS: Dictionary[StringName, Array] = {
	&"town": [&"main_street", 0.0, 0.0, 0.0],
	&"town_hall": [&"main_street", -37.0, -2.0, 90.0],
	&"general_store": [&"main_street", -24.5, -31.0, 90.0],
	&"hardware": [&"main_street", -24.5, -43.6, 90.0],
	&"hotel": [&"main_street", -24.5, -56.2, 90.0],
	&"post_office": [&"main_street", 25.5, -62.5, -90.0],
	&"diner": [&"main_street", 30.0, 28.0, -90.0],
	&"gas_station": [&"main_street", -20.0, 43.0, 90.0],
	&"home_1": [&"main_street", 76.0, -28.0, 0.0],
	&"home_2": [&"main_street", 102.0, -31.0, 0.0],
	&"home_3": [&"main_street", 66.0, 34.0, 180.0],
	&"home_4": [&"main_street", 94.0, 38.0, 180.0],
	&"home_5": [&"main_street", -66.0, 24.0, 90.0],
	&"home_6": [&"main_street", -68.0, 52.0, 90.0],
	&"camp_store": [&"camp", 24.0, -12.0, -90.0],
	&"lodge": [&"timber_lodge", -36.0, -6.0, 90.0],
	&"cabin_1": [&"timber_lodge", -30.0, -44.0, 60.0],
	&"cabin_2": [&"timber_lodge", -8.0, -54.0, 20.0],
	&"cabin_3": [&"timber_lodge", 16.0, -50.0, -10.0],
	&"cabin_4": [&"timber_lodge", -34.0, 34.0, 90.0],
	&"rangers": [&"fire_lookout", 27.0, 4.0, 135.0],
	&"flight_office": [&"airfield", -15.1, -52.0, 90.0],
	&"mesa": [&"airfield", 0.0, 0.0, 0.0],
	&"mesa_cafe": [&"airfield", 2.0, 36.0, 180.0],
	&"rose_gas": [&"desert_rose_motel", -22.0, 27.0, 180.0],
	&"trading_post": [&"desert_rose_motel", 24.0, 30.0, 180.0],
	&"harbor_office": [&"kelp_bay_port", -27.0, 1.0, 90.0],
	&"fish_market": [&"kelp_bay_port", 26.5, 24.0, -90.0],
	&"net_loft": [&"kelp_bay_port", -38.0, 52.0, 0.0],
	&"port": [&"kelp_bay_port", 0.0, 0.0, 0.0],
	&"keeper": [&"lighthouse", 30.0, 56.0, 210.0],
	&"city": [&"kelp_bay_city", 0.0, 0.0, 0.0],
	&"city_bank": [&"kelp_bay_city", 55.0, -55.0, 0.0],
	&"city_pharmacy": [&"kelp_bay_city", 106.0, 18.5, -90.0],
	&"city_hardware": [&"kelp_bay_city", 106.0, 34.0, -90.0],
	&"city_books": [&"kelp_bay_city", 106.0, 49.5, -90.0],
	&"city_mart": [&"kelp_bay_city", 106.0, 65.0, -90.0],
	&"city_guns": [&"kelp_bay_city", -107.0, 52.0, 90.0],
	&"city_cafe": [&"kelp_bay_city", -107.0, 67.5, 90.0],
	&"city_diner": [&"kelp_bay_city", -60.0, 106.0, 180.0],
	&"city_gas": [&"kelp_bay_city", 29.0, 109.0, 180.0],
	&"maple_1": [&"maple_heights", 93.4, 123.0, 28.0],
	&"maple_2": [&"maple_heights", 120.7, 88.5, 78.0],
	&"maple_3": [&"maple_heights", 123.7, 61.4, 87.0],
	&"maple_4": [&"maple_heights", 124.0, 33.2, 93.0],
	&"maple_5": [&"maple_heights", 120.5, 2.4, 102.0],
	&"maple_6": [&"maple_heights", 104.8, -39.3, 119.0],
	&"maple_7": [&"maple_heights", 87.6, -60.8, 139.0],
	&"maple_8": [&"maple_heights", 63.8, -76.5, 156.0],
	&"maple_9": [&"maple_heights", 112.9, 154.5, -152.0],
	&"maple_10": [&"maple_heights", 146.2, 123.5, -119.0],
	&"maple_11": [&"maple_heights", 156.8, 91.2, -100.0],
	&"maple_12": [&"maple_heights", 159.8, 61.3, -93.0],
	&"maple_13": [&"maple_heights", 159.9, 31.6, -87.0],
	&"maple_14": [&"maple_heights", 156.9, 1.4, -80.0],
	&"maple_15": [&"maple_heights", 127.0, -70.2, -53.0],
	&"maple_16": [&"maple_heights", 76.5, -110.2, -24.0],
	&"maple_17": [&"maple_heights", 41.9, -119.1, -5.0],
	&"maple_18": [&"maple_heights", -15.8, 148.2, -178.0],
	&"maple_19": [&"maple_heights", -46.9, 147.0, 172.0],
	&"maple_20": [&"maple_heights", -75.5, 141.9, 169.0],
	&"maple_21": [&"maple_heights", -15.3, 112.2, 2.0],
	&"maple_22": [&"maple_heights", -42.1, 111.3, -8.0],
	&"maple_23": [&"maple_heights", 141.7, -104.2, -103.0],
	&"maple_24": [&"maple_heights", 105.6, -118.2, 85.0],
	&"maple_school": [&"maple_heights", -72.0, 34.0, 150.0],
	&"maple_shops": [&"maple_heights", 6.0, 179.0, 90.0],
	&"maple_market": [&"maple_heights", 6.0, 193.8, 90.0],
	&"maple_drugs": [&"maple_heights", 6.0, 179.0, 90.0],
	&"maple_video": [&"maple_heights", 6.0, 164.2, 90.0],
	&"mill_1": [&"millbrook", 26.0, -84.0, 0.0],
	&"mill_2": [&"millbrook", 52.0, -84.0, 0.0],
	&"mill_3": [&"millbrook", 50.0, -48.0, 180.0],
	&"mill_4": [&"millbrook", -32.0, -84.0, 0.0],
	&"mill_5": [&"millbrook", 102.0, -72.0, 90.0],
	&"mill_6": [&"millbrook", 77.0, 46.0, 90.0],
	&"mill_market": [&"millbrook", -17.8, -20.5, 90.0],
	&"mill_barber": [&"millbrook", -17.8, -35.6, 90.0],
	&"mill_feed": [&"millbrook", -17.8, 20.5, 90.0],
	&"mill_hardware": [&"millbrook", 17.8, -20.5, -90.0],
	&"mill_drugs": [&"millbrook", 17.8, 20.5, -90.0],
	&"mill_guns": [&"millbrook", 17.8, 35.6, -90.0],
	&"mill_barn_1": [&"millbrook", 142.0, -98.0, -90.0],
	&"mill_barn_2": [&"millbrook", 112.0, 88.0, 180.0],
	&"mill_church": [&"millbrook", 26.0, 66.0, -90.0],
	&"mill_elevator": [&"millbrook", -74.0, -34.0, 0.0],
	&"mill_depot": [&"millbrook", -78.0, 24.0, -90.0],
	&"mine_1": [&"cinder_ridge", -30.0, 119.0, 0.0],
	&"mine_2": [&"cinder_ridge", -52.0, 119.0, 0.0],
	&"mine_3": [&"cinder_ridge", -74.0, 119.0, 0.0],
	&"mine_4": [&"cinder_ridge", -96.0, 119.0, 0.0],
	&"mine_5": [&"cinder_ridge", -30.0, 149.0, 180.0],
	&"mine_6": [&"cinder_ridge", -52.0, 149.0, 180.0],
	&"mine_7": [&"cinder_ridge", -74.0, 149.0, 180.0],
	&"mine_8": [&"cinder_ridge", -96.0, 149.0, 180.0],
	&"mine_shop": [&"cinder_ridge", -28.0, 18.0, 90.0],
	&"mine_office": [&"cinder_ridge", -23.0, 50.0, 90.0],
	&"mine_change": [&"cinder_ridge", -23.0, 78.0, 90.0],
	&"mine_store": [&"cinder_ridge", 18.6, 74.0, -90.0],
	&"mine_canteen": [&"cinder_ridge", 18.6, 91.0, -90.0],
	&"mine_mill": [&"cinder_ridge", 84.0, 116.0, 0.0],
	&"mine_engine": [&"cinder_ridge", 4.0, -118.0, 180.0],
	&"mine_magazine": [&"cinder_ridge", -158.0, 6.0, 90.0],
	&"gulch_assay": [&"silver_gulch", -76.0, -17.0, 0.0],
	&"gulch_store": [&"silver_gulch", -60.5, -19.0, 0.0],
	&"gulch_barber": [&"silver_gulch", 5.0, -17.0, 0.0],
	&"gulch_wire": [&"silver_gulch", 46.0, -17.0, 0.0],
	&"gulch_smithy": [&"silver_gulch", -78.0, 17.5, 180.0],
	&"gulch_coffins": [&"silver_gulch", -60.0, 17.0, 180.0],
	&"gulch_bank": [&"silver_gulch", -42.0, 18.0, 180.0],
	&"gulch_jail": [&"silver_gulch", -23.5, 18.0, 180.0],
	&"gulch_goods": [&"silver_gulch", 27.0, 19.0, 180.0],
	&"gulch_press": [&"silver_gulch", 43.5, 17.0, 180.0],
	&"gulch_saloon": [&"silver_gulch", -39.0, -19.0, 0.0],
	&"gulch_hotel": [&"silver_gulch", 26.0, -19.0, 0.0],
	&"gulch_livery": [&"silver_gulch", -104.0, -30.0, 0.0],
	&"gulch_church": [&"silver_gulch", 104.0, 0.0, -90.0],
	&"gulch_1": [&"silver_gulch", -66.0, 72.0, 180.0],
	&"gulch_2": [&"silver_gulch", -44.0, 72.0, 180.0],
	&"gulch_3": [&"silver_gulch", -22.0, 72.0, 180.0],
	&"gulch_4": [&"silver_gulch", 18.0, 72.0, 180.0],
	&"gulch_5": [&"silver_gulch", 40.0, 72.0, 180.0],
	&"gulch_6": [&"silver_gulch", 62.0, 72.0, 180.0],
	&"cove_1": [&"gull_cove", -12.6, -76.0, 90.0],
	&"cove_2": [&"gull_cove", -12.6, -67.0, 90.0],
	&"cove_3": [&"gull_cove", -12.6, -58.0, 90.0],
	&"cove_4": [&"gull_cove", 12.6, -70.0, -90.0],
	&"cove_5": [&"gull_cove", 12.6, -61.0, -90.0],
	&"cove_6": [&"gull_cove", -12.6, -22.0, 90.0],
	&"cove_7": [&"gull_cove", -12.6, -13.0, 90.0],
	&"cove_8": [&"gull_cove", -12.6, -4.0, 90.0],
	&"cove_9": [&"gull_cove", 12.6, -22.0, -90.0],
	&"cove_10": [&"gull_cove", 12.6, -13.0, -90.0],
	&"cove_cottage_1": [&"gull_cove", -34.0, -53.0, 0.0],
	&"cove_cottage_2": [&"gull_cove", -50.0, -53.0, 0.0],
	&"cove_cottage_3": [&"gull_cove", -66.0, -53.0, 0.0],
	&"cove_cottage_4": [&"gull_cove", -42.0, -27.0, 180.0],
	&"cove_cottage_5": [&"gull_cove", -60.0, -27.0, 180.0],
	&"cove_cottage_6": [&"gull_cove", 36.0, -53.0, 0.0],
	&"cove_cottage_7": [&"gull_cove", 52.0, -53.0, 0.0],
	&"cove_cottage_8": [&"gull_cove", 44.0, -27.0, 180.0],
	&"cove_loft_1": [&"gull_cove", -16.0, 126.0, 180.0],
	&"cove_loft_2": [&"gull_cove", -7.0, 126.0, 180.0],
	&"cove_loft_3": [&"gull_cove", 2.0, 126.0, 180.0],
	&"cove_loft_4": [&"gull_cove", 11.0, 126.0, 180.0],
	&"cove_church": [&"gull_cove", 38.0, -84.0, 0.0],
	&"cove_pub": [&"gull_cove", -20.0, 80.0, 0.0],
	&"cove_market": [&"gull_cove", 18.0, 80.0, 0.0],
	&"cove_chandler": [&"gull_cove", -12.0, 26.0, 90.0],
	&"cove_cannery": [&"gull_cove", 60.0, 78.0, 0.0],
	&"cove_smokery": [&"gull_cove", -48.0, 82.0, 0.0],
	&"cove_yard": [&"gull_cove", 78.0, 14.0, 90.0],
	&"farm": [&"main_street", 118.0, 106.0, 180.0],  # The yard of the Fortified Farmhouse.
}

## [building, kind, x, z, yaw, how far over the ground to look for what it stands on, paint].
const CONTAINERS: Array[Array] = [
	[&"town_hall", LOCKER, 0.0, -5.92, 0.0, 0.1, RED],
	[&"general_store", LOCKER, -5.6, -4.92, 0.0, 0.1, RED],
	[&"hardware", TOOLBOX, -3.2, -3.1, 0.0, 0.9, RED],
	[&"hotel", LOCKER, -5.6, -4.92, 0.0, 0.1, RED],
	[&"post_office", LOCKER, -5.6, -4.92, 0.0, 0.1, RED],
	[&"diner", TOOLBOX, -2.6, -1.2, 0.0, 0.9, GREY],
	[&"gas_station", LOCKER, 6.6, -13.92, 0.0, 0.1, RED],
	[&"home_1", TOOLBOX, 1.7, -3.2, 0.0, 0.9, RED],
	[&"home_5", TOOLBOX, 1.7, -3.2, 0.0, 0.9, GREY],
	[&"town", DUMPSTER, -31.4, -29.0, -90.0, 0.1, RED],
	[&"town", DUMPSTER, -31.4, -53.4, -90.0, 0.1, RED],
	[&"town", DUMPSTER, 35.5, 30.0, 90.0, 0.1, RED],
	[&"camp_store", TOOLBOX, 2.4, -3.7, 0.0, 0.9, GREY],
	[&"lodge", LOCKER, 2.4, -8.92, 0.0, 0.1, RED],
	[&"cabin_2", LOCKER, 0.0, -3.66, 0.0, 0.1, RED],
	[&"cabin_3", TOOLBOX, 1.2, -3.6, 0.0, 0.1, RED],
	[&"rangers", LOCKER, 1.0, -4.92, 0.0, 0.1, RED],
	[&"flight_office", LOCKER, -2.6, -2.42, 0.0, 0.1, RED],
	[&"flight_office", TOOLBOX, 0.5, -1.2, 0.0, 0.9, RED],
	[&"mesa_cafe", LOCKER, -5.2, -3.42, 0.0, 0.1, RED],
	[&"mesa_cafe", DUMPSTER, -4.9, -5.0, 180.0, 0.1, RED],
	[&"mesa", TOOLBOX, 46.0, -60.0, 90.0, 0.1, RED],
	[&"rose_gas", LOCKER, 6.6, -13.92, 0.0, 0.1, RED],
	[&"trading_post", TOOLBOX, -1.6, -1.8, 0.0, 0.9, GREY],
	[&"trading_post", DUMPSTER, -4.9, -5.0, 180.0, 0.1, RED],
	[&"harbor_office", LOCKER, -6.0, -4.92, 0.0, 0.1, RED],
	[&"fish_market", TOOLBOX, -4.4, -3.1, 0.0, 0.9, RED],
	[&"net_loft", LOCKER, 5.0, -7.92, 0.0, 1.0, RED],
	[&"port", DUMPSTER, 50.0, 296.0, 180.0, 0.1, RED],
	[&"port", DUMPSTER, 12.6, 88.0, -90.0, 0.1, RED],
	[&"keeper", TOOLBOX, 2.1, -3.45, 0.0, 0.9, RED],
	[&"city", DUMPSTER, -20.0, -121.8, 180.0, 0.2, RED],
	[&"city", DUMPSTER, -64.0, -71.3, 180.0, 0.2, RED],
	[&"city", DUMPSTER, 54.0, -126.3, 180.0, 0.2, RED],
	[&"city", DUMPSTER, 115.4, 15.0, 90.0, 0.2, RED],
	[&"city", DUMPSTER, 115.4, 46.6, 90.0, 0.2, RED],
	[&"city", DUMPSTER, -116.4, 56.4, -90.0, 0.2, RED],
	[&"city", DUMPSTER, 66.0, 123.4, 0.0, 0.2, RED],
	[&"city_diner", TOOLBOX, -2.6, -1.2, 0.0, 0.9, GREY],
	[&"city_gas", LOCKER, 6.6, -13.92, 0.0, 0.1, RED],
	[&"maple_shops", DUMPSTER, -10.0, -9.4, 180.0, 0.1, RED],
	[&"maple_shops", DUMPSTER, 11.0, -9.4, 180.0, 0.1, RED],
	[&"maple_school", DUMPSTER, 13.0, -15.0, 180.0, 0.1, RED],
	[&"maple_5", TOOLBOX, 1.7, -1.9, 90.0, 0.9, GREY],
	[&"maple_11", TOOLBOX, 1.7, -1.9, 90.0, 0.9, RED],
	[&"maple_19", TOOLBOX, 1.7, -1.9, 90.0, 0.9, RED],
	[&"mill_market", DUMPSTER, 3.0, -9.4, 180.0, 0.1, RED],
	[&"mill_hardware", DUMPSTER, -2.0, -9.4, 180.0, 0.1, RED],
	[&"mill_guns", DUMPSTER, 3.0, -9.4, 180.0, 0.1, RED],
	[&"mill_elevator", TOOLBOX, -4.2, 4.2, 0.0, 1.1, RED],
	[&"mine_store", DUMPSTER, 3.0, -9.4, 180.0, 0.1, RED],
	[&"mine_canteen", DUMPSTER, -2.0, -9.4, 180.0, 0.1, RED],
	[&"mine_shop", TOOLBOX, 1.6, -6.6, 0.0, 0.92, RED],
	[&"gulch_smithy", TOOLBOX, 5.6, 0.4, -90.0, 0.92, RED],
	[&"cove_yard", TOOLBOX, 6.1, 0.6, -90.0, 0.92, RED],
]

## The SimReady props of Main Town's gas station, its cottages and the farm:
## [building, what, x, z, yaw, how far over the ground to look for what it stands on].
const SIMREADY: Array[Array] = [
	[&"gas_station", &"crate", -8.5, -7.6, -90.0, 0.1],
	[&"gas_station", &"locker", -8.1, -10.9, -90.0, 0.1],
	[&"gas_station", &"pallet", -7.85, -13.75, -90.0, 0.1],
	[&"gas_station", &"trash_can", 6.5, -5.6, 0.0, 0.1],
	[&"home_1", &"trash_can", 6.5, 2.8, 90.0, 0.1],
	[&"home_2", &"cabinet", 0.45, -3.4, 0.0, 0.1],
	[&"home_2", &"bucket", 4.6, -2.3, 20.0, 0.1],
	[&"home_3", &"sofa", -4.6, 0.6, 90.0, 0.1],
	[&"home_3", &"table", -3.3, 0.6, 90.0, 0.1],
	[&"home_4", &"trash_can", 6.5, 2.8, 90.0, 0.1],
	[&"home_5", &"sofa", -4.6, 0.6, 90.0, 0.1],
	[&"home_5", &"table", -3.3, 0.6, 90.0, 0.1],
	[&"home_6", &"cabinet", 0.45, -3.4, 0.0, 0.1],
	[&"farm", &"crate", -9.4, -2.6, 90.0, 0.1],
	[&"farm", &"locker", -5.75, -1.5, -90.0, 0.1],
	[&"farm", &"pallet", -11.7, 0.0, 90.0, 0.1],
	[&"farm", &"pallet", 8.0, -6.65, 0.0, 0.1],
	[&"farm", &"bucket", 6.6, -6.2, 40.0, 0.1],
]
## Step ladders, as [building, x, z, yaw]. This one leads up onto the farm's hay.
const STEP_LADDERS: Array[Array] = [
	[&"farm", 6.83, -8.1, -90.0],
]

const FENCE_LONG := 2.4
const CREAM := Color("d9cfb4")
const WEATHERED := Color("93704c")
const REDWOOD := Color("9a5236")

## [building, style, paint, the lines it follows]. Each line is cut into lengths.
const FENCES: Array[Array] = [
	[&"home_1", &"picket", CREAM, [[Vector2(-1.8, 10.5), Vector2(-9, 10.5), Vector2(-9, 0.9)], [Vector2(1.8, 10.5), Vector2(9, 10.5), Vector2(9, 0.9)]]],
	[&"home_2", &"picket", CREAM, [[Vector2(-1.8, 10.5), Vector2(-9, 10.5), Vector2(-9, 0.9)], [Vector2(1.8, 10.5), Vector2(9, 10.5), Vector2(9, 0.9)]]],
	[&"home_3", &"picket", CREAM, [[Vector2(-1.8, 10.5), Vector2(-9, 10.5), Vector2(-9, 0.9)], [Vector2(1.8, 10.5), Vector2(9, 10.5), Vector2(9, 0.9)]]],
	[&"home_4", &"picket", CREAM, [[Vector2(-1.8, 10.5), Vector2(-9, 10.5), Vector2(-9, 0.9)], [Vector2(1.8, 10.5), Vector2(9, 10.5), Vector2(9, 0.9)]]],
	[&"home_5", &"picket", CREAM, [[Vector2(-1.8, 10.5), Vector2(-9, 10.5), Vector2(-9, 0.9)], [Vector2(1.8, 10.5), Vector2(9, 10.5), Vector2(9, 0.9)]]],
	[&"camp_store", &"plank", WEATHERED, [[Vector2(-9.5, 4.8), Vector2(-9.5, -7.2), Vector2(2.5, -7.2)]]],
	[&"cabin_1", &"plank", WEATHERED, [[Vector2(-2.0, 9.6), Vector2(-7.0, 9.6), Vector2(-7.0, 0.0)]]],
	[&"cabin_3", &"plank", WEATHERED, [[Vector2(2.0, 9.6), Vector2(7.0, 9.6), Vector2(7.0, 4.8)]]],
	[&"rangers", &"plank", WEATHERED, [[Vector2(-8.4, 6.0), Vector2(-8.4, -8.4), Vector2(3.6, -8.4)]]],
	[&"mesa_cafe", &"plank", REDWOOD, [[Vector2(-8.6, -4.6), Vector2(-8.6, -11.8), Vector2(5.8, -11.8)]]],
	[&"trading_post", &"plank", REDWOOD, [[Vector2(-7.6, -6.6), Vector2(-7.6, -13.0), Vector2(6.8, -13.0)]]],
	[&"fish_market", &"plank", WEATHERED, [[Vector2(-10.6, 3.6), Vector2(-10.6, -8.4), Vector2(3.8, -8.4)]]],
	[&"port", &"plank", WEATHERED, [[Vector2(16.0, 97.0), Vector2(40.0, 97.0)]]],
	[&"keeper", &"picket", CREAM, [[Vector2(-1.8, 10.8), Vector2(-9.6, 10.8), Vector2(-9.6, 1.2)], [Vector2(1.8, 10.8), Vector2(9.6, 10.8), Vector2(9.6, 1.2)]]],
	[&"maple_3", &"plank", CREAM, [[Vector2(-8.2, -5.4), Vector2(-8.2, -13.6), Vector2(9.6, -13.6), Vector2(9.6, -5.4)]]],
	[&"maple_4", &"plank", WEATHERED, [[Vector2(-10.8, -5.4), Vector2(-10.8, -13.6), Vector2(10.8, -13.6), Vector2(10.8, -5.4)]]],
	[&"maple_12", &"plank", WEATHERED, [[Vector2(-10.8, -5.4), Vector2(-10.8, -13.6), Vector2(10.8, -13.6), Vector2(10.8, -5.4)]]],
	[&"maple_13", &"plank", CREAM, [[Vector2(-8.2, -5.4), Vector2(-8.2, -13.6), Vector2(9.6, -13.6), Vector2(9.6, -5.4)]]],
	[&"maple_14", &"plank", WEATHERED, [[Vector2(-10.8, -5.4), Vector2(-10.8, -13.6), Vector2(10.8, -13.6), Vector2(10.8, -5.4)]]],
	[&"maple_18", &"plank", WEATHERED, [[Vector2(-10.8, -5.4), Vector2(-10.8, -13.6), Vector2(10.8, -13.6), Vector2(10.8, -5.4)]]],
	[&"maple_20", &"plank", WEATHERED, [[Vector2(-8.2, -5.4), Vector2(-8.2, -13.6), Vector2(9.6, -13.6), Vector2(9.6, -5.4)]]],
]


## A place in a building's frame, as x and z from its pad's middle.
static func from_pad(building: StringName, x: float, z: float) -> Vector2:
	var row := BUILDINGS[building]
	var turned := Basis(Vector3.UP, deg_to_rad(row[3])) * Vector3(x, 0, z)
	return Vector2(row[1] + turned.x, row[2] + turned.z)


static func yaw_of(building: StringName, yaw: float) -> float:
	return deg_to_rad((BUILDINGS[building][3] as float) + yaw)


## Every length of one row of FENCES: [from, to, whether it is the last of its line].
static func lengths(row: Array) -> Array[Array]:
	var found: Array[Array] = []
	for line: Array in row[3]:
		for i in line.size() - 1:
			var a := from_pad(row[0], line[i].x, line[i].y)
			var b := from_pad(row[0], line[i + 1].x, line[i + 1].y)
			var count := maxi(roundi(a.distance_to(b) / FENCE_LONG), 1)
			for k in count:
				found.append([a.lerp(b, float(k) / count), a.lerp(b, float(k + 1) / count), i == line.size() - 2 and k == count - 1])
	return found

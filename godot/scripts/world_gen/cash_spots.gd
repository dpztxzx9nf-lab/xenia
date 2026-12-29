extends RefCounted
## Where cash registers and wall safes stand. Everything is in a building's frame, front to +z,
## as the kits draw it. Registers sit on the shop counters; safes hang on office walls.

const Places := preload("res://scripts/world_gen/live_places.gd")
const Spots := preload("res://scripts/world_gen/no_fake_props/spots.gd")
const Till := preload("res://scripts/world_gen/cash_register.gd")

const REGISTER := Till.Kind.REGISTER
const SAFE := Till.Kind.SAFE

## [building, kind, x, z, yaw, how far over the floor].
const TILLS: Array[Array] = [
	[&"gas_station", REGISTER, 4.6, -11.9, -90.0, 1.07],
	[&"rose_gas", REGISTER, 4.6, -11.9, -90.0, 1.07],
	[&"general_store", REGISTER, -3.4, -3.1, 0.0, 1.07],
	[&"hardware", REGISTER, -3.0, -3.1, 0.0, 1.07],
	[&"hotel", REGISTER, -3.4, -3.1, 0.0, 1.07],
	[&"post_office", REGISTER, -3.4, -3.1, 0.0, 1.07],
	[&"diner", REGISTER, -3.2, -1.2, 0.0, 1.07],
	[&"camp_store", REGISTER, 2.4, -3.7, 0.0, 1.07],
	[&"harbor_office", REGISTER, -3.6, -3.1, 0.0, 1.07],
	[&"fish_market", REGISTER, -3.8, -3.1, 0.0, 1.07],
	[&"mesa_cafe", REGISTER, -1.6, -1.8, 0.0, 1.07],
	[&"trading_post", REGISTER, -1.6, -1.8, 0.0, 1.07],
	[&"flight_office", REGISTER, 0.6, -1.2, 0.0, 1.07],
	[&"city_pharmacy", REGISTER, -3.4, -1.6, 0.0, 1.07],
	[&"city_hardware", REGISTER, -3.4, -1.6, 0.0, 1.07],
	[&"city_books", REGISTER, -3.4, -1.6, 0.0, 1.07],
	[&"city_mart", REGISTER, -3.4, -1.6, 0.0, 1.07],
	[&"city_guns", REGISTER, -3.4, -1.6, 0.0, 1.07],
	[&"city_cafe", REGISTER, -3.4, -1.6, 0.0, 1.07],
	[&"city_diner", REGISTER, -3.2, -1.2, 0.0, 1.07],
	[&"city_gas", REGISTER, 4.6, -11.9, -90.0, 1.07],
	[&"city_bank", REGISTER, -5.4, -4.0, 0.0, 1.07],
	[&"city_bank", SAFE, -4.2, -12.65, 0.0, 1.35],
	[&"city_bank", SAFE, 4.2, -12.65, 0.0, 1.35],
	[&"maple_market", REGISTER, -3.4, -1.6, 0.0, 1.07],
	[&"maple_drugs", REGISTER, -3.4, -1.6, 0.0, 1.07],
	[&"maple_video", REGISTER, -3.4, -1.6, 0.0, 1.07],
	[&"mill_market", REGISTER, -3.4, -1.6, 0.0, 1.07],
	[&"mill_barber", REGISTER, -3.4, -1.6, 0.0, 1.07],
	[&"mill_feed", REGISTER, -3.4, -1.6, 0.0, 1.07],
	[&"mill_hardware", REGISTER, -3.4, -1.6, 0.0, 1.07],
	[&"mill_drugs", REGISTER, -3.4, -1.6, 0.0, 1.07],
	[&"mill_guns", REGISTER, -3.4, -1.6, 0.0, 1.07],
	[&"mill_depot", REGISTER, -4.2, -1.4, 0.0, 1.07],
	[&"mine_store", REGISTER, -3.4, -1.6, 0.0, 1.07],
	[&"mine_canteen", REGISTER, -3.4, -1.6, 0.0, 1.07],
	[&"mine_office", REGISTER, -3.0, -1.2, 0.0, 1.07],
	[&"gulch_store", REGISTER, -3.4, -1.6, 0.0, 1.07],
	[&"gulch_goods", REGISTER, -3.4, -1.6, 0.0, 1.07],
	[&"gulch_saloon", REGISTER, -6.6, 1.6, 90.0, 1.07],
	[&"gulch_hotel", REGISTER, -5.4, -1.4, 0.0, 1.07],
	[&"gulch_bank", SAFE, 2.0, -6.65, 0.0, 1.35],
	[&"cove_chandler", REGISTER, -3.4, -1.0, 0.0, 1.07],
	[&"cove_pub", REGISTER, -5.8, -0.7, 0.0, 1.07],
	[&"cove_pub", SAFE, 2.6, -6.65, 0.0, 1.35],
	[&"maple_6", SAFE, -1.15, 3.5, 90.0, 1.35],
	[&"town_hall", SAFE, 7.4, -6.15, 0.0, 1.35],
	[&"hotel", SAFE, 5.6, -5.15, 0.0, 1.35],
	[&"harbor_office", SAFE, 6.1, -5.15, 0.0, 1.35],
	[&"post_office", SAFE, 5.6, -5.15, 0.0, 1.35],
]


static func stand(row: Array) -> Vector3:
	var spot := Spots.from_pad(row[0], row[2], row[3])
	var pad: Array = Spots.BUILDINGS[row[0]]
	var at := Places.stand([pad[0], spot.x, spot.y])
	return at + Vector3.UP * float(row[5])


static func yaw_of(row: Array) -> float:
	return Spots.yaw_of(row[0], row[4])


static func pad_of(row: Array) -> StringName:
	return Spots.BUILDINGS[row[0]][0]

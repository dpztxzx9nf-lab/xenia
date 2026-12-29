class_name PoiLife
extends RefCounted
## What people left lying about in each place: gardens behind the houses, tables outside the
## cafes, nets on the quay. tools/qa_place_props.gd checks that none of it stands in a wall, a
## road, a doorway or anything else's spot.

const P := preload("res://scripts/world_gen/poi/poi_materials.gd")
const Spots := preload("res://scripts/world_gen/no_fake_props/spots.gd")
const GROUND := NAN  # Stand on whatever the ground is there.
const PAVED := 0.1

## [the frame from spots.gd it is written in, a prop of PoiProps, x, z, yaw in degrees, the
## height of its floor over the pad, and whatever else that prop takes].
const THINGS: Array[Array] = [
	# Main Town's homes, each with a family of its own.
	[&"home_1", &"swing_set", -3.6, -10.6, 0.0, GROUND],
	[&"home_1", &"sandbox", 2.4, -9.6, 8.0, GROUND],
	[&"home_1", &"kids_bike", 4.6, 8.6, 35.0, GROUND],
	[&"home_1", &"wheelie_bin", 6.6, -2.4, 90.0, GROUND],
	[&"home_1", &"lawn_chair", 6.2, -8.0, -60.0, GROUND],
	[&"home_2", &"trampoline", 4.2, -10.4, 0.0, GROUND],
	[&"home_2", &"clothes_line", -3.2, -9.0, 0.0, GROUND],
	[&"home_2", &"dog_house", 7.4, -5.4, -40.0, GROUND, P.TEAL],
	[&"home_2", &"lawn_mower", -5.2, 8.4, 60.0, GROUND],
	[&"home_3", &"paddling_pool", 0.4, -9.4, 0.0, GROUND],
	[&"home_3", &"lawn_chair", -2.2, -8.4, 60.0, GROUND, P.MUSTARD],
	[&"home_3", &"lawn_chair", -2.0, -10.4, 95.0, GROUND, P.RED],
	[&"home_3", &"barbecue", 4.6, -7.2, 20.0, GROUND, P.NAVY],
	[&"home_3", &"basketball_hoop", 7.4, -9.6, -30.0, GROUND],
	[&"home_3", &"wheelie_bin", 6.6, 1.2, 90.0, GROUND],
	[&"home_4", &"garden_shed", -5.4, -10.6, 0.0, GROUND, P.CREAM, P.GREEN],
	[&"home_4", &"vegetable_rows", 3.2, -10.4, 90.0, GROUND, 4, 5.6],
	[&"home_4", &"wheelbarrow", -1.6, -7.6, 60.0, GROUND],
	[&"home_4", &"bird_bath", -5.0, 8.0, 0.0, GROUND],
	[&"home_5", &"slide", 3.6, -10.0, 90.0, GROUND],
	[&"home_5", &"barbecue", -3.6, -7.0, -20.0, GROUND],
	[&"home_5", &"lawn_chair", -5.4, -9.0, 40.0, GROUND, P.GREEN],
	[&"home_5", &"wheelie_bin", 6.6, -2.4, 90.0, GROUND, P.NAVY],
	[&"home_5", &"kids_bike", -4.2, 8.4, 100.0, GROUND, P.SKY],
	[&"home_6", &"clothes_line", 2.8, -8.6, 0.0, GROUND],
	[&"home_6", &"garden_shed", -5.2, -10.2, 0.0, GROUND, P.BRICK, P.SLATE],
	[&"home_6", &"lawn_mower", -1.8, -9.4, 200.0, GROUND, P.GREEN],
	[&"home_6", &"bird_bath", 4.4, 8.2, 0.0, GROUND],
	# Its streets.
	[&"town", &"food_cart", -12.4, 3.4, 90.0, PAVED],
	[&"town", &"cafe_table", -24.6, 5.0, 20.0, PAVED],
	[&"town", &"cafe_table", -24.6, -7.2, 70.0, PAVED, P.TEAL],
	[&"town", &"bike_rack", -25.4, -1.2, 90.0, PAVED],
	[&"town", &"newspaper_boxes", -14.6, -29.4, 90.0, PAVED],
	[&"town", &"newspaper_boxes", 15.4, -67.4, -90.0, PAVED],
	[&"town", &"hydrant", -14.6, -47.4, 90.0, PAVED],
	[&"town", &"hydrant", -10.2, 8.6, 90.0, PAVED],
	[&"town", &"parking_meter", -14.4, -27.0, 90.0, PAVED],
	[&"town", &"parking_meter", -14.4, -33.2, 90.0, PAVED],
	[&"town", &"parking_meter", -14.4, -41.2, 90.0, PAVED],
	[&"town", &"parking_meter", -14.4, -53.4, 90.0, PAVED],
	[&"town", &"parking_meter", -14.4, -59.4, 90.0, PAVED],
	[&"town", &"cafe_table", -15.6, -71.4, 40.0, PAVED, P.ORANGE],
	[&"diner", &"cafe_table", -6.6, 6.6, 10.0, PAVED, P.RED],
	[&"diner", &"bike_rack", 7.6, 6.4, 0.0, PAVED, false],
	[&"gas_station", &"newspaper_boxes", 3.4, -5.6, 0.0, PAVED],
	# The trail camp.
	[&"camp_store", &"rain_barrel", 7.4, 1.6, 0.0, GROUND],
	[&"camp_store", &"newspaper_boxes", -8.0, 6.2, 20.0, GROUND],
	[&"campground", &"lawn_chair", 10.6, 42.4, 200.0, GROUND, P.RED],
	[&"campground", &"lawn_chair", 6.0, 44.6, 170.0, GROUND],
	[&"campground", &"barbecue", -4.4, 38.2, 120.0, GROUND],
	[&"campground", &"clothes_line", -14.6, 38.0, 60.0, GROUND, 4.2],
	[&"campground", &"kids_bike", 18.0, 43.4, 60.0, GROUND, P.MUSTARD],
	[&"campground", &"wheelbarrow", -26.6, -17.4, 30.0, GROUND],
	# The mountain pass.
	[&"lodge", &"rain_barrel", 10.6, 9.0, 0.0, GROUND],
	[&"lodge", &"wagon", 21.6, 4.6, 30.0, GROUND],
	[&"cabin_1", &"lawn_chair", 3.4, 7.6, 20.0, GROUND, P.GREEN],
	[&"cabin_2", &"barbecue", 4.6, 6.8, -15.0, GROUND],
	[&"cabin_2", &"clothes_line", -8.6, -1.0, 90.0, GROUND, 4.2],
	[&"cabin_3", &"rain_barrel", -5.2, 2.6, 0.0, GROUND],
	[&"cabin_4", &"wheelbarrow", 5.6, 5.8, -50.0, GROUND, P.RED],
	[&"rangers", &"rain_barrel", 6.2, 4.2, 0.0, GROUND],
	[&"rangers", &"lawn_chair", -3.4, 10.6, 10.0, GROUND],
	# The desert: the airfield's cafe, and the motel at the canyon mouth.
	[&"mesa_cafe", &"cafe_table", -4.6, 11.0, 30.0, GROUND, P.TEAL],
	[&"mesa_cafe", &"cafe_table", 4.8, 11.6, 75.0, GROUND, P.RUST],
	[&"mesa_cafe", &"wind_pump", 15.6, -7.0, 20.0, GROUND],
	[&"mesa_cafe", &"newspaper_boxes", -7.2, 5.4, 0.0, GROUND],
	[&"rose", &"lawn_chair", -20.0, -28.6, -20.0, GROUND],
	[&"rose", &"lawn_chair", -18.0, -28.2, 15.0, GROUND, P.RED],
	[&"rose", &"wagon", 10.6, -23.6, 70.0, GROUND],
	[&"rose", &"cafe_table", 21.8, -20.0, 0.0, GROUND, P.TEAL],
	[&"rose", &"wind_pump", 48.0, -40.0, -30.0, GROUND],
	[&"trading_post", &"hitching_rail", 3.4, 8.0, 0.0, PAVED],
	[&"trading_post", &"rain_barrel", -6.6, 4.6, 0.0, PAVED],
	[&"trading_post", &"market_stand", -9.6, 7.4, 20.0, GROUND, "FRUIT", P.RUST],
	# Kelp Bay's upper yard.
	[&"fish_market", &"fish_rack", 10.4, -1.0, 90.0, GROUND],
	[&"fish_market", &"net_rack", 10.8, -7.4, 90.0, GROUND],
	[&"fish_market", &"cafe_table", -5.2, 9.6, 30.0, PAVED, P.SKY],
	[&"port", &"anchor", -16.4, -8.2, 90.0, PAVED],
	[&"port", &"bike_rack", -16.4, 8.6, 90.0, PAVED],
	[&"port", &"hydrant", -14.8, 17.0, 90.0, PAVED],
	[&"port", &"newspaper_boxes", 16.0, 15.6, -90.0, PAVED],
	[&"port", &"upturned_boat", -47.0, 31.0, 30.0, GROUND, P.RED],
	[&"port", &"upturned_boat", -42.6, 32.6, 12.0, GROUND, P.TEAL],
	[&"port", &"net_rack", -34.0, 33.4, 0.0, GROUND, 5.0],
	[&"port", &"net_rack", -26.6, 34.0, 6.0, GROUND, 4.0, P.ORANGE],
	[&"port", &"lobster_pots", -21.0, 33.8, 10.0, GROUND],
	# The lighthouse keeper.
	[&"keeper", &"vegetable_rows", -4.6, -14.6, 90.0, GROUND, 4, 5.6],
	[&"keeper", &"clothes_line", 4.6, -8.4, 0.0, GROUND, 5.0],
	[&"keeper", &"bird_bath", -5.6, 8.4, 0.0, GROUND],
	[&"keeper", &"upturned_boat", 9.6, -6.0, 80.0, GROUND],
	[&"head", &"anchor", 80.6, 68.0, -60.0, GROUND],
	[&"head", &"barbecue", 7.4, 47.4, 0.0, GROUND, P.TEAL],
]
## Frames that spots.gd has no name for: a pad's own middle.
const FRAMES: Dictionary[StringName, Array] = {
	&"campground": [&"camp", 0.0, 0.0, 0.0],
	&"rose": [&"desert_rose_motel", 0.0, 0.0, 0.0],
	&"head": [&"lighthouse", 0.0, 0.0, 0.0],
}


static func frame(row: Array) -> Array:
	return FRAMES[row[0]] if FRAMES.has(row[0]) else Spots.BUILDINGS[row[0]]


## Everything that belongs on this pad.
static func dress(b: PoiBuilder, pad: StringName) -> void:
	b.group(&"Belongings")
	for row in THINGS:
		var home := frame(row)
		if home[0] == pad:
			b.push(home[1], 0, home[2], home[3])
			put(b, row)
			b.pop()


## One row of THINGS, drawn in its own frame.
static func put(b: PoiBuilder, row: Array) -> void:
	var said: Array = [b, row[2], row[3], row[4], row[5]]
	said.append_array(row.slice(6))
	Callable(PoiProps, row[1]).callv(said)

class_name PoiKits
extends RefCounted
## Which kit stands on which of WorldField's pads. `middle` is where a place is centred,
## measured from its pad, and nothing in it stands further than `reach` from there.

const SITES: Dictionary[StringName, Dictionary] = {
	&"main_street": {"kit": &"town", "middle": Vector2(12, 4), "reach": 125.0},
	&"camp": {"kit": &"town", "middle": Vector2(4, 0), "reach": 66.0},
	&"timber_lodge": {"kit": &"mountain", "middle": Vector2(4, -10), "reach": 70.0},
	&"fire_lookout": {"kit": &"mountain", "middle": Vector2(6, 0), "reach": 50.0},
	&"desert_rose_motel": {"kit": &"mesa", "middle": Vector2(0, -6), "reach": 76.0},
	&"airfield": {"kit": &"mesa", "middle": Vector2(0, -80), "reach": 325.0},
	&"kelp_bay_port": {"kit": &"harbor", "middle": Vector2(-20, 220), "reach": 260.0},
	&"lighthouse": {"kit": &"harbor", "middle": Vector2(50, 50), "reach": 85.0},
	&"kelp_bay_city": {"kit": &"city", "middle": Vector2(0, 0), "reach": 176.0, "dense": true},
	&"maple_heights": {"kit": &"suburb", "middle": Vector2(20, 10), "reach": 215.0, "dense": true},
	&"millbrook": {"kit": &"farm", "middle": Vector2(20, 0), "reach": 235.0, "dense": true},
	&"cinder_ridge": {"kit": &"mine", "middle": Vector2(0, 0), "reach": 235.0, "dense": true},
	&"silver_gulch": {"kit": &"ghost", "middle": Vector2(-10, 0), "reach": 190.0, "dense": true},
	&"gull_cove": {"kit": &"cove", "middle": Vector2(14, 56), "reach": 212.0, "dense": true},
}


## Work out a pad's whole place, or only the tiers asked for. Safe on a worker thread.
static func build(field: WorldField, pad: Dictionary, wants := PoiBuilder.EVERYTHING) -> PoiBuilder:
	var b := PoiBuilder.new(field, pad, wants)
	match pad["id"]:
		&"main_street": PoiKitTown.main_street(b)
		&"camp": PoiKitTown.camp(b)
		&"timber_lodge": PoiKitMountain.timber_lodge(b)
		&"fire_lookout": PoiKitMountain.fire_lookout(b)
		&"desert_rose_motel": PoiKitMesa.desert_rose_motel(b)
		&"airfield": PoiKitMesa.airfield(b)
		&"kelp_bay_port": PoiKitHarbor.kelp_bay_port(b)
		&"lighthouse": PoiKitHarbor.headland(b)
		&"kelp_bay_city": PoiKitCity.kelp_bay_city(b)
		&"maple_heights": PoiKitSuburb.maple_heights(b)
		&"millbrook": PoiKitFarm.millbrook(b)
		&"cinder_ridge": PoiKitMine.cinder_ridge(b)
		&"silver_gulch": PoiKitGhost.silver_gulch(b)
		&"gull_cove": PoiKitCove.gull_cove(b)
	PoiLife.dress(b, pad["id"])
	return b

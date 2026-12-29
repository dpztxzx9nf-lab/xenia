extends RefCounted
## Where the two-storey town buildings stand. The lids of the storm drains are in drain_plan.gd.
##
## Places are [pad, x, z, yaw] in metres from the pad's middle, front to +z at yaw 0.
## Each site sits on the level pad, clear of the kit's own buildings, roads, clan yards,
## spawn paving and the marked drop caches. tools/qa_poi_rooms.gd says if that changes.

## Six enterable two-storey buildings across the major places. The last word is what each one is
## for, and so what is inside it: see room_plans.gd.
const BUILDINGS: Array[Array] = [
	[&"main_street", -128.0, 36.0, 90.0, "TOWN CLINIC", Color("e9e4d6"), Color("1c9a9c"), &"clinic"],
	[&"main_street", 46.0, -118.0, 180.0, "POLICE AND FIRE", Color("b9563c"), Color("28466e"), &"station"],
	[&"desert_rose_motel", 64.0, 24.0, -90.0, "MESA LODGING", Color("d9a377"), Color("a9502c"), &"lodging"],
	[&"airfield", 92.0, 10.0, 90.0, "FIELD QUARTERS", Color("e9e4d6"), Color("1c9a9c"), &"lodging"],
	[&"kelp_bay_port", 56.0, -30.0, 180.0, "HARBOR ROOMS", Color("e8d7ae"), Color("1c9a9c"), &"lodging"],
	[&"timber_lodge", 56.0, 44.0, -90.0, "PASS LODGE", Color("bd8450"), Color("714a2e"), &"lodging"],
]

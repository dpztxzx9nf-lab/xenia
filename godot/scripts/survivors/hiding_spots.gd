extends RefCounted
## Where in the world somebody may be holding out: far inside a furnished room, with a way out on
## foot. tools/find_hiding_spots.gd found them and measured the ways. A row is
## [place, where they sit, which way they look, the first step under the open sky, what to call it].
## All in world metres.
##
## A number in here is part of what games tell each other. Only ever add at the end, up to MOST.

const MOST := 64
const CHURCH := 19
const KEPT: Array[int] = [CHURCH]  # For somebody out of a story, see survivor_people.gd. Nobody else goes there.

const ROWS: Array[Array] = [
	[&"main_street", Vector3(-128.00, 31.19, 40.50), 0.00, Vector3(-119.00, 30.72, 36.00), "the clinic on Main Street"],
	[&"main_street", Vector3(33.00, 30.82, 20.50), 1.57, Vector3(22.00, 30.82, 28.00), "the diner on Main Street"],
	[&"main_street", Vector3(-32.50, 30.82, 50.50), -2.36, Vector3(-23.50, 30.82, 34.00), "the gas station on Main Street"],
	[&"desert_rose_motel", Vector3(3064.00, 60.97, 369.50), -3.14, Vector3(3055.00, 60.51, 374.00), "the Desert Rose Motel"],
	[&"airfield", Vector3(5542.00, 86.19, -485.50), 0.00, Vector3(5551.00, 85.72, -490.00), "the crew quarters at Red Mesa Airfield"],
	[&"timber_lodge", Vector3(406.00, 97.04, -3110.50), -3.14, Vector3(397.00, 96.54, -3106.00), "the Timber Lodge"],
	[&"kelp_bay_port", Vector3(449.00, 8.76, 3511.00), -3.14, Vector3(468.50, 8.76, 3502.00), "a warehouse at Kelp Bay Port"],
	[&"kelp_bay_city", Vector3(917.00, 26.64, 2481.00), -1.57, Vector3(896.50, 22.24, 2501.00), "the Kelp Bay City hospital"],
	[&"kelp_bay_city", Vector3(995.50, 22.24, 2449.50), -3.14, Vector3(993.00, 22.24, 2425.00), "the Kelp Bay City police station"],
	[&"kelp_bay_city", Vector3(921.50, 22.24, 2671.11), -1.57, Vector3(917.00, 22.24, 2651.61), "the hotel in Kelp Bay City"],
	[&"kelp_bay_city", Vector3(925.00, 22.24, 2430.50), 1.57, Vector3(931.50, 22.24, 2427.00), "an apartment block in Kelp Bay City"],
	[&"kelp_bay_city", Vector3(1061.00, 22.24, 2577.29), -3.14, Vector3(1050.00, 22.24, 2576.29), "the Kelp Bay City pharmacy"],
	[&"kelp_bay_city", Vector3(1001.00, 22.24, 2671.00), 0.00, Vector3(1010.00, 22.24, 2650.00), "the Kelp Bay City fire station"],
	[&"maple_heights", Vector3(965.50, 24.57, 1847.37), -1.57, Vector3(979.50, 24.41, 1840.37), "a ranch house in Maple Heights"],
	[&"maple_heights", Vector3(1008.91, 27.67, 1781.07), 1.57, Vector3(1003.41, 24.41, 1782.07), "a two-story house in Maple Heights"],
	[&"maple_heights", Vector3(943.63, 24.57, 1871.95), 0.79, Vector3(947.63, 24.41, 1880.95), "a bungalow in Maple Heights"],
	[&"maple_heights", Vector3(790.00, 24.56, 1773.89), 0.79, Vector3(756.50, 24.41, 1789.89), "the school in Maple Heights"],
	[&"millbrook", Vector3(-1270.80, 32.35, 627.21), 0.00, Vector3(-1261.80, 32.16, 612.71), "the hardware store in Millbrook"],
	[&"millbrook", Vector3(-1098.00, 36.05, 498.50), 1.57, Vector3(-1114.00, 32.35, 502.00), "a barn loft in Millbrook"],
	[&"millbrook", Vector3(-1219.50, 32.35, 661.79), -3.14, Vector3(-1214.50, 32.19, 673.79), "the church in Millbrook"],
	[&"millbrook", Vector3(-1198.50, 35.45, 517.00), -3.14, Vector3(-1193.00, 32.19, 525.00), "a farmhouse in Millbrook"],
	[&"cinder_ridge", Vector3(-1278.00, 110.80, -2992.50), 2.36, Vector3(-1264.00, 110.65, -3000.00), "the mine office at Cinder Ridge"],
	[&"cinder_ridge", Vector3(-1278.50, 110.80, -2975.50), 1.57, Vector3(-1264.00, 110.65, -2972.00), "the change house at Cinder Ridge"],
	[&"cinder_ridge", Vector3(-1278.50, 110.96, -2934.00), -3.14, Vector3(-1281.00, 110.80, -2922.00), "a miner's shack at Cinder Ridge"],
	[&"silver_gulch", Vector3(3372.00, 66.28, 2064.50), -1.57, Vector3(3386.00, 62.21, 2052.00), "the saloon in Silver Gulch"],
	[&"silver_gulch", Vector3(3383.71, 62.38, 2104.00), 1.57, Vector3(3385.21, 62.09, 2093.00), "the jail in Silver Gulch"],
	[&"silver_gulch", Vector3(3438.00, 66.27, 2064.00), -3.14, Vector3(3450.00, 62.21, 2052.00), "the hotel in Silver Gulch"],
	[&"gull_cove", Vector3(-286.50, 4.20, 3792.50), 0.00, Vector3(-282.00, 4.20, 3809.00), "the pub in Gull Cove"],
	[&"gull_cove", Vector3(-208.50, 4.36, 3788.00), 1.57, Vector3(-199.00, 3.93, 3810.00), "the cannery in Gull Cove"],
	[&"gull_cove", Vector3(-270.60, 7.36, 3646.50), -0.79, Vector3(-267.60, 3.86, 3644.00), "a cottage in Gull Cove"],
]

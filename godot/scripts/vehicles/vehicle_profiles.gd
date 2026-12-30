extends RefCounted
## What each vehicle class weighs, stands on and pulls with. Only numbers live here, so the
## dedicated server can read them without loading a model or a sound.
##
## Units are metres, kilograms, newtons and radians. Forward is -Z and y = 0 is the ground under a
## vehicle at rest. Pairs are [front, rear]. Cars list their wheels front left, front right, rear
## left, rear right; the dirt bike lists front, rear. A wheel's y is its radius.
##
## The feel of each class:
##   steer_in     how fast the steering follows the keys, standing still and flat out
##   steer_back   how many times faster it centres or crosses over
##   drift_in, drift_out   how fast the tail lets go, and how fast it grips again while still
##                sideways and once nearly straight
##   drift_kick   how sharply the handbrake throws the tail out, in radians a second
##   drift_angle  how far the tail swings before it resists
##   counter      how hard steering into a slide pulls it straight
##   air_gravity, air_drop   a bike's share of gravity rising off a jump and coming back down
##   pitch_calm   how firmly a bike's rider stops it rocking back and forth after a landing
##   sway         how the body moves over its springs, for looks: pitch and roll for each m/s2,
##                stiffness, damping, and how far a landing presses it down
##   exhausts, flame   where the pipes end, and the radius and length of the boost flame
##
## What it runs on and carries:
##   tank, burn   litres in a full tank, and litres a second at idle, flat out, and on top of that
##                with the boost. A full tank lasts a dirt bike about 14 minutes flat out, a pickup
##                11, a buggy 9 and a muscle car under 7.
##   trunk        slots in the trunk
##   engine_at    where smoke comes from when the engine is hurt

## NEW_FEEL holds what differs while new_feel.gd is on:
##   slip_peak, slip_drive   how far a tyre slips to the side, in radians, and along the way it rolls,
##                as a share of the speed, before it grips no harder
##   power_slide  how freely full throttle with the wheel hard over breaks the tail loose

const NewFeel := preload("res://scripts/new_feel.gd")
const DEFAULT := "dune_buggy"
## States carry the place in this list, so only add to the end.
const CLASSES: Array[String] = ["dune_buggy", "pickup_truck", "muscle_car", "dirt_bike"]
const SURFACES: Array[String] = ["asphalt", "dirt", "sand", "grass", "rock"]
## How much each surface holds a vehicle back, and how rough it is in metres.
const DRAG_OF := {"asphalt": 0.0, "dirt": 0.9, "sand": 1.35, "grass": 1.0, "rock": 0.85}
const ROUGH_OF := {"asphalt": 0.0, "dirt": 0.014, "sand": 0.011, "grass": 0.012, "rock": 0.024}

const PROFILES := {
	"dune_buggy": {
		"title": "DUNE BUGGY", "seats": 2, "two_wheeled": false,
		"mass": 680.0, "com": Vector3(0, 0.52, 0.04), "bulk": Vector3(1.5, 1.1, 2.9),
		"wheels": [Vector3(-0.66, 0.34, -1.02), Vector3(0.66, 0.34, -1.02), Vector3(-0.66, 0.34, 0.98), Vector3(0.66, 0.34, 0.98)],
		"track": 1.32, "wheelbase": 2.0,
		"spring": [18800.0, 21500.0], "rest_length": 0.42, "travel": [0.36, 0.38],
		"damper_bump": [980.0, 1120.0], "damper_rebound": [1420.0, 1580.0], "anti_roll": [2200.0, 1300.0],
		"roll_centre": 0.14, "anti_pitch": 0.055,
		"torque": [[800.0, 104.0], [2500.0, 134.0], [4500.0, 146.0], [6000.0, 134.0], [6800.0, 104.0]],
		"idle": 900.0, "redline": 6600.0, "upshift": 6150.0, "downshift": 3300.0,
		"gears": [3.0, 2.05, 1.55, 1.22, 1.0], "final": 5.6, "drive_rear": 0.7,
		"top_speed": 39.6, "drag": 0.00186, "rolling": 0.25, "soft_drag": 0.115,
		"brake": 8500.0, "brake_front": 0.58, "reverse_speed": 8.0,
		"grip": {"asphalt": 0.86, "dirt": 0.62, "sand": 0.60, "grass": 0.60, "rock": 0.64},
		"slip_peak": 0.092, "drift_grip": 0.34, "power_slide": 0.0,
		"lock": 0.60, "turn": 12.0, "yaw_aid": 5.0, "air_gravity": 1.0, "air_level": 3.0,
		"boost_pull": 7.0, "boost_top": 47.0,
		"steer_in": [6.8, 2.35], "steer_back": 1.9, "drift_in": 7.6, "drift_out": [1.05, 2.9], "drift_kick": 0.98, "drift_angle": 0.78, "counter": 2.0,
		"sway": [0.0066, 0.0072, 62.0, 6.0, 0.030],
		"exhausts": [Vector3(0.30, 0.41, 1.59)], "flame": [0.085, 0.62],
		"hull": [[Vector3(1.52, 0.72, 3.16), Vector3(0, 0.80, -0.06)], [Vector3(1.24, 0.82, 1.42), Vector3(0, 1.57, 0.22)]],
		"half_width": 0.76, "nose": 1.64, "tail": 1.52, "door": 1.25,
		"plough": 0.88, "knock": 1.0, "brute_kill": 1.0,
		"dial_top": 100.0, "chase": Vector2(5.0, 1.75), "engine_db": 0.0,
		"tank": 40.0, "burn": [0.008, 0.072, 0.09], "trunk": 6, "engine_at": Vector3(0, 0.98, 1.22),
	},
	"pickup_truck": {
		"title": "4X4 PICKUP TRUCK", "seats": 2, "two_wheeled": false,
		"mass": 2250.0, "com": Vector3(0, 0.78, -0.12), "bulk": Vector3(1.9, 1.3, 4.5),
		"wheels": [Vector3(-0.84, 0.45, -1.55), Vector3(0.84, 0.45, -1.55), Vector3(-0.84, 0.45, 1.50), Vector3(0.84, 0.45, 1.50)],
		"track": 1.68, "wheelbase": 3.05,
		"spring": [45500.0, 41000.0], "rest_length": 0.64, "travel": [0.48, 0.50],
		"damper_bump": [2550.0, 2400.0], "damper_rebound": [3700.0, 3450.0], "anti_roll": [6000.0, 3200.0],
		"roll_centre": 0.20, "anti_pitch": -0.04,
		"torque": [[700.0, 400.0], [1600.0, 452.0], [2600.0, 446.0], [3800.0, 376.0], [4800.0, 270.0]],
		"idle": 700.0, "redline": 4700.0, "upshift": 4200.0, "downshift": 2100.0,
		"gears": [3.6, 2.3, 1.66, 1.26, 1.0], "final": 5.9, "drive_rear": 0.5,
		"top_speed": 34.5, "drag": 0.00125, "rolling": 0.28, "soft_drag": 0.030,
		"brake": 25500.0, "brake_front": 0.60, "reverse_speed": 7.0,
		"grip": {"asphalt": 0.74, "dirt": 0.76, "sand": 0.70, "grass": 0.72, "rock": 0.82},
		"slip_peak": 0.12, "drift_grip": 0.42, "power_slide": 0.0,
		"lock": 0.56, "turn": 9.4, "yaw_aid": 3.6, "air_gravity": 1.0, "air_level": 2.4,
		"boost_pull": 5.4, "boost_top": 41.0,
		"steer_in": [4.8, 2.05], "steer_back": 1.7, "drift_in": 5.0, "drift_out": [1.25, 2.7], "drift_kick": 0.50, "drift_angle": 0.66, "counter": 1.8,
		"sway": [0.0072, 0.0056, 54.0, 9.4, 0.024],
		"exhausts": [Vector3(0.66, 0.50, 2.52)], "flame": [0.105, 0.72],
		"hull": [[Vector3(1.80, 0.66, 4.62), Vector3(0, 1.02, 0.02)], [Vector3(1.60, 0.74, 1.40), Vector3(0, 1.70, -0.08)]],
		"half_width": 0.97, "nose": 2.45, "tail": 2.48, "door": 1.48,
		"plough": 0.97, "knock": 1.9, "brute_kill": 0.70,
		"dial_top": 100.0, "chase": Vector2(7.0, 2.25), "engine_db": 2.0,
		"tank": 80.0, "burn": [0.012, 0.120, 0.14], "trunk": 12, "engine_at": Vector3(0, 1.36, -1.75),
	},
	"muscle_car": {
		"title": "MUSCLE CAR", "seats": 2, "two_wheeled": false,
		"mass": 1550.0, "com": Vector3(0, 0.40, 0.03), "bulk": Vector3(1.85, 0.8, 4.2),
		"wheels": [Vector3(-0.80, 0.36, -1.30), Vector3(0.80, 0.36, -1.30), Vector3(-0.80, 0.36, 1.32), Vector3(0.80, 0.36, 1.32)],
		"track": 1.60, "wheelbase": 2.62,
		"spring": [88000.0, 84000.0], "rest_length": 0.26, "travel": [0.16, 0.17],
		"damper_bump": [5800.0, 5600.0], "damper_rebound": [9000.0, 8800.0], "anti_roll": [14500.0, 9200.0],
		"roll_centre": 0.02, "anti_pitch": -0.10,
		"torque": [[800.0, 500.0], [2400.0, 620.0], [4200.0, 655.0], [5800.0, 600.0], [6700.0, 480.0]],
		"idle": 850.0, "redline": 6500.0, "upshift": 6100.0, "downshift": 3400.0,
		"gears": [2.75, 1.95, 1.50, 1.24, 1.08, 0.96], "final": 4.4, "drive_rear": 1.0,
		"top_speed": 54.0, "drag": 0.00150, "rolling": 0.22, "soft_drag": 0.21,
		"brake": 23500.0, "brake_front": 0.62, "reverse_speed": 9.0,
		"grip": {"asphalt": 1.04, "dirt": 0.50, "sand": 0.42, "grass": 0.45, "rock": 0.46},
		"slip_peak": 0.075, "drift_grip": 0.30, "power_slide": 0.62,
		"lock": 0.56, "turn": 15.0, "yaw_aid": 5.0, "air_gravity": 1.0, "air_level": 2.4,
		"boost_pull": 7.8, "boost_top": 60.0,
		"steer_in": [7.2, 2.85], "steer_back": 2.1, "drift_in": 8.6, "drift_out": [0.88, 2.5], "drift_kick": 1.18, "drift_angle": 0.80, "counter": 2.2,
		"sway": [0.0052, 0.0044, 110.0, 12.2, 0.012],
		"exhausts": [Vector3(-0.56, 0.275, 2.27), Vector3(-0.44, 0.275, 2.27), Vector3(0.44, 0.275, 2.27), Vector3(0.56, 0.275, 2.27)], "flame": [0.072, 0.78],
		"hull": [[Vector3(1.80, 0.48, 4.24), Vector3(0, 0.68, 0.0)], [Vector3(1.30, 0.40, 1.70), Vector3(0, 1.10, 0.25)]],
		"half_width": 0.95, "nose": 2.18, "tail": 2.18, "door": 1.45,
		"plough": 0.92, "knock": 1.15, "brute_kill": 0.95,
		"dial_top": 140.0, "chase": Vector2(5.9, 1.45), "engine_db": 2.5,
		"tank": 60.0, "burn": [0.014, 0.150, 0.20], "trunk": 8, "engine_at": Vector3(0, 0.98, -1.45),
	},
	"dirt_bike": {
		"title": "DIRT BIKE", "seats": 1, "two_wheeled": true,
		"mass": 250.0, "com": Vector3(0, 0.62, 0.0), "bulk": Vector3(0.5, 1.0, 1.5),
		"wheels": [Vector3(0, 0.35, -0.74), Vector3(0, 0.33, 0.70)],
		"track": 0.0, "wheelbase": 1.44,
		"spring": [17800.0, 18800.0], "rest_length": 0.48, "travel": [0.38, 0.40],
		"damper_bump": [1250.0, 1350.0], "damper_rebound": [2150.0, 2250.0], "anti_roll": [0.0, 0.0],
		"roll_centre": 0.0, "anti_pitch": 0.34,
		"torque": [[1200.0, 30.0], [4000.0, 42.0], [6500.0, 48.0], [8000.0, 43.0], [8900.0, 32.0]],
		"idle": 1400.0, "redline": 8700.0, "upshift": 8150.0, "downshift": 4700.0,
		"gears": [2.9, 2.08, 1.62, 1.34, 1.15, 1.0], "final": 8.1, "drive_rear": 1.0,
		"top_speed": 37.0, "drag": 0.0024, "rolling": 0.22, "soft_drag": 0.045,
		"brake": 3300.0, "brake_front": 0.55, "reverse_speed": 2.5,
		"grip": {"asphalt": 1.16, "dirt": 1.06, "sand": 0.90, "grass": 1.00, "rock": 1.00},
		"slip_peak": 0.075, "drift_grip": 0.42, "power_slide": 0.0,
		"lock": 0.72, "turn": 15.4, "yaw_aid": 9.0, "air_gravity": 0.80, "air_drop": 1.05, "air_level": 5.0, "pitch_calm": 4.0,
		"boost_pull": 7.4, "boost_top": 45.0, "lean": 0.88,
		"steer_in": [8.5, 4.6], "steer_back": 2.0, "drift_in": 6.4, "drift_out": [1.35, 3.1], "drift_kick": 0.66, "drift_angle": 0.78, "counter": 1.9,
		# A bike really leans and squats, so its body needs no help.
		"sway": [0.0, 0.0, 130.0, 16.0, 0.0],
		"exhausts": [Vector3(0.155, 0.835, 0.862)], "flame": [0.062, 0.50],
		"hull": [[Vector3(0.46, 0.62, 1.90), Vector3(0, 0.86, 0.0)], [Vector3(0.46, 0.55, 0.60), Vector3(0, 1.45, 0.10)]],
		"half_width": 0.36, "nose": 1.09, "tail": 1.06, "door": 0.85,
		"plough": 0.78, "knock": 0.7, "brute_kill": 1.25,
		"dial_top": 100.0, "chase": Vector2(4.0, 1.60), "gaze": -0.27, "engine_db": -1.0,
		"tank": 12.0, "burn": [0.0025, 0.014, 0.018], "trunk": 4, "engine_at": Vector3(0, 0.72, -0.08),
	},
}


const NEW_FEEL := {
	"dune_buggy": {"grip": {"asphalt": 0.99, "dirt": 0.62, "sand": 0.60, "grass": 0.60, "rock": 0.64}, "slip_drive": 0.13, "power_slide": 0.5, "sway": [0.0078, 0.0076, 62.0, 6.4, 0.030]},
	"pickup_truck": {"grip": {"asphalt": 0.84, "dirt": 0.76, "sand": 0.70, "grass": 0.72, "rock": 0.82}, "slip_drive": 0.15, "power_slide": 0.4, "sway": [0.0086, 0.0062, 54.0, 8.4, 0.024]},
	"muscle_car": {"grip": {"asphalt": 1.12, "dirt": 0.50, "sand": 0.42, "grass": 0.45, "rock": 0.46}, "slip_drive": 0.115, "power_slide": 1.0, "sway": [0.0066, 0.0062, 92.0, 9.6, 0.012]},
}


static func known(kind: String) -> bool:
	return PROFILES.has(kind)


static func of(kind: String) -> Dictionary:
	var usual: Dictionary = PROFILES.get(kind, PROFILES[DEFAULT])
	return usual.merged(NEW_FEEL[kind], true) if NewFeel.cars and NEW_FEEL.has(kind) else usual


static func index_of(kind: String) -> int:
	return maxi(0, CLASSES.find(kind))


## The fastest a class goes by itself, boost included.
static func limit_of(kind: String) -> float:
	return float(of(kind)["boost_top"])


## Engine torque at some rpm, read off the curve.
static func torque_at(profile: Dictionary, rpm: float) -> float:
	var curve: Array = profile["torque"]
	if rpm <= curve[0][0]:
		return curve[0][1]
	for i in range(1, curve.size()):
		if rpm <= curve[i][0]:
			return lerpf(curve[i - 1][1], curve[i][1], (rpm - curve[i - 1][0]) / (curve[i][0] - curve[i - 1][0]))
	return curve[-1][1]

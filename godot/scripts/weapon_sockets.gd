extends RefCounted

## Where Gunsmith parts fit on each weapon, measured from its model. Everything is in the
## weapon's own space: metres, X along the barrel, Y up, +Z the ejection-port side.
## godot/tools/check_gunsmith_fit.gd measures every joint against the model again.
##
## slots    which parts of the weapon can be changed
## look     how paint covers it (see weapon_finish.gd)
## own      the paint that parts take on it when no finish is chosen
## scale    part size against life size. Weapons are not all modelled at the same scale
## optics   sights it takes. The first is the one it comes with
## rail     top of the rail: [height, from, to]
## deck     the same, for a weapon with a bare top: [surface height, from, to]. It gets a rail
## seats    where a sight stands along the rail, when the middle is not right for it
## flip     where flip-up sights stand: [rear, front]
## folded   where the weapon's own raised sights fold down when something else is fitted
## muzzle   where a muzzle device screws on: [x, height, barrel radius, body radius, length]
## under    where a grip hangs: [x, height, half width of what it grips, claw height, slope]
## side     where a laser or light sits: "at" is each position along X, then either a flat
##          face [height, z], the underside of a pistol [height], or a tube [height, radius]
## mag      its shape in slices from the top down: [height, back, front, half width],
##          then where the bottom of the well is and how far an extended one reaches
## stock    [front, height of its axis, back, top and bottom of the butt, half width,
##          half height of the block that joins it to the receiver]
## cuts     boxes of the model that a fitted part replaces.
## pistol   held at arm's length, for one without a magazine to tell it by

const RIFLE: Array[String] = ["optic", "muzzle", "underbarrel", "side", "magazine", "stock", "finish"]
const BULLPUP: Array[String] = ["optic", "muzzle", "underbarrel", "side", "magazine", "finish"]
const PISTOL: Array[String] = ["optic", "muzzle", "side", "magazine", "finish"]
## For one that is built round its silencer.
const SILENCED: Array[String] = ["optic", "underbarrel", "side", "magazine", "stock", "finish"]
## For one whose front grip is part of its frame.
const STUBBY: Array[String] = ["optic", "muzzle", "side", "magazine", "finish"]
const SILENCED_LONG: Array[String] = ["optic", "underbarrel", "magazine", "finish"]
const SHOTGUN: Array[String] = ["optic", "muzzle", "side", "finish"]
const MARKSMAN: Array[String] = ["optic", "muzzle", "underbarrel", "magazine", "finish"]
const CROSSBOW: Array[String] = ["optic", "underbarrel", "side", "finish"]
const SUPPORT: Array[String] = ["optic", "muzzle", "underbarrel", "side", "finish"]

## The seat a sight takes when a weapon's table does not name it, and the sight that says whether
## the weapon takes it at all.
const SEAT_LIKE := {"micro": "reflex", "green_dot": "red_dot", "prism": "scope", "lpvo": "scope", "long_range": "marksman", "acog": "scope"}

const GUNS := {
	"m4": {
		"slots": RIFLE, "look": "metal", "scale": 1.0,
		"optics": ["holo", "holo2", "iron", "reflex", "red_dot", "magnifier", "scope", "marksman"],
		"rail": [0.2045, 0.056, 0.480], "seats": {"holo": 0.115, "holo2": 0.115, "scope": 0.105, "marksman": 0.050}, "flip": [0.076, 0.462],
		"muzzle": [0.600, 0.172, 0.0077, 0.0190, 0.150],
		"under": [0.335, 0.1495, 0.0150, 0.0, 0.0],
		"side": {"at": [0.300, 0.360, 0.420, 0.480], "face": [0.1725, 0.0205]},
		"mag": {"slices": [[0.100, 0.107, 0.179, 0.012], [0.050, 0.107, 0.178, 0.012], [0.025, 0.112, 0.185, 0.0115], [0.0, 0.118, 0.191, 0.011], [-0.025, 0.124, 0.200, 0.011], [-0.034, 0.126, 0.203, 0.011]], "well": 0.081, "reach": 0.050},
		"stock": [-0.052, 0.170, -0.268, 0.187, 0.056, 0.017],
		"cuts": {"muzzle": [AABB(Vector3(0.5970, 0.150, -0.02), Vector3(0.08, 0.05, 0.04))], "stock": [AABB(Vector3(-0.28, 0.04, -0.03), Vector3(0.2185, 0.17, 0.06))]},
	},
	"ak": {
		"slots": RIFLE, "look": "wood", "scale": 1.0,
		"optics": ["iron", "reflex", "red_dot", "holo", "holo2", "scope"],
		"deck": [0.0985, -0.045, 0.155], "seats": {"scope": 0.020},
		"muzzle": [0.574, 0.066, 0.0085, 0.0190, 0.150],
		"under": [0.312, 0.0410, 0.0165, 0.012, 0.08],
		"side": {"at": [0.225, 0.265, 0.305, 0.340], "face": [0.0540, 0.0190]},
		"mag": {"slices": [[0.050, 0.070, 0.136, 0.012], [0.025, 0.077, 0.142, 0.012], [0.0, 0.084, 0.148, 0.012], [-0.025, 0.092, 0.158, 0.012], [-0.050, 0.104, 0.174, 0.0125], [-0.075, 0.119, 0.198, 0.013], [-0.100, 0.140, 0.223, 0.013]], "well": 0.023, "reach": 0.042},
		"stock": [-0.072, 0.040, -0.322, 0.036, -0.076, 0.016, 0.0250],
		"cuts": {"stock": [AABB(Vector3(-0.34, -0.085, -0.03), Vector3(0.2605, 0.147, 0.06))]},
	},
	"scar": {
		"slots": RIFLE, "look": "light", "own": "desert", "scale": 1.06,
		"optics": ["iron", "reflex", "red_dot", "holo", "holo2", "magnifier", "scope", "marksman"],
		"rail": [0.2335, 0.020, 0.400], "seats": {"scope": 0.090, "marksman": 0.030, "holo": 0.110, "holo2": 0.110}, "folded": [-0.011, 0.431],
		"muzzle": [0.610, 0.188, 0.0120, 0.0205, 0.155],
		"under": [0.330, 0.1495, 0.0120, 0.007, 0.0],
		"side": {"at": [0.335, 0.357, 0.380], "face": [0.1820, 0.0240]},
		"mag": {"slices": [[0.075, 0.122, 0.203, 0.013], [0.025, 0.122, 0.203, 0.013], [0.012, 0.124, 0.203, 0.013]], "well": 0.081, "reach": 0.048},
		"stock": [-0.038, 0.180, -0.298, 0.195, 0.014, 0.017, 0.0480],
		"cuts": {
			"optic": [AABB(Vector3(-0.036, 0.2340, -0.03), Vector3(0.052, 0.06, 0.06)), AABB(Vector3(0.408, 0.2240, -0.03), Vector3(0.05, 0.06, 0.06))],
			"muzzle": [AABB(Vector3(0.6095, 0.16, -0.03), Vector3(0.09, 0.06, 0.06))],
			"stock": [AABB(Vector3(-0.32, 0.0, -0.03), Vector3(0.2785, 0.24, 0.06))],
		},
	},
	"rattler": {
		"slots": RIFLE, "look": "metal", "scale": 1.0,
		"optics": ["reflex", "iron", "red_dot", "holo", "holo2", "magnifier", "scope"],
		"rail": [0.1815, 0.002, 0.385], "seats": {"reflex": 0.050, "holo": 0.075, "holo2": 0.075, "scope": 0.075}, "flip": [0.020, 0.355],
		"muzzle": [0.404, 0.126, 0.0085, 0.0190, 0.140],
		"under": [0.310, 0.0925, 0.0150, 0.0, 0.0],
		"side": {"at": [0.285, 0.325, 0.362], "face": [0.1330, 0.0240]},
		"mag": {"slices": [[0.050, 0.118, 0.200, 0.012], [0.0, 0.118, 0.200, 0.012], [-0.025, 0.121, 0.203, 0.012], [-0.050, 0.125, 0.207, 0.012], [-0.075, 0.131, 0.214, 0.012], [-0.100, 0.138, 0.221, 0.0125]], "well": 0.027, "reach": 0.042},
		"stock": [-0.094, 0.140, -0.350, 0.160, 0.034, 0.015, 0.0230],
		"cuts": {"muzzle": [AABB(Vector3(0.3895, 0.11, -0.02), Vector3(0.08, 0.035, 0.04))], "stock": [AABB(Vector3(-0.37, 0.0, -0.04), Vector3(0.265, 0.2, 0.08))]},
	},
	"mpx": {
		"slots": RIFLE, "look": "metal", "scale": 1.15,
		"optics": ["red_dot", "iron", "reflex", "holo", "holo2", "magnifier", "scope"],
		"rail": [0.2355, -0.016, 0.388], "seats": {"red_dot": 0.060, "holo": 0.080, "holo2": 0.080, "scope": 0.080}, "flip": [0.004, 0.360],
		"muzzle": [0.410, 0.179, 0.0085, 0.0205, 0.150],
		"under": [0.330, 0.1480, 0.0150, 0.0, 0.0],
		"side": {"at": [0.285, 0.325, 0.365], "face": [0.1850, 0.0230]},
		"mag": {"slices": [[0.050, 0.187, 0.241, 0.012], [0.025, 0.194, 0.249, 0.012], [0.0, 0.203, 0.258, 0.012], [-0.025, 0.212, 0.269, 0.012], [-0.050, 0.220, 0.279, 0.012], [-0.075, 0.229, 0.289, 0.012], [-0.090, 0.235, 0.293, 0.012]], "well": 0.061, "reach": 0.050},
		"stock": [-0.052, 0.193, -0.335, 0.215, 0.066, 0.015, 0.0230],
		"cuts": {"muzzle": [AABB(Vector3(0.3920, 0.16, -0.02), Vector3(0.05, 0.04, 0.04))], "stock": [AABB(Vector3(-0.36, 0.05, -0.04), Vector3(0.298, 0.18, 0.08))]},
	},
	"mp5": {
		"slots": RIFLE, "look": "metal", "scale": 1.0,
		"optics": ["iron", "reflex", "red_dot", "holo", "holo2"],
		"deck": [0.2000, 0.030, 0.165], "seats": {"reflex": 0.085, "red_dot": 0.085, "holo": 0.090, "holo2": 0.090},
		"muzzle": [0.3795, 0.1613, 0.0076, 0.0190, 0.140],
		"under": [0.285, 0.1436, 0.0170, 0.0, 0.0],
		"side": {"at": [0.235, 0.275, 0.315], "face": [0.1620, 0.0225]},
		"mag": {"slices": [[0.075, 0.131, 0.160, 0.0108], [0.050, 0.138, 0.167, 0.0108], [0.025, 0.146, 0.175, 0.0108], [0.000, 0.157, 0.189, 0.0108], [-0.020, 0.167, 0.199, 0.0108], [-0.034, 0.174, 0.207, 0.0108]], "well": 0.105, "reach": 0.040},
		"stock": [-0.112, 0.160, -0.302, 0.180, 0.068, 0.015, 0.0230],
		"cuts": {"muzzle": [AABB(Vector3(0.3798, 0.14, -0.02), Vector3(0.05, 0.04, 0.04))], "stock": [AABB(Vector3(-0.33, 0.04, -0.04), Vector3(0.2175, 0.16, 0.08))]},
	},
	"aug": {
		"slots": BULLPUP, "look": "metal", "scale": 1.0,
		"optics": ["reflex", "iron", "red_dot", "holo", "holo2", "magnifier", "scope"],
		"rail": [0.1887, -0.050, 0.208], "seats": {"reflex": 0.030, "red_dot": 0.040, "holo": 0.050, "holo2": 0.050, "scope": 0.060}, "flip": [-0.035, 0.195],
		"muzzle": [0.3560, 0.1457, 0.0082, 0.0190, 0.140],
		"under": [0.290, 0.1130, 0.0120, 0.0, 0.0],
		"side": {"at": [0.225, 0.262], "face": [0.1457, 0.0205]},
		"mag": {"slices": [[0.080, -0.142, -0.079, 0.0128], [0.055, -0.139, -0.078, 0.0128], [0.032, -0.137, -0.077, 0.0128]], "well": 0.056, "reach": 0.045},
		"cuts": {"muzzle": [AABB(Vector3(0.3562, 0.12, -0.02), Vector3(0.06, 0.05, 0.04))]},
	},
	"tavor": {
		"slots": BULLPUP, "look": "metal", "scale": 1.20,
		"optics": ["reflex", "iron", "red_dot", "holo", "holo2", "magnifier", "scope"],
		"rail": [0.1795, -0.140, 0.330], "seats": {"reflex": 0.030, "red_dot": 0.040, "holo": 0.060, "holo2": 0.060, "scope": 0.060}, "flip": [-0.110, 0.300],
		"muzzle": [0.4160, 0.1130, 0.0081, 0.0220, 0.165],
		"under": [0.255, 0.0655, 0.0106, 0.0, 0.0],
		"side": {"at": [0.215, 0.265, 0.315], "face": [0.1240, 0.0240]},
		"mag": {"slices": [[0.002, -0.193, -0.108, 0.0127], [-0.025, -0.190, -0.105, 0.0127], [-0.050, -0.186, -0.099, 0.0127], [-0.075, -0.181, -0.092, 0.0127], [-0.095, -0.176, -0.086, 0.0127]], "well": 0.004, "reach": 0.060},
		"cuts": {"muzzle": [AABB(Vector3(0.4158, 0.09, -0.02), Vector3(0.08, 0.05, 0.04))]},
	},
	"mp7": {
		"slots": BULLPUP, "look": "metal", "scale": 1.0,
		"optics": ["reflex", "iron", "red_dot", "holo", "holo2", "scope"],
		"rail": [0.1253, -0.108, 0.182], "seats": {"reflex": 0.005, "red_dot": 0.010, "holo": 0.020, "holo2": 0.020, "scope": 0.030}, "flip": [-0.0840, 0.1600], "folded": [-0.0840, 0.1600],
		"muzzle": [0.2324, 0.0764, 0.0079, 0.0190, 0.140],
		"under": [0.140, 0.0560, 0.0170, 0.0, 0.0],
		"side": {"at": [0.130, 0.165], "face": [0.0714, 0.0306]},
		"mag": {"slices": [[-0.050, -0.016, 0.027, 0.0122], [-0.070, -0.014, 0.029, 0.0122], [-0.090, -0.011, 0.033, 0.0125], [-0.110, -0.007, 0.038, 0.0122]], "well": -0.049, "reach": 0.050},
		"cuts": {
			"muzzle": [AABB(Vector3(0.2322, 0.06, -0.02), Vector3(0.05, 0.04, 0.04))],
			"underbarrel": [AABB(Vector3(0.0800, 0.02, -0.02), Vector3(0.11, 0.0368, 0.04))],
		},
	},
	"ruger22": {
		"slots": MARKSMAN, "look": "wood", "scale": 1.0,
		"optics": ["iron", "reflex", "red_dot", "holo", "holo2", "scope", "marksman"],
		"rail": [0.0800, 0.045, 0.186], "seats": {"scope": 0.115, "marksman": 0.030},
		"muzzle": [0.6010, 0.0520, 0.0076, 0.0180, 0.150],
		"under": [0.285, -0.0070, 0.0120, 0.0, 0.070],
		"mag": {"slices": [[-0.006, 0.100, 0.141, 0.0131], [-0.015, 0.100, 0.141, 0.0135]], "well": -0.013, "reach": 0.045},
		"cuts": {},
	},
	"mini14": {
		"slots": MARKSMAN, "look": "wood", "scale": 1.0,
		"optics": ["iron", "reflex", "red_dot", "holo", "holo2", "scope", "marksman"],
		"rail": [0.0830, 0.030, 0.206], "seats": {"reflex": 0.188, "red_dot": 0.186, "holo": 0.180, "holo2": 0.180, "scope": 0.118, "marksman": 0.030},
		"muzzle": [0.5990, 0.0520, 0.0100, 0.0195, 0.155],
		"under": [0.285, -0.0070, 0.0120, 0.0, 0.070],
		"mag": {"slices": [[-0.015, 0.080, 0.141, 0.0115], [-0.040, 0.082, 0.142, 0.0115], [-0.065, 0.084, 0.146, 0.0115], [-0.090, 0.088, 0.150, 0.0115], [-0.108, 0.091, 0.154, 0.0115]], "well": -0.014, "reach": 0.045},
		"cuts": {"muzzle": [AABB(Vector3(0.5978, 0.03, -0.02), Vector3(0.08, 0.05, 0.04))]},
	},
	"honeybadger": {
		"slots": SILENCED, "look": "light", "own": "desert", "scale": 1.0,
		"optics": ["reflex", "iron", "red_dot", "holo", "holo2", "magnifier", "scope"],
		"rail": [0.2045, 0.056, 0.288], "seats": {"reflex": 0.090, "red_dot": 0.095, "holo": 0.115, "holo2": 0.115, "scope": 0.105}, "flip": [0.072, 0.272],
		"under": [0.300, 0.1475, 0.0125, 0.0, 0.0],
		"side": {"at": [0.252, 0.300], "face": [0.1725, 0.0215]},
		"mag": {"slices": [[0.065, 0.105, 0.181, 0.0115], [0.040, 0.108, 0.184, 0.0115], [0.015, 0.113, 0.188, 0.0115], [-0.010, 0.120, 0.196, 0.0115], [-0.024, 0.125, 0.201, 0.0115]], "well": 0.081, "reach": 0.048},
		"stock": [-0.052, 0.170, -0.268, 0.190, 0.084, 0.017],
		"cuts": {"stock": [AABB(Vector3(-0.28, 0.07, -0.03), Vector3(0.2185, 0.13, 0.06))]},
	},
	"galil": {
		"slots": RIFLE, "look": "metal", "scale": 1.0,
		"optics": ["iron", "reflex", "red_dot", "holo", "holo2", "magnifier", "scope"],
		"rail": [0.1140, -0.074, 0.188], "seats": {"reflex": 0.060, "red_dot": 0.060, "holo": 0.070, "holo2": 0.070, "scope": 0.075},
		"muzzle": [0.5100, 0.0655, 0.0080, 0.0190, 0.150],
		"under": [0.315, 0.0270, 0.0150, 0.0, 0.0],
		"side": {"at": [0.245, 0.300, 0.355], "face": [0.0665, 0.0290]},
		"mag": {"slices": [[0.010, 0.081, 0.143, 0.0120], [-0.015, 0.085, 0.148, 0.0120], [-0.040, 0.092, 0.157, 0.0120], [-0.065, 0.102, 0.170, 0.0120], [-0.085, 0.112, 0.186, 0.0120], [-0.098, 0.120, 0.201, 0.0135]], "well": 0.016, "reach": 0.042},
		"stock": [-0.104, 0.058, -0.322, 0.076, -0.056, 0.016, 0.0220],
		"cuts": {"optic": [AABB(Vector3(-0.080, 0.1142, -0.03), Vector3(0.036, 0.05, 0.06))], "muzzle": [AABB(Vector3(0.5075, 0.045, -0.02), Vector3(0.08, 0.05, 0.04))], "stock": [AABB(Vector3(-0.34, -0.07, -0.03), Vector3(0.2355, 0.17, 0.06))]},
	},
	"mp9": {
		"slots": STUBBY, "look": "metal", "scale": 1.0,
		"optics": ["iron", "reflex", "red_dot", "holo", "holo2"],
		"rail": [0.1130, -0.076, 0.160], "seats": {"reflex": 0.020, "red_dot": 0.025, "holo": 0.035, "holo2": 0.035},
		"muzzle": [0.2140, 0.0760, 0.0086, 0.0190, 0.135],
		"side": {"at": [0.125, 0.150], "face": [0.0500, 0.0220]},
		"mag": {"slices": [[-0.095, -0.044, 0.007, 0.0127], [-0.120, -0.044, 0.007, 0.0127], [-0.150, -0.044, 0.007, 0.0127], [-0.180, -0.044, 0.007, 0.0127]], "well": -0.089, "reach": 0.050},
		"cuts": {"optic": [AABB(Vector3(-0.082, 0.1132, -0.03), Vector3(0.036, 0.05, 0.06)), AABB(Vector3(0.128, 0.1132, -0.03), Vector3(0.026, 0.05, 0.06))], "muzzle": [AABB(Vector3(0.2135, 0.05, -0.02), Vector3(0.05, 0.05, 0.04))]},
	},
	"mcx_spear": {
		"slots": RIFLE, "look": "light", "own": "desert", "scale": 1.0,
		"optics": ["holo", "iron", "reflex", "red_dot", "holo2", "magnifier", "scope", "marksman"],
		"rail": [0.2045, 0.030, 0.428], "seats": {"reflex": 0.090, "red_dot": 0.095, "holo": 0.100, "holo2": 0.110, "scope": 0.095, "marksman": 0.030}, "flip": [-0.004, 0.436],
		"muzzle": [0.5895, 0.1720, 0.0092, 0.0200, 0.160],
		"under": [0.335, 0.1465, 0.0125, 0.0, 0.0],
		"side": {"at": [0.303, 0.348, 0.393], "face": [0.1720, 0.0210]},
		"mag": {"slices": [[0.065, 0.104, 0.184, 0.0131], [0.040, 0.105, 0.187, 0.0131], [0.020, 0.108, 0.191, 0.0131], [0.008, 0.110, 0.196, 0.0146]], "well": 0.081, "reach": 0.050},
		"stock": [-0.070, 0.170, -0.276, 0.190, 0.066, 0.017],
		"cuts": {"muzzle": [AABB(Vector3(0.5590, 0.15, -0.02), Vector3(0.10, 0.05, 0.04))], "stock": [AABB(Vector3(-0.29, 0.05, -0.03), Vector3(0.2155, 0.17, 0.06))]},
	},
	"vss": {
		"slots": SILENCED_LONG, "look": "metal", "scale": 1.0,
		"optics": ["scope", "iron", "reflex", "red_dot", "holo", "holo2", "marksman"],
		"rail": [0.1110, -0.056, 0.146], "seats": {"reflex": 0.030, "red_dot": 0.030, "holo": 0.030, "holo2": 0.030, "scope": 0.040, "marksman": 0.010}, "flip": [-0.050, 0.138],
		"under": [0.250, 0.0316, 0.0150, 0.0, 0.0],
		"mag": {"slices": [[0.005, 0.063, 0.126, 0.0120], [-0.015, 0.065, 0.128, 0.0120], [-0.035, 0.068, 0.132, 0.0120], [-0.045, 0.070, 0.137, 0.0135]], "well": 0.012, "reach": 0.050},
		"cuts": {},
	},
	"ksg": {
		"slots": SHOTGUN, "look": "metal", "scale": 1.10,
		"optics": ["reflex", "iron", "red_dot", "holo", "holo2", "scope"],
		"rail": [0.1560, -0.140, 0.250], "seats": {"reflex": 0.010, "red_dot": 0.015, "holo": 0.030, "holo2": 0.030, "scope": 0.030}, "flip": [-0.088, 0.216],
		"muzzle": [0.3540, 0.1180, 0.0124, 0.0210, 0.160],
		"side": {"at": [0.198, 0.234, 0.270], "face": [0.1165, 0.0235]},
		"cuts": {"muzzle": [AABB(Vector3(0.3538, 0.1030, -0.02), Vector3(0.03, 0.03, 0.04))]},
	},
	"uzi": {
		"slots": RIFLE, "look": "metal", "scale": 1.12,
		"optics": ["iron", "reflex", "red_dot", "holo", "holo2"],
		"deck": [0.1960, -0.135, 0.125], "seats": {"reflex": -0.040, "red_dot": -0.040, "holo": -0.030, "holo2": -0.030},
		"muzzle": [0.430, 0.141, 0.0120, 0.0205, 0.150],
		"under": [0.215, 0.0955, 0.0200, 0.0, 0.0],
		"side": {"at": [0.165, 0.205, 0.245], "face": [0.1280, 0.0245]},
		"mag": {"slices": [[-0.030, -0.019, 0.027, 0.013], [-0.050, -0.019, 0.027, 0.013], [-0.100, -0.019, 0.027, 0.013]], "well": -0.049, "reach": 0.060},
		"stock": [-0.090, 0.084, -0.262, 0.094, -0.040, 0.016, 0.0145],
		"cuts": {"stock": [AABB(Vector3(-0.28, -0.06, -0.03), Vector3(0.1955, 0.1585, 0.06))]},
	},
	"glock": {
		"slots": PISTOL, "look": "frame", "scale": 1.55,
		"optics": ["iron", "reflex"],
		"rail": [0.2095, -0.030, 0.090], "seats": {"reflex": 0.012}, "slide": true,
		"muzzle": [0.349, 0.183, 0.0150, 0.0285, 0.215],
		"side": {"at": [0.292], "below": [0.1235]},
		"mag": {"slices": [[-0.070, -0.074, 0.017, 0.025], [-0.082, -0.078, 0.016, 0.026]], "well": -0.080, "reach": 0.060},
		"cuts": {},
	},
	"m18": {
		"slots": PISTOL, "look": "frame", "own": "desert", "scale": 1.55,
		"optics": ["iron", "reflex"],
		"rail": [0.2042, -0.040, 0.056], "seats": {"reflex": 0.008}, "slide": true,
		"muzzle": [0.2935, 0.1790, 0.0144, 0.0285, 0.215],
		"side": {"at": [0.235], "below": [0.1060]},
		"mag": {"slices": [[-0.095, -0.095, -0.012, 0.0207], [-0.120, -0.101, -0.018, 0.0207]], "well": -0.094, "reach": 0.060},
		"cuts": {},
	},
	"m1911": {
		"slots": PISTOL, "look": "wood", "scale": 1.55,
		"optics": ["iron", "reflex"],
		"rail": [0.2030, -0.044, 0.060], "seats": {"reflex": 0.008}, "slide": true,
		"muzzle": [0.2960, 0.1780, 0.0160, 0.0285, 0.215],
		"side": {"at": [0.165], "below": [0.1160]},
		"mag": {"slices": [[-0.065, -0.118, -0.034, 0.0190], [-0.072, -0.119, -0.036, 0.0190]], "well": -0.064, "reach": 0.055},
		"cuts": {},
	},
	"staccato": {
		"slots": PISTOL, "look": "frame", "scale": 1.55,
		"optics": ["iron", "reflex"],
		"rail": [0.2045, -0.042, 0.050], "seats": {"reflex": 0.004}, "slide": true,
		"muzzle": [0.2905, 0.1780, 0.0150, 0.0285, 0.215],
		"side": {"at": [0.220], "below": [0.1180]},
		"mag": {"slices": [[-0.086, -0.128, -0.025, 0.0210], [-0.100, -0.130, -0.027, 0.0210]], "well": -0.085, "reach": 0.055},
		"cuts": {},
	},
	"deagle": {
		"slots": PISTOL, "look": "metal", "scale": 1.55,
		"optics": ["iron", "reflex", "red_dot"],
		"rail": [0.2465, 0.212, 0.360], "seats": {"reflex": 0.268, "red_dot": 0.268},
		"muzzle": [0.424, 0.212, 0.0150, 0.0300, 0.215],
		"side": {"at": [0.310], "below": [0.1520]},
		"mag": {"slices": [[-0.072, -0.051, 0.054, 0.024], [-0.084, -0.052, 0.063, 0.026]], "well": -0.080, "reach": 0.050},
		"cuts": {},
	},
	"mossberg": {
		"slots": SHOTGUN, "look": "metal", "scale": 1.10,
		"optics": ["factory", "reflex", "red_dot", "holo", "holo2"],
		"deck": [0.0720, 0.078, 0.200], "seats": {"holo": 0.138, "holo2": 0.138},
		"muzzle": [0.7385, 0.053, 0.0130, 0.0210, 0.160],
		"side": {"at": [0.700], "tube": [0.0180, 0.0144]},
		"cuts": {"optic": [AABB(Vector3(0.022, 0.0715, -0.03), Vector3(0.054, 0.03, 0.06))]},
	},
	"mac1014": {
		"slots": SHOTGUN, "look": "light", "scale": 1.10,
		"optics": ["iron", "reflex", "red_dot", "holo", "holo2", "scope"],
		"rail": [0.1625, 0.124, 0.290], "seats": {"scope": 0.155},
		"muzzle": [0.8200, 0.128, 0.0127, 0.0210, 0.160],
		"side": {"at": [0.590, 0.655, 0.710], "tube": [0.0910, 0.0153]},
		"cuts": {},
	},
	"spas12": {
		"slots": SHOTGUN, "look": "metal", "scale": 1.10,
		"optics": ["iron", "reflex", "red_dot", "holo", "holo2"],
		"deck": [0.1520, 0.110, 0.280],
		"muzzle": [0.8080, 0.128, 0.0130, 0.0215, 0.160],
		"side": {"at": [0.560, 0.605, 0.645], "tube": [0.0890, 0.0151]},
		"cuts": {},
	},
	"sawed_off": {
		"slots": SHOTGUN, "look": "wood", "scale": 1.20,
		"optics": ["iron", "reflex", "red_dot", "holo", "holo2"],
		"deck": [0.0735, 0.152, 0.300],
		"muzzle": [0.6670, 0.0655, 0.0140, 0.0230, 0.160],
		"side": {"at": [0.632], "tube": [0.0305, 0.0172]},
		"cuts": {"muzzle": [AABB(Vector3(0.6665, 0.04, -0.03), Vector3(0.02, 0.05, 0.06))]},
	},
	"svch": {
		"slots": MARKSMAN, "look": "metal", "scale": 1.0,
		"optics": ["iron", "reflex", "red_dot", "holo", "holo2", "scope", "marksman"],
		"rail": [0.1270, 0.024, 0.385], "seats": {"holo": 0.095, "holo2": 0.095, "reflex": 0.080, "red_dot": 0.080, "scope": 0.080, "marksman": 0.010}, "folded": [0.000, 0.402],
		"muzzle": [0.7395, 0.099, 0.0100, 0.0195, 0.170],
		"under": [0.290, 0.0715, 0.0120, 0.0, 0.033],
		"mag": {"slices": [[0.050, 0.091, 0.159, 0.013], [0.025, 0.091, 0.159, 0.013], [0.012, 0.096, 0.163, 0.013]], "well": 0.051, "reach": 0.046},
		"cuts": {
			"optic": [AABB(Vector3(-0.030, 0.1275, -0.03), Vector3(0.050, 0.06, 0.06)), AABB(Vector3(0.390, 0.1275, -0.03), Vector3(0.03, 0.06, 0.06))],
			"muzzle": [AABB(Vector3(0.7270, 0.08, -0.02), Vector3(0.08, 0.035, 0.04))],
		},
	},
	"lever3030": {
		"slots": SHOTGUN, "look": "wood", "scale": 1.0,
		"optics": ["iron", "reflex", "red_dot", "holo", "holo2", "scope"],
		"deck": [0.0770, 0.046, 0.168], "seats": {"scope": 0.105},
		"muzzle": [0.6580, 0.0560, 0.0084, 0.0190, 0.160],
		"side": {"at": [0.470, 0.525, 0.575], "tube": [0.0330, 0.0092]},
		"cuts": {},
	},
	"bolt": {
		"slots": MARKSMAN, "look": "wood", "scale": 1.0,
		"optics": ["scope", "reflex", "red_dot", "holo", "holo2", "marksman"],
		"rail": [0.0835, 0.056, 0.210], "seats": {"scope": 0.135, "holo": 0.115, "holo2": 0.115, "marksman": 0.010},
		"muzzle": [0.700, 0.053, 0.0120, 0.0195, 0.170],
		"under": [0.250, 0.0070, 0.0120, 0.0, 0.037],
		"mag": {"slices": [[0.000, 0.085, 0.160, 0.0125], [-0.030, 0.085, 0.160, 0.0125]], "well": -0.004, "reach": 0.030, "box": true},
		"cuts": {"muzzle": [AABB(Vector3(0.6995, 0.03, -0.02), Vector3(0.08, 0.05, 0.04))]},
	},
	"cal50": {
		"slots": MARKSMAN, "look": "metal", "scale": 1.04,
		"optics": ["factory", "red_dot", "holo", "holo2", "marksman"],
		"rail": [0.1350, 0.030, 0.285], "seats": {"holo": 0.120, "holo2": 0.120, "red_dot": 0.110, "marksman": 0.010},
		"muzzle": [0.8400, 0.101, 0.0135, 0.0260, 0.200],
		"under": [0.272, 0.0452, 0.0150, 0.0, 0.0],
		"mag": {"slices": [[0.025, 0.090, 0.207, 0.017], [-0.013, 0.090, 0.207, 0.017], [-0.025, 0.090, 0.208, 0.019]], "well": 0.018, "reach": 0.045},
		"cuts": {
			"optic": [AABB(Vector3(-0.036, 0.1355, -0.05), Vector3(0.300, 0.09, 0.10)), AABB(Vector3(0.055, 0.1250, 0.0112), Vector3(0.130, 0.09, 0.05)), AABB(Vector3(0.055, 0.1250, -0.0612), Vector3(0.130, 0.09, 0.05))],
			"muzzle": [AABB(Vector3(0.8310, 0.07, -0.04), Vector3(0.13, 0.06, 0.08))],
		},
	},
	"lmg_tan": {
		"slots": SUPPORT, "look": "light", "scale": 1.08,
		"optics": ["iron", "reflex", "red_dot", "holo", "holo2", "magnifier", "scope", "marksman"],
		"rail": [0.2085, 0.022, 0.500], "seats": {"holo": 0.110, "holo2": 0.110, "scope": 0.100, "marksman": 0.040}, "folded": [-0.010, 0.535],
		"muzzle": [0.7600, 0.143, 0.0110, 0.0215, 0.165],
		"under": [0.357, 0.0740, 0.0110, 0.006, 0.0],
		"side": {"at": [0.415, 0.465, 0.515], "face": [0.1030, 0.0275]},
		"cuts": {
			"optic": [AABB(Vector3(-0.036, 0.2090, -0.03), Vector3(0.052, 0.06, 0.06)), AABB(Vector3(0.509, 0.2090, -0.03), Vector3(0.052, 0.06, 0.06))],
			"muzzle": [AABB(Vector3(0.7575, 0.12, -0.02), Vector3(0.10, 0.05, 0.04))],
		},
	},
	"revolver": {
		"slots": SHOTGUN, "look": "metal", "scale": 0.80, "pistol": true,
		"optics": ["iron", "reflex", "red_dot"],
		"deck": [0.0975, 0.0150, 0.0800],
		"muzzle": [0.1920, 0.0800, 0.0095, 0.0165, 0.120],
		"side": {"at": [0.1450], "below": [0.0500]},
		"cuts": {},
	},
	"crossbow": {
		"slots": CROSSBOW, "look": "metal", "scale": 1.0,
		"optics": ["iron", "reflex", "red_dot", "holo", "holo2", "scope"],
		"rail": [0.1400, -0.0640, 0.0960],
		"under": [0.3400, 0.0440, 0.0150, 0.0, 0.0],
		"side": {"at": [0.2140, 0.2980, 0.3500], "face": [0.0640, 0.0185]},
		"cuts": {"optic": [AABB(Vector3(-0.0620, 0.1403, -0.02), Vector3(0.04, 0.05, 0.04)), AABB(Vector3(0.4400, 0.1105, -0.02), Vector3(0.03, 0.08, 0.04))]},
	},
}


static func has(kind: String) -> bool:
	return GUNS.has(kind)


static func of(kind: String) -> Dictionary:
	return GUNS.get(kind, {})


## The rail a sight stands on: [height of its teeth, from, to].
static func rail(kind: String) -> Array:
	var gun := of(kind)
	if gun.has("rail"):
		return gun["rail"]
	var deck: Array = gun["deck"]
	return [float(deck[0]) + 0.0095 * float(gun["scale"]), deck[1], deck[2]]


## The point on the rail a sight stands over.
static func seat(kind: String, optic: String) -> Vector2:
	var line := rail(kind)
	var seats: Dictionary = of(kind).get("seats", {})
	if not seats.has(optic):
		optic = SEAT_LIKE.get(optic, optic)
	return Vector2(float(seats.get(optic, (float(line[1]) + float(line[2])) * 0.5)), float(line[0]))

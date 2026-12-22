extends RefCounted
class_name Weapons

# Per-gun combat numbers. Fire modes, cyclic rates, magazines, and kick.

const ORDER: Array[String] = [
	"", "ak", "m4", "scar", "tavor", "rattler", "uzi", "rpg", "glock", "mpx", "m18",
	"hti", "m99", "xm500", "svch", "ballista", "bolt", "lmg_tan", "lmg_black",
	"mossberg", "gauge12", "mac1014", "sawed_off", "chainsaw", "deagle", "cal50",
	"deagle_silver", "bolt_tan", "cal50_tan",
]


## Visual contacts for the Glock reload, shared by the pose and sound.
const GLOCK_MAG_OUT := 0.19
const GLOCK_MAG_SEATED := 0.81


static func spec(kind: String) -> Dictionary:
	if DEFS.has(kind):
		return DEFS[kind]
	return {}


static func cycle_time(kind: String) -> float:
	var gun: Dictionary = spec(kind)
	if gun.is_empty():
		return 0.16
	if gun.has("cycle"):
		return float(gun["cycle"])
	var rpm := float(gun.get("rpm", 600.0))
	return 60.0 / maxf(rpm, 1.0)


const DEFS := {
	"ak": {
		"label": "AK-47", "mode": "auto", "rpm": 600.0, "damage": 1.05, "range": 64.0,
		"aim": 0.70, "mag": 30, "reserve": 90, "reload": 2.45, "recoil": 0.042,
		"recover": 7.2, "kick": 0.13, "sound": "rifle", "pellets": 1, "spread": 0.014,
		"casing": true, "flash": 0.14,
	},
	"m4": {
		"label": "M4", "mode": "auto", "rpm": 800.0, "damage": 0.95, "range": 66.0,
		"aim": 0.68, "mag": 30, "reserve": 90, "reload": 2.25, "recoil": 0.032,
		"recover": 8.0, "kick": 0.11, "sound": "rifle", "pellets": 1, "spread": 0.011,
		"casing": true, "flash": 0.13,
	},
	"scar": {
		"label": "SCAR", "mode": "auto", "rpm": 625.0, "damage": 1.20, "range": 70.0,
		"aim": 0.66, "mag": 20, "reserve": 80, "reload": 2.50, "recoil": 0.046,
		"recover": 6.8, "kick": 0.14, "sound": "rifle", "pellets": 1, "spread": 0.012,
		"casing": true, "flash": 0.14,
	},
	"tavor": {
		"label": "TAVOR", "mode": "auto", "rpm": 750.0, "damage": 0.95, "range": 62.0,
		"aim": 0.68, "mag": 30, "reserve": 90, "reload": 2.35, "recoil": 0.034,
		"recover": 7.8, "kick": 0.11, "sound": "rifle", "pellets": 1, "spread": 0.012,
		"casing": true, "flash": 0.13,
	},
	"rattler": {
		"label": "RATTLER", "mode": "auto", "rpm": 850.0, "damage": 0.82, "range": 48.0,
		"aim": 0.72, "mag": 30, "reserve": 90, "reload": 2.20, "recoil": 0.030,
		"recover": 8.4, "kick": 0.10, "sound": "rifle", "pellets": 1, "spread": 0.016,
		"casing": true, "flash": 0.13,
	},
	"uzi": {
		"label": "UZI", "mode": "auto", "rpm": 600.0, "damage": 0.48, "range": 36.0,
		"aim": 0.78, "mag": 32, "reserve": 96, "reload": 2.05, "recoil": 0.024,
		"recover": 9.0, "kick": 0.08, "sound": "smg", "pellets": 1, "spread": 0.022,
		"casing": true, "flash": 0.12,
	},
	"mpx": {
		"label": "MPX", "mode": "auto", "rpm": 850.0, "damage": 0.50, "range": 38.0,
		"aim": 0.76, "mag": 30, "reserve": 90, "reload": 2.00, "recoil": 0.022,
		"recover": 9.2, "kick": 0.08, "sound": "smg", "pellets": 1, "spread": 0.020,
		"casing": true, "flash": 0.12,
	},
	"lmg_tan": {
		"label": "TAN LMG", "mode": "auto", "rpm": 750.0, "damage": 1.00, "range": 72.0,
		"aim": 0.74, "mag": 100, "reserve": 200, "reload": 5.20, "recoil": 0.040,
		"recover": 6.4, "kick": 0.15, "sound": "rifle", "pellets": 1, "spread": 0.018,
		"casing": true, "flash": 0.14,
	},
	"lmg_black": {
		"label": "BLACK LMG", "mode": "auto", "rpm": 650.0, "damage": 1.08, "range": 74.0,
		"aim": 0.74, "mag": 150, "reserve": 150, "reload": 5.60, "recoil": 0.044,
		"recover": 6.2, "kick": 0.16, "sound": "rifle", "pellets": 1, "spread": 0.017,
		"casing": true, "flash": 0.14,
	},
	"glock": {
		"label": "GLOCK", "mode": "semi", "cycle": 0.15, "damage": 0.62, "range": 32.0,
		"aim": 0.74, "mag": 17, "reserve": 51, "reload": 1.45, "recoil": 0.022,
		"recover": 10.0, "kick": 0.07, "sound": "pistol", "pellets": 1, "spread": 0.016,
		"casing": true, "flash": 0.12,
	},
	"m18": {
		"label": "M18", "mode": "semi", "cycle": 0.16, "damage": 0.60, "range": 32.0,
		"aim": 0.74, "mag": 17, "reserve": 51, "reload": 1.50, "recoil": 0.021,
		"recover": 10.0, "kick": 0.07, "sound": "pistol", "pellets": 1, "spread": 0.016,
		"casing": true, "flash": 0.12,
	},
	"deagle": {
		"label": "DESERT EAGLE", "mode": "semi", "cycle": 0.28, "damage": 1.55, "range": 40.0,
		"aim": 0.70, "mag": 7, "reserve": 28, "reload": 1.85, "recoil": 0.055,
		"recover": 6.5, "kick": 0.16, "sound": "pistol_heavy", "pellets": 1, "spread": 0.014,
		"casing": true, "flash": 0.13,
	},
	"deagle_silver": {
		"label": "SILVER DEAGLE", "mode": "semi", "cycle": 0.32, "damage": 1.80, "range": 44.0,
		"aim": 0.70, "mag": 7, "reserve": 28, "reload": 1.95, "recoil": 0.062,
		"recover": 6.2, "kick": 0.18, "sound": "pistol_heavy", "pellets": 1, "spread": 0.012,
		"casing": true, "flash": 0.14,
	},
	"svch": {
		"label": "SVCH", "mode": "semi", "cycle": 0.22, "damage": 2.15, "range": 110.0,
		"aim": 0.52, "mag": 10, "reserve": 40, "reload": 2.70, "recoil": 0.058,
		"recover": 6.0, "kick": 0.17, "sound": "rifle", "pellets": 1, "spread": 0.006,
		"casing": true, "flash": 0.14,
	},
	"hti": {
		"label": "HTI", "mode": "bolt", "cycle": 1.45, "damage": 4.20, "range": 170.0,
		"aim": 0.46, "mag": 5, "reserve": 20, "reload": 3.40, "recoil": 0.095,
		"recover": 4.4, "kick": 0.24, "sound": "boom", "pellets": 1, "spread": 0.004,
		"casing": true, "flash": 0.16,
	},
	"m99": {
		"label": "M99", "mode": "bolt", "cycle": 1.70, "damage": 4.50, "range": 180.0,
		"aim": 0.44, "mag": 1, "reserve": 12, "reload": 3.10, "recoil": 0.105,
		"recover": 4.2, "kick": 0.26, "sound": "boom", "pellets": 1, "spread": 0.003,
		"casing": true, "flash": 0.16,
	},
	"xm500": {
		"label": "XM500", "mode": "bolt", "cycle": 1.50, "damage": 4.30, "range": 175.0,
		"aim": 0.46, "mag": 5, "reserve": 20, "reload": 3.50, "recoil": 0.098,
		"recover": 4.3, "kick": 0.24, "sound": "boom", "pellets": 1, "spread": 0.004,
		"casing": true, "flash": 0.16,
	},
	"ballista": {
		"label": "BALLISTA", "mode": "bolt", "cycle": 1.25, "damage": 3.20, "range": 150.0,
		"aim": 0.48, "mag": 7, "reserve": 28, "reload": 3.00, "recoil": 0.078,
		"recover": 4.8, "kick": 0.20, "sound": "boom", "pellets": 1, "spread": 0.004,
		"casing": true, "flash": 0.15,
	},
	"bolt": {
		"label": "BOLT ACTION", "mode": "bolt", "cycle": 1.35, "damage": 3.10, "range": 140.0,
		"aim": 0.50, "mag": 5, "reserve": 25, "reload": 3.20, "recoil": 0.074,
		"recover": 5.0, "kick": 0.19, "sound": "boom", "pellets": 1, "spread": 0.005,
		"casing": true, "flash": 0.15,
	},
	"cal50": {
		"label": ".50 CAL", "mode": "semi", "cycle": 0.36, "damage": 4.60, "range": 185.0,
		"aim": 0.44, "mag": 10, "reserve": 40, "reload": 3.20, "recoil": 0.110,
		"recover": 4.0, "kick": 0.27, "sound": "boom", "pellets": 1, "spread": 0.003,
		"casing": true, "flash": 0.16,
	},
	"bolt_tan": {
		"label": "TAN SNIPER", "mode": "bolt", "cycle": 1.40, "damage": 3.90, "range": 165.0,
		"aim": 0.46, "mag": 6, "reserve": 24, "reload": 3.20, "recoil": 0.090,
		"recover": 4.5, "kick": 0.22, "sound": "boom", "pellets": 1, "spread": 0.003,
		"casing": true, "flash": 0.16,
	},
	"cal50_tan": {
		"label": "TAN .50 CAL", "mode": "semi", "cycle": 0.34, "damage": 4.30, "range": 180.0,
		"aim": 0.44, "mag": 10, "reserve": 40, "reload": 3.00, "recoil": 0.098,
		"recover": 4.2, "kick": 0.25, "sound": "boom", "pellets": 1, "spread": 0.003,
		"casing": true, "flash": 0.16,
	},
	"mossberg": {
		"label": "MOSSBERG", "mode": "pump", "cycle": 0.88, "damage": 0.52, "range": 20.0,
		"aim": 0.95, "mag": 6, "reserve": 24, "reload": 4.20, "recoil": 0.088,
		"recover": 4.6, "kick": 0.22, "sound": "boom", "pellets": 8, "spread": 0.055,
		"casing": true, "flash": 0.15, "falloff": 8.0,
	},
	"gauge12": {
		"label": "12 GAUGE", "mode": "pump", "cycle": 0.92, "damage": 0.50, "range": 19.0,
		"aim": 0.95, "mag": 5, "reserve": 20, "reload": 4.00, "recoil": 0.090,
		"recover": 4.5, "kick": 0.22, "sound": "boom", "pellets": 8, "spread": 0.058,
		"casing": true, "flash": 0.15, "falloff": 7.5,
	},
	"mac1014": {
		"label": "MAC 1014", "mode": "semi", "cycle": 0.28, "damage": 0.50, "range": 21.0,
		"aim": 0.95, "mag": 7, "reserve": 28, "reload": 4.40, "recoil": 0.084,
		"recover": 4.8, "kick": 0.21, "sound": "boom", "pellets": 9, "spread": 0.052,
		"casing": true, "flash": 0.14, "falloff": 8.5,
	},
	"sawed_off": {
		"label": "SAWED-OFF", "mode": "pump", "cycle": 1.05, "damage": 0.48, "range": 12.0,
		"aim": 1.05, "mag": 2, "reserve": 16, "reload": 2.60, "recoil": 0.100,
		"recover": 4.2, "kick": 0.24, "sound": "boom", "pellets": 10, "spread": 0.090,
		"casing": true, "flash": 0.16, "falloff": 4.5,
	},
	"rpg": {
		"label": "RPG", "mode": "rocket", "cycle": 0.40, "damage": 6.00, "range": 90.0,
		"aim": 0.80, "mag": 1, "reserve": 4, "reload": 3.80, "recoil": 0.080,
		"recover": 4.6, "kick": 0.22, "sound": "rpg", "pellets": 1, "spread": 0.0,
		"casing": false, "flash": 0.18, "splash": 4.6,
	},
	"chainsaw": {
		"label": "CHAINSAW", "mode": "saw", "cycle": 0.08, "damage": 0.38, "range": 2.15,
		"aim": 0.70, "mag": 100, "reserve": 200, "reload": 2.40, "recoil": 0.010,
		"recover": 12.0, "kick": 0.04, "sound": "saw", "pellets": 1, "spread": 0.0,
		"casing": false, "flash": 0.0,
	},
}

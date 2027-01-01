extends RefCounted
class_name Weapons

# Per-gun combat numbers. Fire modes, cyclic rates, magazines, and kick. How a gun's bullets fly, slow
# down and drop is in ballistics/rounds.gd. The "range" of a gun that shoots bullets is only how far
# off raiders use it; for everything else it is how far it gets.

## What somebody who is down can still shoot, best first. See Last stand in player.gd and on the server.
const SIDEARMS: Array[String] = ["deagle", "revolver", "m1911", "staccato", "m18", "glock"]
const ORDER: Array[String] = [
	"", "m4", "ak", "scar", "aug", "tavor", "galil", "mcx_spear", "honeybadger", "vss", "mini14", "ruger22", "rattler", "mpx", "mp5", "mp7", "mp9", "uzi", "glock", "m18", "staccato", "m1911", "deagle",
	"revolver", "mossberg", "ksg", "mac1014", "spas12", "sawed_off", "pipe_shotgun", "svch", "lever3030", "bolt", "cal50", "lmg_tan",
	"crossbow", "bow", "rpg", "m79", "mgl", "chainsaw", "flamethrower",
	"combat_knife", "camp_hatchet", "crowbar", "baseball_bat", "nail_bat", "iron_club", "machete", "fire_axe",
	"sledgehammer", "katana", "spear", "shovel", "riot_shield",
]

## Weapons that left the roster, and the closest one that stayed. Saved loadouts and
## other players on an older build can still name them.
const RETIRED := {
	"gauge12": "mossberg", "hti": "cal50", "m99": "cal50",
	"xm500": "cal50", "ballista": "bolt",
	"bolt_tan": "bolt", "cal50_tan": "cal50", "deagle_silver": "deagle", "lmg_black": "lmg_tan",
}
## The four that were only a recolour are now a Gunsmith finish on that weapon.
const RETIRED_FINISH := {
	"bolt_tan": "fde", "cal50_tan": "fde", "deagle_silver": "silver", "lmg_black": "black",
}


## The weapon to use for this name: itself, or its replacement if it was retired.
static func resolve(kind: String) -> String:
	return String(RETIRED.get(kind, kind))


## Whether this gun holds slugs beside its buckshot.
static func has_slugs(weapon: String) -> bool:
	return spec(weapon).has("slug")


static var _slugs := {}


## The same gun, firing a slug.
static func slug(weapon: String) -> Dictionary:
	if not _slugs.has(weapon):
		_slugs[weapon] = spec(weapon).merged(spec(weapon)["slug"], true)
	return _slugs[weapon]


static func spec(kind: String) -> Dictionary:
	if DEFS.has(kind):
		return DEFS[kind]
	return {}


## Damage as players read it: a whole number, 95 for the 0.95 a rifle round takes off a zombie.
static func damage_words(amount: float) -> String:
	return str(maxi(1, roundi(amount * 100.0))) if amount > 0.0 else "0"


static func is_melee(kind: String) -> bool:
	return String(spec(kind).get("mode", "")) == "melee"


## Shot from a string, which wakes nobody farther off than a silenced gun does.
static func is_strung(kind: String) -> bool:
	return String(spec(kind).get("mode", "")) in ["bow", "crossbow"]


static func cycle_time(kind: String) -> float:
	var gun: Dictionary = spec(kind)
	if gun.is_empty():
		return 0.16
	if gun.has("cycle"):
		return float(gun["cycle"])
	var rpm := float(gun.get("rpm", 600.0))
	return 60.0 / maxf(rpm, 1.0)


static var DEFS := {
	"ak": {
		"label": "AK-47", "mode": "auto", "rpm": 600.0, "damage": 1.05, "range": 64.0,
		"aim": 0.70, "mag": 30, "reserve": 90, "reload": 2.70, "reload_dry": 3.40, "recoil": 0.042,
		"recover": 8.0, "kick": 0.13, "sound": "rifle", "pellets": 1, "spread": 0.014,
		"casing": true, "flash": 0.14,
	},
	"m4": {
		"label": "M4", "mode": "auto", "rpm": 800.0, "damage": 0.95, "range": 66.0,
		"aim": 0.68, "mag": 30, "reserve": 90, "reload": 2.40, "reload_dry": 2.50, "recoil": 0.032,
		"recover": 8.8, "kick": 0.11, "sound": "rifle", "pellets": 1, "spread": 0.011,
		"casing": true, "flash": 0.13,
	},
	"scar": {
		"label": "SCAR", "mode": "auto", "rpm": 625.0, "damage": 1.20, "range": 70.0,
		"aim": 0.66, "mag": 20, "reserve": 80, "reload": 2.50, "reload_dry": 2.75, "recoil": 0.046,
		"recover": 6.8, "kick": 0.14, "sound": "rifle", "pellets": 1, "spread": 0.012,
		"casing": true, "flash": 0.14,
	},
	"rattler": {
		"label": "RATTLER", "mode": "auto", "rpm": 850.0, "damage": 0.82, "range": 48.0,
		"aim": 0.72, "mag": 30, "reserve": 90, "reload": 2.30, "reload_dry": 2.45, "recoil": 0.030,
		"recover": 8.4, "kick": 0.10, "sound": "rifle", "pellets": 1, "spread": 0.016,
		"casing": true, "flash": 0.13,
	},
	"uzi": {
		"label": "UZI", "mode": "auto", "rpm": 600.0, "damage": 0.48, "range": 36.0,
		"aim": 0.78, "mag": 32, "reserve": 96, "reload": 2.50, "reload_dry": 3.10, "recoil": 0.024,
		"recover": 9.0, "kick": 0.08, "sound": "smg", "pellets": 1, "spread": 0.022,
		"casing": true, "flash": 0.12,
	},
	"mp5": {
		"label": "MP5", "mode": "auto", "rpm": 800.0, "damage": 0.49, "range": 37.0,
		"aim": 0.77, "mag": 30, "reserve": 90, "reload": 2.30, "reload_dry": 3.00, "recoil": 0.021,
		"recover": 9.6, "kick": 0.08, "sound": "smg", "pellets": 1, "spread": 0.018,
		"casing": true, "flash": 0.12,
	},
	"aug": {
		"label": "STEYR AUG", "mode": "auto", "rpm": 700.0, "damage": 0.98, "range": 68.0,
		"aim": 0.70, "mag": 30, "reserve": 90, "reload": 2.75, "reload_dry": 3.10, "recoil": 0.030,
		"recover": 8.8, "kick": 0.11, "sound": "rifle", "pellets": 1, "spread": 0.010,
		"casing": true, "flash": 0.13,
	},
	"mpx": {
		"label": "MPX", "mode": "auto", "rpm": 850.0, "damage": 0.50, "range": 38.0,
		"aim": 0.76, "mag": 30, "reserve": 90, "reload": 2.20, "reload_dry": 2.40, "recoil": 0.022,
		"recover": 10.0, "kick": 0.08, "sound": "smg", "pellets": 1, "spread": 0.020,
		"casing": true, "flash": 0.12,
	},
	"lmg_tan": {
		"label": "LMG", "mode": "auto", "rpm": 750.0, "damage": 1.00, "range": 72.0,
		"aim": 0.74, "mag": 100, "reserve": 200, "reload": 7.40, "reload_dry": 8.20, "recoil": 0.040,
		"recover": 6.4, "kick": 0.15, "sound": "rifle", "pellets": 1, "spread": 0.018,
		"casing": true, "flash": 0.14,
	},
	"tavor": {
		"label": "TAVOR X95", "mode": "auto", "rpm": 750.0, "damage": 0.95, "range": 62.0,
		"aim": 0.70, "mag": 30, "reserve": 90, "reload": 2.70, "reload_dry": 3.05, "recoil": 0.034,
		"recover": 8.2, "kick": 0.11, "sound": "rifle", "pellets": 1, "spread": 0.012,
		"casing": true, "flash": 0.13,
	},
	"mp7": {
		"label": "MP7", "mode": "auto", "rpm": 950.0, "damage": 0.46, "range": 40.0,
		"aim": 0.78, "mag": 40, "reserve": 120, "reload": 2.25, "reload_dry": 2.65, "recoil": 0.020,
		"recover": 10.2, "kick": 0.07, "sound": "smg", "pellets": 1, "spread": 0.017,
		"casing": true, "flash": 0.11,
	},
	"m18": {
		"label": "M18", "mode": "semi", "cycle": 0.16, "damage": 0.64, "range": 32.0,
		"aim": 0.74, "mag": 17, "reserve": 51, "reload": 1.95, "reload_dry": 2.10, "recoil": 0.021,
		"recover": 10.4, "kick": 0.07, "sound": "pistol", "pellets": 1, "spread": 0.015,
		"casing": true, "flash": 0.12,
	},
	"m1911": {
		"label": "M1911", "mode": "semi", "cycle": 0.21, "damage": 1.05, "range": 34.0,
		"aim": 0.73, "mag": 7, "reserve": 35, "reload": 1.95, "reload_dry": 2.10, "recoil": 0.034,
		"recover": 8.4, "kick": 0.10, "sound": "pistol_heavy", "pellets": 1, "spread": 0.014,
		"casing": true, "flash": 0.13,
	},
	"mini14": {
		"label": "MINI-14", "mode": "semi", "cycle": 0.17, "damage": 1.35, "range": 84.0,
		"aim": 0.62, "mag": 20, "reserve": 60, "reload": 2.70, "reload_dry": 3.30, "recoil": 0.040,
		"recover": 7.6, "kick": 0.12, "sound": "rifle", "pellets": 1, "spread": 0.009,
		"casing": true, "flash": 0.14,
	},
	"ruger22": {
		"label": "RUGER 10/22", "mode": "semi", "cycle": 0.13, "damage": 0.44, "range": 60.0,
		"aim": 0.76, "mag": 10, "reserve": 100, "reload": 2.30, "reload_dry": 2.90, "recoil": 0.010,
		"recover": 11.5, "kick": 0.03, "sound": "pistol", "pellets": 1, "spread": 0.007,
		"casing": true, "flash": 0.07,
	},
	"galil": {
		"label": "GALIL ACE", "mode": "auto", "rpm": 680.0, "damage": 1.02, "range": 66.0,
		"aim": 0.68, "mag": 35, "reserve": 105, "reload": 2.75, "reload_dry": 3.20, "recoil": 0.036,
		"recover": 8.0, "kick": 0.12, "sound": "rifle", "pellets": 1, "spread": 0.012,
		"casing": true, "flash": 0.13,
	},
	"honeybadger": {
		"label": "HONEY BADGER", "mode": "auto", "rpm": 800.0, "damage": 0.86, "range": 44.0,
		"aim": 0.73, "mag": 30, "reserve": 90, "reload": 2.30, "reload_dry": 2.45, "recoil": 0.027,
		"recover": 8.8, "kick": 0.09, "sound": "rifle", "pellets": 1, "spread": 0.014,
		"casing": true, "flash": 0.10,
	},
	"mp9": {
		"label": "B&T MP9", "mode": "auto", "rpm": 900.0, "damage": 0.47, "range": 35.0,
		"aim": 0.80, "mag": 30, "reserve": 90, "reload": 2.10, "reload_dry": 2.50, "recoil": 0.023,
		"recover": 10.2, "kick": 0.08, "sound": "smg", "pellets": 1, "spread": 0.020,
		"casing": true, "flash": 0.11,
	},
	"staccato": {
		"label": "STACCATO 2011", "mode": "semi", "cycle": 0.14, "damage": 0.68, "range": 36.0,
		"aim": 0.74, "mag": 20, "reserve": 60, "reload": 1.90, "reload_dry": 2.05, "recoil": 0.018,
		"recover": 11.0, "kick": 0.06, "sound": "pistol", "pellets": 1, "spread": 0.011,
		"casing": true, "flash": 0.12,
	},
	# Its round was made to go through armor: gear does not slow it, and thin cover costs it little.
	"mcx_spear": {
		"label": "SIG SPEAR", "mode": "auto", "rpm": 650.0, "damage": 1.18, "range": 82.0,
		"aim": 0.64, "mag": 20, "reserve": 80, "reload": 2.55, "reload_dry": 2.70, "recoil": 0.046,
		"recover": 7.0, "kick": 0.15, "sound": "rifle", "pellets": 1, "spread": 0.010,
		"casing": true, "flash": 0.14, "pierces": true,
	},
	"vss": {
		"label": "VSS VINTOREZ", "mode": "auto", "rpm": 720.0, "damage": 1.12, "range": 78.0,
		"aim": 0.62, "mag": 10, "reserve": 60, "reload": 2.50, "reload_dry": 3.00, "recoil": 0.036,
		"recover": 7.6, "kick": 0.11, "sound": "rifle", "pellets": 1, "spread": 0.009,
		"casing": true, "flash": 0.08,
	},
	"glock": {
		"label": "GLOCK", "mode": "semi", "cycle": 0.15, "damage": 0.62, "range": 32.0,
		"aim": 0.74, "mag": 17, "reserve": 51, "reload": 2.00, "reload_dry": 2.10, "recoil": 0.022,
		"recover": 10.8, "kick": 0.07, "sound": "pistol", "pellets": 1, "spread": 0.016,
		"casing": true, "flash": 0.12,
	},
	"deagle": {
		"label": "DESERT EAGLE", "mode": "semi", "cycle": 0.28, "damage": 1.55, "range": 40.0,
		"aim": 0.70, "mag": 7, "reserve": 28, "reload": 2.30, "reload_dry": 2.50, "recoil": 0.055,
		"recover": 6.5, "kick": 0.16, "sound": "pistol_heavy", "pellets": 1, "spread": 0.014,
		"casing": true, "flash": 0.13,
	},
	"svch": {
		"label": "SVCH", "mode": "semi", "cycle": 0.22, "damage": 2.15, "range": 110.0,
		"aim": 0.52, "mag": 10, "reserve": 40, "reload": 2.80, "reload_dry": 3.20, "recoil": 0.058,
		"recover": 6.0, "kick": 0.17, "sound": "rifle", "pellets": 1, "spread": 0.006,
		"casing": true, "flash": 0.14,
	},
	"lever3030": {
		"label": "LEVER .30-30", "mode": "pump", "cycle": 0.82, "damage": 2.25, "range": 95.0,
		"aim": 0.62, "mag": 6, "reserve": 30, "recoil": 0.062,
		"recover": 6.0, "kick": 0.17, "sound": "rifle", "pellets": 1, "spread": 0.008,
		"casing": true, "flash": 0.15,
	},
	"bolt": {
		"label": "BOLT ACTION", "mode": "bolt", "cycle": 1.35, "damage": 3.10, "range": 140.0,
		"aim": 0.50, "mag": 5, "reserve": 25, "recoil": 0.074,
		"recover": 5.6, "kick": 0.19, "sound": "boom", "pellets": 1, "spread": 0.005,
		"casing": true, "flash": 0.15,
	},
	"cal50": {
		"label": ".50 CAL", "mode": "semi", "cycle": 0.36, "damage": 4.60, "range": 185.0,
		"aim": 0.44, "mag": 10, "reserve": 40, "reload": 4.20, "reload_dry": 5.30, "recoil": 0.110,
		"recover": 4.0, "kick": 0.27, "sound": "boom", "pellets": 1, "spread": 0.003,
		"casing": true, "flash": 0.16,
	},
	"mossberg": {
		"label": "MOSSBERG", "mode": "pump", "cycle": 0.88, "damage": 0.52, "range": 20.0,
		"aim": 0.95, "mag": 6, "reserve": 24, "recoil": 0.088,
		"recover": 5.2, "kick": 0.22, "sound": "boom", "pellets": 8, "spread": 0.055,
		"casing": true, "flash": 0.15,
	},
	# Two tubes of seven, one with buckshot and one with slugs. What a slug does instead is in "slug".
	"ksg": {
		"label": "KSG", "mode": "pump", "cycle": 0.95, "damage": 0.56, "range": 21.0,
		"aim": 1.00, "mag": 14, "reserve": 42, "recoil": 0.092,
		"recover": 5.0, "kick": 0.22, "sound": "boom", "pellets": 9, "spread": 0.050,
		"casing": true, "flash": 0.15,
		"slug": {"pellets": 1, "damage": 3.40, "range": 62.0, "aim": 0.70, "spread": 0.012},
	},
	"mac1014": {
		"label": "MAC 1014", "mode": "semi", "cycle": 0.28, "damage": 0.50, "range": 21.0,
		"aim": 0.95, "mag": 7, "reserve": 28, "recoil": 0.084,
		"recover": 4.8, "kick": 0.21, "sound": "boom", "pellets": 9, "spread": 0.052,
		"casing": true, "flash": 0.14,
	},
	"spas12": {
		"label": "SPAS-12", "mode": "semi", "cycle": 0.34, "damage": 0.54, "range": 22.0,
		"aim": 0.98, "mag": 8, "reserve": 32, "recoil": 0.090,
		"recover": 4.6, "kick": 0.22, "sound": "boom", "pellets": 9, "spread": 0.050,
		"casing": true, "flash": 0.15,
	},
	"sawed_off": {
		"label": "SAWED-OFF", "mode": "pump", "cycle": 1.05, "damage": 0.48, "range": 12.0,
		"aim": 1.05, "mag": 2, "reserve": 16, "recoil": 0.100,
		"recover": 4.2, "kick": 0.24, "sound": "boom", "pellets": 10, "spread": 0.090,
		"casing": true, "flash": 0.16,
	},
	# Made by hand, see homemade/homemade.gd. One shell at a time out of a barrel with no choke.
	"pipe_shotgun": {
		"label": "PIPE SHOTGUN", "mode": "pump", "cycle": 0.50, "damage": 0.46, "range": 10.0,
		"aim": 0.95, "mag": 1, "reserve": 12, "reload": 2.70, "recoil": 0.110,
		"recover": 4.0, "kick": 0.25, "sound": "boom", "pellets": 8, "spread": 0.080,
		"casing": false, "flash": 0.17,
	},
	"rpg": {
		"label": "RPG", "mode": "rocket", "cycle": 0.40, "damage": 6.00, "range": 90.0,
		"aim": 0.80, "mag": 1, "reserve": 4, "reload": 5.00, "recoil": 0.080,
		"recover": 4.6, "kick": 0.22, "sound": "rpg", "pellets": 1, "spread": 0.0,
		"casing": false, "flash": 0.18, "splash": 4.6,
	},
	# Both fire the same 40 mm grenade and share the spare ones. "pack" is how many come for each
	# magazine that a box of ammo is worth, as six at a time would be far too many.
	"m79": {
		"label": "M79", "mode": "rocket", "flies": "grenade", "caliber": "40mm", "pack": 1, "cycle": 0.45, "damage": 3.80, "range": 140.0,
		"aim": 0.80, "mag": 1, "reserve": 6, "reload": 2.90, "recoil": 0.075,
		"recover": 5.0, "kick": 0.21, "sound": "launcher", "pellets": 1, "spread": 0.0,
		"casing": false, "flash": 0.12, "splash": 3.6,
	},
	"mgl": {
		"label": "MGL-6", "mode": "rocket", "flies": "grenade", "caliber": "40mm", "pack": 1, "cycle": 0.55, "damage": 3.80, "range": 140.0,
		"aim": 0.80, "mag": 6, "reserve": 6, "recoil": 0.070,
		"recover": 4.6, "kick": 0.20, "sound": "launcher", "pellets": 1, "spread": 0.0,
		"casing": false, "flash": 0.12, "splash": 3.6,
	},
	"chainsaw": {
		"label": "CHAINSAW", "mode": "saw", "cycle": 0.08, "damage": 0.38, "range": 2.15,
		"aim": 0.70, "mag": 100, "reserve": 200, "reload": 2.80, "recoil": 0.010,
		"recover": 12.0, "kick": 0.04, "sound": "saw", "pellets": 1, "spread": 0.0,
		"casing": false, "flash": 0.0,
	},
	# Its magazine is one green bottle of propane, in percent, and the spare ones are counted whole.
	# How it burns is in flamethrower/flamer.gd.
	"flamethrower": {
		"label": "FLAMETHROWER", "mode": "flame", "caliber": "propane", "pack": 1, "cycle": 0.20, "damage": 0.18, "range": 7.5,
		"aim": 0.80, "mag": 100, "reserve": 3, "reload": 2.90, "recoil": 0.0,
		"recover": 12.0, "kick": 0.02, "sound": "flame", "pellets": 1, "spread": 0.0,
		"casing": false, "flash": 0.0,
	},
	"revolver": {
		"label": "REVOLVER", "mode": "semi", "cycle": 0.42, "damage": 2.40, "range": 48.0,
		"aim": 0.66, "mag": 6, "reserve": 30, "reload": 3.20, "recoil": 0.072,
		"recover": 5.4, "kick": 0.19, "sound": "pistol_heavy", "pellets": 1, "spread": 0.011,
		"casing": false, "flash": 0.15,
	},
	"crossbow": {
		"label": "CROSSBOW", "mode": "crossbow", "cycle": 0.30, "damage": 5.20, "range": 90.0,
		"aim": 0.50, "mag": 1, "reserve": 16, "reload": 4.00, "recoil": 0.020,
		"recover": 7.5, "kick": 0.09, "sound": "crossbow", "pellets": 1, "spread": 0.006,
		"casing": false, "flash": 0.0,
	},
	# Hold to draw, let go to shoot. The damage is that of a full draw.
	"bow": {
		"label": "COMPOUND BOW", "mode": "bow", "cycle": 0.25, "damage": 4.40, "range": 90.0,
		"aim": 0.45, "mag": 1, "reserve": 24, "reload": 1.15, "recoil": 0.012,
		"recover": 8.0, "kick": 0.05, "sound": "bow", "pellets": 1, "spread": 0.005,
		"casing": false, "flash": 0.0,
	},
	# Hand weapons. The cycle is one whole swing. How each one moves, and how hard it
	# shoves and stops what it hits, is in melee.gd.
	"combat_knife": {
		"label": "COMBAT KNIFE", "mode": "melee", "cycle": 0.34, "damage": 1.10, "range": 2.00,
		"aim": 0.50, "mag": 0, "reserve": 0, "reload": 1.0,
	},
	"camp_hatchet": {
		"label": "CAMP HATCHET", "mode": "melee", "cycle": 0.58, "damage": 1.90, "range": 2.20,
		"aim": 0.50, "mag": 0, "reserve": 0, "reload": 1.0,
	},
	"crowbar": {
		"label": "CROWBAR", "mode": "melee", "cycle": 0.62, "damage": 1.70, "range": 2.35,
		"aim": 0.50, "mag": 0, "reserve": 0, "reload": 1.0,
	},
	"baseball_bat": {
		"label": "BASEBALL BAT", "mode": "melee", "cycle": 0.74, "damage": 1.75, "range": 2.60,
		"aim": 0.50, "mag": 0, "reserve": 0, "reload": 1.0,
	},
	# A bat with nails through it, until they are gone. See homemade/homemade.gd.
	"nail_bat": {
		"label": "NAIL BAT", "mode": "melee", "cycle": 0.78, "damage": 2.10, "range": 2.60,
		"aim": 0.50, "mag": 0, "reserve": 0, "reload": 1.0,
	},
	"iron_club": {
		"label": "IRON CLUB", "mode": "melee", "cycle": 0.56, "damage": 1.45, "range": 2.70,
		"aim": 0.50, "mag": 0, "reserve": 0, "reload": 1.0,
	},
	"machete": {
		"label": "MACHETE", "mode": "melee", "cycle": 0.60, "damage": 1.95, "range": 2.50,
		"aim": 0.50, "mag": 0, "reserve": 0, "reload": 1.0,
	},
	"fire_axe": {
		"label": "FIRE AXE", "mode": "melee", "cycle": 1.15, "damage": 4.20, "range": 2.80,
		"aim": 0.50, "mag": 0, "reserve": 0, "reload": 1.0,
	},
	"sledgehammer": {
		"label": "SLEDGEHAMMER", "mode": "melee", "cycle": 1.38, "damage": 2.70, "range": 2.80,
		"aim": 0.50, "mag": 0, "reserve": 0, "reload": 1.0,
	},
	"katana": {
		"label": "KATANA", "mode": "melee", "cycle": 0.50, "damage": 2.60, "range": 2.75,
		"aim": 0.50, "mag": 0, "reserve": 0, "reload": 1.0,
	},
	"spear": {
		"label": "SPEAR", "mode": "melee", "cycle": 0.72, "damage": 2.20, "range": 3.90,
		"aim": 0.50, "mag": 0, "reserve": 0, "reload": 1.0,
	},
	"shovel": {
		"label": "SHOVEL", "mode": "melee", "cycle": 0.80, "damage": 1.90, "range": 2.55,
		"aim": 0.50, "mag": 0, "reserve": 0, "reload": 1.0,
	},
	"riot_shield": {
		"label": "RIOT SHIELD", "mode": "melee", "cycle": 0.84, "damage": 0.45, "range": 1.95,
		"aim": 0.50, "mag": 0, "reserve": 0, "reload": 1.0,
	},
}

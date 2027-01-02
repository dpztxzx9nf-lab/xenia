extends RefCounted

## How each hand weapon is held and swung. The first-person view, the body and the hit all
## read this table, so what lands is what is seen.
##
## A place is [where the right fist is, which way the head end points, which way the striking
## side faces], from the eye: X right, Y up, -Z ahead, in metres. Weapon models lie along X
## with the head end forward and the striking side down.
##
## hold      at rest
## swings    keys of one swing, [time, fist, head end, striking side, slide], from 0 to 1 over
##           the weapon's cycle. A weapon with two swings takes turns
## contact   when it lands, on the same clock
## left      where the left fist holds the handle, for a two-handed weapon
## guard     where an empty left fist waits, for one that is held up in front
## arc       how wide it cuts, in degrees, and how many it can hit at once
## knock     push in metres a second, and how long what it hits is stopped for
## head      extra damage on a clean hit to the head
## stick     how long the swing catches on what it hits, in seconds
## heavy     keys of the smash. The first one is where it is held while it charges. A weapon
##           without its own holds back its first swing instead
## wind      seconds to a full charge
## cleaves   goes through vests as if they were not there
## floors    knocks what it hits off its feet; `floor_smash` only does with a smash
## locks     breaks a padlock off with one blow
## pokes     reaches through a fence, and between the panels of a base wall
## ahead     where the left fist waits for the shaft to slide through it, instead of `left`
## beside    where the left fist holds a handle of its own, for the riot shield
## block     where it is held up to stop what comes, for the riot shield
## pry       extra against boards, doors, fences and glass

const DEFS := {
	"combat_knife": {
		"hold": [Vector3(0.205, -0.215, -0.420), Vector3(-0.46, 0.76, -0.46), Vector3(-0.74, -0.58, -0.34)],
		"swings": [
			[[0.18, Vector3(0.330, -0.130, -0.360), Vector3(0.45, 0.68, -0.58), Vector3(-0.55, -0.25, -0.80)],
				[0.40, Vector3(0.090, -0.150, -0.560), Vector3(-0.20, 0.34, -0.92), Vector3(-0.95, -0.28, 0.10)],
				[0.60, Vector3(-0.110, -0.250, -0.470), Vector3(-0.86, 0.05, -0.50), Vector3(-0.40, -0.55, 0.60)]],
			[[0.18, Vector3(-0.050, -0.170, -0.400), Vector3(-0.80, 0.50, -0.33), Vector3(0.10, -0.40, -0.90)],
				[0.40, Vector3(0.120, -0.140, -0.560), Vector3(0.05, 0.36, -0.93), Vector3(0.95, -0.28, -0.05)],
				[0.60, Vector3(0.330, -0.220, -0.440), Vector3(0.80, 0.22, -0.55), Vector3(0.50, -0.55, 0.50)]],
		],
		"contact": 0.38, "guard": Vector3(-0.190, -0.265, -0.360),
		"arc": 70.0, "targets": 1, "knock": 0.8, "stagger": 0.18, "head": 1.0, "stick": 0.030, "air": "melee_swing_light", "hit": "melee_hit_blade",
	},
	"camp_hatchet": {
		"hold": [Vector3(0.235, -0.255, -0.450), Vector3(-0.24, 0.91, -0.33), Vector3(-0.72, -0.36, -0.60)],
		"swings": [
			[[0.30, Vector3(0.280, -0.020, -0.350), Vector3(0.22, 0.86, 0.46), Vector3(-0.10, 0.45, -0.89)],
				[0.46, Vector3(0.170, -0.150, -0.540), Vector3(-0.32, 0.50, -0.80), Vector3(-0.34, -0.80, -0.50)],
				[0.60, Vector3(0.070, -0.300, -0.480), Vector3(-0.42, -0.22, -0.88), Vector3(-0.22, -0.93, 0.30)]],
		],
		"contact": 0.46,
		"arc": 60.0, "targets": 1, "knock": 2.5, "stagger": 0.30, "head": 1.15, "stick": 0.055, "air": "melee_swing_light", "hit": "melee_hit_axe_chop",
	},
	"crowbar": {
		"hold": [Vector3(0.225, -0.280, -0.440), Vector3(-0.36, 0.82, -0.44), Vector3(-0.80, -0.50, -0.34)],
		"swings": [
			[[0.28, Vector3(0.360, -0.050, -0.320), Vector3(0.55, 0.75, 0.36), Vector3(-0.50, 0.05, -0.86)],
				[0.46, Vector3(0.080, -0.160, -0.550), Vector3(-0.10, 0.32, -0.94), Vector3(-0.80, -0.58, -0.10)],
				[0.62, Vector3(-0.120, -0.330, -0.440), Vector3(-0.78, -0.28, -0.56), Vector3(-0.40, -0.75, 0.52)]],
			[[0.28, Vector3(-0.060, -0.080, -0.360), Vector3(-0.72, 0.68, 0.10), Vector3(0.15, -0.05, -0.98)],
				[0.46, Vector3(0.120, -0.160, -0.550), Vector3(0.00, 0.32, -0.95), Vector3(0.84, -0.52, -0.14)],
				[0.62, Vector3(0.330, -0.320, -0.420), Vector3(0.74, -0.20, -0.64), Vector3(0.45, -0.72, 0.52)]],
		],
		"heavy": [[0.30, Vector3(0.270, -0.055, -0.400), Vector3(0.44, 0.88, 0.16), Vector3(-0.15, 0.10, -0.98)],
			[0.48, Vector3(0.130, -0.130, -0.560), Vector3(-0.12, 0.42, -0.90), Vector3(-0.20, -0.88, -0.42)],
			[0.64, Vector3(0.040, -0.350, -0.470), Vector3(-0.30, -0.42, -0.86), Vector3(-0.16, -0.88, 0.44)]],
		"contact": 0.45, "wind": 0.42, "pry": 1.6,
		"arc": 75.0, "targets": 2, "knock": 3.5, "stagger": 0.40, "head": 1.1, "stick": 0.034, "air": "melee_swing_heavy", "hit": "melee_hit_metal_crowbar",
	},
	"baseball_bat": {
		"hold": [Vector3(0.190, -0.270, -0.420), Vector3(0.36, 0.88, -0.30), Vector3(-0.45, -0.12, -0.88)],
		"swings": [
			[[0.32, Vector3(0.320, -0.130, -0.270), Vector3(0.60, 0.62, 0.50), Vector3(-0.55, -0.10, -0.83)],
				[0.50, Vector3(0.050, -0.190, -0.520), Vector3(0.10, 0.10, -0.99), Vector3(-1.00, 0.0, -0.08)],
				[0.66, Vector3(-0.170, -0.170, -0.400), Vector3(-0.93, 0.20, -0.30), Vector3(-0.30, 0.0, 0.95)],
				[0.78, Vector3(-0.170, -0.160, -0.330), Vector3(-0.88, 0.46, 0.10), Vector3(0.10, 0.0, 0.99)]],
			[[0.32, Vector3(-0.150, -0.140, -0.330), Vector3(-0.84, 0.50, 0.20), Vector3(0.20, -0.05, -0.98)],
				[0.50, Vector3(0.060, -0.190, -0.530), Vector3(-0.08, 0.12, -0.99), Vector3(1.00, 0.0, -0.08)],
				[0.66, Vector3(0.260, -0.200, -0.420), Vector3(0.90, 0.20, -0.38), Vector3(0.36, 0.0, 0.93)],
				[0.78, Vector3(0.280, -0.190, -0.360), Vector3(0.86, 0.48, 0.02), Vector3(0.05, 0.0, 0.99)]],
		],
		"heavy": [[0.30, Vector3(0.250, -0.110, -0.400), Vector3(0.64, 0.73, 0.24), Vector3(-0.60, 0.20, -0.77)],
			[0.50, Vector3(0.060, -0.170, -0.560), Vector3(0.06, 0.14, -0.99), Vector3(-0.99, -0.12, -0.06)],
			[0.66, Vector3(-0.200, -0.130, -0.400), Vector3(-0.92, 0.30, -0.25), Vector3(-0.26, 0.0, 0.96)],
			[0.80, Vector3(-0.190, -0.100, -0.320), Vector3(-0.78, 0.58, 0.22), Vector3(0.16, 0.0, 0.98)]],
		"contact": 0.49, "wind": 0.50, "left": -0.090,
		"arc": 110.0, "targets": 3, "knock": 8.0, "stagger": 0.50, "head": 1.0, "stick": 0.040, "air": "melee_swing_heavy", "hit": "melee_hit_wood_bat",
	},
	"nail_bat": {
		"hold": [Vector3(0.190, -0.270, -0.420), Vector3(0.36, 0.88, -0.30), Vector3(-0.45, -0.12, -0.88)],
		"swings": [
			[[0.32, Vector3(0.320, -0.130, -0.270), Vector3(0.60, 0.62, 0.50), Vector3(-0.55, -0.10, -0.83)],
				[0.50, Vector3(0.050, -0.190, -0.520), Vector3(0.10, 0.10, -0.99), Vector3(-1.00, 0.0, -0.08)],
				[0.66, Vector3(-0.170, -0.170, -0.400), Vector3(-0.93, 0.20, -0.30), Vector3(-0.30, 0.0, 0.95)],
				[0.78, Vector3(-0.170, -0.160, -0.330), Vector3(-0.88, 0.46, 0.10), Vector3(0.10, 0.0, 0.99)]],
			[[0.32, Vector3(-0.150, -0.140, -0.330), Vector3(-0.84, 0.50, 0.20), Vector3(0.20, -0.05, -0.98)],
				[0.50, Vector3(0.060, -0.190, -0.530), Vector3(-0.08, 0.12, -0.99), Vector3(1.00, 0.0, -0.08)],
				[0.66, Vector3(0.260, -0.200, -0.420), Vector3(0.90, 0.20, -0.38), Vector3(0.36, 0.0, 0.93)],
				[0.78, Vector3(0.280, -0.190, -0.360), Vector3(0.86, 0.48, 0.02), Vector3(0.05, 0.0, 0.99)]],
		],
		"heavy": [[0.30, Vector3(0.250, -0.110, -0.400), Vector3(0.64, 0.73, 0.24), Vector3(-0.60, 0.20, -0.77)],
			[0.50, Vector3(0.060, -0.170, -0.560), Vector3(0.06, 0.14, -0.99), Vector3(-0.99, -0.12, -0.06)],
			[0.66, Vector3(-0.200, -0.130, -0.400), Vector3(-0.92, 0.30, -0.25), Vector3(-0.26, 0.0, 0.96)],
			[0.80, Vector3(-0.190, -0.100, -0.320), Vector3(-0.78, 0.58, 0.22), Vector3(0.16, 0.0, 0.98)]],
		"contact": 0.49, "wind": 0.50, "left": -0.090,
		"arc": 110.0, "targets": 2, "knock": 5.5, "stagger": 0.55, "head": 1.0, "stick": 0.058, "air": "melee_swing_heavy", "hit": "melee_hit_wood_bat",
	},
	"iron_club": {
		"hold": [Vector3(0.170, -0.285, -0.420), Vector3(-0.22, -0.20, -0.95), Vector3(-0.95, -0.18, 0.25)],
		"swings": [
			[[0.30, Vector3(0.330, -0.040, -0.300), Vector3(0.62, 0.66, 0.42), Vector3(-0.50, -0.10, -0.86)],
				[0.47, Vector3(0.060, -0.150, -0.530), Vector3(0.04, 0.16, -0.98), Vector3(-0.99, 0.05, -0.05)],
				[0.60, Vector3(-0.150, -0.060, -0.400), Vector3(-0.80, 0.52, -0.30), Vector3(-0.35, 0.15, 0.92)],
				[0.74, Vector3(-0.140, -0.030, -0.330), Vector3(-0.60, 0.78, 0.18), Vector3(0.10, -0.15, 0.98)]],
		],
		"contact": 0.46, "left": -0.095,
		"arc": 60.0, "targets": 1, "knock": 2.5, "stagger": 0.28, "head": 1.7, "stick": 0.040, "air": "melee_swing_light", "hit": "melee_hit_metal_crowbar",
	},
	"machete": {
		"hold": [Vector3(0.245, -0.265, -0.440), Vector3(-0.44, 0.76, -0.48), Vector3(-0.76, -0.60, -0.26)],
		"swings": [
			[[0.26, Vector3(0.350, 0.000, -0.310), Vector3(0.62, 0.74, 0.25), Vector3(-0.45, 0.10, -0.88)],
				[0.45, Vector3(0.080, -0.150, -0.560), Vector3(-0.05, 0.28, -0.96), Vector3(-0.78, -0.60, -0.12)],
				[0.62, Vector3(-0.170, -0.320, -0.440), Vector3(-0.90, -0.18, -0.40), Vector3(-0.25, -0.70, 0.66)]],
			[[0.26, Vector3(-0.080, -0.230, -0.390), Vector3(-0.92, 0.12, -0.36), Vector3(0.10, 0.30, -0.95)],
				[0.45, Vector3(0.110, -0.170, -0.560), Vector3(-0.04, 0.22, -0.97), Vector3(0.88, 0.46, 0.02)],
				[0.62, Vector3(0.340, -0.080, -0.420), Vector3(0.80, 0.42, -0.42), Vector3(0.30, 0.45, 0.84)]],
		],
		"contact": 0.44,
		"arc": 110.0, "targets": 3, "knock": 1.8, "stagger": 0.28, "head": 1.1, "stick": 0.045, "air": "melee_swing_light", "hit": "melee_hit_blade",
	},
	"fire_axe": {
		"hold": [Vector3(0.170, -0.230, -0.460), Vector3(0.30, 0.84, -0.45), Vector3(-0.78, -0.10, -0.62)],
		"swings": [
			[[0.36, Vector3(0.190, 0.010, -0.360), Vector3(0.30, 0.82, 0.48), Vector3(-0.30, 0.45, -0.84)],
				[0.44, Vector3(0.190, 0.035, -0.360), Vector3(0.28, 0.84, 0.44), Vector3(-0.30, 0.42, -0.86)],
				[0.55, Vector3(0.110, -0.170, -0.500), Vector3(-0.14, 0.52, -0.84), Vector3(-0.22, -0.82, -0.52), 0.8],
				[0.66, Vector3(0.050, -0.300, -0.460), Vector3(-0.26, -0.20, -0.94), Vector3(-0.16, -0.96, 0.22), 1.0],
				[0.76, Vector3(0.060, -0.310, -0.440), Vector3(-0.24, -0.16, -0.95), Vector3(-0.16, -0.96, 0.18), 0.8]],
			[[0.36, Vector3(-0.020, -0.010, -0.370), Vector3(-0.44, 0.78, 0.42), Vector3(0.34, 0.38, -0.86)],
				[0.44, Vector3(-0.020, 0.010, -0.370), Vector3(-0.42, 0.80, 0.40), Vector3(0.34, 0.36, -0.87)],
				[0.55, Vector3(0.070, -0.170, -0.510), Vector3(0.02, 0.50, -0.86), Vector3(0.36, -0.80, -0.46), 0.8],
				[0.66, Vector3(0.170, -0.300, -0.460), Vector3(0.24, -0.18, -0.95), Vector3(0.34, -0.90, 0.26), 1.0],
				[0.76, Vector3(0.170, -0.310, -0.440), Vector3(0.22, -0.14, -0.96), Vector3(0.34, -0.91, 0.22), 0.8]],
		],
		"heavy": [[0.30, Vector3(0.170, 0.080, -0.290), Vector3(0.16, 0.56, 0.81), Vector3(-0.10, 0.80, -0.58)],
			[0.55, Vector3(0.090, -0.150, -0.540), Vector3(-0.08, 0.48, -0.87), Vector3(-0.10, -0.86, -0.48), 0.9],
			[0.68, Vector3(0.050, -0.340, -0.470), Vector3(-0.14, -0.42, -0.90), Vector3(-0.08, -0.90, 0.42), 1.0],
			[0.80, Vector3(0.060, -0.340, -0.440), Vector3(-0.14, -0.34, -0.93), Vector3(-0.08, -0.93, 0.34), 0.8]],
		"contact": 0.55, "wind": 0.62, "cleaves": true, "pry": 1.4, "left": -0.250, "slide": 0.130,
		"arc": 80.0, "targets": 3, "knock": 6.0, "stagger": 0.90, "head": 1.0, "stick": 0.050, "air": "melee_swing_heavy", "hit": "melee_hit_axe_chop",
	},
	"sledgehammer": {
		"hold": [Vector3(0.180, -0.250, -0.450), Vector3(0.34, 0.80, -0.50), Vector3(-0.78, -0.10, -0.62)],
		"swings": [
			[[0.34, Vector3(0.210, 0.000, -0.330), Vector3(0.30, 0.74, 0.60), Vector3(-0.28, 0.55, -0.79)],
				[0.45, Vector3(0.205, 0.045, -0.320), Vector3(0.26, 0.70, 0.67), Vector3(-0.26, 0.58, -0.77)],
				[0.56, Vector3(0.110, -0.150, -0.500), Vector3(-0.12, 0.54, -0.83), Vector3(-0.20, -0.82, -0.53), 0.9],
				[0.66, Vector3(0.050, -0.330, -0.470), Vector3(-0.22, -0.28, -0.93), Vector3(-0.14, -0.95, 0.28), 1.0],
				[0.80, Vector3(0.060, -0.340, -0.450), Vector3(-0.22, -0.24, -0.95), Vector3(-0.14, -0.96, 0.24), 0.9]],
			[[0.34, Vector3(0.330, -0.120, -0.270), Vector3(0.66, 0.58, 0.48), Vector3(-0.55, -0.05, -0.84)],
				[0.45, Vector3(0.335, -0.105, -0.260), Vector3(0.68, 0.54, 0.50), Vector3(-0.55, -0.05, -0.84)],
				[0.56, Vector3(0.060, -0.180, -0.520), Vector3(0.10, 0.12, -0.99), Vector3(-1.00, 0.0, -0.10), 0.6],
				[0.68, Vector3(-0.170, -0.190, -0.400), Vector3(-0.93, 0.12, -0.34), Vector3(-0.34, 0.0, 0.94), 0.4],
				[0.82, Vector3(-0.170, -0.180, -0.360), Vector3(-0.92, 0.30, -0.10), Vector3(-0.10, 0.0, 0.99), 0.2]],
		],
		"heavy": [[0.30, Vector3(0.150, 0.110, -0.270), Vector3(0.12, 0.42, 0.90), Vector3(-0.08, 0.88, -0.44)],
			[0.55, Vector3(0.090, -0.150, -0.540), Vector3(-0.08, 0.48, -0.87), Vector3(-0.10, -0.86, -0.48), 0.9],
			[0.68, Vector3(0.050, -0.360, -0.470), Vector3(-0.12, -0.50, -0.86), Vector3(-0.08, -0.86, 0.50), 1.0],
			[0.84, Vector3(0.060, -0.360, -0.450), Vector3(-0.12, -0.44, -0.89), Vector3(-0.08, -0.89, 0.44), 0.9]],
		"contact": 0.56, "wind": 0.78, "pry": 2.6, "floors": true, "locks": true, "left": -0.260, "slide": 0.150,
		"arc": 70.0, "targets": 2, "knock": 7.0, "stagger": 1.0, "head": 1.25, "stick": 0.074, "air": "melee_swing_heavy", "hit": "melee_hit_metal_crowbar",
	},
	"katana": {
		"hold": [Vector3(0.140, -0.290, -0.420), Vector3(-0.16, 0.74, -0.65), Vector3(-0.30, -0.62, -0.72)],
		"swings": [
			[[0.24, Vector3(0.270, -0.010, -0.300), Vector3(0.52, 0.76, 0.40), Vector3(-0.50, 0.12, -0.86)],
				[0.42, Vector3(0.070, -0.160, -0.560), Vector3(-0.02, 0.24, -0.97), Vector3(-0.80, -0.58, -0.13)],
				[0.60, Vector3(-0.130, -0.330, -0.430), Vector3(-0.84, -0.30, -0.46), Vector3(-0.24, -0.70, 0.67)]],
			[[0.24, Vector3(-0.100, -0.300, -0.370), Vector3(-0.90, -0.12, -0.42), Vector3(0.10, 0.62, -0.78)],
				[0.42, Vector3(0.090, -0.180, -0.560), Vector3(-0.02, 0.20, -0.98), Vector3(0.84, 0.54, 0.02)],
				[0.60, Vector3(0.270, -0.040, -0.400), Vector3(0.70, 0.62, -0.36), Vector3(0.36, 0.40, 0.84)]],
			[[0.24, Vector3(-0.110, -0.110, -0.330), Vector3(-0.80, 0.56, 0.22), Vector3(0.20, 0.05, -0.98)],
				[0.42, Vector3(0.060, -0.180, -0.560), Vector3(-0.06, 0.12, -0.99), Vector3(1.00, -0.06, -0.08)],
				[0.60, Vector3(0.270, -0.200, -0.420), Vector3(0.90, 0.14, -0.41), Vector3(0.40, -0.06, 0.91)]],
		],
		"heavy": [[0.30, Vector3(0.090, 0.090, -0.300), Vector3(0.06, 0.62, 0.78), Vector3(-0.02, 0.78, -0.62)],
			[0.46, Vector3(0.070, -0.110, -0.570), Vector3(-0.04, 0.50, -0.86), Vector3(-0.06, -0.86, -0.50)],
			[0.62, Vector3(0.030, -0.370, -0.450), Vector3(-0.12, -0.52, -0.84), Vector3(-0.06, -0.85, 0.52)]],
		"contact": 0.41, "wind": 0.40, "left": -0.135,
		"arc": 120.0, "targets": 3, "knock": 1.4, "stagger": 0.26, "head": 1.35, "stick": 0.028, "air": "melee_swing_light", "hit": "melee_hit_blade",
	},
	"spear": {
		"hold": [Vector3(0.190, -0.290, -0.260), Vector3(-0.16, 0.16, -0.97), Vector3(-0.30, -0.94, -0.10)],
		"swings": [
			[[0.30, Vector3(0.250, -0.200, 0.020), Vector3(-0.17, 0.09, -0.98), Vector3(-0.50, -0.86, 0.0)],
				[0.46, Vector3(0.100, -0.150, -0.500), Vector3(-0.045, 0.06, -1.00), Vector3(-0.10, -0.99, -0.05)],
				[0.56, Vector3(0.100, -0.150, -0.500), Vector3(-0.045, 0.06, -1.00), Vector3(-0.10, -0.99, -0.05)],
				[0.76, Vector3(0.220, -0.240, -0.120), Vector3(-0.17, 0.12, -0.98), Vector3(-0.40, -0.91, -0.05)]],
		],
		"contact": 0.45, "wind": 0.45, "ahead": Vector3(0.060, -0.250, -0.560), "pokes": true, "thrust": true,
		"arc": 26.0, "targets": 1, "knock": 2.2, "stagger": 0.42, "head": 1.4, "stick": 0.054, "air": "melee_swing_light", "hit": "melee_hit_blade",
	},
	"shovel": {
		"hold": [Vector3(0.190, -0.270, -0.430), Vector3(0.24, 0.84, -0.48), Vector3(-0.70, -0.22, -0.68)],
		"swings": [
			[[0.30, Vector3(0.330, -0.090, -0.290), Vector3(0.58, 0.68, 0.44), Vector3(-0.52, -0.06, -0.85)],
				[0.48, Vector3(0.060, -0.180, -0.530), Vector3(0.02, 0.18, -0.98), Vector3(-0.95, -0.30, -0.08)],
				[0.64, Vector3(-0.160, -0.250, -0.400), Vector3(-0.90, -0.02, -0.43), Vector3(-0.34, -0.40, 0.85)]],
			[[0.30, Vector3(-0.120, -0.120, -0.340), Vector3(-0.80, 0.56, 0.20), Vector3(0.22, -0.05, -0.97)],
				[0.48, Vector3(0.080, -0.180, -0.530), Vector3(-0.04, 0.18, -0.98), Vector3(0.95, -0.30, -0.08)],
				[0.64, Vector3(0.270, -0.250, -0.410), Vector3(0.88, 0.02, -0.47), Vector3(0.40, -0.38, 0.83)]],
		],
		"heavy": [[0.30, Vector3(0.200, 0.050, -0.330), Vector3(0.24, 0.76, 0.60), Vector3(-0.90, 0.36, -0.16)],
			[0.50, Vector3(0.090, -0.140, -0.550), Vector3(-0.08, 0.46, -0.88), Vector3(-0.99, -0.04, 0.10)],
			[0.66, Vector3(0.040, -0.350, -0.460), Vector3(-0.20, -0.40, -0.89), Vector3(-0.98, 0.08, 0.18)]],
		"contact": 0.47, "wind": 0.50, "pry": 1.25, "left": -0.160,
		"arc": 85.0, "targets": 2, "knock": 5.0, "stagger": 0.50, "head": 1.2, "stick": 0.048, "air": "melee_swing_heavy", "hit": "melee_hit_metal_crowbar",
	},
	"riot_shield": {
		"hold": [Vector3(0.118, -0.445, -0.510), Vector3(-0.03, 0.98, 0.10), Vector3(-0.06, 0.10, -0.99)],
		"block": [Vector3(0.108, -0.340, -0.400), Vector3(0.0, 1.0, 0.03), Vector3(-0.02, 0.03, -1.0)],
		"swings": [
			[[0.26, Vector3(0.120, -0.360, -0.270), Vector3(0.02, 0.98, 0.18), Vector3(-0.04, 0.18, -0.98)],
				[0.40, Vector3(0.105, -0.250, -0.600), Vector3(0.0, 0.98, -0.20), Vector3(0.0, -0.20, -0.98)],
				[0.52, Vector3(0.105, -0.260, -0.590), Vector3(0.0, 0.98, -0.20), Vector3(0.0, -0.20, -0.98)]],
		],
		"beside": Vector3(0.0, 0.0, -0.210),
		"contact": 0.39, "wind": 0.45, "pry": 1.2, "floor_smash": true, "shoves": true,
		"arc": 100.0, "targets": 4, "knock": 8.5, "stagger": 0.90, "head": 1.0, "stick": 0.052, "air": "melee_swing_heavy", "hit": "melee_hit_wood_bat",
	},
}

# Middle of what the closed fist holds, from the wrist. The left hand mirrors it.
const FIST := Vector3(-0.031, 0.092, 0.010)
# An empty fist held up in front.
static var GUARD_TURN := Basis.from_euler(Vector3(0.50, -0.35, -0.30))
# Lowered and tipped forward while running.
const RUN := Vector3(0.050, -0.120, 0.070)
const RUN_TILT := -0.42

## What the blow is, besides the weapon that dealt it. Sent to other players, so only add to
## the end.
enum How { SWING, SMASH, KICK, SLAM, BURN }
## `swing_side` while a smash is held or under way.
const HEAVY := -1
## The part of a smash, from 0 to 1 over its cycle, that is the wind-up.
const COCKED := 0.30
const WIND := 0.45
const SMASH_CYCLE := 1.12  # The smash takes this much longer than a swing.
const KICK_BLOW := {"knock": 9.5, "stagger": 0.75}
const SLAM_BLOW := {"knock": 0.0, "stagger": 1.1}

static var SMASH_PUSH := 1.0  # Times what a full smash gives to whoever it throws back.
static var _paths := {}


static func has(kind: String) -> bool:
	return DEFS.has(kind)


static func of(kind: String) -> Dictionary:
	return DEFS.get(kind, {})


## How hard this blow shoves and how long it stops whoever it lands on.
static func blow(kind: String, how: int) -> Dictionary:
	match how:
		How.KICK:
			return KICK_BLOW
		How.SLAM:
			return SLAM_BLOW
		How.SMASH:
			var gun := of(kind)
			return {} if gun.is_empty() else {"knock": maxf(float(gun["knock"]) * 1.45, 8.0), "stagger": maxf(float(gun["stagger"]) * 1.8, 1.0), "floors": gun.has("floors") or gun.has("floor_smash")}
	return of(kind)


## Whether no vest softens it.
static func cleaves(kind: String, how: int) -> bool:
	return how == How.SMASH or how == How.SWING and of(kind).get("cleaves", false) == true


## How much harder it is on gear than its damage says.
static func cracks(kind: String, how: int) -> float:
	return (1.5 if how == How.SMASH else 1.0) * (1.5 if of(kind).get("cleaves", false) == true and how <= How.SMASH else 1.0)


## Extra against something of wood or glass. It takes a smash to lean all the way in; a light
## swing gets a third of it.
static func pry(kind: String, wooden_or_glass: bool, how: int = How.SWING) -> float:
	var extra := float(of(kind).get("pry", 1.0)) - 1.0 if wooden_or_glass else 0.0
	return 1.0 + extra * (1.0 if how == How.SMASH else 1.0 / 3.0)


## Seconds from the start of a swing until the weapon is as far back as it goes.
static func drawn_back(kind: String, side: int) -> float:
	return cycle(kind, side) * float(_path(kind, side)[2][0])


static func wind_time(kind: String) -> float:
	return float(of(kind).get("wind", WIND))


## Seconds one whole swing takes. A smash counts from the start of its wind-up.
static func cycle(kind: String, side: int = 0) -> float:
	return Weapons.cycle_time(kind) * (SMASH_CYCLE if side == HEAVY else 1.0)


## Seconds from letting go of a smash until it lands.
static func smash_contact(kind: String) -> float:
	return cycle(kind, HEAVY) * (float(DEFS[kind]["contact"]) - COCKED if DEFS[kind].has("heavy") else 0.18)


## Where the weapon is, from the eye. `at` runs from 0 to 1 over a swing, or is below zero at
## rest. `side` counts swings or is HEAVY, and `run` lowers it for a sprint.
static func place(kind: String, at: float, side: int = 0, run: float = 0.0) -> Transform3D:
	var gun: Dictionary = DEFS[kind]
	var fist: Vector3
	var turn: Quaternion
	var slid := 0.0
	if at < 0.0 or at >= 1.0:
		fist = gun["hold"][0]
		turn = _facing(gun["hold"][1], gun["hold"][2])
	else:
		var path := _path(kind, side)
		var i := 1
		while i < path.size() - 2 and at > float(path[i + 1][0]):
			i += 1
		var a: Array = path[i - 1]
		var b: Array = path[i]
		var c: Array = path[i + 1]
		var d: Array = path[mini(i + 2, path.size() - 1)]
		var span := float(c[0]) - float(b[0])
		var t := (at - float(b[0])) / span
		var before := float(a[0]) - float(b[0])
		var after := float(d[0]) - float(b[0])
		fist = (b[1] as Vector3).cubic_interpolate_in_time(c[1], a[1], d[1], t, span, before, after)
		turn = (b[2] as Quaternion).spherical_cubic_interpolate_in_time(c[2], a[2], d[2], t, span, before, after)
		slid = lerpf(b[3], c[3], smoothstep(0.0, 1.0, t)) * float(gun.get("slide", 0.0))
	var basis := Basis(turn)
	if run > 0.0:
		fist += RUN * run
		basis = Basis(Vector3.RIGHT, RUN_TILT * run) * basis
	# Sliding lets the handle run up through the right fist, toward the left one.
	return Transform3D(basis, fist + basis.x * slid)


## The point on the handle the right fist is on.
static func grip(kind: String, tool: Transform3D, at: float, side: int = 0) -> Vector3:
	var gun: Dictionary = DEFS[kind]
	if not gun.has("slide") or at < 0.0:
		return tool.origin
	var path := _path(kind, side)
	var i := 1
	while i < path.size() - 2 and at > float(path[i + 1][0]):
		i += 1
	var t := clampf((at - float(path[i][0])) / (float(path[i + 1][0]) - float(path[i][0])), 0.0, 1.0)
	return tool.origin - tool.basis.x * lerpf(path[i][3], path[i + 1][3], smoothstep(0.0, 1.0, t)) * float(gun["slide"])


## A fist closed on the handle: the head end leaves on the thumb's side, and the knuckles
## face the way it strikes.
static func fist(tool: Transform3D, at: Vector3, left: bool = false) -> Transform3D:
	var hand := Basis(tool.basis.z, -tool.basis.y, tool.basis.x)
	var middle := Vector3(-FIST.x, FIST.y, FIST.z) if left else FIST
	return Transform3D(hand, at - hand * middle)


## Whether the left hand is on it as well.
static func two_handed(gun: Dictionary) -> bool:
	return gun.has("left") or gun.has("ahead") or gun.has("beside")


## Where the left fist is, from the right one's place on it.
static func left_place(gun: Dictionary, tool: Transform3D) -> Vector3:
	if gun.has("beside"):
		return gun["beside"]
	if gun.has("ahead"):
		return Vector3(clampf(((gun["ahead"] as Vector3) - tool.origin).dot(tool.basis.x), 0.17, 0.60), 0.0, 0.0)
	return Vector3(float(gun["left"]), 0.0, 0.0)


## Held up to stop what comes.
static func raised(kind: String) -> Transform3D:
	var at: Array = DEFS[kind]["block"]
	return Transform3D(Basis(_facing(at[1], at[2])), at[0])


## Where the swing is on the clock when it lands, in seconds from the start.
static func contact(kind: String, side: int = 0) -> float:
	if side == HEAVY:
		return COCKED * cycle(kind, HEAVY) + smash_contact(kind)
	return Weapons.cycle_time(kind) * float(DEFS[kind]["contact"])


## How far drawn back a swing is, and how far the weight has gone in behind it, both from 0 to 1.
static func effort(kind: String, at: float, side: int = 0) -> Vector2:
	if at < 0.0:
		return Vector2.ZERO
	var cocked := float(_path(kind, side)[2][0])
	var lands := contact(kind, side) / cycle(kind, side)
	var thrown := smoothstep(cocked, lands, at)
	return Vector2(smoothstep(0.0, cocked, at) * (1.0 - thrown), thrown * (1.0 - smoothstep(0.70, 1.0, at)))


static func _path(kind: String, side: int) -> Array:
	side = HEAVY if side < 0 else side % (DEFS[kind]["swings"] as Array).size()
	var key := "%s%d" % [kind, side]
	if not _paths.has(key):
		var gun: Dictionary = DEFS[kind]
		var hold: Array = gun["hold"]
		var rest := _facing(hold[1], hold[2])
		var made := [[-0.2, hold[0], rest, 0.0], [0.0, hold[0], rest, 0.0]]
		for step: Array in (_smash_of(gun) if side == HEAVY else gun["swings"][side]):
			made.append([step[0], step[1], _facing(step[2], step[3]), step[4] if step.size() > 4 else 0.0])
		made.append_array([[1.0, hold[0], rest, 0.0], [1.2, hold[0], rest, 0.0]])
		_paths[key] = made
	return _paths[key]


## A weapon without a smash of its own holds back its first swing, so that starts where it is cocked.
static func _smash_of(gun: Dictionary) -> Array:
	if gun.has("heavy"):
		return gun["heavy"]
	var made := []
	var from := float(gun["swings"][0][0][0])
	var way := float(gun["contact"]) - from
	for step: Array in gun["swings"][0]:
		var own := step.duplicate()
		own[0] = COCKED + (float(step[0]) - from) * 0.18 / way
		made.append(own)
	return made


static func _facing(head: Vector3, edge: Vector3) -> Quaternion:
	var along := head.normalized()
	var up := -(edge - along * edge.dot(along)).normalized()
	return Basis(along, up, along.cross(up)).get_rotation_quaternion()

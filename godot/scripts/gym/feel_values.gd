extends RefCounted
## The numbers that decide how moving, aiming and shooting feel, for the sliders of the motion gym.
##
## Each one lives where it always did, as a `static var` in the script that uses it, and the game
## only ever reads it. The gym is the one place that writes them, and `leave` puts the real ones
## back. What was tuned is kept in a file of its own, and `as_text` is what goes back into the
## source with scripts/apply-feel.py.

const Legacy := preload("res://scripts/gym/legacy_feel.gd")
const QuietSave := preload("res://scripts/quiet_save.gd")
const HandlingScript := preload("res://scripts/weapon_handling.gd")
const SAVED := "user://gym_feel.cfg"
const TITLE := "XENIA FEEL"
const NEAR := 0.00001

const FILES := {
	"player.gd": preload("res://scripts/player.gd"),
	"player_movement_tech.gd": preload("res://scripts/player_movement_tech.gd"),
	"orbit_camera.gd": preload("res://scripts/orbit_camera.gd"),
	"view_punch.gd": preload("res://scripts/view_punch.gd"),
	"weapon_sights.gd": preload("res://scripts/weapon_sights.gd"),
	"mockup_human.gd": preload("res://scripts/mockup_human.gd"),
	"stealth_stance.gd": preload("res://scripts/stealth/stealth_stance.gd"),
	"gun_feel.gd": preload("res://scripts/gun_feel.gd"),
	"rounds.gd": preload("res://scripts/ballistics/rounds.gd"),
	"parkour_mantle.gd": preload("res://scripts/parkour_mantle.gd"),
	"vehicle_physics.gd": preload("res://scripts/vehicles/vehicle_physics.gd"),
	"melee.gd": preload("res://scripts/melee.gd"),
	"zombie.gd": preload("res://scripts/zombie.gd"),
	"zombie_balance.gd": preload("res://scripts/zombie_balance.gd"),
	"lock_cylinder.gd": preload("res://scripts/locks/lock_cylinder.gd"),
	"lock_work.gd": preload("res://scripts/locks/lock_work.gd"),
}

## [what it is called, file, name there, least, most, step, unit]
const GROUPS := {
	"Moving": [
		["Walk speed", "player.gd", "WALK_SPEED", 1.5, 7.0, 0.1, "m/s"],
		["Sprint speed", "player.gd", "SPRINT_SPEED", 4.0, 12.0, 0.1, "m/s"],
		["Tactical sprint speed", "player.gd", "TAC_SPRINT_SPEED", 5.0, 16.0, 0.1, "m/s"],
		["Tactical sprint lasts", "player.gd", "TAC_SPRINT_TIME", 1.0, 10.0, 0.1, "s"],
		["Crouch speed", "player.gd", "CROUCH_SPEED", 0.6, 4.0, 0.1, "m/s"],
		["Crawling speed", "stealth_stance.gd", "PRONE_SPEED", 0.4, 3.0, 0.05, "m/s"],
		["Speeding up", "player.gd", "ACCEL", 6.0, 120.0, 1.0, "m/s²"],
		["Stopping", "player.gd", "DECEL", 6.0, 120.0, 1.0, "m/s²"],
		["Turning around", "player.gd", "TURN_ACCEL", 6.0, 140.0, 1.0, "m/s²"],
	],
	"Jumping": [
		["Steering in the air", "player.gd", "AIR_ACCEL", 0.0, 60.0, 1.0, "m/s²"],
		["Jump strength", "player.gd", "JUMP_VELOCITY", 3.0, 14.0, 0.1, "m/s"],
		["Gravity", "player.gd", "GRAVITY", 6.0, 40.0, 0.1, "m/s²"],
		["Pull on the way down", "player.gd", "FALL_PULL", 0.5, 2.5, 0.05, "x gravity"],
		["Jump pressed early", "player.gd", "JUMP_EARLY", 0.0, 0.4, 0.01, "s"],
		["Jump pressed late", "player.gd", "JUMP_LATE", 0.0, 0.4, 0.01, "s"],
	],
	"Slides": [
		["Speed needed to slide", "player_movement_tech.gd", "SLIDE_MIN_SPEED", 2.0, 9.0, 0.1, "m/s"],
		["How far a slide carries", "player_movement_tech.gd", "SLIDE_TIME_FLAT", 0.3, 2.5, 0.02, "s"],
		["Speed a slide ends at", "player_movement_tech.gd", "SLIDE_END_SPEED", 0.5, 5.0, 0.05, "m/s"],
		["Dive height", "player_movement_tech.gd", "DIVE_UP", 0.5, 6.0, 0.05, "m/s"],
		["Dive hang", "player_movement_tech.gd", "DIVE_GRAVITY", 0.3, 1.5, 0.01, "x gravity"],
		["Skid after a dive", "player_movement_tech.gd", "DIVE_SKID", 0.1, 1.5, 0.02, "s"],
	],
	"Climbing": [
		["Reach for a ledge", "parkour_mantle.gd", "REACH", 0.5, 1.8, 0.01, "m"],
		["Time to vault over", "parkour_mantle.gd", "VAULT_TIME", 0.4, 2.0, 0.02, "x"],
		["Time to climb up", "parkour_mantle.gd", "CLIMB_TIME", 0.4, 2.0, 0.02, "x"],
	],
	"Aiming": [
		["Bringing up the sights", "weapon_sights.gd", "RAISE_PACE", 0.2, 2.0, 0.01, "x"],
		["Sprint to first shot", "player.gd", "SPRINT_TO_FIRE", 0.0, 0.8, 0.01, "s"],
		["Tactical sprint to first shot", "player.gd", "TAC_TO_FIRE", 0.0, 1.0, 0.01, "s"],
		["Camera comes in", "orbit_camera.gd", "AIM_LAG", 2.0, 40.0, 0.5, ""],
		["Camera distance", "orbit_camera.gd", "AIM_DISTANCE", 1.25, 3.5, 0.02, "m"],
		["Camera to the side", "orbit_camera.gd", "AIM_SHOULDER", 0.0, 1.6, 0.01, "m"],
		["Bullet speed", "rounds.gd", "SPEED", 0.1, 2.0, 0.01, "x"],
		["Bullet drop", "rounds.gd", "DROP", 0.0, 5.0, 0.05, "x"],
		["Power lost on the way", "rounds.gd", "FADE", 0.0, 4.0, 0.05, "x"],
	],
	"Camera": [
		["Distance", "orbit_camera.gd", "DISTANCE", 1.25, 5.0, 0.02, "m"],
		["Height", "orbit_camera.gd", "HEIGHT", 1.2, 2.2, 0.01, "m"],
		["Shoulder", "orbit_camera.gd", "SHOULDER", 0.0, 1.6, 0.01, "m"],
		["Follows sideways", "orbit_camera.gd", "FOLLOW_FLAT", 4.0, 80.0, 1.0, ""],
		["Follows up and down", "orbit_camera.gd", "FOLLOW_UP", 2.0, 60.0, 1.0, ""],
		["Dips in a crouch", "orbit_camera.gd", "CROUCH_DROP", 0.0, 0.8, 0.01, "m"],
		["Settles after a landing", "orbit_camera.gd", "LANDING_SETTLE", 0.1, 1.0, 0.01, "s"],
		["View in a sprint", "orbit_camera.gd", "SPRINT_FOV", 80.0, 100.0, 0.5, "°"],
		["View in a tactical sprint", "orbit_camera.gd", "TAC_SPRINT_FOV", 80.0, 110.0, 0.5, "°"],
	],
	"Body": [
		["Blend between moves", "mockup_human.gd", "BLEND_TIME", 0.02, 0.6, 0.01, "s"],
		["Into and out of a crouch", "mockup_human.gd", "CROUCH_TIME", 0.05, 0.8, 0.01, "s"],
		["Settling into a stand", "mockup_human.gd", "STAND_TIME", 0.05, 0.8, 0.01, "s"],
		["Landing", "mockup_human.gd", "PLAYER_LAND_TIME", 0.13, 0.8, 0.01, "s"],
		["Gun up and down", "mockup_human.gd", "CARRY_TIME", 0.05, 0.8, 0.01, "s"],
		["Changing guns", "mockup_human.gd", "SWAP_FADE", 0.04, 0.6, 0.01, "s"],
		["Hips bounce", "mockup_human.gd", "HIP_BOB", 0.0, 1.2, 0.01, "x"],
		["Lean into hills", "mockup_human.gd", "HILL_LEAN", 0.0, 0.8, 0.01, "rad"],
		["Limp, hips sink", "mockup_human.gd", "LIMP_DROP", 0.0, 0.2, 0.005, "m"],
		["Limp, back leans", "mockup_human.gd", "LIMP_LEAN", 0.0, 0.8, 0.01, "rad"],
	],
	"Melee": [
		["Smash throws them back", "melee.gd", "SMASH_PUSH", 0.5, 1.6, 0.05, "x"],
	],
	"Infected": [
		["Hits push them", "zombie_balance.gd", "PUSH", 0.0, 1.5, 0.02, "m/s"],
		["Lean before they fall", "zombie_balance.gd", "FALLS_AT", 0.2, 2.0, 0.02, "m"],
		["Bullets to the body count", "zombie.gd", "FLESH_TAKES", 0.3, 1.0, 0.01, "x"],
		["Get up again once", "zombie.gd", "NOT_DONE", 0.0, 100.0, 1.0, "%"],
		["Grab instead of hit", "zombie.gd", "GRABS", 0.0, 100.0, 1.0, "%"],
		["Your pace while held", "zombie.gd", "HELD_PACE", 0.1, 1.0, 0.01, "x"],
		["Pull this far to get loose", "zombie.gd", "PULLS_FREE", 0.3, 8.0, 0.1, "m"],
	],
	"Cars": [
		["Steering at speed", "vehicle_physics.gd", "STEER_BITE", 0.5, 1.6, 0.01, "x"],
		["Grip at the back", "vehicle_physics.gd", "REAR_GRIP", 0.8, 1.3, 0.01, "x front"],
		["Grip left in a slide", "vehicle_physics.gd", "SLIDE_GRIP", 0.5, 1.0, 0.01, "x"],
		["Help with countersteering", "vehicle_physics.gd", "COUNTER_HELP", 0.0, 1.0, 0.01, "x"],
		["Throttle breaks the tail loose", "vehicle_physics.gd", "POWER_OVER", 0.0, 0.15, 0.005, ""],
		["Throttle spins the wheels", "vehicle_physics.gd", "SPIN", 0.0, 1.0, 0.01, "x"],
		["Power in a slide", "vehicle_physics.gd", "SLIDE_POWER", 0.0, 2.0, 0.01, "x"],
		["Handbrake lets the tail go", "vehicle_physics.gd", "HAND_SLIP", 0.1, 1.0, 0.01, "x"],
		["Braking swings the tail", "vehicle_physics.gd", "BRAKE_TURN", 0.0, 1.4, 0.01, "x"],
		["Weight shift when lifting off", "vehicle_physics.gd", "LIFT_DRAG", 0.0, 6.0, 0.05, "m/s²"],
		["Swinging dies down", "vehicle_physics.gd", "SWING_CALM", 0.0, 4.0, 0.05, "/s"],
		["Grip on a wet road", "vehicle_physics.gd", "WET_GRIP", 0.4, 1.0, 0.01, "x dry"],
		["Grip on snow", "vehicle_physics.gd", "SNOW_GRIP", 0.5, 1.6, 0.01, "x"],
		["Dirt bike: throttle digs in", "vehicle_physics.gd", "BIKE_DIG", 0.0, 0.3, 0.01, ""],
		["Dirt bike: how far it slides", "vehicle_physics.gd", "BIKE_FAR", 0.2, 1.2, 0.01, "rad"],
		["Dirt bike: rider steadies it", "vehicle_physics.gd", "RIDER_HOLD", 0.0, 1.0, 0.01, "x"],
		["Dirt bike: countersteers itself", "vehicle_physics.gd", "RIDER_COUNTER", 0.0, 1.0, 0.01, "x"],
	],
	"Locks": [
		["Room for the right spot", "lock_cylinder.gd", "SPOT", 3.0, 30.0, 0.5, "°"],
		["Gives near the spot", "lock_cylinder.gd", "GIVES", 10.0, 90.0, 1.0, "°"],
		["Clicks tell from", "lock_cylinder.gd", "HEARD", 4.0, 60.0, 1.0, "°"],
		["Time to turn", "lock_cylinder.gd", "TURN_TIME", 0.1, 1.5, 0.02, "s"],
		["Pick lasts while it shakes", "lock_cylinder.gd", "PICK_LASTS", 0.2, 4.0, 0.05, "s"],
		["Pick speed, mouse", "lock_work.gd", "MOUSE", 0.05, 1.0, 0.01, "°"],
		["Pick speed, stick", "lock_work.gd", "STICK", 40.0, 400.0, 5.0, "°/s"],
	],
}

## What moving a slider does, where its name alone does not say it.
const HINTS := {
	"PUSH": "What one point of damage does to their balance. Higher staggers and drops them sooner.",
	"FALLS_AT": "Higher lets them catch themselves from further off their feet.",
	"GRABS": "Hitting, kicking or shooting it hard enough breaks the hold. So does pulling away.",
	"FLESH_TAKES": "Lower takes more pistol and rifle rounds to the body. The head stays the same.",
	"NOT_DONE": "How many of those you drop with shots to the body were not finished yet.",
	"ACCEL": "Higher gets to full speed sooner. Lower feels heavier.",
	"DECEL": "Higher stops on the spot. Lower glides to a stop.",
	"TURN_ACCEL": "Higher snaps around. Lower carries the old direction on.",
	"AIR_ACCEL": "Higher lets you change direction in a jump.",
	"JUMP_VELOCITY": "Higher jumps further and higher.",
	"GRAVITY": "Higher is quicker and heavier. Lower floats.",
	"FALL_PULL": "Higher drops faster than it rises, so a jump feels less floaty.",
	"JUMP_EARLY": "How long before landing a press still counts.",
	"JUMP_LATE": "How long after running off an edge a press still counts.",
	"SLIDE_TIME_FLAT": "Higher slides further.",
	"SLIDE_END_SPEED": "Higher comes out of a slide faster.",
	"REACH": "Higher grabs ledges from further away.",
	"VAULT_TIME": "Lower goes over faster.",
	"CLIMB_TIME": "Lower gets up faster.",
	"RAISE_PACE": "Lower brings the sights up faster.",
	"SPRINT_TO_FIRE": "Lower shoots sooner after a sprint.",
	"TAC_TO_FIRE": "Lower shoots sooner after a tactical sprint.",
	"AIM_LAG": "Higher snaps in. Lower eases in.",
	"FOLLOW_FLAT": "Higher sticks to you. Lower trails behind.",
	"FOLLOW_UP": "Higher bobs with every step. Lower smooths it out.",
	"BLEND_TIME": "Higher flows from move to move. Lower is snappier.",
	"PER_KICK": "Higher shakes the view more with each shot.",
	"CLIMB": "Higher pushes the aim up more with each shot.",
	"PATH": "Higher makes each gun's own path wider. At zero it goes straight up.",
	"CHANCE": "At zero every burst goes the same way. Higher is less predictable.",
	"HOLD_BACK": "Lower keeps climbing for longer. Higher settles by itself.",
	"CONTROL": "At 1 the aim stays where you pulled it. At zero it drops below after a burst.",
	"START_OVER": "Lower rewards short bursts sooner.",
	"CLICK_EARLY": "How long before the gun is ready a click still fires.",
	"WEIGHT": "Higher leaves the gun behind more as you turn, in first person.",
	"SWING": "Lower swings further past and back. Higher settles sooner.",
	"recoil": "Higher climbs more with each shot.",
	"recover": "Higher comes back to the target sooner.",
	"spread": "Higher scatters shots more from the hip.",
	"STEER_BITE": "Higher turns in harder at speed. Lower is calmer.",
	"REAR_GRIP": "Higher keeps the tail planted. Lower slides sooner.",
	"SLIDE_GRIP": "Lower makes slides longer and wilder.",
	"COUNTER_HELP": "Higher catches slides for you. At zero it is all you.",
	"POWER_OVER": "Higher swings the tail out sooner on full throttle in a tight bend.",
	"SPIN": "Higher lets the throttle push the tail out further.",
	"SLIDE_POWER": "Higher keeps more speed while sliding.",
	"HAND_SLIP": "Higher swings the tail out faster on the handbrake.",
	"BRAKE_TURN": "Higher swings the tail out when you brake hard into a bend.",
	"LIFT_DRAG": "Higher tips the weight forward when you let go of the throttle.",
	"BIKE_DIG": "Higher lets full throttle slide the bike sooner on dirt and snow.",
	"BIKE_FAR": "Higher lets the tail swing further out before the rider catches it.",
	"RIDER_HOLD": "Higher keeps a sliding bike calmer. Lower leaves more of it to you.",
	"RIDER_COUNTER": "Higher straightens a slide by itself sooner.",
	"WET_GRIP": "Lower slides more in the rain. Pick Rain above to feel it.",
	"SNOW_GRIP": "Lower slides more in the snow. Pick Snow above to feel it.",
	"SWING_CALM": "Higher settles the car sooner after a slide.",
	"SPOT": "Higher is easier. A harder lock and less practice make it smaller.",
	"GIVES": "Higher lets the lock turn a little from further off.",
	"HEARD": "Higher clicks differently from further off, so the spot is found sooner.",
	"TURN_TIME": "Lower opens faster once the pick is right.",
	"PICK_LASTS": "Higher gives you longer to let go when it shakes.",
	"MOUSE": "Higher moves the pick faster with the mouse.",
	"STICK": "Higher moves the pick faster with the stick.",
	"SMASH_PUSH": "Higher throws infected further with a fully charged smash.",
}

## The same for every gun.
const ALL_GUNS := [
	["Bringing up the sights", "weapon_sights.gd", "RAISE_PACE", 0.2, 2.0, 0.01, "x"],
	["Jolt of the view", "view_punch.gd", "PER_KICK", 0.0, 90.0, 1.0, "x"],
	["How far the aim climbs", "gun_feel.gd", "CLIMB", 0.0, 2.5, 0.02, "x"],
	["Wander to the sides", "gun_feel.gd", "PATH", 0.0, 2.5, 0.02, "x"],
	["Chance in the kick", "gun_feel.gd", "CHANCE", 0.0, 1.0, 0.01, "x"],
	["Comes back while firing", "gun_feel.gd", "HOLD_BACK", 0.0, 1.5, 0.02, "x"],
	["Your pull counts", "gun_feel.gd", "CONTROL", 0.0, 1.0, 0.02, "x"],
	["Pause that starts the kick over", "gun_feel.gd", "START_OVER", 0.05, 1.5, 0.01, "s"],
	["Early clicks count", "gun_feel.gd", "CLICK_EARLY", 0.0, 0.3, 0.01, "s"],
	["Weight of the gun", "gun_feel.gd", "WEIGHT", 0.0, 2.5, 0.02, "x"],
	["Swing dies down", "gun_feel.gd", "SWING", 0.3, 1.5, 0.01, "x"],
]
## For the gun in hand: a text key is in weapons.gd, and a number is a place in RECOIL of weapon_handling.gd.
const ONE_GUN := [
	["Aim climbs", "recoil", 0.0, 0.25, 0.001, "rad"],
	["Aim comes back", "recover", 1.0, 25.0, 0.1, ""],
	["Bullet spread", "spread", 0.0, 0.12, 0.001, ""],
	["Shots a minute", "rpm", 30.0, 1400.0, 5.0, ""],
	["Gun pushes back", 0, 0.0, 0.2, 0.001, "m"],
	["Muzzle rises", 1, 0.0, 0.5, 0.001, "rad"],
	["Gun rolls", 2, 0.0, 0.2, 0.001, "rad"],
	["Gun settles", 3, 0.04, 1.0, 0.01, "s"],
]

## What the game really has, by id, for everything that a slider has touched. An id is a file and a name.
static var _real: Dictionary[String, float] = {}
static var _tuned: Dictionary[String, float] = {}
static var comparing := false


static func id_of(row: Array) -> String:
	return "%s %s" % [row[1], row[2]]


static func gun_id(kind: String, key: Variant) -> String:
	return "weapon_handling.gd %s RECOIL[%d]" % [kind, key] if key is int else "weapons.gd %s %s" % [kind, key]


## The rows that this gun has a number for, as [label, id, least, most, step, unit].
static func gun_rows(kind: String) -> Array:
	var rows := []
	for row: Array in ONE_GUN:
		var id := gun_id(kind, row[1])
		if known(id):
			rows.append([row[0], id, row[2], row[3], row[4], row[5]])
	return rows


static func known(id: String) -> bool:
	return read(id) != INF


## What the game uses now. INF if there is no such number.
static func read(id: String) -> float:
	var words := id.split(" ")
	if words.size() == 2 and FILES.has(words[0]):
		var found: Variant = FILES[words[0]].get(words[1])
		return float(found) if found is float else INF
	if words.size() != 3:
		return INF
	if words[0] == "weapons.gd" and Weapons.DEFS.has(words[1]):
		return float(Weapons.DEFS[words[1]].get(words[2], INF))
	if words[0] == "weapon_handling.gd" and HandlingScript.RECOIL.has(words[1]):
		return float(HandlingScript.RECOIL[words[1]][int(words[2])])
	return INF


static func _write(id: String, value: float) -> void:
	var words := id.split(" ")
	if words.size() == 2:
		FILES[words[0]].set(words[1], value)
	elif words[0] == "weapons.gd":
		Weapons.DEFS[words[1]][words[2]] = value
	else:
		HandlingScript.RECOIL[words[1]][int(words[2])] = value


static func real(id: String) -> float:
	return _real.get(id, read(id))


## What the slider says, which is not in use while the real game is being played.
static func value(id: String) -> float:
	return _tuned.get(id, real(id))


static func changed(id: String) -> bool:
	return _tuned.has(id)


static func count() -> int:
	return _tuned.size()


static func tune(id: String, to: float) -> void:
	if not known(id):
		return
	if comparing:
		compare(false)  # What is moved is felt.
	if not _real.has(id):
		_real[id] = read(id)
	if absf(to - _real[id]) < NEAR:
		_tuned.erase(id)
	else:
		_tuned[id] = to
	_write(id, value(id))


## Three ways for the cars to start tuning from.
const CAR_MOODS := {
	"Planted": {"REAR_GRIP": 1.12, "COUNTER_HELP": 0.88, "POWER_OVER": 0.0, "SPIN": 0.5, "HAND_SLIP": 0.42, "BRAKE_TURN": 0.4, "SWING_CALM": 1.5},
	"Balanced": {},
	"Loose": {"REAR_GRIP": 0.97, "COUNTER_HELP": 0.7, "POWER_OVER": 0.07, "SPIN": 0.95, "HAND_SLIP": 0.6, "BRAKE_TURN": 1.0, "LIFT_DRAG": 3.0},
}


static func set_mood(mood: String) -> void:
	for row: Array in GROUPS["Cars"]:
		var id := id_of(row)
		tune(id, float(CAR_MOODS[mood].get(row[2], real(id))))


static func reset(id: String) -> void:
	tune(id, real(id))


static func reset_all() -> void:
	for id: String in _tuned.keys():
		reset(id)


## Everything that is changed, as {id: number}.
static func changes() -> Dictionary:
	return _tuned.duplicate()


## These changes and no others.
static func put_changes(to: Dictionary) -> void:
	reset_all()
	for id: String in to:
		tune(id, to[id])


## Whether these are the changes there are now. What the game has by itself since then is no change.
static func same(as_these: Dictionary) -> bool:
	for id: String in _tuned:
		if absf(float(as_these.get(id, INF)) - _tuned[id]) >= NEAR:
			return false
	return as_these.keys().all(func(id: String) -> bool: return _tuned.has(id) or not known(id) or absf(float(as_these[id]) - real(id)) < NEAR)


## Every number that can be tuned, as the game has it now: {id: number}.
static func everything() -> Dictionary:
	var found := {}
	for group: String in GROUPS:
		for row: Array in GROUPS[group]:
			found[id_of(row)] = real(id_of(row))
	for row: Array in ALL_GUNS:
		found[id_of(row)] = real(id_of(row))
	for kind: String in Weapons.DEFS:
		for row: Array in gun_rows(kind):
			found[row[1]] = real(row[1])
	return found


## Changes that were made when the game had an older feel, so that they still feel the same: what
## they left alone gets the number that it had then. `base` says how many feels had been retired.
static func since(these: Dictionary, base: int) -> Dictionary:
	var full := these.duplicate()
	if base >= 0 and base < Legacy.ALL.size():
		var then: Dictionary = Legacy.ALL[base]["feel"]
		for id: String in then:
			if not full.has(id) and known(id) and absf(then[id] - real(id)) >= NEAR:
				full[id] = then[id]
	return full


## The real game's feel for a moment, without losing what was tuned.
static func compare(on: bool) -> void:
	comparing = on
	for id: String in _tuned:
		_write(id, _real[id] if on else _tuned[id])


## Into the gym: what was tuned last time counts again.
static func enter() -> void:
	comparing = false
	var file := ConfigFile.new()
	if file.load(SAVED) != OK or not file.has_section("tuned"):
		return
	var kept := {}
	for id: String in file.get_section_keys("tuned"):
		var number: Variant = file.get_value("tuned", id)
		if (number is float or number is int) and is_finite(number):
			kept[id] = float(number)
	put_changes(since(kept, int(file.get_value("about", "base", 0))))


static func save() -> void:
	var file := ConfigFile.new()
	if not _tuned.is_empty():
		file.set_value("about", "base", Legacy.ALL.size())
	for id: String in _tuned:
		file.set_value("tuned", id, _tuned[id])
	QuietSave.put(SAVED, file.encode_to_text())


## Out of the gym: the rest of the game never sees any of it.
static func leave() -> void:
	save()
	for id: String in _real:
		_write(id, _real[id])
	_real.clear()
	_tuned.clear()
	comparing = false


## One line for each number that was changed, for scripts/apply-feel.py.
static func as_text() -> String:
	var lines := [TITLE]
	var ids := _tuned.keys()
	ids.sort()
	for id: String in ids:
		lines.append("%s %s -> %s" % [id, short(_real[id]), short(_tuned[id])])
	return "\n".join(lines)


static func short(number: float) -> String:
	return String.num(snappedf(number, 0.0001), 4)

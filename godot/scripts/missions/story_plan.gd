extends RefCounted
## The missions with a story. Each is a row of steps, and each step is a place with something to do
## there. What is found at one place says where the next is.
##
## A step has:
##   do      one of Do, see below
##   spot    where, as frame_of() reads it
##   title   what it is called on the map, and `line` under it
##   prompt  what the use key does there
##   note    [heading, words] that can be read there, and in the journal from then on
##   voice   a line of story_clips.gd that is heard when the step is done
##   guards  infected that wait there: [kind, spot, variant, which look or ""]. The first has a name if `who` is set
##   air     [spot, metres]: until this step is done, whoever is on the mission cannot breathe there
##   ends    (of the mission) what the last word on it is
##   pays    what is thrown onto the ground when it is done, see loot_spill.gd
##
## A step is known by one number, its leg. These are in saves and are sent between games, so new
## missions go at the end, and a mission that is out keeps its steps in their order.

const Places := preload("res://scripts/world_gen/live_places.gd")
const Holdouts := preload("res://scripts/poi_holdouts/holdout_sites.gd")
const Under := preload("res://scripts/world_gen/storm_drains/drain_sites.gd")
const Spots := preload("res://scripts/survivors/hiding_spots.gd")
const Zombie := preload("res://scripts/zombie.gd")
const Variants := Zombie.Variants

## FIND is read or searched, and by anybody who comes across it, whatever they have done so far.
## BOARD is a panel of levers that go over in one order, and then has to be held while it runs.
## CLEAR is done when its guards are down. FETCH puts something into the field pack, and DELIVER
## takes it out again. OTHER is done when some other system says so, see finish_other() of the rules.
enum Do { FIND, BOARD, CLEAR, FETCH, DELIVER, OTHER }

const STEPS := 16  # The most that one mission can have.
const NEAR := 60.0  # Metres. Whoever is this near when a step is done has done it too.

const RELIEF_ORDER := "MOVEMENT ORDER, RELIEF TWO\n\nThree trucks. Insulin, antibiotics, dressings.\nRed Mesa Airfield to Kelp Bay City Hospital.\nThe highway south is blocked. Go round by the mountains.\nKeep radio watch with the Fire Lookout.\n\nOn the back, in pencil:\n\nThey had to leave me, with this leg. Vega said a day, two at the most. It has been nine.\nIf your legs are good, go up to the lookout and ask where she sent them.\nPvt. Tom Adair"
const RELIEF_LOG := "LOG, FIRE LOOKOUT. R. CALDER\n\nDay 6, 21:40. Three sets of headlights on the lodge road. It is Relief Two, a Sergeant Vega. She wants somewhere with one way in.\n21:55. Sent them to the West Adit at Cinder Ridge. Rock on every side of you.\n\nDay 7, 02:10. Vega again. The air in there is bad and the fan will not start.\n02:20. Told her what my father told me, who worked that hill. Fuel first. Then the pump, or it runs dry. Then the fan. The lamps last, always last, or the whole panel trips.\n02:50. No answer.\n\nDay 8. No answer.\n\nI sent them in there."

const MISSIONS: Array[Dictionary] = [
	{
		"id": &"relief_two", "title": "Relief Two", "after": -1, "call": "relief_call",
		"tells": "A convoy with medicine never reached Kelp Bay",
		"steps": [
			{"do": Do.FIND, "spot": [&"post", &"valley_checkpoint", Vector3(-4.7, 0.1, -2.6), 25.0], "prop": &"soldier",
				"title": "Look around Checkpoint 1", "line": "Relief Two's beacon is sending from there", "prompt": "Search the soldier", "note": ["In his breast pocket", RELIEF_ORDER]},
			{"do": Do.FIND, "spot": [&"pad", &"fire_lookout", Vector3(3.45, 13.82, -13.6), 70.0], "prop": &"log",
				"title": "Ask at the Fire Lookout", "line": "She kept radio watch for the convoy", "prompt": "Read the log", "note": ["On the desk, beside the radio", RELIEF_LOG]},
			{"do": Do.BOARD, "spot": [&"way", "cinder_ridge_1", Vector3(4.6, 0.0, 0.6), 0.0], "prop": &"fan", "prompt": "Throw the lever",
				"title": "Start the fan at the West Adit", "line": "The log at the lookout says in what order", "levers": ["Lamps", "Fan", "Fuel", "Pump"], "order": [2, 3, 1, 0],
				"runs": 75.0, "running": "Hold on while the air clears", "air": [[&"room", &"cr_stope", Vector2.ZERO, 0.0], 15.0], "ways": [[&"cinder_ridge", -147.0, -2.0], [&"cinder_ridge", -92.0, 14.0], [&"cinder_ridge", -113.0, 26.0], [&"cinder_ridge", -138.0, 20.0], [&"cinder_ridge", -88.0, -2.0]]},
			{"do": Do.CLEAR, "spot": [&"room", &"cr_stope", Vector2(0.0, 1.0), 0.0],
				"title": "Find Relief Two", "line": "Through the West Adit, as far as it goes", "who": "Sergeant Vega",
				"guards": [[Zombie.Kind.WALKER, [&"room", &"cr_stope", Vector2(-2.6, 0.6), 90.0], Variants.HOWLER, "WOMAN"], [Zombie.Kind.WALKER, [&"room", &"cr_stope", Vector2(2.4, 1.4), 200.0], Variants.ARMORED, "RUNNER"],
					[Zombie.Kind.WALKER, [&"room", &"cr_stope", Vector2(0.6, -3.0), 20.0], Variants.PLAIN, ""], [Zombie.Kind.RUNNER, [&"room", &"cr_stope", Vector2(-0.8, 3.4), 140.0], Variants.ARMORED, "RUNNER"]]},
			{"do": Do.FETCH, "spot": [&"room", &"cr_stope", Vector2(-5.2, 3.1), 90.0], "prop": &"cases", "item": "medicine",
				"title": "Take the medicine", "line": "Their cases are still stacked in the stope", "prompt": "Take a medicine case", "voice": "relief_tape"},
			{"do": Do.DELIVER, "spot": [&"room", &"kc_hospital", Vector2(1.5, 3.55), 180.0], "prop": &"cabinet", "item": "medicine",
				"title": "Bring the medicine to Dr. Reyes", "line": "Kelp Bay City, in the hospital basement", "prompt": "Put the medicine in the cabinet", "voice": "relief_reyes",
				"pays": [["cash", 900], ["scrap", 90], ["medkit", 2], ["armor", 2], ["blueprint", 1], ["gun", 1, "scar", 3]]},
		],
	},
	{
		"id": &"reyes", "title": "The Last Doctor", "after": 0, "call": "reyes_call",
		"tells": "Dr. Reyes is on the radio, and in trouble", "ends": "Dr. Reyes is out of there. Get her home",
		"steps": [
			{"do": Do.OTHER, "spot": [&"hiding", Spots.CHURCH, Vector3.ZERO, 0.0],
				"title": "Get Dr. Reyes out", "line": "She is shut in at the church in Millbrook"},
		],
	},
]

## The step that is done once Dr. Reyes is free, see reyes_wanted() of the rules.
const REYES := 1 * STEPS

static var _frames: Dictionary[Array, Transform3D] = {}


static func leg_of(mission: int, step: int) -> int:
	return mission * STEPS + step


static func is_leg(leg: int) -> bool:
	return leg >= 0 and leg / STEPS < MISSIONS.size() and leg % STEPS < count_of(leg / STEPS)


static func count_of(mission: int) -> int:
	return (MISSIONS[mission]["steps"] as Array).size()


static func step_of(leg: int) -> Dictionary:
	return MISSIONS[leg / STEPS]["steps"][leg % STEPS]


## Where it is, in world metres. +z is its front.
static func at_of(leg: int) -> Transform3D:
	return frame_of(step_of(leg)["spot"])


## A spot is one of
##   [&"pad", place, metres from its middle with y over its level, yaw]
##   [&"post", roadside stop, metres in its own space, yaw]
##   [&"room", room of drain_plan.gd, metres from its middle, yaw]
##   [&"hiding", row of hiding_spots.gd, metres, yaw]
##   [&"way", way in of drain_plan.gd, metres in its own space, yaw], which stands on the ground there.
static func frame_of(spot: Array) -> Transform3D:
	if not _frames.has(spot):
		_frames[spot] = _work_out(spot)
	return _frames[spot]


static func _work_out(spot: Array) -> Transform3D:
	var turn := Basis(Vector3.UP, deg_to_rad(spot[3]))
	match spot[0]:
		&"pad":
			var pad := Places.field().poi(spot[1])
			return Transform3D(turn, Vector3(pad["x"], pad["height"], pad["z"]) + (spot[2] as Vector3))
		&"post":
			for stop: Dictionary in Holdouts.Density.of(Places.field()).stops:
				if stop["id"] == spot[1]:
					return (stop["frame"] as Transform3D) * Transform3D(turn, spot[2])
		&"room":
			return Transform3D(turn, Under.stand_in(spot[1], spot[2]))
		&"hiding":
			return Transform3D(turn, Spots.ROWS[spot[1]][1])
		&"way":
			for way in Under.ways():
				if way["id"] == spot[1]:
					var street: Transform3D = way["street"]
					var made := street * Transform3D(turn, spot[2])
					made.origin.y = Places.height_at(made.origin.x, made.origin.z)
					return made
	push_error("There is no such place: %s" % [spot])
	return Transform3D.IDENTITY


## A place to come from, on the ground: [place, x, z].
static func way_in(row: Array) -> Vector3:
	return Places.stand(row)

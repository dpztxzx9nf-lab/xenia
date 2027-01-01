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
##   lost    no pin leads there. What was found has to
##   later   nothing is there before the player has come this far
##   greets  a line that is heard by whoever comes near, and where it comes from in the step's space
##   wake    metres at which the guards are there, for places that are seen from afar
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
## BEARING is a loop that is turned until the voice on the air is at its loudest, and leaves a line on
## the map that runs through `toward`. SIGNAL is a lamp that flashes short and long in one order, and
## then has to be held like a board.
enum Do { FIND, BOARD, CLEAR, FETCH, DELIVER, OTHER, BEARING, SIGNAL }

const STEPS := 16  # The most that one mission can have.
const NEAR := 60.0  # Metres. Whoever is this near when a step is done has done it too.

const RELIEF_ORDER := "MOVEMENT ORDER, RELIEF TWO\n\nThree trucks. Insulin, antibiotics, dressings.\nRed Mesa Airfield to Kelp Bay City Hospital.\nThe highway south is blocked. Go round by the mountains.\nKeep radio watch with the Fire Lookout.\n\nOn the back, in pencil:\n\nThey had to leave me, with this leg. Vega said a day, two at the most. It has been nine.\nIf your legs are good, go up to the lookout and ask where she sent them.\nPvt. Tom Adair"
const RELIEF_LOG := "LOG, FIRE LOOKOUT. R. CALDER\n\nDay 6, 21:40. Three sets of headlights on the lodge road. It is Relief Two, a Sergeant Vega. She wants somewhere with one way in.\n21:55. Sent them to the West Adit at Cinder Ridge. Rock on every side of you.\n\nDay 7, 02:10. Vega again. The air in there is bad and the fan will not start.\n02:20. Told her what my father told me, who worked that hill. Fuel first. Then the pump, or it runs dry. Then the fan. The lamps last, always last, or the whole panel trips.\n02:50. No answer.\n\nDay 8. No answer.\n\nI sent them in there."

const AIR_SPOT := [&"land", 2375.0, -700.0, 20.0]
const BOAT_ANSWER: Array[int] = [1, 0, 1]  # To LAMP_CARD: long, short, long.

const AIR_BOOK := "H. OKAFOR, COUNTY RADIO\n\nHow to find a voice.\n\nThe set has a loop on it. Turn the loop and she gets louder, then fades. Where she is loudest, that is the way to her. Draw the line on the map.\n\nOne line only tells you which way. Go somewhere else and draw another. Where the two cross, there she is.\n\nThe first loop is set up in the yard of the ranger post on the camp road. I am taking the second one east to Route Gas.\n\nI know what I think I hear. I will not write it down until I have both lines."
const AIR_LAST := "Second loop is up. My leg is not. One of them had hold of it at the pumps.\n\nI got her on the set just now, clear as anything. It is Ada. It is my girl. She always did say please to a machine.\n\nI can not walk this line. If you have the first one, take the second from here and go and see. If she is there, tell her I was listening.\n\nHenry Okafor"
const AIR_ADA := "TO WHOEVER FOLLOWED THE SIGNAL\n\nI am Ada Okafor. When the county building fell I drove the emergency trailer up here, where it reaches everybody. I read the notices myself for eleven days.\n\nOn day 12 people came through on their way to the coast. They have a boat, and they need somebody who can run a radio. I put my voice on a loop and went with them.\n\nPlease leave it running. The sun keeps it going, and somebody might be sitting alone with a set in their hands.\n\nDad, if it is you: you told me never to wait for you, so I did not. Look for a light on the water.\n\nWhat is in the crate is for you. You came all this way.\nAda"
const LAMP_CARD := "LAMP SIGNALS, KELP BAY LIGHT\nKeep dry. Keep by the door.\n\nTO ASK A BOAT WHAT SHE WANTS\nlong   short   short   long\n\nSHE ANSWERS ONE OF THESE, OVER AND OVER\n\nshort   short   short\nLeave us be. We want nothing.\n\nlong   short   long\nMeet us at the end of the pier, Gull Cove.\n\nshort   long   short\nMeet us at the port, Kelp Bay.\n\nlong   long   short\nSend a doctor.\n\nA short is a tap. A long is a slow breath.\nIn pencil: they can see it too, on land. Have somebody watch the path."
const LAMP_BOAT := "To the one who answered\n\nWe have been fourteen since the summer. We fish, we keep off the land, and nobody has been bitten in four months. Every night we ask the light if anybody is there.\n\nOur radio operator asks if I would add this. Her father is Henry Okafor, county radio. If you ever meet him, light the lamp and tell her.\n\nWe will be out there.\n\nThe Marguerite"

const MISSIONS: Array[Dictionary] = [
	{
		"id": &"relief_two", "title": "Relief Two", "after": -1, "call": "relief_call",
		"tells": "A convoy with medicine never reached Kelp Bay", "ends": "You found out what became of them",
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
	{
		"id": &"dead_air", "title": "Dead Air", "after": -1, "call": "air_call",
		"tells": "The same voice, over and over, on the county band", "ends": "Ada Okafor got out, and her voice is still on the air",
		"steps": [
			{"do": Do.FIND, "spot": [&"post", &"valley_ranger", Vector3(-5.2, 0.1, 5.4), 0.0], "prop": &"book",
				"title": "See how far the radio man got", "line": "He worked out of the ranger post north of Main Town", "prompt": "Read the field book", "note": ["On the table, beside a headset", AIR_BOOK]},
			{"do": Do.BEARING, "spot": [&"post", &"camp_ranger", Vector3(6.8, 0.1, 3.4), 0.0], "prop": &"loop", "prompt": "Turn the loop",
				"title": "Take the first bearing", "line": "His loop stands at the ranger post on the camp road", "hears": "air_ada", "toward": AIR_SPOT},
			{"do": Do.FIND, "spot": [&"post", &"scrub_gas", Vector3(-1.4, 0.1, -3.9), 90.0], "prop": &"officer", "wake": 85.0,
				"title": "Find the second loop", "line": "He took it east, to Route Gas", "prompt": "Search the radio man", "note": ["In his hand", AIR_LAST],
				"guards": [[Zombie.Kind.WALKER, [&"post", &"scrub_gas", Vector3(3.4, 0.1, 5.6), 200.0], Variants.PLAIN, ""], [Zombie.Kind.WALKER, [&"post", &"scrub_gas", Vector3(-6.4, 0.1, 6.6), 90.0], Variants.PLAIN, ""],
					[Zombie.Kind.RUNNER, [&"post", &"scrub_gas", Vector3(8.0, 0.1, -3.4), 0.0], Variants.PLAIN, ""]]},
			{"do": Do.BEARING, "spot": [&"post", &"scrub_gas", Vector3(2.4, 0.1, 8.6), 0.0], "prop": &"loop", "prompt": "Turn the loop",
				"title": "Take the second bearing", "line": "Where the two lines cross, there she is", "hears": "air_ada", "toward": AIR_SPOT},
			{"do": Do.FIND, "spot": AIR_SPOT, "prop": &"trailer", "lost": true, "wake": 85.0,
				"title": "Find the voice", "line": "Both bearings are on your map. Go to where they cross", "prompt": "Read what she left", "note": ["Taped inside the door", AIR_ADA],
				"greets": ["air_ada", Vector3(0, 2.2, -0.6)],
				"guards": [[Zombie.Kind.WALKER, [&"land", 2369.0, -693.0, 40.0], Variants.PLAIN, ""], [Zombie.Kind.WALKER, [&"land", 2382.0, -691.0, 300.0], Variants.PLAIN, ""],
					[Zombie.Kind.WALKER, [&"land", 2384.0, -704.0, 200.0], Variants.PLAIN, ""], [Zombie.Kind.BRUTE, [&"land", 2364.0, -706.0, 90.0], Variants.PLAIN, ""]],
				"pays": [["cash", 750], ["scrap", 70], ["medkit", 2], ["armor", 1], ["blueprint", 1]]},
		],
	},
	{
		"id": &"low_water", "title": "Low Water", "after": 2, "call": "water_call",
		"tells": "Somebody out at sea is asking the lighthouse a question", "ends": "They know that somebody is still here",
		"steps": [
			{"do": Do.FIND, "spot": [&"pad", &"lighthouse", Vector3(28.84, 1.175, 60.59), 210.0], "prop": &"card",
				"title": "Look in the keeper's cottage", "line": "The keeper at Kelp Bay Light used to talk to the boats", "prompt": "Read the signal card", "note": ["The keeper's card", LAMP_CARD]},
			{"do": Do.SIGNAL, "spot": [&"land", 2613.5, 5237.5, 210.0], "prop": &"lamp", "prompt": "Tap for short, hold for long",
				"title": "Ask with the signal lamp", "line": "It stands at the edge of the bluff. The card says what to send", "order": [1, 0, 0, 1], "runs": 50.0, "running": "Keep the lamp lit until they answer",
				"ways": [[&"lighthouse", 26.0, 26.0], [&"lighthouse", 60.0, 20.0], [&"lighthouse", 52.0, 92.0], [&"lighthouse", 40.0, 80.0], [&"lighthouse", 84.0, 40.0]]},
			{"do": Do.FIND, "spot": [&"pad", &"gull_cove", Vector3(19.4, 0.05, 212.0), 180.0], "prop": &"crate", "lost": true, "later": true,
				"title": "Go where they asked you to", "line": "Read their answer from the bluff, with the keeper's card", "prompt": "Open the crate", "note": ["Under the lid", LAMP_BOAT],
				"greets": ["water_boat", Vector3(-3, 3, -16)],
				"pays": [["cash", 900], ["scrap", 60], ["medkit", 3], ["armor", 2], ["blueprint", 1], ["gun", 1, "scar", 3]]},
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
##   [&"land", x, z, yaw], which stands on the ground there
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
		&"land":
			return Transform3D(turn, Vector3(spot[1], Places.height_at(spot[1], spot[2]), spot[2]))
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

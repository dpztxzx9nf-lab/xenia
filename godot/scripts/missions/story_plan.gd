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
##   hideout  which one a STAY is in. Its spot is the bed, since it counts from there
##   lacks   what is said at a board that does nothing before the step ahead of it is done
##   stands  it is there for everybody, whether they are after it or not
##   later   nothing is there before the player has come this far
##   greets  a line that is heard by whoever comes near, and where it comes from in the step's space
##   wake    metres at which the guards are there, for places that are seen from afar
##   chalk   [room of drain_plan.gd, metres from its middle, yaw, which way the arrow goes] of each mark on a wall
##   trail   [x, z] of each mark that leads to it, in order, see story_trail.gd
##   item    what goes into the field pack, or comes out of it, and `also` what comes out with it
##   to      somebody of settlement_plan.gd who has to be talked to, by their number. Its spot is their room
##   reach   metres from the spot at which it counts, where that is more than an arm's length
##   trust   [whose, deed, worth] that it means to a settlement, see standing.gd
##   picture what the place looks like. It is held up once the player is somewhere near
##   hints   what somebody says about it who is asked: {number: words}
##   veil    it is not shown. The screen goes dark, and whoever did it is at this spot after that
##   toward  (also of other steps than a BEARING) a line to there is on the map from then on
##   airs    [pause before it, line] of what is heard while a board runs, one after the other
##
## A step is known by one number, its leg. These are in saves and are sent between games, so new
## missions go at the end, and a mission that is out keeps its steps in their order.

const Places := preload("res://scripts/world_gen/live_places.gd")
const Holdouts := preload("res://scripts/poi_holdouts/holdout_sites.gd")
const Under := preload("res://scripts/world_gen/storm_drains/drain_sites.gd")
const Spots := preload("res://scripts/survivors/hiding_spots.gd")
const Hideouts := preload("res://scripts/hideouts/hideout_sites.gd")
const Town := preload("res://scripts/settlements/settlement_plan.gd")
const Zombie := preload("res://scripts/zombie.gd")
const Variants := Zombie.Variants

## FIND is read or searched, and by anybody who comes across it, whatever they have done so far.
## BOARD is a panel of levers that go over in one order, and then has to be held while it runs.
## CLEAR is done when its guards are down. FETCH puts something into the field pack, and DELIVER
## takes it out again. OTHER is done when some other system says so, see finish_other() of the rules.
## BEARING is a loop that is turned until the voice on the air is at its loudest, and leaves a line on
## the map that runs through `toward`. SIGNAL is a lamp that flashes short and long in one order, and
## then has to be held like a board. STAY is a night in the hideout `hideout`. LOCK is a box with a
## padlock that opens to `code`, and what is in it goes into the field pack. BEACON is a fire that is
## lit once, and then has to be held like a board. DIG takes `spits` of earth out of one place. VALVES
## are wheels that have to stand as in `sets`, as their gauges say, and are then held like a board. USE
## is done once, with nothing but the hands. ASK is to talk to somebody.
enum Do { FIND, BOARD, CLEAR, FETCH, DELIVER, OTHER, BEARING, SIGNAL, STAY, LOCK, BEACON, DIG, VALVES, USE, ASK }

const STEPS := 16  # The most that one mission can have.
const NEAR := 60.0  # Metres. Whoever is this near when a step is done has done it too.

const RELIEF_ORDER := "MOVEMENT ORDER, RELIEF TWO\n\nThree trucks. Insulin, antibiotics, dressings.\nRed Mesa Airfield to Kelp Bay City Hospital.\nThe highway south is blocked. Go round by the mountains.\nKeep radio watch with the Fire Lookout.\n\nOn the back, in pencil:\n\nThey had to leave me, with this leg. Vega said a day, two at the most. It has been nine.\nIf your legs are good, go up to the lookout and ask where she sent them.\nPvt. Tom Adair"
const RELIEF_LOG := "LOG, FIRE LOOKOUT. R. CALDER\n\nDay 6, 21:40. Three sets of headlights on the lodge road. It is Relief Two, a Sergeant Vega. She wants somewhere with one way in.\n21:55. Sent them to the West Adit at Cinder Ridge. Rock on every side of you.\n\nDay 7, 02:10. Vega again. The air in there is bad and the fan will not start.\n02:20. Told her what my father told me, who worked that hill. Fuel first. Then the pump, or it runs dry. Then the fan. The lamps last, always last, or the whole panel trips.\n02:50. No answer.\n\nDay 8. No answer.\n\nI sent them in there."

const AIR_SPOT := [&"land", 2375.0, -700.0, 20.0]
const BOAT_ANSWER: Array[int] = [1, 0, 1]  # To LAMP_CARD: long, short, long.

const AIR_BOOK := "H. OKAFOR, COUNTY RADIO, 46.8\n\nHow to find a voice.\n\nThe set has a loop on it. Turn the loop and she gets louder, then fades. Where she is loudest, that is the way to her. Draw the line on the map.\n\nOne line only tells you which way. Go somewhere else and draw another. Where the two cross, there she is.\n\nThe first loop is set up in the yard of the ranger post on the camp road. I am taking the second one east to Route Gas.\n\nI know what I think I hear. I will not write it down until I have both lines."
const AIR_LAST := "Second loop is up. My leg is not. One of them had hold of it at the pumps.\n\nI got her on the set just now, clear as anything. It is Ada. It is my girl. She always did say please to a machine.\n\nI can not walk this line. If you have the first one, take the second from here and go and see. If she is there, tell her I was listening.\n\nHenry Okafor"
const AIR_ADA := "TO WHOEVER FOLLOWED THE SIGNAL\n\nI am Ada Okafor. When the county building fell I drove the emergency trailer up here, where it reaches everybody. I read the notices myself for eleven days.\n\nOn day 12 people came through on their way to the coast. They have a boat, and they need somebody who can run a radio. I put my voice on a loop and went with them.\n\nPlease leave it running. The sun keeps it going, and somebody might be sitting alone with a set in their hands.\n\nDad, if it is you: you told me never to wait for you, so I did not. Look for a light on the water.\n\nWhat is in the crate is for you. You came all this way.\nAda"
const LAMP_CARD := "LAMP SIGNALS, KELP BAY LIGHT\nKeep dry. Keep by the door.\n\nTO ASK A BOAT WHAT SHE WANTS\nlong   short   short   long\n\nSHE ANSWERS ONE OF THESE, OVER AND OVER\n\nshort   short   short\nLeave us be. We want nothing.\n\nlong   short   long\nMeet us at the end of the pier, Gull Cove.\n\nshort   long   short\nMeet us at the port, Kelp Bay.\n\nlong   long   short\nSend a doctor.\n\nA short is a tap. A long is a slow breath.\nIn pencil: they can see it too, on land. Have somebody watch the path."
const LAMP_BOAT := "To the one who answered\n\nWe have been fourteen since the summer. We fish, we keep off the land, and nobody has been bitten in four months. Every night we ask the light if anybody is there.\n\nOur radio operator asks if I would add this. Her father is Henry Okafor, county radio. If you ever meet him, light the lamp and tell her.\n\nWe will be out there.\n\nThe Marguerite"

const TAPE_GONE := "GONE WALKING\n\nI sent three trucks into that mountain. I have looked at it every night since.\n\nOn Tuesday there was a fire in the trees below me, on the west side. A small one, and out again before morning. Somebody is alive down there, and they are being careful.\n\nI am done sitting up here. I tie orange tape as I go, each one in sight of the last. If I am not back, follow it, and bring something that shoots.\n\nRuth Calder, Fire Lookout"
const TAPE_CAMP := "To whoever can follow a bit of tape\n\nThere are two of them. Pell and Ruiz, from the last truck of Relief Two. Vega left them to watch the road, so they never went into that mine. They have lived under this roof ever since, with one blanket.\n\nPell has a broken foot, and the dead have found my tape too. We can not outrun them. We are going down to the creek to lie still.\n\nI stacked a fire by the helipad, for a helicopter that never came. Light it. Every one of them on this hill will go up to look, and we will walk out the other way.\n\nThen hold on. I am sorry to ask.\n\nRuth"
const BOX_LETTER := "Ada\n\nYour mother's ring is in the tin. So is the tape of your first time on the air. You were six. You read the weather for the whole county, and you got every word of it wrong.\n\nI have played it every year on that day.\n\nI taught you to talk to people you can not see. I never told you that I was always one of them.\n\nDad"

const NAMES_BOOK := "SAFE KEEPING. LAST DAY\n\nThe vault is full. So I said give it to me, one envelope each, and I will write it down.\n\n1. A. Lindqvist. Two rings.\n2. The Marsh family. Letters.\n9. J. Adair. A watch, for Tom if he asks.\n17. Mrs. Bell. Reading glasses.\n23. P. Reyes. A house key.\n41. A boy, would not say his name. One marble.\n\nForty-one. I told every one of them that they will get it back.\n\nDay 12. This door will hold, but I will not. I am taking the box home to Silver Gulch. Ask for me at the telegraph office.\n\nT. Osei, guard"
const NAMES_LAST := "I did not think that I would get this far with that arm.\n\nI can not leave forty-one envelopes on a counter. People dig up everything now. Gardens, cellars, other people's floors.\n\nBut I have noticed one thing. They do not dig where there is a name on it.\n\nSo I went up the hill, where my grandmother is, and I made one more. It took all day. The name on it is mine, and by the time you read this it will be nearly true.\n\nI am not in it. I want to sit outside, and look at the street.\n\nThere is a board in Main Town, across from the fountain, where people look for each other. That is where it should go.\n\nT. Osei"
const CLEAN_PLAN := "MAINS UNDER KELP BAY. L. MARSH, WATER WORKS\n\nThere is nothing wrong with the water. It is the pipes. Nobody has opened a tap in months, and what stands in them has gone bad. All it needs is a good hard flush.\n\nThree wheels in the valve chamber: North, Harbor, Hill. Each of them opens its own main, and takes from the one to the left of it. The first takes from the last.\n\nSomebody painted green marks on the gauges, years ago. Get all three needles on their green at once, and the whole city flushes itself.\n\nIt is loud. I got two of them right, and then they came down the tunnels, and I ran.\n\nI am going back tomorrow. If it works, open the hydrant on the square. I left my key on it. You will see by the color.\n\nLena"

const HORN_NOTE := "THE REED IS IN THIS BOX\n\nWithout it the horn is only a pipe.\n\nIt goes into the brass case on the side of the horn house. After that it is always in this order. Open the drain, or she spits water. Start the engine. Let the air in. The horn comes last.\n\nIt calls boats. It calls everything else too, so stand with your back to the wall.\n\nThere was a boat out here on Thursday, going round and round in the fog. I shouted until I had no voice left. Nobody can hear an old man in this.\n\nI have a pair of oars, and I know these rocks. I am going out to show them the way. If the fog is still here tomorrow and I am not, somebody will have to sound it for me.\n\nM. Brandt"
const BOY_NOTE := "NUMBER 41 IS MINE\n\nit is a marble. it is blue\n\nI did not take it becaus there were people and I dont know them\n\nMr Osei let me sleep where the boxes are when he was the gard. he showed me how the big door goes. I still sleep there when nobody is in it\n\nif you are nice you can bring it. I will look at you first"
const BOY_SLIP := "YOU SNORE\n\nI looked at you for a long time. you had my envelope and you did not open it. so I think you are nice\n\nI cant stay in the bank today. they came down the pipes and they are where my things are\n\nyou go down in the cellar under the bank and then you follow my arrows. I made them with chalk so I dont get lost\n\ndont tell anybody"

const LISTENING := "THOSE WHO CALLED. H. OKAFOR\n\nSince the tower fell my set only hears. It can not answer. So I write them down.\n\n31.4   Farm people. The set was left on in a kitchen. Two of them, shouting about a cow. It was the night after the child.\n\n27.2   A child. Never a word. Only breathing, and the button, pressed twice. The same evening as the woman, but late, when she had gone to bed.\n\n39.6   A woman on a mountain. She counts headlights out loud. I got her at dusk.\n\n42.0   An old man at a light. He gives the weather at five in the morning. He had been on for an hour before I ever found anybody else.\n\nAll four of them asked if somebody was there, each in their own way. Somebody ought to call them back, in the order that they asked. It is only manners.\n\nAda would do it better than me.\n\n46.8   Mine. Nobody has called it yet."

const GATE_BACK := "GRANDDAD'S GATE\n\nDad took it. T and W would not stand still, so he took the view.\n\nAnd in newer ink:\n\nWren. They ship us out tomorrow and I can not get up to the farm first. What I kept for you is in the ground at the foot of the post, the one with our letters on it.\n\nYou were too small to remember the road. You do not need the road. Stand where Dad stood.\n\nTom"
const GATE_PICTURE := "res://assets/story/gate.jpg"

## The way that Ruth Calder went, down from the lookout.
const TAPE: Array[Vector2] = [Vector2(1478, -4758), Vector2(1456, -4766), Vector2(1432, -4776), Vector2(1408, -4790), Vector2(1382, -4801), Vector2(1354, -4807), Vector2(1326, -4818), Vector2(1300, -4836), Vector2(1273, -4850), Vector2(1246, -4863), Vector2(1226, -4885), Vector2(1205, -4906), Vector2(1181, -4921), Vector2(1158, -4937), Vector2(1133, -4949)]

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
				"pays": [["swap", 900, "pay"], ["scrap", 90], ["medkit", 2], ["armor", 2], ["blueprint", 1], ["gun", 1, "scar", 3]]},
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
				"pays": [["swap", 750, "pay"], ["scrap", 70], ["medkit", 2], ["armor", 1], ["blueprint", 1]]},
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
				"pays": [["swap", 900, "pay"], ["scrap", 60], ["medkit", 3], ["armor", 2], ["blueprint", 1], ["gun", 1, "scar", 3]]},
		],
	},
	{
		"id": &"orange_tape", "title": "Orange Tape", "after": 0, "call": "tape_call",
		"tells": "The Fire Lookout has stopped answering", "ends": "Ruth Calder is alive, and two of Relief Two with her",
		"steps": [
			{"do": Do.FIND, "spot": [&"pad", &"fire_lookout", Vector3(-12.5, 0.0, -2.0), 75.0], "prop": &"post",
				"title": "Look for Ruth Calder", "line": "She kept watch at the Fire Lookout", "prompt": "Read the note", "note": ["Nailed to a post", TAPE_GONE]},
			{"do": Do.FIND, "spot": [&"land", 1112.0, -4956.0, 90.0], "prop": &"camp", "lost": true, "trail": TAPE, "wake": 70.0,
				"title": "Follow the orange tape", "line": "It starts at the post and goes down the west side", "prompt": "Read what she left", "note": ["Under a stone", TAPE_CAMP],
				"guards": [[Zombie.Kind.WALKER, [&"land", 1119.0, -4950.0, 250.0], Variants.PLAIN, ""], [Zombie.Kind.WALKER, [&"land", 1106.0, -4950.0, 60.0], Variants.PLAIN, ""],
					[Zombie.Kind.RUNNER, [&"land", 1104.0, -4962.0, 100.0], Variants.PLAIN, ""], [Zombie.Kind.WALKER, [&"land", 1117.0, -4964.0, 0.0], Variants.PLAIN, ""]]},
			{"do": Do.BEACON, "spot": [&"pad", &"fire_lookout", Vector3(-9.0, 0.0, 18.5), 30.0], "prop": &"pyre", "prompt": "Light the fire",
				"title": "Light the fire on the summit", "line": "By the helipad at the Fire Lookout. Then hold on", "order": [0], "runs": 70.0, "running": "Hold on while they get away", "voice": "tape_fire",
				"ways": [[&"fire_lookout", -34.0, 8.0], [&"fire_lookout", 20.0, 36.0], [&"fire_lookout", -24.0, 38.0], [&"fire_lookout", 32.0, 12.0], [&"fire_lookout", -38.0, 24.0]],
				"pays": [["swap", 850, "pay"], ["scrap", 80], ["medkit", 2], ["armor", 2], ["blueprint", 1]]},
		],
	},
	{
		"id": &"night_watch", "title": "Night Watch", "after": 3, "call": "night_call",
		"tells": "Ada Okafor is on the radio, and asks for you", "ends": "Ada knows that he was listening",
		"steps": [
			{"do": Do.STAY, "spot": [&"hideout", 2, Vector3(-1.84, 0, 1.84), 0.0], "hideout": 2, "voice": "night_tape",
				"title": "Spend a night in the control tower", "line": "Red Mesa Airfield. Make it safe, and sleep there"},
			{"do": Do.LOCK, "spot": [&"pad", &"maple_heights", Vector3(-9.73, 0.855, 160.05), -178.0], "prop": &"strongbox", "later": true, "item": "keepsake", "code": 468, "wake": 55.0,
				"title": "Open the box in Henry's shed", "line": "Cedar Court, Maple Heights. The lock is the county's frequency", "prompt": "Try the padlock", "again": "Take the tin", "note": ["On top, in the box", BOX_LETTER],
				"guards": [[Zombie.Kind.WALKER, [&"pad", &"maple_heights", Vector3(-15.0, 0.1, 156.0), 90.0], Variants.PLAIN, ""], [Zombie.Kind.WALKER, [&"pad", &"maple_heights", Vector3(-3.5, 0.1, 156.0), 250.0], Variants.PLAIN, ""],
					[Zombie.Kind.RUNNER, [&"pad", &"maple_heights", Vector3(-20.0, 0.1, 161.0), 90.0], Variants.PLAIN, ""]]},
			{"do": Do.DELIVER, "spot": [&"pad", &"gull_cove", Vector3(19.35, 0.05, 215.6), 90.0], "prop": &"basket", "later": true, "item": "keepsake", "prompt": "Put the tin in the basket", "voice": "night_ada",
				"title": "Bring Ada the tin", "line": "The Marguerite is off the pier in Gull Cove", "greets": ["night_pier", Vector3(-14, 3, 3)],
				"pays": [["swap", 950, "pay"], ["scrap", 90], ["medkit", 3], ["armor", 2], ["blueprint", 1], ["gun", 1, "scar", 3]]},
		],
	},
	{
		"id": &"forty_one_names", "title": "Forty-One Names", "after": -1, "call": "names_call",
		"tells": "A guard at the bank promised to look after something", "ends": "Forty-one people get something back",
		"steps": [
			{"do": Do.FIND, "spot": [&"pad", &"kelp_bay_city", Vector3(57.6, 1.23, -58.86), 0.0], "prop": &"register",
				"title": "Look for the guard's book", "line": "On the counter of the bank in Kelp Bay City", "prompt": "Read the book", "note": ["Open on the counter", NAMES_BOOK]},
			{"do": Do.FIND, "spot": [&"pad", &"silver_gulch", Vector3(45.0, 1.23, -15.72), 0.0], "prop": &"cap", "wake": 50.0,
				"title": "Ask for T. Osei", "line": "At the telegraph office in Silver Gulch", "prompt": "Read the letter", "note": ["Under his keys", NAMES_LAST],
				"guards": [[Zombie.Kind.WALKER, [&"pad", &"silver_gulch", Vector3(41.0, 0.15, -4.0), 90.0], Variants.PLAIN, ""], [Zombie.Kind.WALKER, [&"pad", &"silver_gulch", Vector3(52.0, 0.15, -3.0), 250.0], Variants.PLAIN, ""],
					[Zombie.Kind.RUNNER, [&"pad", &"silver_gulch", Vector3(47.0, 0.15, 4.0), 180.0], Variants.PLAIN, ""]]},
			{"do": Do.DIG, "spot": [&"pad", &"silver_gulch", Vector3(105.8, 0.02, 49.8), 0.0], "prop": &"grave", "lost": true, "spits": 5, "wake": 40.0, "prompt": "Dig",
				"title": "Find what he buried", "line": "He wrote where nobody would dig, and whose name is on it",
				"guards": [[Zombie.Kind.WALKER, [&"pad", &"silver_gulch", Vector3(114.0, 0.1, 41.0), 200.0], Variants.PLAIN, ""], [Zombie.Kind.WALKER, [&"pad", &"silver_gulch", Vector3(120.0, 0.1, 48.0), 260.0], Variants.PLAIN, ""],
					[Zombie.Kind.BRUTE, [&"pad", &"silver_gulch", Vector3(117.0, 0.1, 51.5), 270.0], Variants.PLAIN, ""]]},
			{"do": Do.FETCH, "spot": [&"pad", &"silver_gulch", Vector3(105.8, 0.02, 49.8), 0.0], "prop": &"deposits", "later": true, "item": "envelopes",
				"title": "Take the box", "line": "It lies open in the grave on the hill", "prompt": "Lift the box out"},
			{"do": Do.DELIVER, "spot": [&"pad", &"main_street", Vector3(-18.5, 0.1, 13.4), 180.0], "prop": &"board", "stands": true, "item": "envelopes",
				"title": "Bring the box to the board", "line": "Main Town, across from the fountain", "prompt": "Put the box on the shelf", "voice": "names_end",
				"pays": [["swap", 900, "pay"], ["scrap", 80], ["medkit", 2], ["armor", 2], ["blueprint", 1]]},
		],
	},
	{
		"id": &"clean_water", "title": "Clean Water", "after": 5, "call": "clean_call",
		"tells": "Ada Okafor would love to change an old notice", "ends": "The water in Kelp Bay is running clear",
		"steps": [
			{"do": Do.FIND, "spot": [&"room", &"kc_tower", Vector2(0.9, 3.2), 180.0], "prop": &"table",
				"title": "Find the plan of the mains", "line": "Kelp Bay City, in the basement of the unfinished tower", "prompt": "Read the plan", "note": ["Spread over a door on trestles", CLEAN_PLAN]},
			{"do": Do.VALVES, "spot": [&"room", &"kc_valves", Vector2(-3.45, 3.95), 145.0], "prop": &"valves", "prompt": "Turn the wheel",
				"title": "Set the three valves", "line": "In the valve chamber under Center Street. All three needles on their green", "levers": ["North", "Harbor", "Hill"], "sets": [2, 3, 1],
				"runs": 75.0, "running": "Hold on while the mains flush", "ways": [[&"room", &"kc_n", Vector2(0.0, 2.0), 0.0], [&"room", &"kc_mid", Vector2(0.0, -4.0), 0.0], [&"room", &"kc_n", Vector2(-1.6, 1.0), 0.0], [&"room", &"kc_hospital", Vector2(1.5, 0.0), 0.0], [&"room", &"kc_mid", Vector2(1.6, -3.0), 0.0]]},
			{"do": Do.USE, "spot": [&"pad", &"kelp_bay_city", Vector3(21.0, 0.16, -10.7), 0.0], "prop": &"hydrant", "prompt": "Open the hydrant", "voice": "clean_end",
				"title": "Open the hydrant", "line": "On the square, beside Center Street. See what color it runs",
				"pays": [["swap", 1000, "pay"], ["scrap", 90], ["medkit", 3], ["armor", 2], ["blueprint", 1], ["gun", 1, "scar", 3]]},
		],
	},
	{
		"id": &"fog_horn", "title": "The Horn", "after": 7, "call": "horn_call",
		"tells": "The Marguerite is lost in the fog", "ends": "The Marguerite is past the rocks, and the keeper is with her",
		"steps": [
			{"do": Do.STAY, "spot": [&"hideout", 3, Vector3(-2.3, 0, -0.7), 0.0], "hideout": 3, "voice": "horn_tape",
				"title": "Spend a night at the lighthouse", "line": "Kelp Bay Light. Get into the keeper's room, make it safe, and sleep there"},
			{"do": Do.FIND, "spot": [&"pad", &"kelp_bay_port", Vector3(-100.4, -4.48, 367.7), 200.0], "prop": &"mooring", "wake": 70.0,
				"title": "Walk to the end of the breakwater", "line": "Kelp Bay Harbor. That is where he took the reed", "prompt": "Read the note", "note": ["Under his boots", HORN_NOTE],
				"guards": [[Zombie.Kind.WALKER, [&"pad", &"kelp_bay_port", Vector3(-106.4, -4.48, 350.0), 0.0], Variants.PLAIN, ""], [Zombie.Kind.WALKER, [&"pad", &"kelp_bay_port", Vector3(-107.9, -4.48, 335.0), 180.0], Variants.PLAIN, ""],
					[Zombie.Kind.RUNNER, [&"pad", &"kelp_bay_port", Vector3(-104.8, -4.48, 362.0), 20.0], Variants.PLAIN, ""], [Zombie.Kind.WALKER, [&"pad", &"kelp_bay_port", Vector3(-109.4, -4.48, 320.0), 180.0], Variants.PLAIN, ""]]},
			{"do": Do.FETCH, "spot": [&"pad", &"kelp_bay_port", Vector3(-99.3, -4.48, 368.7), 215.0], "prop": &"reed", "item": "horn_reed",
				"title": "Take the reed", "line": "In the box beside his boots", "prompt": "Take the reed"},
			{"do": Do.DELIVER, "spot": [&"pad", &"lighthouse", Vector3(95.67, -0.42, 57.64), -30.0], "prop": &"horn_case", "stands": true, "item": "horn_reed", "prompt": "Put the reed in",
				"title": "Put the reed back into the horn", "line": "The brass case on the side of the horn house, beside Kelp Bay Light"},
			{"do": Do.BOARD, "spot": [&"pad", &"lighthouse", Vector3(97.05, -0.42, 58.44), -30.0], "prop": &"horn", "prompt": "Throw the lever", "lacks": "The horn has no reed",
				"title": "Sound the horn", "line": "The keeper's note says in what order", "levers": ["Horn", "Air", "Drain", "Engine"], "order": [2, 3, 1, 0], "runs": 85.0, "running": "Hold on until they are past the rocks", "voice": "horn_end",
				"ways": [[&"lighthouse", 26.0, 26.0], [&"lighthouse", 60.0, 20.0], [&"lighthouse", 52.0, 92.0], [&"lighthouse", 40.0, 80.0], [&"lighthouse", 84.0, 30.0]],
				"pays": [["scrap", 120], ["medkit", 3], ["armor", 3], ["blueprint", 2], ["gun", 1, "scar", 3]]},
		],
	},
	{
		"id": &"one_marble", "title": "One Marble", "after": 6, "call": "marble_call",
		"tells": "Somebody has pinned a note to the board in Main Town", "ends": "Number forty-one has a name",
		"steps": [
			{"do": Do.FIND, "spot": [&"pad", &"main_street", Vector3(-18.02, 0.1, 13.4), 180.0], "prop": &"scrawl", "later": true,
				"title": "Read the new note on the board", "line": "Main Town, across from the fountain", "prompt": "Read the note", "note": ["Pinned up low, in pencil", BOY_NOTE]},
			{"do": Do.FETCH, "spot": [&"pad", &"main_street", Vector3(-18.95, 0.1, 13.4), 180.0], "prop": &"envelope", "item": "marble",
				"title": "Take envelope 41", "line": "It stands on the shelf of the board", "prompt": "Take envelope 41"},
			{"do": Do.STAY, "spot": [&"hideout", 1, Vector3(-4.35, 0, -9.7), 0.0], "hideout": 1,
				"title": "Spend a night in the bank vault", "line": "Kelp Bay City. He will want to have a look at you first"},
			{"do": Do.FIND, "spot": [&"hideout", 1, Vector3(0.7, 0.0, -8.1), 0.0], "prop": &"slip", "later": true,
				"title": "See what was pushed under the door", "line": "On the floor of the vault", "prompt": "Read the slip", "note": ["Pushed under the door", BOY_SLIP]},
			{"do": Do.CLEAR, "spot": [&"room", &"kc_ne", Vector2.ZERO, 0.0], "lost": true,
				"chalk": [[&"kc_bank", Vector2(-3.97, -2.7), 90.0, -1.0], [&"kc_valves", Vector2(3.8, -4.97), 0.0, -1.0], [&"kc_n", Vector2(4.97, 3.8), -90.0, -1.0]],
				"title": "Follow the chalk arrows", "line": "They start in the cellar under the bank. Get rid of what is down there",
				"guards": [[Zombie.Kind.WALKER, [&"room", &"kc_ne", Vector2(2.2, -1.6), 250.0], Variants.PLAIN, ""], [Zombie.Kind.WALKER, [&"room", &"kc_ne", Vector2(-1.6, 2.4), 120.0], Variants.PLAIN, ""],
					[Zombie.Kind.RUNNER, [&"room", &"kc_ne", Vector2(0.4, 3.2), 30.0], Variants.PLAIN, ""], [Zombie.Kind.BRUTE, [&"room", &"kc_ne", Vector2(3.0, 1.8), 300.0], Variants.PLAIN, ""]]},
			{"do": Do.DELIVER, "spot": [&"room", &"kc_ne", Vector2(-3.55, -3.55), 45.0], "prop": &"den", "item": "marble", "voice": "marble_end",
				"title": "Leave him his marble", "line": "In the corner where he keeps his things", "prompt": "Put the marble on the crate",
				"pays": [["scrap", 110], ["medkit", 3], ["armor", 2], ["blueprint", 2]]},
		],
	},
	{
		"id": &"the_gate", "title": "The Gate", "after": 0, "call": "gate_call",
		"tells": "Somebody at the farm is asking about Relief Two", "ends": "Wren has what Tom kept for her",
		"steps": [
			{"do": Do.ASK, "to": Town.WREN, "spot": [&"folk", &"ranch", Vector3(0.7, 0.0, 1.0), 0.0], "reach": 8.0, "prompt": "Tell Wren about Relief Two", "voice": "gate_wren",
				"title": "Talk to Wren Adair", "line": "In the barn of the farm north of Main Town"},
			{"do": Do.FIND, "spot": [&"post", &"valley_checkpoint", Vector3(-5.45, 0.1, -3.55), 65.0], "prop": &"helmet", "later": true, "prompt": "Look at the picture",
				"title": "Go back to Tom", "line": "Checkpoint 1. Wren says he kept a picture in his helmet", "note": ["On the back of it", GATE_BACK, GATE_PICTURE]},
			{"do": Do.FETCH, "spot": [&"post", &"valley_checkpoint", Vector3(-5.45, 0.1, -3.55), 65.0], "prop": &"tags", "later": true, "item": "dog_tags",
				"title": "Take his tags", "line": "They hang from the strap of his helmet", "prompt": "Take Tom's tags"},
			{"do": Do.DIG, "spot": [&"land", -1087.85, 821.55, 43.0], "prop": &"gate", "lost": true, "spits": 5, "wake": 55.0, "prompt": "Dig", "picture": GATE_PICTURE,
				"hints": {Town.WREN: ["Granddad farmed outside Millbrook. I remember corn, higher than my head, and a bell on Sundays.", "The bell was on one side of the sky and the co-op was on the other. Except at the gate. At the gate there was only one of them."]},
				"title": "Find Granddad's gate", "line": "Stand where the picture was taken. It is in the journal, and Wren may remember more",
				"guards": [[Zombie.Kind.WALKER, [&"land", -1099.0, 812.0, 130.0], Variants.PLAIN, ""], [Zombie.Kind.WALKER, [&"land", -1093.0, 806.0, 160.0], Variants.PLAIN, ""],
					[Zombie.Kind.RUNNER, [&"land", -1104.0, 822.0, 90.0], Variants.PLAIN, ""], [Zombie.Kind.WALKER, [&"land", -1078.0, 808.0, 220.0], Variants.PLAIN, ""]]},
			{"do": Do.FETCH, "spot": [&"land", -1087.85, 821.55, 43.0], "prop": &"satchel", "later": true, "item": "vet_kit",
				"title": "Take what he kept", "line": "It lies open in the ground at the foot of the post", "prompt": "Lift it out"},
			{"do": Do.DELIVER, "to": Town.WREN, "spot": [&"folk", &"ranch", Vector3(0.7, 0.0, 1.0), 0.0], "reach": 8.0, "item": "vet_kit", "also": "dog_tags", "prompt": "Give Wren what Tom kept", "voice": "gate_end", "trust": [&"ranch", &"tom", 26.0],
				"title": "Bring it to Wren", "line": "In the barn of the farm north of Main Town",
				"pays": [["antibiotics", 2], ["medkit", 3], ["scrap", 100], ["blueprint", 2]]},
		],
	},
	{
		"id": &"was_listening", "title": "I Was Listening", "after": 8, "call": "listen_call",
		"tells": "Ada Okafor wants to bury her father", "ends": "Four people got an answer, and Henry Okafor got a call",
		"steps": [
			{"do": Do.FIND, "spot": [&"post", &"scrub_gas", Vector3(-1.4, 0.1, -3.9), 90.0], "prop": &"listening_book", "later": true, "prompt": "Look in the lid of his case",
				"title": "Go back to Henry Okafor", "line": "Route Gas. Ada says he kept a book in the lid of his case", "note": ["In the lid of his case", LISTENING]},
			{"do": Do.FETCH, "spot": [&"post", &"scrub_gas", Vector3(-1.4, 0.1, -3.9), 90.0], "prop": &"headset", "later": true, "item": "headset", "prompt": "Take his headset",
				"title": "Take his headset", "line": "It lies beside him. Ada asked for it"},
			{"do": Do.DIG, "spot": [&"land", 1916.0, 101.0, 150.0], "prop": &"plot", "later": true, "spits": 6, "wake": 45.0, "prompt": "Dig",
				"title": "Dig him a grave", "line": "On the grass beside Route Gas, where he can look along his line",
				"guards": [[Zombie.Kind.WALKER, [&"land", 1901.0, 92.0, 60.0], Variants.PLAIN, ""], [Zombie.Kind.WALKER, [&"land", 1924.0, 84.0, 320.0], Variants.PLAIN, ""],
					[Zombie.Kind.RUNNER, [&"land", 1899.0, 108.0, 100.0], Variants.PLAIN, ""], [Zombie.Kind.WALKER, [&"land", 1908.0, 80.0, 0.0], Variants.PLAIN, ""]]},
			{"do": Do.USE, "spot": [&"post", &"scrub_gas", Vector3(-1.4, 0.1, -3.9), 90.0], "prop": &"blanket", "later": true, "prompt": "Wrap him in the blanket and carry him over", "veil": [&"land", 1917.3, 98.7, 150.0], "toward": AIR_SPOT,
				"title": "Bury Henry Okafor", "line": "Carry him over to the grave"},
			{"do": Do.DELIVER, "spot": AIR_SPOT, "prop": &"ada", "lost": true, "later": true, "item": "headset", "prompt": "Give Ada the headset", "voice": "listen_ada", "greets": ["listen_here", Vector3(0, 1.95, -0.9)],
				"title": "Go and meet Ada", "line": "She is where he was walking to. His line is on your map again, and she is at the far end of it"},
			{"do": Do.BOARD, "spot": [&"land", 2372.8, -697.6, 30.0], "prop": &"calls", "later": true, "prompt": "Put it through", "levers": ["27.2", "31.4", "39.6", "42.0"], "order": [3, 2, 0, 1],
				"title": "Put the callers through", "line": "The switches stand outside the trailer. His book says who called first", "runs": 80.0, "running": "Keep them off Ada while she talks", "voice": "listen_end",
				"airs": [[1.5, "listen_calls"], [3.0, "listen_brandt"], [3.0, "listen_ruth"], [3.0, "listen_child"], [3.0, "listen_june"]],
				"ways": [[&"land", 2346.0, -682.0, 0.0], [&"land", 2402.0, -726.0, 0.0], [&"land", 2342.0, -716.0, 0.0], [&"land", 2406.0, -690.0, 0.0], [&"land", 2370.0, -664.0, 0.0]],
				"pays": [["swap", 800, "pay"], ["scrap", 120], ["medkit", 3], ["armor", 3], ["blueprint", 2]]},
		],
	},
]

## What stands at a step of an earlier mission, once a later one has come there: leg -> [the later
## mission, from which step of it there is nothing more to do with it, from which step it is gone].
const PASSED := {2 * STEPS + 2: [11, 0, 4], 2 * STEPS + 4: [11, 4, STEPS], 11 * STEPS: [11, STEPS, 4], 11 * STEPS + 3: [11, STEPS, 4]}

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
##   [&"hideout", row of hideout_sites.gd, metres in its own space, yaw]
##   [&"folk", group of settlement_plan.gd, metres in its room, yaw]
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
		&"hideout":
			return Hideouts.frame_of(spot[1]) * Transform3D(turn, spot[2])
		&"folk":
			return Town.frame_of(Town.find(spot[1])) * Transform3D(turn, spot[2])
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


## A place to come from, on the ground: [place, x, z], or a room or open land as in frame_of().
static func way_in(row: Array) -> Vector3:
	return frame_of(row).origin if row[0] in [&"room", &"land"] else Places.stand(row)

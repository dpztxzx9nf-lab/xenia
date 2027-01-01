extends RefCounted
## Who the survivors are. All there is to know of one follows from a single number, so that is all
## that is ever saved or told: the same number is the same person in every game.
##
## What stands in these lists is picked by its place. Only ever add at the end of one, or people who
## live at somebody's base would turn into others. A list that grows changes who is picked, so NAMES
## and TRADES stay as long as they are.

enum Trade { MEDIC, MECHANIC, GUARD }

const MOST := 10000000
const TITLES: Array[String] = ["Medic", "Mechanic", "Guard"]
## The free crew skins that no raider wears.
const WOMEN: Array[String] = ["imani", "rhea", "mina", "ember"]
const MEN: Array[String] = ["niko", "rowan", "bone", "field"]
const NAMES := {
	true: ["Dana", "Ruth", "Carmen", "Priya", "Nora", "Elena", "Joy", "Tess", "Marisol", "Beth", "Ines", "Hannah", "Lena", "Grace", "Yolanda", "Fern"],
	false: ["Walt", "Omar", "Luis", "Ray", "Theo", "Gus", "Marcus", "Eli", "Hank", "Samir", "Pete", "Victor", "Cal", "Andre", "Joel", "Ben"],
}
## What they did before.
const PASTS := {
	Trade.MEDIC: ["was a school nurse", "drove an ambulance", "was a vet's assistant", "worked nights in an emergency room"],
	Trade.MECHANIC: ["fixed tractors", "ran a tire shop", "wired houses", "kept the county's trucks running"],
	Trade.GUARD: ["was a park ranger", "worked security at a mall", "hunted all their life", "served two tours"],
}

## Somebody out of a story, by a number that nobody else is given: see rescue_rules.gd.
const DOCTOR := 900001
const NAMED := {
	DOCTOR: {"woman": true, "trade": Trade.MEDIC, "title": "Doctor", "name": "Dr. Reyes", "skin": "rhea", "past": "ran the hospital in Kelp Bay", "lively": 0.3,
		"freed": "You are the one with the case. I should have known."},
	# Those who live at a place of their own, see settlements/settlement_plan.gd.
	900002: {"woman": true, "trade": Trade.MEDIC, "title": "Runs the farm", "name": "June Hale", "skin": "ember", "past": "grew up on this farm", "lively": 0.2},
	900003: {"woman": false, "trade": Trade.GUARD, "title": "Keeps watch", "name": "Cole Hale", "skin": "field", "past": "hunted this valley since he was a boy", "lively": 0.3},
	900004: {"woman": true, "trade": Trade.MECHANIC, "title": "Fixes things, people too", "name": "Wren Adair", "skin": "mina", "past": "was going to be a vet", "lively": 0.7},
	900005: {"woman": true, "trade": Trade.GUARD, "title": "Skipper", "name": "Hester Quill", "skin": "june", "past": "has fished out of Gull Cove since she was ten", "lively": 0.3},
	900006: {"woman": false, "trade": Trade.MECHANIC, "title": "Mends the pots", "name": "Amos Bell", "skin": "bone", "past": "fished these waters since he left school", "lively": 0.2},
	900007: {"woman": false, "trade": Trade.GUARD, "title": "Deckhand", "name": "Jory Quill", "skin": "niko", "past": "was about to leave for college", "lively": 0.7},
	900008: {"woman": true, "trade": Trade.MECHANIC, "title": "On the air", "name": "Ada Okafor", "skin": "imani", "past": "read the notices on county radio", "lively": 0.3},
	900016: {"woman": true, "trade": Trade.MEDIC, "title": "Unlocked the church", "name": "Lucille Ames", "skin": "suna", "past": "played the organ on Sundays", "lively": 0.3},
	900017: {"woman": false, "trade": Trade.GUARD, "title": "Keeps the door", "name": "Tobias Reed", "skin": "tomas", "past": "was a guard at the county jail", "lively": 0.2},
	900018: {"woman": false, "trade": Trade.MECHANIC, "title": "Buries the dead", "name": "Nico Soto", "skin": "felix", "past": "taught third grade in Kelp Bay", "lively": 0.6},
	# Those who keep a Black Market stall, see trade/regulars.gd.
	900010: {"woman": true, "trade": Trade.GUARD, "title": "Trader", "name": "Marla", "skin": "imani", "past": "ran a pawn shop", "lively": 0.5},
	900011: {"woman": false, "trade": Trade.GUARD, "title": "Trader", "name": "Sully", "skin": "bone", "past": "sold guns at fairs", "lively": 0.3},
	900012: {"woman": true, "trade": Trade.MEDIC, "title": "Nurse", "name": "Opal", "skin": "rhea", "past": "was a nurse", "lively": 0.4},
	900013: {"woman": false, "trade": Trade.GUARD, "title": "Trapper", "name": "Everett", "skin": "rowan", "past": "trapped these woods", "lively": 0.2},
	900014: {"woman": true, "trade": Trade.MECHANIC, "title": "Harbor master", "name": "Noor", "skin": "mina", "past": "ran the ferry", "lively": 0.5},
	900015: {"woman": false, "trade": Trade.MECHANIC, "title": "Crew chief", "name": "Dutch", "skin": "niko", "past": "kept planes flying", "lively": 0.5},
}

const HIDING: Array[String] = ["Is somebody there? In here!", "Quiet. They're right outside.", "Please. I can't get past them alone.", "Don't shoot. I'm not bitten."]
const FREED: Array[String] = ["Lead the way. I'm right behind you.", "I thought nobody would come.", "Okay. Okay. Let's go.", "Thank you. Just get me out of here."]
const WAITS: Array[String] = ["I'll stay low. Don't be long.", "Right here. Got it."]
const COMES: Array[String] = ["Coming.", "Right behind you."]
const HUNTED: Array[String] = ["Behind us!", "They've seen us!", "Keep them off me!"]
const FALLS: Array[String] = ["I'm down! Help me!", "Don't leave me here!"]
const RISES: Array[String] = ["I'm all right. Keep moving.", "That was close. Thank you."]
const HOME: Array[String] = ["You built all this?", "Walls. A real bed. I could cry.", "I'll pull my weight. You'll see."]
const DAY: Array[String] = ["Morning watch was quiet.", "Slept a whole night. First time in months.", "I keep listening for them. Habit.", "Good to have dirt under my nails that isn't from hiding.", "Heard an engine out past the ridge. Not ours."]
const NIGHT: Array[String] = ["Can't sleep. Too quiet.", "Keep the gate shut tonight.", "Lights carry a long way out there."]
const ALARM: Array[String] = ["They're at the wall!", "I'm staying in here!"]
const HUNGRY: Array[String] = ["Is there anything left to eat?", "I can't work on an empty stomach."]
const PATCHED: Array[String] = ["Hold still. There. Good as it gets.", "Keep it clean. Try not to tear it open again.", "You'll live. Drink some water."]
const NO_CURE: Array[String] = ["That bite needs antibiotics. I don't have any. Look in the clinics."]
const WET: Array[String] = ["At least the barrels will fill.", "I hate this rain. It hides their steps."]


static func is_one(told: Variant) -> bool:
	return ClanPass.number(told) and int(told) > 0 and int(told) < MOST


## {seed, name, woman, skin, trade, title, past, lively}
static func of(number: int) -> Dictionary:
	if NAMED.has(number):
		return {"seed": number}.merged(NAMED[number])
	var dice := RandomNumberGenerator.new()
	dice.seed = hash(number * 7919 + 13)
	var trade := dice.randi_range(0, 2) as Trade
	var woman := dice.randf() < 0.5
	var names: Array = NAMES[woman]
	var skins := WOMEN if woman else MEN
	return {
		"seed": number, "woman": woman, "trade": trade, "title": TITLES[trade],
		"name": names[dice.randi_range(0, 15)], "skin": skins[dice.randi_range(0, 3)],
		"past": PASTS[trade][dice.randi_range(0, 3)], "lively": dice.randf(),
	}


static func line(from: Array[String], n: int) -> String:
	return from[posmod(n, from.size())]

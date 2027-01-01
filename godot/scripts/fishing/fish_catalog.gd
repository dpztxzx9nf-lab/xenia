extends RefCounted
## Every fish there is: where it lives, when it feeds, what it takes, how it comes to the bait, how it
## fights, how large it grows, what it looks like and what it is worth. Nothing here remembers
## anything; what a player caught is in creel.gd.

enum Water { MOUNTAIN, RIVER, LOWER, SHORE, DEEP, BLUE }
const WATER_NAMES: Array[String] = ["mountain river", "river", "river mouth", "shore", "deep water", "open sea"]

## How it comes to the bait.
##  NIBBLE  pecks at it, and then takes it
##  STRIKE  rushes in from afar and has it at once
##  CIRCLE  goes round it, and only trusts what lies still
##  FOLLOW  comes after what moves
##  CREEP   slides up along the bottom, slow and sure
##  SUNK    is no fish
enum Way { NIBBLE, STRIKE, CIRCLE, FOLLOW, CREEP, SUNK }

## How it fights. DART turns all the time, JUMP leaps, DIVE goes straight down and is heavy, RUN takes
## a lot of line at once, ROLL shakes its head, and SULK lies like a stone and then goes.
enum Fight { DART, JUMP, DIVE, RUN, ROLL, SULK, DEAD }

const DAY := "day"
const NIGHT := "night"
const DUSK := "dusk"  # Dawn too.
const ANY := "any"

const BAITS: Array[String] = ["worm", "spinner", "fly", "live"]
const BAIT_NAMES := {"worm": "Worm", "spinner": "Spinner", "fly": "Fly", "live": "Small Fish"}
const BAIT_WORDS := {
	"worm": "Leave it still", "spinner": "Keep it moving", "fly": "Twitch it now and then", "live": "For the big ones",
}

const M := Water.MOUNTAIN
const R := Water.RIVER
const L := Water.LOWER
const S := Water.SHORE
const D := Water.DEEP
const B := Water.BLUE

## Who comes and goes with the year, as [spring, summer, autumn, winter].
const SEASONS := {
	"brown_trout": [0.9, 0.7, 1.7, 1.1],
	"brook_trout": [1.0, 0.8, 1.5, 1.0],
	"grayling": [1.4, 0.9, 1.1, 1.2],
	"smallmouth": [1.2, 1.2, 1.1, 0.3],
	"largemouth": [1.5, 1.2, 0.9, 0.3],
	"bluegill": [1.2, 1.4, 0.8, 0.3],
	"yellow_perch": [1.1, 0.8, 1.1, 1.7],
	"crappie": [1.8, 0.9, 1.0, 0.9],
	"walleye": [1.3, 0.8, 1.2, 1.5],
	"pike": [1.3, 0.7, 1.2, 1.6],
	"muskie": [0.7, 0.9, 2.0, 0.9],
	"channel_cat": [1.0, 1.5, 0.9, 0.3],
	"flathead": [0.9, 1.6, 0.9, 0.3],
	"carp": [1.2, 1.4, 0.9, 0.4],
	"gar": [0.9, 1.8, 0.7, 0.2],
	"eel": [0.9, 1.1, 1.8, 0.3],
	"sturgeon": [1.5, 0.9, 1.1, 1.0],
	"salmon": [0.7, 0.9, 3.5, 0.4],
	"striper": [1.5, 0.9, 1.6, 0.6],
	"herring": [1.8, 0.7, 0.9, 1.5],
	"mackerel": [0.9, 1.7, 1.0, 0.3],
	"bluefish": [0.7, 1.7, 1.2, 0.2],
	"cod": [1.0, 0.6, 1.0, 1.9],
	"tuna": [0.6, 1.4, 1.6, 0.6],
	"mahi": [0.8, 1.9, 0.9, 0.3],
}

## `kg` is [small, usual, record]. `build` is one of fish_mesh.gd's and `deep` stretches it. `cm` is
## the length of one that weighs a kilo. `coat` is [back, side, belly, marks, fins, pattern].
## `likes` is how much it cares for each bait, `each` the worth of one and `kilo` for each kilo.
const FISH := {
	"rainbow_trout": {"name": "Rainbow Trout", "in": [M, R], "when": DUSK, "rain": 0.5, "common": 10, "kg": [0.3, 1.0, 5.5], "cm": 44, "build": "trout", "deep": 1.0, "way": Way.FOLLOW, "fight": Fight.JUMP, "likes": {"fly": 1.0, "spinner": 0.7, "worm": 0.5}, "each": 6, "kilo": 7,
		"coat": ["5F7A5C", "C9CDBE", "F0EBDD", "D8707A", "8F9A74", "rainbow"], "tip": "Mountain and upper river. Dawn and dusk, on a fly. It jumps."},
	"brown_trout": {"name": "Brown Trout", "in": [M, R], "when": NIGHT, "rain": 0.6, "common": 7, "kg": [0.3, 1.4, 9.0], "cm": 43, "build": "trout", "deep": 1.05, "way": Way.CIRCLE, "fight": Fight.SULK, "likes": {"worm": 1.0, "fly": 0.6, "live": 0.8}, "each": 7, "kilo": 7,
		"coat": ["6B5230", "B98F4A", "E8D49A", "4A2A22", "A8803C", "spots"], "tip": "Wary. After dark or in rain, with bait that lies still."},
	"brook_trout": {"name": "Brook Trout", "in": [M], "when": DAY, "rain": 0.2, "common": 9, "kg": [0.15, 0.5, 2.8], "cm": 43, "build": "trout", "deep": 1.05, "way": Way.NIBBLE, "fight": Fight.DART, "likes": {"worm": 0.9, "fly": 0.9, "spinner": 0.4}, "each": 7, "kilo": 9,
		"coat": ["3F4F3A", "6F7A50", "E08A4A", "D9CE8A", "D9683A", "spots"], "tip": "Only in the cold headwater, all day long."},
	"cutthroat": {"name": "Cutthroat Trout", "in": [M], "when": DAY, "rain": 0.2, "common": 6, "kg": [0.3, 1.1, 5.0], "cm": 44, "build": "trout", "deep": 1.0, "way": Way.FOLLOW, "fight": Fight.RUN, "likes": {"fly": 1.0, "spinner": 0.6, "worm": 0.4}, "each": 9, "kilo": 8,
		"coat": ["7C7A45", "C9AE62", "E9C98A", "3A2A22", "D0603A", "spots"], "tip": "High up in the mountains, on a fly by day."},
	"grayling": {"name": "Arctic Grayling", "in": [M], "when": DUSK, "rain": 0.0, "common": 4, "kg": [0.2, 0.7, 2.3], "cm": 45, "build": "grayling", "deep": 1.0, "way": Way.NIBBLE, "fight": Fight.DART, "likes": {"fly": 1.0, "worm": 0.3}, "each": 14, "kilo": 9,
		"coat": ["56607A", "9AA0B0", "D9D5CC", "2F3346", "7A5F92", "spots"], "tip": "A sail for a back fin. Headwater, at dusk, on nothing but a fly."},
	"smallmouth": {"name": "Smallmouth Bass", "in": [R], "when": DUSK, "rain": 0.3, "common": 9, "kg": [0.4, 1.3, 5.2], "cm": 39, "build": "bass", "deep": 0.95, "way": Way.STRIKE, "fight": Fight.JUMP, "likes": {"spinner": 1.0, "live": 0.7, "worm": 0.5}, "each": 7, "kilo": 6,
		"coat": ["5E5A34", "9A8A4C", "DDD0A4", "4B4426", "7A6A38", "bars"], "tip": "Hits a moving spinner hard, and then it is in the air."},
	"largemouth": {"name": "Largemouth Bass", "in": [R, L], "when": DUSK, "rain": 0.4, "common": 8, "kg": [0.5, 1.8, 9.5], "cm": 38, "build": "bass", "deep": 1.05, "way": Way.STRIKE, "fight": Fight.JUMP, "likes": {"spinner": 0.8, "worm": 0.7, "live": 0.9}, "each": 7, "kilo": 6,
		"coat": ["4E6236", "8C9C58", "E5E2C4", "2E3A22", "6C7A48", "stripe"], "tip": "Slow water, morning and evening. All mouth."},
	"bluegill": {"name": "Bluegill", "in": [R, L], "when": DAY, "rain": 0.0, "common": 14, "kg": [0.06, 0.2, 1.3], "cm": 32, "build": "panfish", "deep": 1.0, "way": Way.NIBBLE, "fight": Fight.DART, "likes": {"worm": 1.0, "fly": 0.6}, "each": 3, "kilo": 6, "small": true,
		"coat": ["45583C", "6C8A7A", "E2A04A", "35503F", "5C6E54", "bars"], "tip": "Everywhere by day. A meal, or bait for something bigger."},
	"yellow_perch": {"name": "Yellow Perch", "in": [R, L], "when": DAY, "rain": 0.1, "common": 11, "kg": [0.08, 0.3, 1.5], "cm": 42, "build": "bass", "deep": 0.85, "way": Way.NIBBLE, "fight": Fight.DART, "likes": {"worm": 1.0, "spinner": 0.4}, "each": 4, "kilo": 9, "small": true,
		"coat": ["6A6A2E", "D9B63E", "F2E7C2", "4B5226", "E0702E", "bars"], "tip": "In schools, by day. They peck before they bite."},
	"crappie": {"name": "Black Crappie", "in": [R, L], "when": NIGHT, "rain": 0.0, "common": 7, "kg": [0.15, 0.5, 2.2], "cm": 36, "build": "panfish", "deep": 0.9, "way": Way.CIRCLE, "fight": Fight.DART, "likes": {"live": 0.7, "worm": 0.8, "spinner": 0.4}, "each": 5, "kilo": 8,
		"coat": ["4C5548", "B4BBAA", "E8E8DC", "2E342E", "6A7264", "mottled"], "tip": "Schools up at night, most of all in spring. Easy on the line, its mouth is thin as paper."},
	"walleye": {"name": "Walleye", "in": [R, L], "when": NIGHT, "rain": 0.5, "common": 6, "kg": [0.6, 1.9, 10.0], "cm": 48, "build": "pike_perch", "deep": 1.0, "way": Way.FOLLOW, "fight": Fight.SULK, "likes": {"live": 1.0, "spinner": 0.8, "worm": 0.6}, "each": 11, "kilo": 8,
		"coat": ["5F5A30", "B49C4E", "F0E8CE", "433F24", "A58E48", "mottled"], "tip": "Its eyes shine in the dark. Night, or a cloudy day. The best meal in the river."},
	"pike": {"name": "Northern Pike", "in": [R, L], "when": DAY, "rain": 0.4, "common": 5, "kg": [1.0, 3.6, 18.0], "cm": 56, "build": "pike", "deep": 1.0, "way": Way.STRIKE, "fight": Fight.ROLL, "likes": {"live": 1.0, "spinner": 0.9}, "each": 10, "kilo": 5,
		"coat": ["4A5A32", "7E8A4C", "E8E3C6", "D8D49A", "A8693A", "pale"], "tip": "Waits in ambush. Give it a small fish, or a spinner that hurries past."},
	"muskie": {"name": "Muskellunge", "in": [L], "when": DUSK, "rain": 0.5, "common": 2, "kg": [4.0, 9.0, 30.0], "cm": 58, "build": "pike", "deep": 1.05, "way": Way.FOLLOW, "fight": Fight.JUMP, "likes": {"live": 1.0, "spinner": 0.7}, "each": 30, "kilo": 5,
		"coat": ["5A5E3C", "A3A074", "ECE6CF", "3F4128", "9A5A38", "bars"], "tip": "The fish of ten thousand casts, best in autumn. It follows the bait right up to your feet."},
	"channel_cat": {"name": "Channel Catfish", "in": [R, L], "when": NIGHT, "rain": 0.7, "common": 8, "kg": [0.8, 2.6, 24.0], "cm": 45, "build": "catfish", "deep": 1.0, "way": Way.CREEP, "fight": Fight.DIVE, "likes": {"worm": 1.0, "live": 0.8}, "each": 6, "kilo": 4,
		"coat": ["4C5560", "8A929A", "E4E1D8", "2C3238", "565E68", "spots"], "tip": "Smells its food. Worms on the bottom after dark, and even better in rain."},
	"flathead": {"name": "Flathead Catfish", "in": [L, R], "when": NIGHT, "rain": 0.4, "common": 2, "kg": [3.0, 9.0, 50.0], "cm": 44, "build": "catfish", "deep": 1.0, "way": Way.CREEP, "fight": Fight.DIVE, "likes": {"live": 1.0, "worm": 0.3}, "each": 18, "kilo": 4,
		"coat": ["5C4A2E", "8E764A", "D9C796", "3B2F1E", "6A5634", "mottled"], "tip": "Eats only what swims. Night, near the river mouth."},
	"carp": {"name": "Common Carp", "in": [R, L], "when": DAY, "rain": 0.1, "common": 7, "kg": [1.5, 4.5, 30.0], "cm": 37, "build": "carp", "deep": 1.0, "way": Way.CIRCLE, "fight": Fight.RUN, "likes": {"worm": 0.9}, "each": 6, "kilo": 2,
		"coat": ["6A5830", "B08C46", "E6CF8E", "57461F", "A5703A", "scales"], "tip": "Shy and strong. Don't move the bait, whatever it does."},
	"gar": {"name": "Longnose Gar", "in": [L], "when": DAY, "rain": 0.0, "common": 4, "kg": [1.0, 3.5, 22.0], "cm": 66, "build": "gar", "deep": 1.0, "way": Way.CIRCLE, "fight": Fight.ROLL, "likes": {"live": 1.0, "spinner": 0.4}, "each": 14, "kilo": 3,
		"coat": ["5C5E3E", "9C996C", "E9E4CC", "3A3B26", "8A6A3C", "spots"], "tip": "Older than the dinosaurs. Hot, still summer days near the river mouth."},
	"eel": {"name": "American Eel", "in": [R, L, S], "when": NIGHT, "rain": 0.8, "common": 5, "kg": [0.3, 0.9, 4.0], "cm": 75, "build": "eel", "deep": 1.0, "way": Way.CREEP, "fight": Fight.ROLL, "likes": {"worm": 1.0, "live": 0.5}, "each": 12, "kilo": 7,
		"coat": ["3A3E2C", "6A6A42", "DCD2A2", "2B2E20", "4A4C34", "plain"], "tip": "Rainy nights. Ties itself in knots."},
	"sturgeon": {"name": "White Sturgeon", "in": [L], "when": ANY, "rain": 0.3, "common": 1.2, "kg": [10.0, 32.0, 160.0], "cm": 50, "build": "sturgeon", "deep": 1.0, "way": Way.CREEP, "fight": Fight.JUMP, "likes": {"worm": 0.8, "live": 0.9}, "each": 60, "kilo": 3,
		"coat": ["565C60", "8F9594", "E9E6DC", "D5D3C8", "5E6468", "scutes"], "tip": "A giant with armor plates, on the bottom of the river mouth. Take your time."},
	"salmon": {"name": "Chinook Salmon", "in": [M, R, L], "when": DUSK, "rain": 0.7, "common": 4, "kg": [3.0, 8.0, 40.0], "cm": 45, "build": "salmon", "deep": 1.0, "way": Way.STRIKE, "fight": Fight.RUN, "likes": {"spinner": 1.0, "live": 0.6, "fly": 0.4}, "each": 18, "kilo": 6,
		"coat": ["3F5560", "B4BCC0", "EEECE4", "28343A", "5C6C74", "spots"], "tip": "Runs up from the sea in autumn, and after rain. A spinner across its nose."},
	"striper": {"name": "Striped Bass", "in": [L, S], "when": DUSK, "rain": 0.4, "common": 7, "kg": [1.0, 4.5, 34.0], "cm": 43, "build": "bass", "deep": 0.85, "way": Way.STRIKE, "fight": Fight.RUN, "likes": {"live": 1.0, "spinner": 0.8, "worm": 0.4}, "each": 10, "kilo": 5,
		"coat": ["47584C", "C6CCC2", "F3F1E8", "2F3A34", "7E8A80", "lines"], "tip": "Hunts along the beach at dusk. Look for water that boils."},
	"flounder": {"name": "Summer Flounder", "in": [S, L], "when": DAY, "rain": 0.0, "common": 7, "kg": [0.4, 1.4, 11.0], "cm": 44, "build": "flat", "deep": 1.0, "way": Way.CREEP, "fight": Fight.DIVE, "likes": {"live": 0.9, "worm": 0.8, "spinner": 0.3}, "each": 8, "kilo": 8,
		"coat": ["7A6644", "8E7850", "EFE8D8", "3F3320", "6F5C3C", "mottled"], "tip": "Lies flat on the sand. Let the bait rest on the bottom."},
	"herring": {"name": "Atlantic Herring", "in": [S, D], "when": ANY, "rain": 0.2, "common": 12, "kg": [0.08, 0.22, 0.7], "cm": 47, "build": "herring", "deep": 1.0, "way": Way.STRIKE, "fight": Fight.DART, "likes": {"fly": 0.9, "spinner": 0.8, "worm": 0.6}, "each": 2, "kilo": 6, "small": true,
		"coat": ["3E5A78", "C4D0D6", "F2F2EC", "8FA6B8", "8A97A0", "plain"], "tip": "Whole clouds of them by the shore in spring and winter. The best bait for the deep."},
	"mackerel": {"name": "Atlantic Mackerel", "in": [S, D], "when": DAY, "rain": 0.1, "common": 9, "kg": [0.2, 0.6, 2.8], "cm": 45, "build": "mackerel", "deep": 1.0, "way": Way.STRIKE, "fight": Fight.DART, "likes": {"spinner": 1.0, "fly": 0.8, "live": 0.5}, "each": 5, "kilo": 7,
		"coat": ["2C6A78", "B8CAC8", "F4F3EC", "17333C", "5E7F86", "tiger"], "tip": "Fast, in schools, on anything that flashes."},
	"bluefish": {"name": "Bluefish", "in": [S, D], "when": DUSK, "rain": 0.3, "common": 5, "kg": [0.8, 2.8, 12.0], "cm": 45, "build": "mackerel", "deep": 1.15, "way": Way.STRIKE, "fight": Fight.JUMP, "likes": {"live": 1.0, "spinner": 1.0}, "each": 9, "kilo": 4,
		"coat": ["3F6A80", "AEBFC4", "EFF0EA", "31525F", "5D7880", "plain"], "tip": "Bites at everything that moves, and at fingers."},
	"red_drum": {"name": "Red Drum", "in": [S, L], "when": DUSK, "rain": 0.4, "common": 5, "kg": [1.0, 4.0, 30.0], "cm": 43, "build": "carp", "deep": 0.86, "way": Way.CREEP, "fight": Fight.RUN, "likes": {"live": 0.9, "worm": 0.9}, "each": 10, "kilo": 5,
		"coat": ["A05A34", "CC8450", "F1DCC4", "2A1A14", "B06A40", "eyespot"], "tip": "Roots along the beach. A black eye on its tail fools the hunters."},
	"cod": {"name": "Atlantic Cod", "in": [D], "when": ANY, "rain": 0.1, "common": 9, "kg": [1.0, 4.0, 40.0], "cm": 45, "build": "cod", "deep": 1.0, "way": Way.NIBBLE, "fight": Fight.DIVE, "likes": {"live": 0.9, "worm": 0.8, "spinner": 0.4}, "each": 10, "kilo": 5,
		"coat": ["6A6038", "A89A66", "ECE6D2", "4F4628", "877A4C", "spots"], "tip": "Take a boat out to where it gets dark blue."},
	"rockfish": {"name": "Vermilion Rockfish", "in": [D], "when": DAY, "rain": 0.0, "common": 7, "kg": [0.5, 1.6, 7.0], "cm": 36, "build": "bass", "deep": 1.12, "way": Way.NIBBLE, "fight": Fight.DIVE, "likes": {"live": 0.9, "worm": 0.7, "spinner": 0.5}, "each": 11, "kilo": 7,
		"coat": ["A8332A", "D9583C", "F0B48E", "7A241E", "C8442E", "mottled"], "tip": "Red as rust, among the rocks of deep water."},
	"lingcod": {"name": "Lingcod", "in": [D], "when": DAY, "rain": 0.0, "common": 4, "kg": [2.0, 7.0, 36.0], "cm": 48, "build": "pike_perch", "deep": 1.05, "way": Way.STRIKE, "fight": Fight.SULK, "likes": {"live": 1.0, "spinner": 0.5}, "each": 16, "kilo": 5,
		"coat": ["4A5A50", "7E8E78", "D8D8C2", "2E3832", "66745E", "mottled"], "tip": "A mouth full of needles. It may grab another fish off your hook."},
	"halibut": {"name": "Pacific Halibut", "in": [D, B], "when": DAY, "rain": 0.0, "common": 2, "kg": [6.0, 22.0, 190.0], "cm": 45, "build": "flat", "deep": 0.85, "way": Way.CREEP, "fight": Fight.DIVE, "likes": {"live": 1.0, "worm": 0.3}, "each": 45, "kilo": 3,
		"coat": ["4E4A34", "625C40", "ECE8DA", "2E2B1E", "56503A", "mottled"], "tip": "A barn door from the deep. It never stops going down."},
	"ray": {"name": "Cownose Ray", "in": [S, D], "when": DAY, "rain": 0.0, "common": 2, "kg": [4.0, 11.0, 23.0], "cm": 30, "build": "ray", "deep": 1.0, "way": Way.CREEP, "fight": Fight.RUN, "likes": {"live": 0.7, "worm": 0.9}, "each": 20, "kilo": 2,
		"coat": ["6A5A48", "7C6A54", "EDE6DA", "4B3F32", "5F5040", "plain"], "tip": "Flies under water. When it goes, you hold on."},
	"tuna": {"name": "Bluefin Tuna", "in": [B], "when": DAY, "rain": 0.0, "common": 5, "kg": [15.0, 60.0, 420.0], "cm": 39, "build": "tuna", "deep": 1.0, "way": Way.STRIKE, "fight": Fight.RUN, "likes": {"live": 1.0, "spinner": 0.6}, "each": 90, "kilo": 3,
		"coat": ["1E3350", "8A9CB0", "E9ECEA", "41597A", "D8B23A", "plain"], "tip": "Far out, on a small live fish. Hold on to the rod."},
	"mahi": {"name": "Mahi-Mahi", "in": [B], "when": DAY, "rain": 0.0, "common": 6, "kg": [2.0, 7.0, 38.0], "cm": 52, "build": "mahi", "deep": 1.0, "way": Way.STRIKE, "fight": Fight.JUMP, "likes": {"spinner": 1.0, "live": 0.9, "fly": 0.4}, "each": 25, "kilo": 6,
		"coat": ["1F7A6A", "8FBF4A", "F0D95A", "1F5C86", "2A6A8E", "spots"], "tip": "Green and gold, out on the open sea, and more in the air than in it."},
	"mako": {"name": "Shortfin Mako", "in": [B], "when": DUSK, "rain": 0.2, "common": 1.5, "kg": [30.0, 80.0, 500.0], "cm": 50, "build": "shark", "deep": 1.0, "way": Way.CIRCLE, "fight": Fight.JUMP, "likes": {"live": 1.0}, "each": 110, "kilo": 2,
		"coat": ["2E4A6E", "7E93AC", "F1F0EA", "2E4A6E", "3B5878", "plain"], "tip": "The fastest shark there is. It only wants fish."},
}

## The one of its kind that everybody talks about. `at` is its hole, x and z in world metres, of which
## only z counts in the river, and `hours` is when it is in. Whoever lands it does not meet it again for REST_LEGEND of world time.
const LEGENDS := {
	"old_granite": {"name": "Old Granite", "fish": "brown_trout", "kg": 14.5, "at": Vector2(-478, -4900), "hours": Vector2(18, 24), "worth": 420, "tip": "A brown trout as old as the pines, far up the mountain river. Evenings."},
	"ferryman": {"name": "The Ferryman", "fish": "flathead", "kg": 58.0, "at": Vector2(-322, 2060), "hours": Vector2(21, 5), "worth": 560, "tip": "A flathead catfish that took a ferry's anchor chain for a worm. The river below Main Town, at night."},
	"the_deacon": {"name": "The Deacon", "fish": "sturgeon", "kg": 212.0, "at": Vector2(-150, 3560), "hours": Vector2(4, 9), "worth": 900, "tip": "A sturgeon longer than a rowing boat. The river mouth, early morning."},
	"rustjaw": {"name": "Rustjaw", "fish": "muskie", "kg": 34.0, "at": Vector2(-262, 2900), "hours": Vector2(19, 1), "worth": 640, "infected": true, "tip": "A muskie with a dozen old lures in its jaw. It is not well, and it is not alive either."},
	"long_tom": {"name": "Long Tom", "fish": "tuna", "kg": 455.0, "at": Vector2(450, 6900), "hours": Vector2(9, 16), "worth": 1500, "tip": "The bluefin that pulled three boats under. Far out south of the harbor, around noon."},
}
const REST_LEGEND := 5760.0  # Seconds of the world's clock: two of its days.

## What lies on the bottom and can be hooked. It throws out what it holds, as every crate does.
const SUNK := "sunk"

const INFECTED_WORTH := 14  # An infected fish is good for nothing but a jar at the Black Market.
const TROPHY := 0.62  # From this share of the way to the record on, it is one.
const LB := 2.20462
const INCH := 2.54


static func known(id: String) -> bool:
	return FISH.has(id)


static func name_of(id: String, infected := false, legend := "") -> String:
	if LEGENDS.has(legend):
		return LEGENDS[legend]["name"]
	if id == SUNK:
		return "Sunken Bag"
	return ("Infected " if infected else "") + String(FISH[id]["name"])


static func order() -> Array[String]:
	var made: Array[String] = []
	made.assign(FISH.keys())
	return made


# How large

## A weight for this one, from a number between 0 and 1: mostly usual, and seldom near the record.
static func weigh(id: String, part: float) -> float:
	var kg: Array = FISH[id]["kg"]
	if part < 0.55:
		return lerpf(kg[0], kg[1], part / 0.55)
	var up := (part - 0.55) / 0.45
	return kg[1] + (float(kg[2]) - float(kg[1])) * pow(up, 3.2)


## 0 for the smallest there is and 1 for a record.
static func rank(id: String, kilos: float) -> float:
	var kg: Array = FISH[id]["kg"]
	if kilos <= kg[1]:
		return 0.45 * clampf(inverse_lerp(kg[0], kg[1], kilos), 0.0, 1.0)
	return 0.45 + 0.55 * pow(clampf(inverse_lerp(kg[1], kg[2], kilos), 0.0, 1.0), 0.45)


static func is_trophy(id: String, kilos: float) -> bool:
	return rank(id, kilos) >= TROPHY + 0.1


## Metres from nose to tail. A ray is measured across.
static func length_of(id: String, kilos: float) -> float:
	return float(FISH[id]["cm"]) * 0.01 * pow(maxf(kilos, 0.01), 1.0 / 3.0)


static func size_words(id: String, kilos: float) -> String:
	var inches := roundi(length_of(id, kilos) * 100.0 / INCH)
	var feet := "%d in" % inches if inches < 48 else "%d ft %d in" % [inches / 12, inches % 12]
	return "%s  ·  %s" % [weight_words(kilos), feet]


static func weight_words(kilos: float) -> String:
	var pounds := kilos * LB
	if pounds < 1.0:
		return "%d oz" % maxi(roundi(pounds * 16.0), 1)
	return "%.1f lb" % pounds if pounds < 100.0 else "%d lb" % roundi(pounds)


# What it is worth

static func worth(id: String, kilos: float, infected := false, legend := "") -> int:
	if LEGENDS.has(legend):
		return LEGENDS[legend]["worth"]
	if infected:
		return INFECTED_WORTH
	var paid := float(FISH[id]["each"]) + float(FISH[id]["kilo"]) * minf(kilos, 90.0)
	return roundi(paid * (1.35 if is_trophy(id, kilos) else 1.0))


## How many meals there are on it.
static func meals(kilos: float) -> int:
	return clampi(roundi(sqrt(kilos * 1.6)), 1, 8)


# When and where

static func is_day(hour: float) -> bool:
	return hour > 7.5 and hour < 17.5


static func is_dusk(hour: float) -> bool:
	return hour >= 5.0 and hour <= 8.5 or hour >= 16.5 and hour <= 20.5


## How many there are this time of the year, 1 for most. It goes by the season alone and not by how far
## it has turned, so that everybody sees the same schools.
static func in_season(id: String) -> float:
	return SEASONS[id][Climate.season()] if SEASONS.has(id) else 1.0


## How much a fish is out and about at this hour and in this rain, 0 to 1.4.
static func keen(id: String, hour: float, rain: float) -> float:
	var row: Dictionary = FISH[id]
	var out := in_season(id)
	match row["when"]:
		DAY:
			out *= 1.0 if is_day(hour) else (0.7 if is_dusk(hour) else 0.12)
		NIGHT:
			out *= 1.0 if hour < 5.0 or hour > 20.0 else (0.65 if is_dusk(hour) else 0.15)
		DUSK:
			out *= 1.0 if is_dusk(hour) else 0.3
	return out * (1.0 + float(row["rain"]) * rain * 0.8) + 0.25 * float(row["rain"]) * rain


## Which fish it is, from a number between 0 and 1. With a bait in the water, one that cares for it.
static func pick(water: Water, hour: float, rain: float, part: float, bait := "") -> String:
	var all := 0.0
	var shares: Array[Array] = []
	for id: String in FISH:
		if water in FISH[id]["in"]:
			var share := float(FISH[id]["common"]) * keen(id, hour, rain) * (1.0 if bait == "" else likes(id, bait) + 0.01)
			all += share
			shares.append([id, all])
	for row in shares:
		if part * all <= row[1]:
			return row[0]
	return ""


static func in_hours(hour: float, hours: Vector2) -> bool:
	return hour >= hours.x and hour < hours.y if hours.x < hours.y else hour >= hours.x or hour < hours.y


## 0 when it swims past without a look, 1 when it is just what it wants.
static func likes(id: String, bait: String) -> float:
	return float(FISH[id]["likes"].get(bait, 0.0))


static func way(id: String) -> Way:
	return Way.SUNK if id == SUNK else FISH[id]["way"]


static func fight(id: String) -> Fight:
	return Fight.DEAD if id == SUNK else FISH[id]["fight"]

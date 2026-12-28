extends RefCounted
## The music stations: who they are and how much their hosts talk. The songs of each are in
## radio_songs.gd and the host's lines in radio_voices.gd, both written by radio/build.py.

const FOLDER := "res://audio/radio/"

## `breaks` is the round of gaps between songs: "s" is a jingle, "m" a few words, "l" a real break
## with news, weather or a story. The order is the number that goes between games, so only add to the end.
const LIST: Array[Dictionary] = [
	{"id": "rust", "name": "RUST AND ROLL", "dial": "91.5", "kind": "Rock", "host": "Dutch", "breaks": "smsl", "tone": Color("FF6A3D")},
	{"id": "block", "name": "THE BLOCK", "dial": "94.1", "kind": "Hip hop and funk", "host": "Big Reese", "breaks": "smsl", "tone": Color("F7B317")},
	{"id": "neon", "name": "NEON", "dial": "103.3", "kind": "Electronic", "host": "Pixel", "breaks": "ssml", "tone": Color("E75BFF")},
	{"id": "dust", "name": "DUST ROAD", "dial": "88.9", "kind": "Country and blues", "host": "Loretta", "breaks": "msml", "tone": Color("E0A15A")},
	{"id": "lantern", "name": "THE LANTERN", "dial": "97.7", "kind": "Late night, slow", "host": "Wren", "breaks": "smsl", "tone": Color("FFD98A")},
	{"id": "club", "name": "THE VELVET BUNKER", "dial": "99.3", "kind": "Jazz and lounge", "host": "Sterling", "breaks": "smsl", "tone": Color("D9455F")},
	{"id": "kelp", "name": "KELP BAY SOUND", "dial": "101.5", "kind": "Reggae and Latin", "host": "Captain Moss", "breaks": "smsl", "tone": Color("3FD6C2")},
	{"id": "attic", "name": "THE ATTIC", "dial": "780 AM", "kind": "Records from 1915 to 1925", "host": "Mr. Pettigrew", "breaks": "mmsl", "tone": Color("C9B48A")},
	{"id": "chapel", "name": "THE LONG TABLE", "dial": "90.3", "kind": "Quiet music", "host": "Sister Ada", "breaks": "msml", "tone": Color("BFE3EA")},
	{"id": "deadair", "name": "DEAD AIR", "dial": "106.6", "kind": "Nobody knows", "host": "", "breaks": "ml", "tone": Color("7F8C99")},
	{"id": "valley", "name": "FREE VALLEY RADIO", "dial": "107.1", "kind": "News, talk and a bit of everything", "host": "Cass", "breaks": "l", "tone": Color("7FC4FF")},
]


static func known(station: int) -> bool:
	return station >= 0 and station < LIST.size()


static func label(station: int) -> String:
	return "%s  %s" % [LIST[station]["dial"], LIST[station]["name"]] if known(station) else ""

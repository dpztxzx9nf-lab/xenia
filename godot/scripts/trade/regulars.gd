extends RefCounted
## What a trader makes of a player: how much less a friend pays, what is only brought out for them,
## what it takes to fall out with one, and how word of it gets around. The count itself is kept by
## settlements/standing.gd, where a stall is called "stall_<name>".

const Standing := preload("res://scripts/settlements/standing.gd")
const Level := Standing.Level
const People := preload("res://scripts/survivors/survivor_people.gd")

## What is asked next to what a stranger pays.
const ASKS: Array[float] = [1.0, 1.0, 0.94, 0.88, 0.8]
const PER_TRADE := 150.0  # So much worth is a point of trust,
const MOST_A_TRADE := 3.0  # and one trade is never more than this.
const JOB := 5.0
const ROBBED := -80.0
const SHOT := -70.0
const WORD := 0.2  # What the others make of what happened at one stall.
const AMENDS := "amends"
const AMENDS_WORTH := 500.0  # More than anybody gives for what there is to rob,
const LOOT_WORTH := 220.0  # which is never more than this. The good things are not left lying about.

const PEOPLE := {
	"Vault Hub": 900010, "Black Market Station": 900011, "Desert Rose Motel": 900012,
	"Timber Lodge": 900013, "Kelp Bay Harbor": 900014, "Red Mesa Airfield": 900015,
}
## Brought out from under the counter for those they know, and for those they trust. Nothing of it is
## on the shelf in stalls.gd as well.
const UNDER := {
	"Vault Hub": {Level.KNOWN: {"pack:lockpick": 4, "pack:painkillers": 3}, Level.TRUSTED: {"pack:grapple": 1, "med:antibiotics": 3}},
	"Black Market Station": {Level.KNOWN: {"gadget:tripwire": 4, "pack:adrenaline": 2}, Level.TRUSTED: {"gun:bolt": 1, "pack:parachute": 1}},
	"Desert Rose Motel": {Level.KNOWN: {"med:antibiotics": 4, "pack:poncho": 1}, Level.TRUSTED: {"gun:deagle": 1, "pack:siege_kit": 1}},
	"Timber Lodge": {Level.KNOWN: {"pack:noisemaker": 4, "pack:poncho": 1}, Level.TRUSTED: {"gun:bolt": 1, "gadget:frag": 3}},
	"Kelp Bay Harbor": {Level.KNOWN: {"gadget:molotov": 4, "pack:repair_kit": 2}, Level.TRUSTED: {"gun:uzi": 1, "pack:grapple": 1}},
	"Red Mesa Airfield": {Level.KNOWN: {"gadget:smoke": 3, "pack:steel": 6}, Level.TRUSTED: {"gun:m4": 1, "gadget:c4": 2}},
}
const LINES := {
	Level.SHUT: ["I know your face. Keep walking.", "Everybody here knows what you did."],
	Level.STRANGER: ["Look all you want. Hands where I can see them.", "Never seen you before. What have you got?", "You trading, or just getting out of the sun?"],
	Level.KNOWN: ["You again. Good. Come see.", "Still breathing, then. What did you bring me?"],
	Level.TRUSTED: ["For you I have something under the counter.", "Sit down a minute. You look like hell."],
	Level.FAMILY: ["There you are. I was starting to worry.", "Take what you need. We'll sort it out."],
}
const SAID := {
	"scared": ["Easy. Easy! It's only things.", "Don't. Please don't.", "You don't want to do this."],
	"robbed": ["Take it! Just go!", "They'll hear about this. All of them will."],
	"job": ["I heard what you did. Thank you.", "Word is you got it done."],
	"amends": ["All right. We start over. Once."],
}


static func has(title: String) -> bool:
	return PEOPLE.has(title)


static func who(title: String) -> StringName:
	return StringName("stall_" + title)


static func person(title: String) -> int:
	return PEOPLE[title]


static func first_name(title: String) -> String:
	return People.of(PEOPLE[title])["name"] if has(title) else title


static func level(title: String) -> Level:
	return Standing.level(who(title)) if has(title) else Level.STRANGER


static func asks(title: String) -> float:
	return ASKS[level(title)]


static func greeting(title: String, n: int) -> String:
	var all: Array = LINES[level(title)]
	return all[posmod(n, all.size())]


static func line(what: String, n: int) -> String:
	return SAID[what][posmod(n, SAID[what].size())]


## For the top of the trade screen.
static func words(title: String) -> String:
	if not has(title):
		return ""
	var less := roundi((1.0 - asks(title)) * 100.0)
	match level(title):
		Level.SHUT:
			return "%s won't deal with you." % first_name(title)
		Level.STRANGER:
			return "%s doesn't know you yet. Trades and jobs change that." % first_name(title)
		Level.KNOWN:
			return "%s knows you, and asks %d%% less." % [first_name(title), less]
		Level.TRUSTED:
			return "%s trusts you, and asks %d%% less." % [first_name(title), less]
	return "You are family to %s, who asks %d%% less." % [first_name(title), less]


static func traded(title: String, worth: float) -> void:
	if has(title) and worth > 0.0:
		Standing.did(who(title), &"traded", minf(worth / PER_TRADE, MOST_A_TRADE))


## Something that gets around: the others make a part of it their own. Whoever was wronged forgets all
## the good there was before it.
static func did(title: String, deed: StringName, worth: float) -> void:
	for each: String in PEOPLE:
		var forgets := maxf(0.0, Standing.of(who(each))) if worth < 0.0 and each == title else 0.0
		Standing.did(who(each), deed if each == title else StringName("heard_" + deed), worth - forgets if each == title else worth * WORD)


static func make_up(title: String) -> void:
	Standing.did(who(title), &"amends", maxf(0.0, -Standing.of(who(title))))


## {id: {n, level}} of what is under the counter, as far as this player is told of it: a friend
## hears of what the next step would bring.
static func under(title: String) -> Dictionary:
	var made := {}
	var now := level(title)
	if now < Level.KNOWN or not UNDER.has(title):
		return made
	for at: int in UNDER[title]:
		for id: String in UNDER[title][at]:
			made[id] = {"n": UNDER[title][at][id], "level": at}
	return made


static func is_kept_back(title: String, id: String) -> bool:
	var row: Dictionary = under(title).get(id, {})
	return not row.is_empty() and level(title) < int(row["level"])

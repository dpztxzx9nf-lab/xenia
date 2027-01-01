extends RefCounted
## The small groups of living people on the map: where each of them is, who they are, what they run
## out of and what they say. Add a group only at the END of GROUPS, and a store only at the end of its
## group, because their places are sent between games.
##
## Places are in the group's own space: its room, with +z to the front and y = 0 for the floor.

const Plan := preload("res://scripts/world_gen/density/density_plan.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")

const JUNE := 900002
const COLE := 900003
const WREN := 900004

const FULL := 88.0  # They take nothing more of what they have so much of.
const SHORT := 45.0  # Under this they ask for it.

const GROUPS: Array[Dictionary] = [
	{
		"id": &"ranch", "stop": &"valley_farm", "room": Vector3(-8.4, 0.1, -4.8), "name": "The Hales", "place": "the farm north of Main Town",
		"people": [JUNE, COLE, WREN],
		"guns": [COLE, WREN],  # Who shoots, each from the post of the same number.
		"posts": [Vector3(-2.2, 0, 4.1), Vector3(-0.2, 0, 4.1)],
		"front": Vector3(-1.2, 0, 6.35),  # Where infected claw at what keeps them out.
		"table": Vector3(2.6, 0, 2.4), "board": Vector3(2.35, 1.55, 5.72), "guest": Vector3(4.7, 0, -1.9),
		"yard": Rect2(-17.0, -13.0, 34.0, 24.4),  # In the space of the stop. What can be opened in there is theirs.
		"stores": [
			{"id": "medicine", "title": "Medicine", "takes": {"bandage": 12.0, "antibiotics": 30.0}, "gives": [["food", 2, "corn"], ["food", 1, "potato"]]},
			{"id": "scrap", "title": "Scrap metal", "takes": {"scrap": 16.0}, "gives": [["food", 1, "bottled_water"], ["food", 1, "tomato"]]},
			{"id": "food", "title": "Meat and tins", "takes": {"canned_food": 12.0, "cooked_meat": 14.0, "raw_meat": 10.0, "fish": 8.0}, "gives": [["scrap", 12]]},
		],
	},
]
const LOT := {"scrap": 20}  # How much of it goes on the table at once, where that is not one.
const THINGS := {"bandage": "a bandage", "antibiotics": "antibiotics", "scrap": "20 scrap", "canned_food": "a tin of beans", "cooked_meat": "cooked meat", "raw_meat": "raw meat", "fish": "a fish"}

# What they say. {n} is the store they are shortest of.

const LINES := {
	&"ranch": {
		"halt": ["That's close enough. Put the gun away.", "Gun down, or you can turn around.", "We don't talk to people who point things."],
		"eased": ["All right. Better.", "Good. Now we can talk."],
		"shut": ["You've got some nerve coming back here.", "Turn around. I won't say it twice."],
		"shut_gift": ["Leave it on the table, and then leave."],
		"alarm": ["They're at the bales! Get in or get down!", "Talk later! Shoot now!"],
		"hit": ["We're hit! Get behind the bales!"],
		"held": ["That's the last of them. Everybody in one piece?"],
		"lost": ["They got in. Took half of what we had."],
		"stole": ["Hey! That was ours!", "We saw that. All of us saw that."],
		"took": ["That helps. More than you know.", "Put it there. Here, take this. Fair is fair.", "We won't forget it."],
		"enough": ["We have plenty of that. Keep it."],
		"none": ["We're short of {n}. If you find any, there's a table."],
		"full": ["We're all right for now. First time in a while."],
		"need": {"medicine": "We're nearly out of bandages.", "scrap": "Those bales won't hold on hope. We need metal to brace them.", "food": "We've been on corn for two weeks. Meat, tins, anything."},
		"rise": {2: "You keep turning up, and nobody's worse off for it. All right. You're known here.", 3: "There's a spare bedroll by the wall. It's yours when you need it.", 4: "You're family now. God help you."},
		"fall": {0: "We're done with you. Go."},
		"sleep": ["Boots off. We'll keep watch."],
		"rifle": ["This was our dad's. He'd want it out there, not on a nail in here."],
		"tip": ["You need somewhere safe to sleep out there? Look at the {p}, over in {q}. I marked it for you."],
		"recall": {
			"tom": ["Tom's tags hang over Wren's bed now. You did that.", "Wren sleeps through the night. First time since the trucks left."],
			"stood": ["You stood with us when they came. I don't forget that.", "Still finding shells from the night you helped us."],
			"gave_medicine": ["That medicine you brought? Wren's hand healed clean."],
			"gave_scrap": ["See those braces? That's your metal."],
			"gave_food": ["We ate well, thanks to you."],
			"stole": ["I count what's in those lockers, you know."],
			"shot": ["You shot at us. I'm trying to let that go. Don't make it hard."],
			"watched": ["You were right there when they came. You just watched."],
		},
		"talk": {
			JUNE: ["June Hale. This was my father's barn. Now it's the whole farm.", "House has nine ways in. The barn has one. So we live in the barn.", "We had forty head of cattle. They drew every dead thing in the valley.", "Folks used to come by for eggs. Now they come by with guns."],
			COLE: ["Aim low in the dark. They're always closer than they look.", "They come down the road at night. Always the road.", "I don't sleep till it's light. Somebody has to watch the gap.", "One shot, one of them. I can't afford it any other way."],
			WREN: ["I came here one summer to work with the cattle. I was going to be a vet. Now I mostly do people.", "You get used to the smell. I hate that you do.", "June says we stay. Cole says we go. I just fix things.", "If you see a brown cow out there, she's called Biscuit. She's ours."],
		},
		"night": {
			JUNE: ["Keep your voice down. Sound carries at night."],
			COLE: ["Quiet so far. I don't like quiet."],
			WREN: ["Can't sleep. I keep counting the bales."],
		},
	},
}


static func number(told: Variant) -> bool:
	return ClanPass.number(told) and int(told) >= 0 and int(told) < GROUPS.size()


static func find(id: StringName) -> int:
	return GROUPS.find_custom(func(row: Dictionary) -> bool: return row["id"] == id)


static var _frames: Dictionary[int, Transform3D] = {}

## The space of its room, in world metres.
static func frame_of(i: int) -> Transform3D:
	if not _frames.has(i):
		for row: Dictionary in Plan.of(Places.field()).stops:
			if row["id"] == GROUPS[i]["stop"]:
				_frames[i] = (row["frame"] as Transform3D) * Transform3D(Basis.IDENTITY, GROUPS[i]["room"])
	return _frames[i]


static func spot(i: int, what: String) -> Vector3:
	return frame_of(i) * (GROUPS[i][what] as Vector3)

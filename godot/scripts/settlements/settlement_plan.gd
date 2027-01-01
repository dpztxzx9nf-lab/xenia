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
const HESTER := 900005
const AMOS := 900006
const JORY := 900007
const LUCILLE := 900016
const TOBIAS := 900017
const NICO := 900018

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
		"yard": Rect2(-8.6, -8.2, 34.0, 24.4),  # What can be opened in there is theirs.
		"gun": "bolt", "gift": "bolt",
		# As in trade/stalls.gd. What they want more or less of follows from the stores below.
		"trade": {
			"wants": {"good:coffee": 1.3, "good:batteries": 1.2, "food:corn": 0.5, "food:potato": 0.5, "food:tomato": 0.5},
			"shelf": {"food:corn": 10, "food:potato": 8, "food:tomato": 6, "food:bottled_water": 4, "food:herbal_tea": 2, "pack:duct_tape": 2},
			"friends": {2: {"pack:repair_kit": 1, "hide:deer_hide": 3}, 3: {"ammo": 3, "special:hp": 2, "pack:medkit": 2}},
		},
		# Where they stand, what they look at, and what they do there.
		"spots": {
			"table": [Vector3(2.5, 0, 1.45), Vector3(2.6, 0, 9.0), ""],
			"behind": [Vector3(3.3, 0, 1.3), Vector3(2.2, 0, 9.0), "Idle_FoldArms_Loop"],
			"bench": [Vector3(4.55, 0, 1.3), Vector3(-4.0, 0, 1.3), "Sitting_Idle_Loop"],
			"wheel": [Vector3(-3.35, 0, 1.45), Vector3(-3.5, 0, 2.6), "Fixing_Kneeling"],
			"post0": [Vector3(-2.2, 0, 4.1), Vector3(-2.2, 0, 40.0), "Idle_FoldArms_Loop"],
			"post1": [Vector3(-0.2, 0, 4.1), Vector3(-0.2, 0, 40.0), "Idle_FoldArms_Loop"],
			"low": [Vector3(3.1, 0, 1.45), Vector3(2.6, 0, 9.0), "Crouch_Idle_Loop"],
		},
		"seat": Vector3(4.95, 0, 1.3),
		# What each of them is at by day: a spot and up to where the dice go for it.
		"days": [[["table", 0.7], ["bench", 1.0]], [["post0", 0.8], ["post1", 1.0]], [["wheel", 0.5], ["behind", 0.7], ["bench", 0.85], ["wheel", 1.0]]],
		"hub": Vector3(0.75, 0, 1.0),  # The open middle that every way goes through,
		"round": Vector3(-1.4, 0, 0.5), "rounds": [0],  # and a corner on the way to the beds of these.
		"beds": [Vector3(-1.3, 0, -2.8), Vector3(0.15, 0, -2.85), Vector3(1.55, 0, -2.75)],
		"words": {"seen": "Smoke from a barn", "door": "GUNS AWAY. USE THE DOOR", "way": "The door is on the right. Put the gun away first",
			"night": "Infected at the barn", "held": "The barn held", "lost": "They got into the barn"},
		"stores": [
			{"id": "medicine", "title": "Medicine", "heap": "medicine", "takes": {"bandage": 12.0, "antibiotics": 30.0}, "gives": [["food", 2, "corn"], ["food", 1, "potato"]]},
			{"id": "scrap", "title": "Scrap metal", "heap": "metal", "takes": {"scrap": 16.0}, "gives": [["food", 1, "bottled_water"], ["food", 1, "tomato"]]},
			{"id": "food", "title": "Meat and tins", "heap": "tins", "takes": {"canned_food": 12.0, "cooked_meat": 14.0, "raw_meat": 10.0, "fish": 8.0, "grilled_fish": 12.0, "fish_stew": 14.0}, "gives": [["scrap", 12]]},
		],
	},
	{
		"id": &"crew", "pad": &"gull_cove", "room": Vector3(62.0, 0.05, 150.0), "yaw": 180.0, "name": "The Hester Ann", "place": "the quay in Gull Cove",
		"people": [HESTER, AMOS, JORY],
		"guns": [AMOS, JORY],
		"posts": [Vector3(-3.6, 0, 5.35), Vector3(1.3, 0, 5.35)],
		"front": Vector3(-1.2, 0, 7.5),
		"table": Vector3(2.6, 0, 2.6), "board": Vector3(3.6, 1.55, 6.78), "guest": Vector3(-3.5, 0, 1.75),
		"yard": Rect2(-9.6, -0.5, 14.6, 7.3),
		"gun": "mossberg", "gift": "lever3030",
		"trade": {
			"wants": {"pack:fuel_can": 1.3, "good:soap": 1.2, "fish": 0.5, "food:grilled_fish": 0.5, "food:fish_stew": 0.5},
			"shelf": {"food:grilled_fish": 8, "food:fish_stew": 3, "scrap": 60, "pack:road_flare": 4, "pack:fishing_rod": 1},
			"friends": {2: {"good:whiskey": 2, "pack:marine_part": 2}, 3: {"ammo": 3, "special:sub": 2, "pack:fuel_can": 1}},
		},
		"spots": {
			"table": [Vector3(2.5, 0, 1.65), Vector3(2.6, 0, 9.0), ""],
			"behind": [Vector3(1.6, 0, 1.6), Vector3(2.4, 0, 9.0), "Idle_FoldArms_Loop"],
			"bench": [Vector3(3.6, 0, 1.3), Vector3(-4.0, 0, 1.3), "Sitting_Idle_Loop"],
			"wheel": [Vector3(-1.2, 0, 4.3), Vector3(-1.2, 0, 5.4), "Fixing_Kneeling"],
			"sea": [Vector3(-1.7, 0, 0.7), Vector3(-1.7, 0, -30.0), "Idle_FoldArms_Loop"],
			"post0": [Vector3(-3.6, 0, 5.35), Vector3(-3.6, 0, 40.0), "Idle_FoldArms_Loop"],
			"post1": [Vector3(1.3, 0, 5.35), Vector3(1.3, 0, 40.0), "Idle_FoldArms_Loop"],
			"low": [Vector3(3.0, 0, 1.65), Vector3(2.6, 0, 9.0), "Crouch_Idle_Loop"],
		},
		"seat": Vector3(4.0, 0, 1.3),
		"days": [[["table", 0.5], ["sea", 0.8], ["bench", 1.0]], [["wheel", 0.5], ["post0", 0.8], ["wheel", 1.0]], [["post1", 0.5], ["sea", 0.7], ["behind", 1.0]]],
		"hub": Vector3(0.2, 0, 2.2),
		"round": Vector3(-1.9, 0, 3.3), "rounds": [0, 1, 2],
		"beds": [Vector3(-7.9, 0, 1.75), Vector3(-6.45, 0, 1.7), Vector3(-4.95, 0, 1.8)],
		"words": {"seen": "People on the quay", "door": "GUNS AWAY. USE THE SIDE", "way": "The way in is round the right side. Put the gun away first",
			"night": "Infected on the quay", "held": "The quay held", "lost": "They got over the boxes"},
		"stores": [
			{"id": "greens", "title": "Anything green", "heap": "greens", "takes": {"corn": 9.0, "tomato": 9.0, "potato": 9.0}, "gives": [["food", 1, "fish"], ["food", 2, "fish"]]},
			{"id": "water", "title": "Clean water", "heap": "water", "takes": {"bottled_water": 14.0}, "gives": [["food", 2, "fish"]]},
			{"id": "medicine", "title": "Medicine", "heap": "medicine", "takes": {"bandage": 12.0, "antibiotics": 30.0}, "gives": [["food", 3, "fish"], ["scrap", 14]]},
		],
	},
	{
		"id": &"chapel", "pad": &"silver_gulch", "room": Vector3(104.0, 0.16, 0.0), "yaw": -90.0, "name": "The Open Door", "place": "the church in Silver Gulch",
		"people": [LUCILLE, TOBIAS, NICO],
		"guns": [TOBIAS, NICO],
		"posts": [Vector3(-2.4, 0, 10.1), Vector3(1.0, 0, 10.1)],
		"front": Vector3(-0.8, -0.1, 11.9),
		"table": Vector3(2.9, 0, 6.0), "board": Vector3(2.75, 1.6, 9.1), "guest": Vector3(3.9, 0, 3.0),
		"yard": Rect2(-5.0, -9.0, 10.0, 20.0),
		"gun": "lever3030", "gift": "revolver",
		"forgives": 2.0,  # What is given to make up for something counts for so much more.
		"trade": {
			"wants": {"good:coffee": 1.3, "hides": 1.2, "ammo": 0.5, "guns": 0.5},
			"shelf": {"ammo": 4, "food:herbal_tea": 6, "good:smokes": 6, "pack:poncho": 2, "pack:duct_tape": 2},
			"friends": {2: {"pack:painkillers": 3, "good:whiskey": 2}, 3: {"pack:armor": 2, "pack:medkit": 2}},
		},
		"spots": {
			"table": [Vector3(2.8, 0, 5.05), Vector3(2.9, 0, 12.0), ""],
			"behind": [Vector3(1.4, 0, 5.1), Vector3(1.6, 0, 12.0), "Idle_FoldArms_Loop"],
			"bench": [Vector3(1.7, 0, 0.1), Vector3(1.7, 0, -9.0), "Sitting_Idle_Loop"],
			"candles": [Vector3(1.0, 0, -4.75), Vector3(1.0, 0, -6.0), "Fixing_Kneeling"],
			"pulpit": [Vector3(-1.9, 0.24, -6.75), Vector3(-1.9, 0.24, 4.0), "Idle_FoldArms_Loop"],
			"stove": [Vector3(-3.3, 0, 7.0), Vector3(-4.1, 0, 7.9), "Idle_FoldArms_Loop"],
			"post0": [Vector3(-2.4, 0, 10.1), Vector3(-2.4, 0, 40.0), "Idle_FoldArms_Loop"],
			"post1": [Vector3(1.0, 0, 10.1), Vector3(1.0, 0, 40.0), "Idle_FoldArms_Loop"],
			"low": [Vector3(3.3, 0, 5.05), Vector3(2.9, 0, 12.0), "Crouch_Idle_Loop"],
		},
		"seat": Vector3(1.7, 0, 0.8),
		# What lies between the hub and some of them: the aisle, the step and the door.
		"by": {"bench": [Vector3(0, 0, 0.1)], "candles": [Vector3(0, 0, -4.5)], "pulpit": [Vector3(0, 0, -5.1), Vector3(-0.4, 0.24, -6.9)],
			"post0": [Vector3(0, 0, 8.2), Vector3(0, 0, 9.7)], "post1": [Vector3(0, 0, 8.2), Vector3(0, 0, 9.7)]},
		"days": [[["table", 0.5], ["pulpit", 0.7], ["bench", 1.0]], [["post0", 0.8], ["bench", 1.0]], [["candles", 0.35], ["stove", 0.6], ["behind", 0.75], ["post1", 1.0]]],
		"hub": Vector3(0, 0, 5.3),
		"round": Vector3(0, 0, 7.0), "rounds": [],
		"beds": [Vector3(-4.05, 0, 3.0), Vector3(-2.75, 0, 3.05), Vector3(-1.45, 0, 2.95)],
		"words": {"seen": "Candles in the church", "door": "GUNS AWAY. COME IN AND EAT", "way": "The way in is past the right end of the pews. Put the gun away first",
			"night": "Infected at the church", "held": "The church held", "lost": "They got into the church"},
		"stores": [
			{"id": "meals", "title": "Food of any kind", "heap": "tins", "takes": {"canned_food": 12.0, "hearty_stew": 16.0, "fish_stew": 14.0, "cooked_meat": 14.0, "grilled_fish": 12.0, "spiced_jerky": 10.0, "corn": 8.0, "potato": 8.0, "tomato": 8.0, "fish": 8.0}, "gives": [["ammo", 1], ["food", 1, "herbal_tea"]]},
			{"id": "light", "title": "Batteries", "heap": "cells", "takes": {"batteries": 9.0}, "gives": [["food", 1, "herbal_tea"], ["ammo", 1]]},
			{"id": "sick", "title": "Soap and dressings", "heap": "soap", "takes": {"soap": 8.0, "bandage": 12.0, "antibiotics": 30.0}, "gives": [["ammo", 1], ["smokes", 1]]},
		],
	},
]
const LOT := {"scrap": 20}  # How much of it goes on the table at once, where that is not one.
const THINGS := {"bandage": "a bandage", "antibiotics": "antibiotics", "scrap": "20 scrap", "canned_food": "a tin of beans", "cooked_meat": "cooked meat", "raw_meat": "raw meat", "fish": "a fish", "grilled_fish": "grilled fish", "fish_stew": "fish stew",
	"corn": "corn", "tomato": "a tomato", "potato": "a potato", "bottled_water": "a bottle of water", "hearty_stew": "stew", "spiced_jerky": "jerky", "batteries": "batteries", "soap": "a bar of soap"}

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
		"traded": ["Done. Mind how you go.", "That's a fair trade.", "Good doing business. Strange how that still means something."],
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
			"traded": ["You trade fair. That's rarer than meat these days."],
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
	&"crew": {
		"halt": ["Put it away, or go back the way you came.", "No guns on my quay but ours.", "Hands where I can see them, and nothing in them."],
		"eased": ["Better. Come round the side.", "Good. Sit, if you want."],
		"shut": ["You're not welcome on this quay.", "Walk away. The tide's the only thing that comes back here."],
		"shut_gift": ["I'll take it. It doesn't square us."],
		"alarm": ["They're on the stones! Get behind the boxes!", "Not now! Shoot!"],
		"hit": ["Man down! Get behind the boxes!"],
		"held": ["That's all of them. Hose down the stones before the gulls come."],
		"lost": ["They got over. Half the stores are in the harbor."],
		"stole": ["Put that back!", "Saw that. So did everybody else."],
		"took": ["Good. Here, this was swimming this morning.", "You have no idea how tired I am of fish.", "Fair trade. Come back."],
		"traded": ["Done. Come back when you have more.", "That'll do us both.", "Shake on it. All right. Mind the wet stones."],
		"enough": ["We have plenty of that. Keep it."],
		"none": ["We're short of {n}. Put it on the hatch there."],
		"full": ["Nothing we need today. Strange thing to say."],
		"need": {"greens": "My gums are bleeding. We need something that grew in the ground. Corn, tomatoes, anything.", "water": "Water all around and none of it to drink. Bring bottles, if you find them.", "medicine": "A hook through the hand used to be nothing. Now it can kill you. We need dressings."},
		"rise": {2: "You again. Good. You can come along this quay without anybody reaching for anything.", 3: "There's a dry bed under the sail. Nobody will touch you there.", 4: "If we ever cast off for good, there's a place for you aboard."},
		"fall": {0: "Get off my quay."},
		"sleep": ["Sleep. You'll hear the water, and then nothing."],
		"rifle": ["My husband shot seals with this, and lied to me about it. Take it. It never jammed on him."],
		"tip": ["You sleep out there? Try the {p}, over in {q}. I put a mark on your map."],
		"recall": {
			"stood": ["You stood on the stones with us that night. That counts for more than money ever did.", "Amos still talks about the night you helped."],
			"gave_greens": ["Those greens you brought? First time in a month my teeth feel like mine."],
			"traded": ["I told Amos you'd come back with more. He owes me a smoke."],
			"gave_water": ["We made coffee with your water. Real coffee."],
			"gave_medicine": ["Jory still has all his fingers. That was your dressing."],
			"stole": ["I know what was in our boxes. I counted it, after you."],
			"shot": ["You put a bullet in one of mine. I haven't decided about you."],
			"watched": ["You stood there and watched them come at us."],
		},
		"talk": {
			HESTER: ["Hester Quill. The Hester Ann is mine. What's left of the village is nobody's.", "They can't swim. Took us a winter to be sure of it.", "If it goes bad here, we cut the lines. That's the whole plan.", "There's a boat called Marguerite off the long pier. Ada Okafor keeps to it. We leave fish on her rail.", "There's a family in a barn north of Main Town. They grow corn, and they'd kill for a fish. You see where I'm going."],
			AMOS: ["I used to mend pots for lobster. Now I stack them against dead people.", "Sleeping on stone does nothing for your back. Waking up does plenty for your mood.", "The cannery whistle went once, in the first week. They came from everywhere. Don't make noise here.", "I've buried most of this village. They were good people."],
			JORY: ["I was supposed to go to college in September. Which September, I couldn't tell you.", "Hester says I shoot like I'm apologizing.", "I sleep best on the boat. Hester says we sleep where we stand watch.", "You came over land? All that way?"],
		},
		"night": {
			HESTER: ["Listen. When the gulls go quiet, something's walking."],
			AMOS: ["They come down the street by the market. They always do."],
			JORY: ["I can hear them in the cannery, some nights."],
		},
	},
	&"chapel": {
		"halt": ["You're welcome in here. That isn't.", "Put it away, friend. Then come in and eat.", "I've had guns on me by better people than you. Put it down."],
		"eased": ["Thank you. Mind the step.", "There. That wasn't so hard."],
		"shut": ["Not today. Go and think about it.", "The door's open to everybody. You're working hard at being the one it isn't."],
		"shut_gift": ["Thank you. That's a start. I mean that."],
		"alarm": ["They're in the street! Get behind the pews!", "Away from the windows! Talk after!"],
		"hit": ["We've got one down! Get behind the pews!"],
		"held": ["That's all of them. Nico, get the shovel."],
		"lost": ["They got in among the beds. We lost half of what was on that table."],
		"stole": ["You could have asked. We'd have given it to you.", "That was for somebody who needed it. Maybe that's you. Was it?"],
		"took": ["That's supper for somebody you'll never meet. Thank you.", "People leave their bullets here. Take some. We'd rather they were gone.", "Bless you. Is that too much? People say it's too much."],
		"traded": ["Fair's fair. Sit a while, if you like.", "Done. Nobody walks out of here cheated.", "Good. That was somebody's, once. Now it's yours."],
		"enough": ["We have plenty of that. Give it to somebody on the road."],
		"none": ["We're short of {n}. There's a table by the beds."],
		"full": ["Nobody goes hungry tonight. Write down the date."],
		"need": {"meals": "We feed whoever comes through that door. Lately that's more people than soup.", "light": "The candles won't last. Batteries would, if you come across any.", "sick": "It's never the bite that we see. It's a scratch, and dirty hands. Soap would save more people than bullets."},
		"rise": {2: "I know your step by now. Come in, come in.", 3: "The bed by the table is yours. It was always somebody's. Now it's yours.", 4: "You keep coming back here. I think that's all church ever was."},
		"fall": {0: "Go outside. Come back when you're sorry. I'll be here."},
		"sleep": ["Sleep. Somebody is always awake in here."],
		"rifle": ["A man left this at the door the first winter, and went out without it. I've kept it clean for him. He's not coming back for it."],
		"tip": ["You shouldn't sleep outside. There's the {p}, over in {q}. I put it on your map."],
		"recall": {
			"stood": ["You stood at the pews with us that night. I had a speech ready for the end. I never had to give it.", "Tobias says you don't scare. I told him everybody scares."],
			"gave_meals": ["A woman came through with two boys. They ate what you brought."],
			"gave_light": ["We read until ten last night. That was your batteries."],
			"gave_sick": ["Nobody in here has had a fever since you brought that."],
			"traded": ["That thing you traded us went out of the door again with a girl from the mine road. It does go round."],
			"stole": ["I left that locker open, you know. After you. I left it open on purpose."],
			"shot": ["You shot one of us. I've said I forgive you. I'm still working on it."],
			"watched": ["You watched. I've done that, too. It doesn't leave you."],
		},
		"talk": {
			LUCILLE: ["Lucille Ames. The pastor left in the first week. I only played the organ. But I had the key.", "People ask me if I still believe. I believe in soup. Sit down.", "We took the front doors off. A door that's shut makes people wonder what you have.", "A crew in Gull Cove sent us fish once. It had turned by the time it got here. We said thank you anyway.", "I don't ring the bell. Everybody in this valley would come, and most of them are dead."],
			TOBIAS: ["I kept people in, for nineteen years. Now I keep things out. Same chair, same hours.", "They come straight up the street. Main street, sunset, all of it. You'd laugh, if you had the time.", "Lucille lets anybody in. So I look at everybody twice.", "Some of the men I locked up were better than the men who paid me. I think about that up here."],
			NICO: ["I taught third grade. You'd be surprised how much of it still helps.", "I bury them. Theirs and ours. Somebody has to write the names down.", "There was a grave up on the hill when we came. Fresh, with a name on it. I've dug enough of them to know when nobody's in one.", "The kids always asked what I did before I was a teacher. Nobody ever asks what comes after."],
		},
		"night": {
			LUCILLE: ["Leave that candle. Somebody out there might be looking for it."],
			TOBIAS: ["Long street. You see them coming for a good while. That's the bad part."],
			NICO: ["I do the names at night. It's quieter, and nobody sees my face."],
		},
	},
}


## What one of them says -> the mission after which it is no longer so, as in missions/story_plan.gd.
const UNTIL := {"There's a boat called Marguerite off the long pier. Ada Okafor keeps to it. We leave fish on her rail.": 11,
	"There was a grave up on the hill when we came. Fresh, with a name on it. I've dug enough of them to know when nobody's in one.": 6}


static func number(told: Variant) -> bool:
	return ClanPass.number(told) and int(told) >= 0 and int(told) < GROUPS.size()


static func find(id: StringName) -> int:
	return GROUPS.find_custom(func(row: Dictionary) -> bool: return row["id"] == id)


static var _frames: Dictionary[int, Transform3D] = {}

## The space of its room, in world metres.
static func frame_of(i: int) -> Transform3D:
	if not _frames.has(i) and GROUPS[i].has("pad"):
		var pad: Dictionary = Places.field().poi(GROUPS[i]["pad"])
		_frames[i] = Transform3D(Basis(Vector3.UP, deg_to_rad(GROUPS[i]["yaw"])), Vector3(pad["x"], pad["height"], pad["z"]) + (GROUPS[i]["room"] as Vector3))
	elif not _frames.has(i):
		for row: Dictionary in Plan.of(Places.field()).stops:
			if row["id"] == GROUPS[i]["stop"]:
				_frames[i] = (row["frame"] as Transform3D) * Transform3D(Basis.IDENTITY, GROUPS[i]["room"])
	return _frames[i]


static func spot(i: int, what: String) -> Vector3:
	return frame_of(i) * (GROUPS[i][what] as Vector3)

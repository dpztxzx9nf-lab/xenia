extends RefCounted
## The skill tree as it grows: three paths, and in each path three branches. A branch is something
## people do, and it only grows by doing it. Every step of it is one skill, or a fork of two of
## which one is chosen. The last step needs something else besides practice: a lesson, which is a
## book somebody left behind or a hard first time. See skill_trees.gd for how it grows.

## What it takes to reach each step of a branch, all together.
const NEEDS: Array[int] = [30, 100, 230, 430, 700, 1000]

const PATHS: Array[Dictionary] = [
	{"id": "gunsmith", "title": "Gunsmith", "blurb": "Steady hands, good tools, engines that run.", "branches": [
		{"id": "shooting", "title": "Shooting", "how": "Kill infected with guns. Headshots and long shots teach more.", "steps": [
			["steady_ads"], ["quick_reload"], ["iron_grip", "quick_hands"], ["steady_aim"], ["one_breath"],
		]},
		{"id": "bench", "title": "Bench work", "how": "Build weapon parts, tune guns, and clean them when they are dirty.", "steps": [
			["bench_hand"], ["master_smith"], ["hand_loader", "demolitionist"], ["gun_care"], ["fine_tuning"],
		]},
		{"id": "mechanic", "title": "Mechanic", "how": "Repair vehicles, patch armor and build at your base.", "steps": [
			["grease_monkey"], ["field_repair"], ["nest_optics", "cheap_frames"], ["tinkerer"], ["limp_home"],
		]},
	]},
	{"id": "scavenger", "title": "Scavenger", "blurb": "Finds it first, and is never seen.", "branches": [
		{"id": "searching", "title": "Searching", "how": "Search containers and wrecks, and pick locks.", "steps": [
			["salvage_eye"], ["scavenger"], ["deep_search", "deep_pockets"], ["lock_picks"],
		]},
		{"id": "hunting", "title": "Hunting", "how": "Hunt animals and catch fish.", "steps": [
			["tracker"], ["keen_harvest"], ["trail_pack", "light_eater"], ["apex_hunter"],
		]},
		{"id": "stealth", "title": "Stealth", "how": "Creep past infected that never notice you.", "steps": [
			["quiet_step"], ["cool_head"], ["night_owl", "still_life"], ["can_maker"], ["silent_kill"],
		]},
	]},
	{"id": "fighter", "title": "Fighter", "blurb": "Goes further, hits harder, gets up again.", "branches": [
		{"id": "running", "title": "Running", "how": "Sprint and climb through places you have not just been, or walk far with a heavy load.", "steps": [
			["iron_lungs"], ["parkour_flow"], ["second_wind", "long_legs"], ["strong_back"], ["sure_feet"],
		]},
		{"id": "brawling", "title": "Close combat", "how": "Kill infected with hand weapons, fists and boots.", "steps": [
			["heavy_hitter"], ["steady_swing"], ["crowd_fighter", "duelist"], ["hard_shove"],
		]},
		{"id": "survival", "title": "Staying alive", "how": "Treat real wounds, help others up and live through sieges.", "steps": [
			["field_medic"], ["grit"], ["thick_skin", "slow_bleed"], ["last_stand"],
		]},
	]},
]

const PERKS := {
	"steady_ads": {"title": "Steady sights", "icon": "focus-2", "tip": "Your aim sways and kicks 18% less."},
	"quick_reload": {"title": "Quick reload", "icon": "reload", "tip": "You reload 18% faster."},
	"iron_grip": {"title": "Iron grip", "icon": "hand-grab", "tip": "Guns kick 12% less. For long bursts."},
	"quick_hands": {"title": "Quick hands", "icon": "hand-move", "tip": "You reload another 20% faster. For when they get close."},
	"steady_aim": {"title": "Steady aim", "icon": "target", "tip": "Another 20% less sway and kick."},
	"one_breath": {"title": "One breath", "icon": "lungs", "tip": "Aim for a full second without moving, and the next shot hits 50% harder and barely kicks."},
	"bench_hand": {"title": "Bench hand", "icon": "hammer", "tip": "Attachments take 25% less to make."},
	"master_smith": {"title": "Waste nothing", "icon": "recycle", "tip": "Everything you craft takes 20% less scrap."},
	"hand_loader": {"title": "Hand loader", "icon": "stack-push", "tip": "Turn 3 raw salvage into a magazine for the gun in your hands, anywhere."},
	"demolitionist": {"title": "Demolitionist", "icon": "bomb", "tip": "Your explosives reach 20% further and hit 20% harder."},
	"gun_care": {"title": "Gun care", "icon": "spray", "tip": "You clean a gun and clear a jam in half the time, and your guns stay clean half as long again."},
	"fine_tuning": {"title": "Fine tuning", "icon": "adjustments", "tip": "You tune guns one step past what your bay allows, for 20% less."},
	"grease_monkey": {"title": "Grease monkey", "icon": "engine", "tip": "Your repairs do 25% more, and fuel lasts 25% longer."},
	"field_repair": {"title": "Field repair", "icon": "shield-plus", "tip": "Patch your armor with raw salvage from your backpack."},
	"nest_optics": {"title": "Turret hand", "icon": "radar-2", "tip": "Your turrets hit 20% harder and see 20% further."},
	"cheap_frames": {"title": "Good bones", "icon": "building-warehouse", "tip": "Everything you build at your base costs 15% less."},
	"tinkerer": {"title": "Tinkerer", "icon": "drone", "tip": "Your drone flies 50% longer and takes half the scrap to mend. Your grapple reaches 6 meters further."},
	"limp_home": {"title": "Limp home", "icon": "steering-wheel", "tip": "A wrecked engine still turns for you, slowly. Enough to get home."},
	"salvage_eye": {"title": "Salvage eye", "icon": "eye-search", "tip": "You spot what nobody has searched yet."},
	"scavenger": {"title": "Scavenger", "icon": "coins", "tip": "You find 25% more in containers and wrecks."},
	"deep_search": {"title": "Deep search", "icon": "package", "tip": "One container in three also holds a supply bundle."},
	"deep_pockets": {"title": "Deep pockets", "icon": "stack-2", "tip": "You carry 30% more spare rounds."},
	"lock_picks": {"title": "Lock picks", "icon": "lock-open", "tip": "You feel every pin as it sets, and your picks hardly ever snap."},
	"tracker": {"title": "Tracker", "icon": "paw", "tip": "You see the tracks that animals leave."},
	"keen_harvest": {"title": "Keen harvest", "icon": "meat", "tip": "You get 25% more from what you hunt."},
	"trail_pack": {"title": "Trail pack", "icon": "backpack", "tip": "6 more backpack slots, and you can carry 20 lb more."},
	"light_eater": {"title": "Lean days", "icon": "leaf", "tip": "Hunger and thirst come 30% slower."},
	"apex_hunter": {"title": "Apex hunter", "icon": "deer", "tip": "6 more backpack slots, 30 lb more to carry, and another 15% from what you hunt."},
	"quiet_step": {"title": "Quiet step", "icon": "footsteps", "tip": "Your footsteps carry 25% less far."},
	"cool_head": {"title": "Cool head", "icon": "eye-off", "tip": "Infected have to be 15% closer to make you out."},
	"night_owl": {"title": "Night owl", "icon": "moon", "tip": "In the dark they have to be another 30% closer."},
	"still_life": {"title": "Still life", "icon": "trees", "tip": "Crouch and keep still, and they have to be another 40% closer."},
	"can_maker": {"title": "Suppressor maker", "icon": "volume-off", "tip": "At any Gunsmith you can build a suppressor out of scrap, for every gun that takes one. Soda bottles that you tape on last twice as long."},
	"silent_kill": {"title": "Silent kill", "icon": "slice", "tip": "A blow from behind with a hand weapon kills any infected that has not noticed you, also when you are on your feet. Only brutes survive it."},
	"iron_lungs": {"title": "Iron lungs", "icon": "run", "tip": "20% more stamina, and it comes back faster."},
	"parkour_flow": {"title": "Parkour flow", "icon": "stairs-up", "tip": "You climb and get up from a slide 15% faster."},
	"second_wind": {"title": "Second wind", "icon": "wind", "tip": "Every kill gives back stamina."},
	"long_legs": {"title": "Long legs", "icon": "run-sprint", "tip": "You hold a full sprint 60% longer."},
	"strong_back": {"title": "Strong back", "icon": "weight", "tip": "You can carry 25 lb more."},
	"sure_feet": {"title": "Sure feet", "icon": "shoe", "tip": "You land like a cat: your legs take a drop half as deep again before they break."},
	"heavy_hitter": {"title": "Heavy hitter", "icon": "hammer-drill", "tip": "Hand weapons hit 25% harder and stagger more."},
	"steady_swing": {"title": "Easy swing", "icon": "rotate-clockwise-2", "tip": "Swings and kicks cost 30% less stamina."},
	"crowd_fighter": {"title": "Crowd fighter", "icon": "users-group", "tip": "You do 15% more damage with four or more infected close by."},
	"duelist": {"title": "Duelist", "icon": "sword", "tip": "Your hand weapons do 30% more damage when only one is near you."},
	"hard_shove": {"title": "Make room", "icon": "arrows-maximize", "tip": "Your kick throws back everybody in front of you, and not only the nearest."},
	"field_medic": {"title": "Field medic", "icon": "first-aid-kit", "tip": "You heal 30% more, and bandage faster."},
	"grit": {"title": "Grit", "icon": "heart-plus", "tip": "20 more health, and hard landings slow you less."},
	"thick_skin": {"title": "Thick skin", "icon": "shield-half", "tip": "Half as many blows turn into an infected bite."},
	"slow_bleed": {"title": "Slow bleed", "icon": "droplet-half-2", "tip": "Open wounds cost you half as much, and close twice as fast."},
	"last_stand": {"title": "Last stand", "icon": "heartbeat", "tip": "Go down with a pistol on you and you keep shooting. With nobody near, a kill gets you back up, once every 5 minutes."},
}

## The last step of each branch. "book" is an item that has to be read, and "feat" is something that
## has to be done once, or "times" times.
const LESSONS := {
	"one_breath": {"feat": "long_shot", "how": "Kill one with a shot to the head from 60 meters or more."},
	"fine_tuning": {"book": "book_guns", "how": "Read The Gunsmith's Handbook. Look in weapon crates and armory cases."},
	"limp_home": {"book": "book_cars", "how": "Read Roadside Repairs. Look in wrecks, toolboxes and tool chests."},
	"lock_picks": {"book": "book_locks", "how": "Read A Locksmith's Notebook. Look in lockers."},
	"apex_hunter": {"feat": "bear", "how": "Bring down a bear and dress it."},
	"silent_kill": {"feat": "ten_past", "times": 10, "how": "Creep past ten infected in a row without being noticed."},
	"sure_feet": {"feat": "leg", "how": "Break a leg, and live until it carries you again."},
	"hard_shove": {"feat": "surrounded", "how": "Kill five with hand weapons inside half a minute."},
	"last_stand": {"feat": "nearly_dead", "times": 3, "how": "Kill three infected with less than 20 health left."},
}


static func branches() -> Array[Dictionary]:
	var all: Array[Dictionary] = []
	for path in PATHS:
		for branch: Dictionary in path["branches"]:
			all.append(branch)
	return all


static func branch(id: String) -> Dictionary:
	for each in branches():
		if each["id"] == id:
			return each
	return {}


## [id of the branch, which step] of a skill, or [] when there is no such skill.
static func place(perk: String) -> Array:
	for each in branches():
		for i: int in (each["steps"] as Array).size():
			if perk in each["steps"][i]:
				return [each["id"], i]
	return []

extends Node
## People who teach. The last skill of every branch takes a lesson, see LESSONS in skill_branches.gd,
## and somebody who did that for a living can give it too: those who live at a base and the family at
## the ranch. They ask for real work first. Once it is done the player goes back, stands with them
## and is shown the rest.
##
## What was asked and how far along it is lies in the skill save, see `homework` in skill_trees.gd.
## Everybody who knows the same thing can finish what another began.

const People := preload("res://scripts/survivors/survivor_people.gd")
const Town := preload("res://scripts/settlements/settlement_plan.gd")
const Standing := preload("res://scripts/settlements/standing.gd")

const STAYS := 5.0  # Metres from them, or the lesson is over.
const LINE := 5.2  # Seconds for each thing they say.
const LISTENS := 1.0  # Seconds that they keep facing the player, renewed all along.

## What they did before, as in survivor_people.gd, and the skill that comes with it.
const PASTS := {
	"was a school nurse": "sure_feet", "drove an ambulance": "last_stand", "was a vet's assistant": "apex_hunter", "worked nights in an emergency room": "last_stand",
	"fixed tractors": "fine_tuning", "ran a tire shop": "limp_home", "wired houses": "lock_picks", "kept the county's trucks running": "limp_home",
	"was a park ranger": "silent_kill", "worked security at a mall": "hard_shove", "hunted all their life": "apex_hunter", "served two tours": "one_breath",
}
## Those with a name of their own, and how they ask for it.
const NAMED := {
	900001: ["last_stand", "I can teach you how not to die. Treat three real wounds first. Yours or theirs."],
	900002: ["hard_shove", "Dad made us move bulls by hand. Put fifteen of those things down up close, and I'll show you how."],
	900003: ["one_breath", "You shoot too fast. Get me ten in the head, one at a time. Then we'll talk."],
	900004: ["limp_home", "Engines are just animals that complain less. Fix up some wrecks and I'll show you a trick."],
	900005: ["apex_hunter", "You carry a deer like a wet net. Bring down six, dress them yourself, and I'll show you how a load should sit."],
	900006: ["fine_tuning", "Forty years of other people's broken gear. Tune three guns on your own, then bring me your questions."],
	900007: ["sure_feet", "I've come off that mast more times than Hester knows. Climb fifteen things and I'll show you how to land."],
	900016: ["lock_picks", "That church was chained shut when I got here. I had a hairpin and all night. Open five locks on your own, then sit down with me."],
	900017: ["hard_shove", "Nineteen years at the county jail, and I never drew my gun. Put fifteen of them down up close, then I'll show you how to clear a door."],
	900018: ["silent_kill", "I go out and bring the dead in, so I learned to be quiet around the others. Finish five before they notice you. Then I can teach you the rest."],
}
## The work: what counts, how much of it, what it is on the screen, who knows this, how they ask for
## it, and what they show in the end.
const LESSONS := {
	"one_breath": {"deed": "head_kill", "times": 10, "task": "Kill ten with shots to the head.", "who": "somebody who served", "asks": "Ten of them, in the head. Don't rush it. Then come and see me.",
		"shows": ["Breathe in. Let half of it go. Now hold what is left.", "Feel that? Your hands just went quiet.", "That's when you squeeze. Not before."]},
	"fine_tuning": {"deed": "tune", "times": 3, "task": "Tune your guns three times.", "who": "somebody who fixed tractors", "asks": "Tune three guns on your own first. Make your mistakes on those.",
		"shows": ["See this edge? The factory never finished it.", "Two strokes with the stone. Wipe it. Check it. Two more.", "Stop before you think you're done. That's all of it."]},
	"limp_home": {"deed": "mend", "times": 150, "whole": true, "task": "Repair wrecked vehicles, a wreck and a half in all.", "who": "somebody who ran a tire shop or kept trucks running", "asks": "Get your hands dirty first. Patch up a wreck or two, then find me.",
		"shows": ["Most dead engines are only hurt. Listen first.", "Pinch this line, leave that one open. It'll hate you, but it'll turn.", "Keep it slow and don't switch it off until you're home."]},
	"lock_picks": {"deed": "lock", "times": 5, "task": "Pick five locks.", "who": "somebody who wired houses", "asks": "Half my customers had locked themselves out. Open five on your own, then I'll show you what you're missing.",
		"shows": ["You're pushing. Don't. Just lean on it.", "There. That click? One pin. Leave it alone now.", "The lock tells you which one is next. Let it."]},
	"apex_hunter": {"deed": "hunt", "times": 6, "task": "Hunt six animals and dress them.", "who": "somebody who hunted or worked with animals", "asks": "Bring down six and dress every one. Waste nothing. Then come back.",
		"shows": ["Start here, at the joint. Let the knife find the gap.", "Roll the hide, don't fold it. Packs half as big.", "Carry it high on your back. Now you can walk all day."]},
	"silent_kill": {"deed": "quiet_kill", "times": 5, "task": "Kill five by hand before they notice you.", "who": "somebody who was a park ranger", "asks": "Get close to five of them and finish it before they know. If you can do that, I can teach you.",
		"shows": ["Walk when it walks. Stop when it stops.", "Come in from behind the shoulder, never straight at the back.", "One hand on the head. One cut. Lay it down, don't drop it."]},
	"sure_feet": {"deed": "climb", "times": 15, "task": "Climb over fifteen different things.", "who": "somebody who was a school nurse", "asks": "I've splinted more legs than I can count. Go climb fifteen things. Then I'll teach you to come down.",
		"shows": ["Everybody lands on their heels. That's how legs break.", "Toes, knees, then roll it out through your hip.", "Again. Quieter. Good. Keep that."]},
	"hard_shove": {"deed": "hand_kill", "times": 15, "task": "Kill fifteen with hand weapons, fists or boots.", "who": "somebody who worked security", "asks": "Saturdays at the mall, I've seen worse crowds. Put fifteen down up close, then come back.",
		"shows": ["Don't fight the crowd. Make a door in it.", "Foot back, hips low. The push comes from the floor.", "Hit the one in front into the ones behind. Then you go."]},
	"last_stand": {"deed": "treat", "times": 3, "task": "Treat three real wounds, yours or somebody else's.", "who": "somebody who drove an ambulance or worked in an emergency room", "asks": "Treat three real wounds first. I need to know you don't freeze.",
		"shows": ["The ones who made it all did the same thing. They stayed busy.", "If you go down, roll on your side. Knee up. That slows the blood.", "Now your good hand is free. You know what to do with it."]},
}
const BUSY: Array[String] = ["Not there yet. You'll know when.", "Keep at it. I'm not going anywhere.", "How's it going out there?"]
const LEFT: Array[String] = ["Hey. We're not done.", "Come back when you have a minute."]
const DONE: Array[String] = ["That's all I know. It's yours now.", "That's it. Look after yourself out there."]

var trees: SkillTrees
var world: Node
var player: Node3D
var folk: Node3D  # Who is showing the player something right now.
var skill := ""
var number := 0
var _line := 0
var _left := 0.0
var _listens := Callable()


func _init(skills: SkillTrees, scene: Node, body: Node3D) -> void:
	name = "Teachers"
	trees = skills
	world = scene
	player = body


## The skill that somebody can teach, or "".
static func taught_by(who: int) -> String:
	return NAMED[who][0] if NAMED.has(who) else PASTS.get(People.of(who)["past"], "")


## What somebody has to say about a lesson, as [what to do, on the button, below it], or empty when
## there is none. What to do is "ask", "busy" or "show".
func offer(who: int) -> Array:
	var id := taught_by(who)
	if id == "" or id in trees.lessons or trees.has_perk(id):
		return []
	var calls: String = People.of(who)["name"]
	var title: String = trees.perk_of(id)["title"]
	if not trees.homework.has(id):
		return ["ask", "Ask %s to Teach You" % calls, title]
	if is_done(id):
		return ["show", "Learn From %s" % calls, title]
	return ["busy", "Talk to %s" % calls, "%s. %s" % [title, so_far(id)]]


func is_done(id: String) -> bool:
	return trees.homework.has(id) and float(trees.homework[id][1]) >= float(LESSONS[id]["times"]) - 0.001


func so_far(id: String) -> String:
	var work: Dictionary = LESSONS[id]
	var did := minf(trees.homework[id][1], work["times"])
	return "%d%% so far" % floori(did / float(work["times"]) * 100.0) if work.get("whole", false) else "%d of %d so far" % [floori(did + 0.001), work["times"]]


## Somebody is asked, and says what they want to see first.
func ask(who: int, body: Node3D) -> void:
	var id := taught_by(who)
	body.says(NAMED[who][1] if NAMED.has(who) else LESSONS[id]["asks"])
	trees.take_homework(id, who)


func busy(who: int, body: Node3D, turn: int) -> void:
	body.says(LESSONS[taught_by(who)]["task"] if turn % 2 == 0 else People.line(BUSY, who + turn))


## They begin to show it. `listens` is called with seconds for which they stay with the player.
func begin(who: int, body: Node3D, listens: Callable) -> void:
	folk = body
	number = who
	skill = taught_by(who)
	_listens = listens
	_line = -1
	_left = 0.0
	set_process(true)


func is_with(body: Node3D) -> bool:
	return folk != null and folk == body


## From 0 to 1, how much of it has been shown.
func share() -> float:
	return clampf((_line * LINE + LINE - _left) / (LINE * (LESSONS[skill]["shows"] as Array).size()), 0.0, 1.0) if folk else 0.0


## It stops here: a fight, somebody down, or the player has walked off.
func stop(aloud := true) -> void:
	if is_instance_valid(folk) and aloud and not folk.down:
		folk.says(People.line(LEFT, number + _line))
	folk = null
	set_process(false)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	set_process(false)


func _process(delta: float) -> void:
	if not is_instance_valid(folk) or not folk.is_inside_tree() or folk.down or player.health <= 0.0:
		stop(false)
		return
	if player.global_position.distance_to(folk.global_position) > STAYS:
		stop()
		return
	_listens.call(LISTENS)
	if folk == null:
		return
	_left -= delta
	if _left > 0.0:
		return
	_line += 1
	_left = LINE
	var shows: Array = LESSONS[skill]["shows"]
	if _line < shows.size():
		folk.says(shows[_line])
		return
	folk.says(People.line(DONE, number))
	var learned := skill
	folk = null
	set_process(false)
	trees.teach(learned)


# For the screen

## Somebody the player knows of who can teach this, where they are and when they will, or "".
func known_for(id: String) -> String:
	var folks: Variant = world.get("survivors") if world else null
	if folks != null:
		for life: Node3D in folks.lives.values():
			for who: int in life.people:
				if taught_by(who) == id:
					return "%s at the base to teach you" % People.of(who)["name"]
	for group: Dictionary in Town.GROUPS:
		if Standing.flag(group["id"], "met"):
			for who: int in group["people"]:
				if taught_by(who) == id:
					return "%s at %s to teach you%s" % [People.of(who)["name"], group["place"], "" if Standing.level(group["id"]) >= Standing.Level.KNOWN else ", once they know you better"]
	return ""


## The other way to a lesson, in words.
func way_to(id: String) -> String:
	var who := known_for(id)
	return "Or ask %s." % who if who != "" else "Or learn it from %s." % LESSONS[id]["who"]


## What the card says while there is work to do for a lesson.
func work_words(id: String) -> Dictionary:
	var calls: String = People.of(int(trees.homework[id][0]))["name"]
	if is_done(id):
		return {"head": "Go back to %s" % calls, "how": "You have done what was asked. Stay with them and they will show you the rest.", "share": 1.0}
	return {"head": "%s is teaching you" % calls, "how": "%s %s." % [LESSONS[id]["task"], so_far(id)], "share": float(trees.homework[id][1]) / float(LESSONS[id]["times"])}

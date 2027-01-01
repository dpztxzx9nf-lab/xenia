extends Node3D
## The missions with a story, see story_plan.gd. A call on the radio or a note on a dead soldier
## starts one, and from then on what is found at each place says where the next one is.
##
## How far this player has come is kept here and on disk. What everybody shares is in
## story_rules.gd, with whoever runs the world, who also says when a step is done and who was there.
## This node lies over the zone, so a place in here is a place in world metres.

const Aim := preload("res://scripts/aim_use.gd")
const Plan := preload("res://scripts/missions/story_plan.gd")
const Rules := preload("res://scripts/missions/story_rules.gd")
const Props := preload("res://scripts/missions/story_props.gd")
const Voice := preload("res://scripts/missions/story_voice.gd")
const Ui := preload("res://scripts/missions/story_ui.gd")
const Hands := preload("res://scripts/missions/story_hands.gd")
const Boat := preload("res://scripts/missions/story_boat.gd")
const Trail := preload("res://scripts/missions/story_trail.gd")
const Picture := preload("res://scripts/missions/story_picture.gd")
const Save := preload("res://scripts/missions/story_save.gd")
const Veil := preload("res://scripts/missions/story_veil.gd")
const News := preload("res://scripts/world_gen/world_news.gd")
const TopBanners := preload("res://scripts/hud/top_banners.gd")
const Tag := preload("res://scripts/hud/world_tag.gd")
const LootHud := preload("res://scripts/world_gen/loot_hud.gd")
const FX := preload("res://scripts/combat_fx.gd")
const Do := Plan.Do

const CALL_AFTER := 240.0  # Seconds in the world, above the ground and out of trouble, before the radio calls.
const CALL_NEXT := 600.0  # From the end of one mission to the call of the next.
const ASK_AGAIN := 0.5
const SPIT_TIME := 0.85  # Seconds for each, as with what else is buried.
const NEAR := 120.0  # Metres at which what stands at a place is made,
const FAR := 170.0  # and at which it is let go.
const DEEP := 60.0  # The same for what lies under the ground.
const TONE := 0.7
const TAG_FROM := 26.0
const TOO_CLOSE := 20.0  # Metres to an infected, for what takes its time.
const AIR_GAP := 0.7  # Seconds between two who are heard one after the other.
const GREETS := 24.0  # Metres.
const LINE_LONG := 3200.0  # Of a bearing on the map.
const TINT := Color("8FE3C8")
const WARN := Color("FF9A6B")
const ONLY_ONE: Array[StringName] = [&"deposits", &"reed", &"envelope", &"tags", &"satchel", &"headset"]
const HOLDS_UP := 420.0  # Metres to a place at which a picture of it is of any use.

signal moved_on(mission: int, step: int)

var world: Node
var zone: Node3D
var player: CharacterBody3D
var rules := Rules.new()
var prompt := LootHud.new()
var voice := Voice.new()
var ui := Ui.new()
var hands := Hands.new()
var boat := Boat.new()
var trail := Trail.new()
var picture := Picture.new()
var veil := Veil.new()

var steps: Dictionary[int, int] = {}  # Mission -> the step this player is at. Past the last one it is done.
var hidden: Dictionary[int, bool] = {}  # Missions that are not to be on the map.
var props: Dictionary[int, Props] = {}
var boards: Dictionary[int, Array] = {}  # leg -> [levers down, seconds left, trips], as the rules have them.
var on: Dictionary[int, Array] = {}  # leg -> everybody who is at it.

var _foes: Array = []
var _told: Array = []
var _me := -1
var _teller := -1
var _ask_wait := 0.0
var _slow := 0.0
var _quiet := 0.0  # Seconds of peace so far.
var _next_call := CALL_AFTER
var _say: Array[int] = []  # Missions whose next step is to be announced.
var _health := 0.0
var _choked := false
var _my_lamp := -1  # The next flash that comes back is this player's own.
var _lock := -1  # The leg whose padlock is in the player's hands.
var _greeted: Dictionary[int, bool] = {}
var _aired: Dictionary[int, int] = {}  # leg -> how many of its lines were heard since it began to run.
var _carried := -1  # The leg that this player has just done behind the veil.
var _aimed: Dictionary[int, int] = {}  # Mission -> the step that the map leads to.


static func boot(host: Node, live_zone: Node3D, who: CharacterBody3D) -> Node3D:
	var made := new()
	made.name = "Stories"
	made.world = host
	made.zone = live_zone
	made.player = who
	return made


func _ready() -> void:
	global_transform = zone.global_transform
	rules.setup(world, zone, _throw_out, _bang, _choke)
	add_child(prompt)
	add_child(voice)
	ui.setup(self)
	add_child(ui)
	hands.stories = self
	boat.setup(self)
	add_child(boat)
	add_child(trail)
	add_child(picture)
	veil.player = player
	add_child(veil)
	_load()
	for mission: int in steps:
		_mark(mission, false)


func _exit_tree() -> void:
	veil.lift()
	ui.close()
	for mission: int in steps:
		News.forget(_news_id(mission))
		News.lines.erase(_news_id(mission))
	Props.clear()


func shift_world(by: Vector3) -> void:
	global_position += by
	force_update_transform()


func _process(delta: float) -> void:
	_tick_shared(delta)
	_ask_wait -= delta
	for leg: int in boards:
		if boards[leg][1] > 0.0:
			boards[leg][1] = maxf(boards[leg][1] - delta, 0.0)
	_slow -= delta
	if _slow <= 0.0:
		_slow = 0.4
		_mind_props()
		_mind_foes()
		_mind_air()
		_mind_boards()
		_mind_marks()
		_think_of_calling(0.4)
		_mind_greetings()
		boat.mind(zone.to_local(player.global_position))
		trail.mind(zone.to_local(player.global_position))
		_mind_hideouts()
		_mind_picture()
	hands.tick(delta)
	if not _say.is_empty() and not ui.is_open():
		_mark(_say.pop_front(), true)
	if ui.is_open():
		# A blow, and not what thirst or a fever takes bit by bit.
		if player.health < _health - 0.5 or player.dying or player.in_match or Boot.map_open:
			ui.close()
		_health = player.health


# How far this player is

func step_at(mission: int) -> int:
	return steps.get(mission, 0)


func is_started(mission: int) -> bool:
	return steps.has(mission)


func is_done(mission: int) -> bool:
	return step_at(mission) >= Plan.count_of(mission)


## Everything this player is after, as the rules want to know it.
func legs() -> Array[int]:
	var found: Array[int] = []
	for mission: int in steps:
		if not is_done(mission):
			found.append(Plan.leg_of(mission, steps[mission]))
	return found


func start(mission: int) -> void:
	if steps.has(mission):
		return
	steps[mission] = 0
	_changed(mission)


func follow(mission: int, yes: bool) -> void:
	if yes:
		hidden.erase(mission)
	else:
		hidden[mission] = true
	_mark(mission, false)
	_keep()


func _reach(mission: int, step: int) -> void:
	steps[mission] = step
	hidden.erase(mission)
	_changed(mission)
	moved_on.emit(mission, step)


func _changed(mission: int) -> void:
	if mission not in _say:
		_say.append(mission)
	_say_held()
	_keep()
	_mind_props()
	ui.refresh()


## What is asked for at a step was lost on the way: back to where there is more of it.
func _aim_step(mission: int) -> int:
	var step := step_at(mission)
	var row := Plan.step_of(Plan.leg_of(mission, step))
	var lost := _lacks(row) if row["do"] == Do.DELIVER else ""
	if lost != "":
		for back in range(step - 1, -1, -1):
			var before := Plan.step_of(Plan.leg_of(mission, back))
			if before["do"] in [Do.FETCH, Do.LOCK] and before["item"] == lost:
				return back
	return step


## What is not carried of all that is to be handed over, or "".
func _lacks(row: Dictionary) -> String:
	for item: String in [row["item"], row.get("also", row["item"])]:
		if not _carries(item):
			return item
	return ""


func _carries(item: String) -> bool:
	return world.logistics.pack.count(item) > 0


static func _news_id(mission: int) -> StringName:
	return StringName("story:%d" % mission)


## The next place on the map, and with `say` in words as well.
func _mark(mission: int, say: bool) -> void:
	var id := _news_id(mission)
	_draw_bearings(mission)
	if is_done(mission):
		if say:
			News.over(id, Plan.MISSIONS[mission]["title"], Plan.MISSIONS[mission].get("ends", "You found out what became of them"))
		else:
			News.forget(id)
		return
	if hidden.has(mission):
		News.forget(id)
		return
	var step := _aim_step(mission)
	_aimed[mission] = step
	var row := Plan.step_of(Plan.leg_of(mission, step))
	if row.has("lost"):
		# It is said, but no pin leads there.
		if say:
			News.over(id, row["title"], row["line"])
		else:
			News.forget(id)
		return
	News.tell(id, {"title": row["title"], "line": row["line"], "at": Plan.at_of(Plan.leg_of(mission, step)).origin, "tint": TINT, "say": say, "waits": false})


## The bearings that were taken, as lines on both maps, until what they lead to is found.
func _draw_bearings(mission: int) -> void:
	var id := _news_id(mission)
	News.lines.erase(id)
	if is_done(mission) or hidden.has(mission):
		return
	var rows: Array = []
	for step in step_at(mission):
		var row := Plan.step_of(Plan.leg_of(mission, step))
		if row.has("toward"):
			var from := Plan.at_of(Plan.leg_of(mission, step)).origin
			var way := from.direction_to(Plan.frame_of(row["toward"]).origin)
			rows.append([Vector2(from.x, from.z), Vector2(from.x, from.z) + Vector2(way.x, way.z).normalized() * LINE_LONG, TINT])
	if not rows.is_empty():
		News.lines[id] = rows


## Somebody at the place speaks to whoever comes near and is after it.
func _mind_greetings() -> void:
	for leg in legs():
		var row := Plan.step_of(leg)
		if row.has("greets") and not _greeted.has(leg) and Rules._near(zone.to_local(player.global_position), Plan.at_of(leg).origin, GREETS):
			_greeted[leg] = true
			voice.say(row["greets"][0], 0.2, zone.to_global(Plan.at_of(leg) * (row["greets"][1] as Vector3)))


## Near the place that it shows, the player has the picture in front of them.
func _mind_picture() -> void:
	var shows := ""
	for leg in legs():
		var row := Plan.step_of(leg)
		if row.has("picture") and not hidden.has(leg / Plan.STEPS) and Rules.Held.flat(zone.to_local(player.global_position), Plan.at_of(leg).origin) < HOLDS_UP:
			shows = row["picture"]
	picture.hold("" if ui.is_open() or player.dying or player.in_match else shows)


## A night in a hideout is over once the player is awake again.
func _mind_hideouts() -> void:
	var rooms: Variant = world.get("hideouts")
	if rooms and not rooms.slept.is_connected(_on_slept):
		rooms.slept.connect(_on_slept)


func _on_slept(i: int) -> void:
	for leg in legs():
		if Plan.step_of(leg)["do"] == Do.STAY and Plan.step_of(leg)["hideout"] == i:
			_report(leg, 0)


## What has to be brought was dropped or put away, or is back in the pack.
func _mind_marks() -> void:
	for mission: int in steps:
		if mission not in _say and not is_done(mission) and not hidden.has(mission) and _aimed.get(mission, -1) != _aim_step(mission):
			_mark(mission, true)


# The call

## The radio calls when there is time for it: no other mission, no fight and nothing under way.
func _think_of_calling(gone: float) -> void:
	if world.get("first_steps") != null or player.dying or player.in_match or Boot.map_open or TopBanners.pressing() or not legs().is_empty():
		return
	_quiet += gone
	if _quiet < _next_call:
		return
	for mission in Plan.MISSIONS.size():
		var row := Plan.MISSIONS[mission]
		if not steps.has(mission) and (row["after"] < 0 or is_done(row["after"])):
			call_out(mission)
			return


func call_out(mission: int) -> void:
	start(mission)
	_say.erase(mission)
	var row := Plan.MISSIONS[mission]
	var first := Plan.step_of(Plan.leg_of(mission, 0))
	News.tell(_news_id(mission), {"title": row["title"], "line": row["tells"], "at": Plan.at_of(Plan.leg_of(mission, 0)).origin, "tint": TINT, "say": true, "waits": false})
	News.tell(_news_id(mission), {"title": first["title"], "line": first["line"], "say": false})
	voice.say(row["call"], TONE)


# What stands there

func _shown(leg: int) -> bool:
	var row := Plan.step_of(leg)
	if not row.has("prop") or _has_passed(leg, 2):
		return false
	if row.has("later"):
		return is_started(leg / Plan.STEPS) and step_at(leg / Plan.STEPS) >= leg % Plan.STEPS
	return row["do"] in [Do.FIND, Do.BOARD, Do.BEARING, Do.SIGNAL, Do.BEACON, Do.DIG, Do.VALVES, Do.USE] or row.has("stands") or is_started(leg / Plan.STEPS)


## Whether a later mission has been here, see PASSED of the plan.
func _has_passed(leg: int, which: int) -> bool:
	if not Plan.PASSED.has(leg):
		return false
	var row: Array = Plan.PASSED[leg]
	return is_started(row[0]) and step_at(row[0]) >= row[which] and not (which == 2 and veil.is_closing())


## One at a time is made, so that nobody sees a slow frame.
func _mind_props() -> void:
	var here := zone.to_local(player.global_position)
	var made := false
	for mission in Plan.MISSIONS.size():
		for step in Plan.count_of(mission):
			var leg := Plan.leg_of(mission, step)
			if not _shown(leg):
				if props.has(leg) and _has_passed(leg, 2):
					props[leg].queue_free()
					props.erase(leg)
				continue
			var at := Plan.at_of(leg)
			var gap := here.distance_to(at.origin)
			var under: bool = Plan.step_of(leg)["spot"][0] == &"room"
			if props.has(leg):
				if gap > (DEEP * 1.4 if under else FAR):
					props[leg].queue_free()
					props.erase(leg)
			elif not made and gap < (DEEP if under else NEAR):
				made = true
				var piece := Props.new()
				add_child(piece)
				piece.setup(Plan.step_of(leg)["prop"], Plan.step_of(leg), at)
				props[leg] = piece
				_show_board(leg, false)
				if step_at(mission) > step:
					piece.open_door()
			if props.has(leg) and Plan.step_of(leg)["prop"] in ONLY_ONE:
				# It lies there, or is with whoever took it.
				props[leg].visible = _use_of(leg) != "" and not _carries(Plan.step_of(leg)["item"])
			if props.has(leg) and props[leg]._folk:
				# To whoever comes, or to the set while there is somebody on it, and after that for good.
				var to := props[leg].to_local(player.global_position)
				props[leg].faces = clampf(atan2(to.x, to.z + 0.66), -0.9, 0.9) if step_at(mission) <= step + 1 and not _runs(leg + 1) else PI


## The named ones wear their name, for everybody.
func _mind_foes() -> void:
	for row: Array in _foes:
		var step := Plan.step_of(row[0])
		if not step.has("who") or row[1].is_empty():
			continue
		var body: Node3D = world._zombies.get(row[1][0][0])
		if is_instance_valid(body) and not body.has_node(^"Named"):
			var tag := Tag.over(body, step["who"], Vector3(0, 2.05, 0), Color("FFB38A"))
			tag.name = "Named"
			tag.visibility_range_end = TAG_FROM


func _runs(leg: int) -> bool:
	return boards.has(leg) and boards[leg][1] > 0.0


func _mind_air() -> void:
	var here := zone.to_local(player.global_position)
	var bad := legs().any(func(leg: int) -> bool: return Rules.is_bad(leg, here))
	if bad and not _choked:
		prompt.toast("The air in here is bad. Get out, and start the fan", WARN)
	_choked = bad


# Those who are talked to, see settlements.gd

func _leg_with(who: int) -> int:
	for leg in legs():
		var row := Plan.step_of(leg)
		if row.get("to", 0) == who and (row["do"] == Do.ASK or _lacks(row) == ""):
			return leg
	return -1


## What there is to say to them, or "".
func word_for(who: int) -> String:
	var leg := _leg_with(who)
	return Plan.step_of(leg)["prompt"] if leg >= 0 else ""


## True if they were told.
func speak_with(who: int) -> bool:
	var leg := _leg_with(who)
	if leg < 0 or _ask_wait > 0.0:
		return leg >= 0
	_ask_wait = ASK_AGAIN
	if Plan.step_of(leg)["do"] == Do.DELIVER:
		player.act("loot")
	_report(leg, 0)
	return true


## What they remember about the place that this player looks for.
func hints_from(who: int) -> Array:
	for leg in legs():
		var hints: Dictionary = Plan.step_of(leg).get("hints", {})
		if hints.has(who):
			return hints[who]
	return []


# The panels

func _mind_boards() -> void:
	for leg: int in _aired.keys():
		if not _runs(leg):
			_aired.erase(leg)
	for leg: int in boards:
		_mind_airs(leg)
		if hidden.has(leg / Plan.STEPS):
			continue
		var here := zone.to_local(player.global_position)
		if boards[leg][1] > 0.0 and Rules.Held.flat(here, Plan.at_of(leg).origin) < Rules.HOLD and step_at(leg / Plan.STEPS) <= leg % Plan.STEPS:
			News.tell(_news_id(leg / Plan.STEPS), {"title": Plan.step_of(leg)["running"], "line": "%d seconds" % ceili(boards[leg][1]), "at": Plan.at_of(leg).origin, "tint": TINT, "ends": boards[leg][1], "waits": false})


## Who is heard while it runs, by everybody near, one after the other.
func _mind_airs(leg: int) -> void:
	var airs: Array = Plan.step_of(leg).get("airs", [])
	if airs.is_empty() or not _runs(leg):
		_aired.erase(leg)
		return
	if Rules.Held.flat(zone.to_local(player.global_position), Plan.at_of(leg).origin) > Rules.HOLD or step_at(leg / Plan.STEPS) != leg % Plan.STEPS:
		return
	var gone: float = Plan.step_of(leg)["runs"] - boards[leg][1]
	var at := 0.0
	for i in airs.size():
		at += float(airs[i][0])
		if gone >= at and gone < at + 2.5 and _aired.get(leg, 0) <= i:
			_aired[leg] = i + 1
			voice.say(airs[i][1])
		at += Voice.seconds_of(airs[i][1]) + AIR_GAP


func _show_board(leg: int, heard: bool, tripped := false) -> void:
	if not props.has(leg):
		return
	if Plan.step_of(leg)["do"] == Do.SIGNAL:
		_show_lamp(leg, tripped)
		return
	if Plan.step_of(leg)["do"] == Do.BEACON:
		if not boards.has(leg) and step_at(leg / Plan.STEPS) > leg % Plan.STEPS:
			props[leg].burn_out()
		props[leg].set_running(boards.has(leg) and boards[leg][1] > 0.0)
		return
	if Plan.step_of(leg)["do"] == Do.DIG:
		var spits: int = (boards[leg][0] as Array).size() if boards.has(leg) else Plan.step_of(leg)["spits"] if step_at(leg / Plan.STEPS) > leg % Plan.STEPS else 0
		if props[leg].show_dug(spits, _is_filled(leg)) and heard:
			FX.dust(self, props[leg].global_position + Vector3.UP * 0.15, 0.5)
			WorldSfx.play_impact("dirt", props[leg].global_position)
		return
	if props[leg].panel == null:
		return
	var piece := props[leg]
	var at := piece.to_global(Vector3(0, 1.2, 0.2))
	var row: Array = boards.get(leg, [])
	var over: bool = row.is_empty() and step_at(leg / Plan.STEPS) > leg % Plan.STEPS
	if tripped:
		piece.panel.trip()
		piece.set_running(false)
		WorldSfx.play_made(Props.Box.take("trip"), at, 2.0, 120.0, 16.0)
		WorldSfx.play_made(Props.Box.take("relay_off"), at, -2.0, 60.0, 9.0)
		return
	# What was started stays on, but for a horn, which calls more than boats.
	var goes: bool = over and not piece._horn.is_finite() or not row.is_empty() and row[1] > 0.0
	var starts := goes and not piece.running
	if piece.panel.show_state(row[0] if not row.is_empty() else [], goes) and heard:
		WorldSfx.play_made(Props.Box.take("lever"), at, -3.0, 50.0, 8.0)
		if starts and (piece._blades or piece._horn.is_finite()):
			WorldSfx.play_made(Props.Box.take("engine_start"), piece.to_global(Vector3(1.7, 0.8, 0)), 0.0, 90.0, 10.0)
	piece.set_running(goes)


## Whoever it was dug for is in it: the step after it has a veil, and is done.
func _is_filled(leg: int) -> bool:
	return leg % Plan.STEPS + 1 < Plan.count_of(leg / Plan.STEPS) and Plan.step_of(leg + 1).has("veil") and step_at(leg / Plan.STEPS) > leg % Plan.STEPS + 1 and not veil.is_closing()


func _show_lamp(leg: int, tripped: bool) -> void:
	var row: Array = boards.get(leg, [])
	props[leg].set_running(not row.is_empty() and row[1] > 0.0)
	if tripped and Rules._near(zone.to_local(player.global_position), Plan.at_of(leg).origin, Rules.REACH):
		prompt.toast("That is not what the card says. Start again", WARN)


## Somebody else works the shutter, and it is seen.
func _show_flashes(was: Dictionary) -> void:
	for leg: int in boards:
		if Plan.step_of(leg)["do"] == Do.SIGNAL and props.has(leg) and leg != _my_lamp:
			for i in range((was.get(leg, [[]])[0] as Array).size(), boards[leg][0].size()):
				props[leg].show_flash(boards[leg][0][i])
	_my_lamp = -1


# The key

func ui_open() -> bool:
	return ui.is_open()


func offered() -> String:
	return "Reading" if ui.is_open() else prompt.offered()


func tick_key(free: bool, key: String, pressed: bool) -> void:
	var look := Aim.new(player)
	if hands.turning >= 0:
		if free:
			# Wherever the player turns with it, the loop has the key.
			look.area([hands.turning, 0], Transform3D(Basis.IDENTITY, look._from + look._ahead * (look._start + 0.4)), AABB(Vector3.ONE * -0.2, Vector3.ONE * 0.4))
			look.take()
			hands.offer(key, pressed)
		else:
			prompt.offer("", "")
		return
	if free and not ui.is_open():
		for leg: int in props:
			if _use_of(leg) == "":
				continue
			for target: Array in props[leg].targets:
				if props[leg].panel == null or not _is_down(leg, target[0]):
					look.area([leg, target[0]], (target[1] as Node3D).global_transform, target[2], Aim.REACH, props[leg])
	var found: Variant = look.take()
	if found == null:
		prompt.offer("", "")
		return
	var leg: int = found[0]
	var words := _use_of(leg)
	if words == "full":
		prompt.say("Your pack is full", WARN, "Make room first")
		return
	if words == "not now":
		prompt.say("Not with them this close", WARN)
		return
	if words == "lacks":
		prompt.say(Plan.step_of(leg)["lacks"], WARN)
		return
	if props[leg].panel:
		words = "%s: %s" % [words, Plan.step_of(leg)["levers"][found[1]]]
	prompt.offer(key, words, TINT, _needle(leg, found[1]) if Plan.step_of(leg)["do"] == Do.VALVES else _sent(leg))
	var digs: bool = Plan.step_of(leg)["do"] == Do.DIG
	if digs:
		prompt.progress(float((boards[leg][0] as Array).size() if boards.has(leg) else 0) / float(Plan.step_of(leg)["spits"]))
	if (pressed or digs and Input.is_action_pressed("interact")) and _ask_wait <= 0.0:
		_use(leg, found[1])


func _is_hunted() -> bool:
	return world._zombies.values().any(func(each: Node3D) -> bool: return is_instance_valid(each) and each.get("dead") != true and each.global_position.distance_to(player.global_position) < TOO_CLOSE)


## What the gauge over a wheel shows, for whoever can not tell it from there.
func _needle(leg: int, part: int) -> String:
	return Props.Valves.says(props[leg].panel.down, Plan.step_of(leg)["sets"], part)


## What the lamp has sent so far.
func _sent(leg: int) -> String:
	if Plan.step_of(leg)["do"] != Do.SIGNAL or not boards.has(leg) or boards[leg][0].is_empty():
		return ""
	return "Sent: " + ", ".join((boards[leg][0] as Array).map(func(mark: int) -> String: return "long" if mark else "short"))


func _is_down(leg: int, part: int) -> bool:
	return Plan.step_of(leg)["do"] == Do.BOARD and boards.has(leg) and part in boards[leg][0]


## What the key would do at that place now. "" is nothing, "full" is not with this pack, and "lacks" is not before the
## step ahead of it is done.
func _use_of(leg: int) -> String:
	var row := Plan.step_of(leg)
	var mine := step_at(leg / Plan.STEPS)
	var step := leg % Plan.STEPS
	if veil.is_down() or _has_passed(leg, 1):
		return ""
	match row["do"]:
		Do.FIND:
			return row["prompt"]
		Do.BEARING, Do.DIG, Do.USE:
			if mine != step:
				return ""
			return "not now" if row.has("veil") and _is_hunted() else row["prompt"]
		Do.LOCK:
			if is_done(leg / Plan.STEPS) or mine < step or _carries(row["item"]):
				return ""
			if world.logistics.pack.room_for({"id": row["item"], "n": 1}) < 1:
				return "full"
			return row["prompt"] if mine == step else row["again"]
		Do.BOARD, Do.SIGNAL, Do.BEACON, Do.VALVES:
			if mine < step and row.has("lacks"):
				return "lacks"
			return row["prompt"] if mine <= step and (not boards.has(leg) or boards[leg][1] <= 0.0) else ""
		Do.FETCH:
			if is_done(leg / Plan.STEPS) or mine < step or mine > step and _carries(row["item"]):
				return ""
			return row["prompt"] if _carries(row["item"]) or world.logistics.pack.room_for({"id": row["item"], "n": 1}) > 0 else "full"
		Do.DELIVER:
			return row["prompt"] if mine == step and _lacks(row) == "" else ""
	return ""


func _use(leg: int, part: int) -> void:
	var row := Plan.step_of(leg)
	var again := step_at(leg / Plan.STEPS) > leg % Plan.STEPS
	_ask_wait = ASK_AGAIN if props[leg].panel == null else 0.35
	prompt.offer("", "")
	if row["do"] == Do.DIG:
		_ask_wait = SPIT_TIME
	match row["do"]:
		Do.BEARING, Do.SIGNAL:
			hands.begin(leg)
			return
		Do.FIND:
			if row.has("pays") and not again:
				# Whoever comes across it by themselves has found it all the same.
				if step_at(leg / Plan.STEPS) < leg % Plan.STEPS or not is_started(leg / Plan.STEPS):
					steps[leg / Plan.STEPS] = leg % Plan.STEPS
					_say_held()
			props[leg].open_door()
			player.act("loot")
			WorldSfx.play_made(Props.Box.take("rummage"), props[leg].global_position, -8.0, 14.0, 4.0)
			_health = player.health
			ui.read(row["note"])
		Do.FETCH:
			player.act("loot")
			if not _carries(row["item"]) and world.logistics.pack.add(row["item"]) < 1:
				return
			WorldSfx.play_pickup(props[leg].global_position)
			if again:
				_mark(leg / Plan.STEPS, true)
				return
		Do.LOCK:
			if not again:
				_open_lock(leg)
				return
			player.act("loot")
			if world.logistics.pack.add(row["item"]) > 0:
				WorldSfx.play_pickup(props[leg].global_position)
				_mark(leg / Plan.STEPS, true)
			return
		Do.DELIVER, Do.BEACON, Do.DIG, Do.USE:
			player.act("loot")
			_carried = leg if row.has("veil") else -1
	if not again:
		_report(leg, part)


## The same padlock as in the hideouts, held up close.
func _open_lock(leg: int) -> void:
	var panel: CanvasLayer = world.hideouts.panel
	if panel.is_open():
		return
	_lock = leg
	panel.tried.connect(_on_tried)
	panel.closed.connect(func() -> void: panel.tried.disconnect(_on_tried), CONNECT_ONE_SHOT)
	panel.show_dial()


func _on_tried(said: int) -> void:
	var leg := _lock
	var row := Plan.step_of(leg)
	if said != row["code"] or not props.has(leg):
		return
	world.hideouts.panel.close()
	if step_at(leg / Plan.STEPS) != leg % Plan.STEPS or world.logistics.pack.add(row["item"]) < 1:
		return
	props[leg].open_door()
	WorldSfx.play_made(Props.Box.take("open_light"), props[leg].global_position, -4.0, 30.0, 6.0)
	_health = player.health
	ui.read(row["note"])
	_report(leg, said)


# With everybody else in the world

func _runs_world() -> bool:
	return Net.is_online() and not Net.using_dedicated and world.get("is_keeper") == true


func _throw_out(rows: Array, from: Vector3, spot: Vector3) -> void:
	if _runs_world():
		world.supply_drops.spill(rows, from, spot)
	else:
		world.supply_drops.spill_here(rows, from)


func _bang(at: Vector3, reach: float) -> void:
	WorldStimuli.crash(zone.to_global(at), reach)


func _choke(who: int, amount: float) -> void:
	var body: Variant = player if who == _me else world.remotes.get(who)
	if is_instance_valid(body):
		world._on_zombie_attack(body, amount) if _me != 0 else player.take_damage(amount)


func _tick_shared(delta: float) -> void:
	var me := Net.local_id if Net.is_online() else 0
	var teller := int(world.get("_keeper")) if me != 0 and not Net.using_dedicated else 0
	if me != _me or teller != _teller:
		_me = me
		_teller = teller
		_foes = []
		boards.clear()
		on.clear()
		if not _runs_world():
			rules.forget()
		_say_held()
	if me != 0 and not _runs_world():
		return
	var here := {_me: [zone.to_local(player.global_position), not player.dying]}
	for who: int in world.remotes:
		here[who] = [zone.to_local(world.remotes[who].global_position), not world.remotes[who].is_down()]
	for who: int in rules.everyone():
		if not here.has(who):
			rules.leave(who)
	_flush(rules.tick(delta, here))


func _flush(news: bool) -> void:
	var done := rules.take_done()
	if news:
		_hear(rules.pack())
	if not done.is_empty():
		_hear_done(done)
	if _runs_world() and (news or not done.is_empty()):
		_send({"legs": rules.pack(), "did": done})


func _say_held() -> void:
	if _me < 0:
		return
	if _me == 0 or _runs_world():
		rules.hold(_me, legs())
	else:
		_send({"do": "legs", "held": legs()}, _teller)


func _report(leg: int, part: int) -> void:
	if Plan.step_of(leg)["do"] == Do.SIGNAL:
		_my_lamp = leg
	if _me == 0 or _runs_world():
		if rules.report(_me, leg, part, zone.to_local(player.global_position), 1.4):
			_flush(true)
	else:
		_send({"do": "leg", "leg": leg, "part": part}, _teller)


func accept(from: int, data: Dictionary) -> void:
	match data.get("do"):
		"legs":
			if _runs_world():
				rules.hold(from, data.get("held"))
				_send({"legs": rules.pack(), "did": []}, from)
		"leg":
			var body: Variant = world.remotes.get(from)
			if _runs_world() and ClanPass.number(data.get("leg")) and ClanPass.number(data.get("part")) and is_instance_valid(body) and not body.is_down():
				if rules.report(from, int(data["leg"]), int(data["part"]), zone.to_local(body.global_position), 1.4):
					_flush(true)
		_:
			if data.has("legs") and (Net.using_dedicated or not _runs_world() and int(world._keeper) in [0, from]):
				var told := Rules.checked(data["legs"])
				if not told.is_empty():
					_hear(told)
				_hear_done(Rules.checked_done(data.get("did")))


func _send(words: Dictionary, to := 0) -> void:
	words.merge({"t": "ow_story", "op": "ow_story"})
	if to != 0:
		Net.send_to(to, words)
	else:
		Net.send(words)


func _hear(told: Array) -> void:
	_told = told
	var was := boards.duplicate()
	boards.clear()
	for row: Array in told[0]:
		boards[row[0]] = [row[1], row[2], row[3]]
	for leg: int in was.keys() + boards.keys():
		var before: Array = was.get(leg, [[], 0.0, 0])
		_show_board(leg, true, boards.has(leg) and boards[leg][2] > before[2])
	_show_flashes(was)
	_foes = told[1]
	on.clear()
	for row: Array in told[2]:
		on[row[0]] = row[1]


func _hear_done(rows: Array) -> void:
	for row: Array in rows:
		var leg: int = row[0]
		var step := Plan.step_of(leg)
		var mission := leg / Plan.STEPS
		if props.has(leg):
			if step["do"] == Do.FETCH:
				props[leg].play_tape(Voice.seconds_of(step.get("voice", "")))
			elif step["do"] in [Do.DELIVER, Do.USE]:
				props[leg].open_door()
				WorldSfx.play_made(Props.Box.take("open_light"), props[leg].global_position, -4.0, 30.0, 6.0)
		if _me not in row[1] or step_at(mission) > leg % Plan.STEPS:
			continue
		if not is_started(mission) and leg % Plan.STEPS == Plan.count_of(mission) - 1:
			continue  # Somebody who only stood there has all of it before them.
		if step["do"] == Do.DELIVER:
			var pack: RefCounted = world.logistics.pack
			for item: String in [step["item"], step.get("also", "")]:
				if pack.find(item) >= 0:
					pack.take(pack.find(item))
		if leg % Plan.STEPS == Plan.count_of(mission) - 1:
			_quiet = 0.0
			_next_call = CALL_NEXT
		if step.has("voice"):
			voice.say(step["voice"], 0.9, _mouth(step, zone.to_global(Plan.at_of(leg) * Vector3(0, 1.0, 0))))
		if step.has("trust") and world.get("settlements"):
			world.settlements.owes(step["trust"][0], step["trust"][1], step["trust"][2])
		if step.has("veil"):
			_drop_veil(leg, _carried == leg)
		_carried = -1
		_reach(mission, leg % Plan.STEPS + 1)
		_show_board(leg, true)


## What is done at this step is not shown. Everybody who was there stands by, and whoever did it has gone along.
func _drop_veil(leg: int, goes: bool) -> void:
	veil.drop(func() -> void:
		if goes and not player.dying:
			var to := Plan.frame_of(Plan.step_of(leg)["veil"])
			player.global_position = zone.to_global(to.origin + Vector3.UP * 0.15)
			player.velocity = Vector3.ZERO
			player.look_yaw = to.basis.get_euler().y
			player.camera_rig.yaw = player.look_yaw
		_mind_props()
		_show_board(leg - 1, false)
		FX.dust(self, Plan.at_of(leg - 1).origin + Vector3.UP * 0.15, 0.5))


## Where somebody speaks from, who walks about.
func _mouth(step: Dictionary, spot: Vector3) -> Vector3:
	var folk: Node3D = world.settlements.body_of(step["to"]) if step.has("to") and world.get("settlements") else null
	return folk.global_position + Vector3.UP * 1.5 if folk else spot


## This game has just become the one that runs the zombies.
func take_over() -> void:
	rules.adopt(_told)
	rules.hold(Net.local_id, legs())


# The journal

func journal_rows() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for mission: int in steps:
		var notes: Array = []
		for step in mini(steps[mission], Plan.count_of(mission)):
			var row := Plan.step_of(Plan.leg_of(mission, step))
			if row.has("note"):
				notes.append(row["note"])
			for said: String in [row.get("voice", ""), row.get("greets", [""])[0]]:
				if said == "":
					continue
				var clip: Array = Voice.Lines.CLIPS[said]
				notes.append([clip[2], " ".join((clip[3] as Array).map(func(part: Array) -> String: return part[1]))])
		notes.reverse()
		var done := is_done(mission)
		var now := {} if done else Plan.step_of(Plan.leg_of(mission, _aim_step(mission)))
		rows.append({"id": mission, "title": Plan.MISSIONS[mission]["title"], "done": done, "follows": not hidden.has(mission), "line": "" if done else "%s. %s" % [now["title"], now["line"]], "notes": notes})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return not a["done"] and b["done"])
	return rows


func open_journal() -> void:
	_health = player.health
	ui.open_journal()


# On disk

func _keep() -> void:
	Save.write({"steps": steps.keys().map(func(mission: int) -> Array: return [String(Plan.MISSIONS[mission]["id"]), steps[mission], hidden.has(mission)])})


func _load() -> void:
	var rows: Variant = Save.read().get("steps")
	if rows is not Array:
		return
	for row: Variant in rows:
		if row is not Array or (row as Array).size() != 3 or not ClanPass.number(row[1]):
			continue
		var mission := Plan.MISSIONS.find_custom(func(each: Dictionary) -> bool: return String(each["id"]) == str(row[0]))
		if mission >= 0:
			steps[mission] = clampi(int(row[1]), 0, Plan.count_of(mission))
			if row[2] == true:
				hidden[mission] = true

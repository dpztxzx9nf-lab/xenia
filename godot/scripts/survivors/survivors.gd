extends Node3D
## Survivors worth saving. A few people hold out in the buildings of the map with infected at the
## door, see rescue_rules.gd. Whoever gets one out has them at their heels, see walker.gd, and has to
## bring them home alive: to a bed in their own base, where they live from then on, see camp_life.gd,
## or to the camp, where others look after them.
##
## This node lies over the zone, so a place in here is a place in world metres.

const Household := preload("res://scripts/survivors/household.gd")
const CARE := 60.0  # Health from a medic,
const CARE_AGAIN := 240.0  # and how long until there is more. Wounds they see to at any time.
const Aim := preload("res://scripts/aim_use.gd")
const Rules := preload("res://scripts/survivors/rescue_rules.gd")
const Spots := preload("res://scripts/survivors/hiding_spots.gd")
const People := preload("res://scripts/survivors/survivor_people.gd")
const Folk := preload("res://scripts/survivors/folk_body.gd")
const Walker := preload("res://scripts/survivors/walker.gd")
const WalkNet := preload("res://scripts/survivors/walk_net.gd")
const CampLife := preload("res://scripts/survivors/camp_life.gd")
const Save := preload("res://scripts/survivors/survivors_save.gd")
const News := preload("res://scripts/world_gen/world_news.gd")
const LootHud := preload("res://scripts/world_gen/loot_hud.gd")
const Spill := preload("res://scripts/world_gen/loot_spill.gd")
const How := WalkNet.How

const OP := "ow_folk"
const MOST := 2  # Who walk with one player at a time.
const SHOWN := 80.0
const CALLS := 11.0
const HEARD := 1600.0  # Metres within which the radio says that somebody new is out there.
const HOLD := 1.7
const ASK_AGAIN := 1.5
const SAY_EVERY := 0.12
const TINT := Color("BFE8D2")
const BAD := Color("FF8A7A")
## What somebody gives to whoever brought them to the camp: all they still had on them.
const THANKS: Array = [["swap", 160, "pay"], ["scrap", 35], ["medkit", 1]]


## Somebody who still sits where they hid.
class Trapped extends Node3D:
	var number := 0
	var folk := Folk.new()
	var lamp := OmniLight3D.new()
	var called := 0.0


## One who follows another player.
class Guest extends Node3D:
	var who := 0
	var peer := 0
	var folk := Folk.new()
	var goal := Vector3.ZERO
	var yaw := 0.0
	var pace := 0.0
	var how := 0
	var words := -1
	var bitten := Callable()

	func take_bite(harm: float) -> void:
		bitten.call(peer, who, harm)


var world: Node
var zone: Node3D
var player: CharacterBody3D
var rules := Rules.new()
var prompt := LootHud.new()
var chats := 0
var told: Array = []  # As the rules have it: [number, the infected at the door].
var trapped: Dictionary[int, Trapped] = {}
var walkers: Array[Walker] = []
var guests: Dictionary[int, Array] = {}  # Whose -> those of theirs that are drawn here.
var lives: Dictionary[int, CampLife] = {}  # Base, by its instance -> who lives there.

var _heard: Dictionary[int, float] = {}
var _me := -1
var _teller := -1
var _ask_wait := 0.0
var _say_wait := 0.0
var _slow := 0.0
var _held := -1.0
var _full_told := 0.0
var _first := true
var _said_any := false
var _keep_wait := 10.0
var _cared := -1.0e9  # When a medic last saw to this player.


static func boot(host: Node, live_zone: Node3D, who: CharacterBody3D) -> Node3D:
	var made := new()
	made.name = "Survivors"
	made.world = host
	made.zone = live_zone
	made.player = who
	return made


func _ready() -> void:
	global_transform = zone.global_transform
	rules.setup(world, zone)
	rules.wanted = func() -> Array: return world.stories.rules.wanted() if world.stories else []
	add_child(prompt)
	_load()


func _exit_tree() -> void:
	for row: Array in told:
		News.forget(_news_id(row[0]))
	for walker in walkers:
		News.forget(_walk_id(walker.seed))


func shift_world(by: Vector3) -> void:
	global_position += by
	force_update_transform()
	for walker in walkers:
		walker.shift(by)


# What the others in here ask

func here() -> Vector3:
	return to_local(player.global_position)


func clock() -> float:
	return float(zone.atmosphere._seconds) if zone.get("atmosphere") else 0.0


func hour() -> float:
	return float(zone.atmosphere.time_of_day) if zone.get("atmosphere") else 12.0


func riding() -> bool:
	return is_instance_valid(player.ride_vehicle) or world.has_method("_riding") and world._riding()


## Places near the player that they do not look at, the best first.
func places_behind() -> Array[Vector3]:
	return world.wildlife.places_behind()


static func _news_id(number: int) -> StringName:
	return StringName("trapped:%d" % number)


static func _walk_id(who: int) -> StringName:
	return StringName("walker:%d" % who)


# Every frame

func _process(delta: float) -> void:
	_tick_shared(delta)
	_ask_wait -= delta
	_full_told -= delta
	_slow -= delta
	if _slow <= 0.0:
		_slow = 0.4
		_mind_trapped()
		_mind_homes()
		_mind_walkers()
	for each: Trapped in trapped.values():
		_sit(delta, each)
	for peer: int in guests.keys():
		_heard[peer] += delta
		if _heard[peer] > 3.0 or not world.remotes.has(peer):
			_forget_guests(peer)
			continue
		for guest: Guest in guests[peer]:
			_follow(delta, guest)
	for life: CampLife in lives.values():
		life.tick(delta)
	_say_wait -= delta
	if _say_wait <= 0.0:
		_say_wait = SAY_EVERY
		_say_walkers()
	_keep_wait -= delta
	if _keep_wait <= 0.0:
		_keep_wait = 10.0
		if not walkers.is_empty():
			_keep()


# Those who are trapped

func _mind_trapped() -> void:
	var near := {}
	for row: Array in told:
		if Rules.is_named(row[0]) and _story_marks(row[0]) == News.knows(_news_id(row[0])):
			_mark_trapped(row[0], false)
		var at: Vector3 = Spots.ROWS[Rules.spot_of(row[0])][1]
		if at.distance_to(here()) < (SHOWN if not trapped.has(row[0]) else SHOWN + 15.0):
			near[row[0]] = true
			if not trapped.has(row[0]):
				_set_down(row[0])
	for number: int in trapped.keys():
		if not near.has(number):
			trapped[number].queue_free()
			trapped.erase(number)


func _set_down(number: int) -> void:
	var spot: Array = Spots.ROWS[Rules.spot_of(number)]
	var made := Trapped.new()
	made.number = number
	made.position = spot[1]
	made.rotation.y = spot[2]
	made.folk.setup(Rules.person_of(number))
	add_child(made)
	made.add_child(made.folk)
	# A small light on the floor beside them. It is how somebody finds them in a dark house.
	made.lamp.light_color = Color("FFC983")
	made.lamp.light_energy = 0.9
	made.lamp.omni_range = 4.5
	made.lamp.shadow_enabled = false
	made.lamp.position = Vector3(0.42, 0.35, -0.2)
	made.add_child(made.lamp)
	var lantern := MeshInstance3D.new()
	lantern.mesh = _lantern()
	lantern.position = Vector3(0.42, 0.0, -0.2)
	made.add_child(lantern)
	trapped[number] = made


static var _lantern_mesh: ArrayMesh

static func _lantern() -> ArrayMesh:
	if _lantern_mesh:
		return _lantern_mesh
	var made := ArrayMesh.new()
	for part: Array in [[0.055, 0.05, 0.025, Color("3A4048"), 0.0], [0.042, 0.12, 0.11, Color("FFD9A0"), 2.2], [0.06, 0.035, 0.185, Color("3A4048"), 0.0]]:
		var tube := CylinderMesh.new()
		tube.top_radius = part[0] * (0.7 if part[2] > 0.15 else 1.0)
		tube.bottom_radius = part[0]
		tube.height = part[1]
		tube.radial_segments = 10
		tube.rings = 1
		var arrays := tube.get_mesh_arrays()
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for i in points.size():
			points[i].y += part[2]
		arrays[Mesh.ARRAY_VERTEX] = points
		made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var paint := StandardMaterial3D.new()
		paint.albedo_color = part[3]
		paint.roughness = 0.6
		if part[4] > 0.0:
			paint.emission_enabled = true
			paint.emission = part[3]
			paint.emission_energy_multiplier = part[4]
		made.surface_set_material(made.get_surface_count() - 1, paint)
	_lantern_mesh = made
	return made


func _sit(delta: float, each: Trapped) -> void:
	var gap := each.global_position.distance_to(player.global_position)
	each.folk.thin_out(gap)
	each.folk.hold(delta, 0.0, true, true, "Crouch_Idle_Loop")
	each.called -= delta
	if gap < CALLS and each.called <= 0.0:
		each.called = 9.0
		chats += 1
		each.folk.says(People.line(People.HIDING, each.number + chats))


## The marks on the map, and a word on the radio when somebody new is out there.
func _hear(rows: Array) -> void:
	var before := told.map(func(row: Array) -> int: return row[0])
	told = rows
	var now := {}
	for row: Array in rows:
		now[row[0]] = true
		if row[0] in before:
			continue
		if _story_marks(row[0]):
			continue
		var spot: Array = Spots.ROWS[Rules.spot_of(row[0])]
		var near := (spot[1] as Vector3).distance_to(here()) < HEARD
		_mark_trapped(row[0], near and not _first)
	for number: int in before:
		if not now.has(number):
			News.forget(_news_id(number))
	_first = false
	_mind_trapped()


## Whether this player is on the mission about that person, which has its own mark there.
func _story_marks(number: int) -> bool:
	return Rules.is_named(number) and world.stories and number in world.stories.rules.named_in(world.stories.legs())


func _mark_trapped(number: int, say: bool) -> void:
	if _story_marks(number):
		News.forget(_news_id(number))
		return
	var spot: Array = Spots.ROWS[Rules.spot_of(number)]
	News.tell(_news_id(number), {"title": "Survivor trapped", "line": "Somebody is holding out in %s" % spot[4], "at": spot[1], "tint": TINT, "say": say, "waits": true})


func _hear_freed(rows: Array) -> void:
	for row: Array in rows:
		var who := Rules.person_of(row[0])
		if row[1] != _me or walkers.size() >= MOST or walkers.any(func(walker: Walker) -> bool: return walker.seed == who):
			continue
		var spot: Array = Spots.ROWS[Rules.spot_of(row[0])]
		var walker := _lead(who, spot[1], spot[2])
		walker.says([People.of(who)["freed"]] as Array[String] if People.NAMED.has(who) else People.FREED)
		prompt.toast("%s is with you. Bring them home alive" % People.of(who)["name"], TINT)
		_keep()


# Those who walk with this player

func _lead(who: int, at: Vector3, yaw: float) -> Walker:
	var walker := Walker.new()
	walker.setup(self, who)
	walker.position = at + Vector3.UP * 0.05
	walker.rotation.y = yaw
	add_child(walker)
	walkers.append(walker)
	walker.fell.connect(func() -> void:
		var row := People.of(who)
		News.tell(_walk_id(who), {"title": "%s is down" % row["name"], "line": "Get to them before they bleed out", "at": walker.position, "tint": BAD, "urgent": true, "ends": Walker.BLEEDS, "say": true}))
	walker.died.connect(func() -> void:
		News.over(_walk_id(who), "%s is dead" % People.of(who)["name"], "You could not get them home", "", true)
		walkers.erase(walker)
		_keep())
	return walker


func _mind_walkers() -> void:
	for i in walkers.size():
		walkers[i].behind = i * 1.3
	for walker: Walker in walkers.duplicate():
		if walker.down or walker.aboard:
			continue
		var gap := walker.global_position.distance_to(player.global_position)
		var id := _walk_id(walker.seed)
		if walker.waits and gap > 25.0:
			News.tell(id, {"title": "%s waits here" % walker.folk.person["name"], "line": "", "at": walker.position, "tint": TINT, "say": false, "waits": true, "urgent": false})
		else:
			News.forget(id)
		if gap < 30.0:
			_try_home(walker)


func _try_home(walker: Walker) -> void:
	var base: Node3D = world.player_bases
	if base == null or not base._planted or not base.at_home(walker.position):
		return
	if not base.take_in(walker.seed):
		if _full_told <= 0.0:
			_full_told = 60.0
			prompt.toast("No bed is free for %s. Build a bunkhouse, or take them to the camp" % walker.folk.person["name"], LootHud.GOLD)
		return
	var person: Dictionary = walker.folk.person
	_part(walker)
	_mind_homes()
	var life: CampLife = lives.get(base.get_instance_id())
	if life:
		life.welcome(walker.seed, walker.position, walker.rotation.y)
	News.over(_walk_id(walker.seed), "%s has moved in" % person["name"], "Your %s %s" % [String(person["title"]).to_lower(), person["past"]], "", true)
	world.player._audio.play_cue("buy")


## They stay at the camp, and give what they had on them.
func _leave_at_camp(walker: Walker) -> void:
	var from := walker.global_position + Vector3.UP * 1.0
	_part(walker)
	Spill.burst(world, from, THANKS, "Thanks from %s" % walker.folk.person["name"])
	News.over(_walk_id(walker.seed), "%s is safe" % walker.folk.person["name"], "They stay at the camp", "", true)


func _part(walker: Walker) -> void:
	walkers.erase(walker)
	walker.queue_free()
	News.forget(_walk_id(walker.seed))
	_keep()


# Those who live somewhere

func _mind_homes() -> void:
	var standing := {}
	var bases: Array = []
	if world.player_bases:
		bases = [world.player_bases] + world.player_bases.guests.values()
	for base: Node3D in bases:
		if is_instance_valid(base) and base._planted and not base.folk.is_empty() and is_instance_valid(base._root) and base.core_at().distance_to(here()) < CampLife.GONE:
			standing[base.get_instance_id()] = true
			if not lives.has(base.get_instance_id()):
				var life := CampLife.new()
				life.setup(self, base)
				add_child(life)
				lives[base.get_instance_id()] = life
	for id: int in lives.keys():
		if not standing.has(id):
			lives[id].queue_free()
			lives.erase(id)


# The key

func offered() -> String:
	return prompt.offered()


func tick_key(free: bool, key: String, pressed: bool) -> void:
	var look := Aim.new(player)
	if free:
		for each: Trapped in trapped.values():
			look.area(["out", each], each.global_transform, each.folk.bulk(), Aim.REACH, each)
		for walker in walkers:
			if walker.down and not walker.dead:
				look.area(["up", walker], walker.global_transform, walker.folk.bulk(), Aim.REACH, walker)
		for life: CampLife in lives.values():
			for each: CampLife.Resident in life.people.values():
				if each.folk.down:
					look.area(["lift", each, life], each.folk.global_transform, each.folk.bulk(), Aim.REACH, each.folk)
		# They are in the way of all sorts of things, so those go first.
		look.exact = true
		look.later = Aim.REACH
		for walker in walkers:
			if not walker.down and not walker.aboard:
				look.area(["walk", walker], walker.global_transform, walker.folk.bulk(), Aim.REACH, walker)
		for life: CampLife in lives.values():
			for each: CampLife.Resident in life.people.values():
				if each.folk.down:
					continue
				look.area(["chat", each, life], each.folk.global_transform, each.folk.bulk(), Aim.REACH, each.folk)
	var found: Variant = look.take()
	if found == null:
		_held = -1.0
		prompt.offer("", "")
		return
	match found[0]:
		"out":
			_offer_out(found[1], key, pressed)
		"up":
			_offer_up(found[1], key, pressed)
		"walk":
			_offer_walk(found[1], key, pressed)
		"chat":
			_offer_chat(found[1], found[2], key, pressed)
		"lift":
			prompt.offer(key, "Hold to Help %s Up" % found[1].folk.person["name"], BAD, "They will not last long")
			if _held_down(pressed):
				found[2].base.aid(found[1].number)


static func _first_up(words: String) -> String:
	return words.left(1).to_upper() + words.substr(1)


func _offer_out(each: Trapped, key: String, pressed: bool) -> void:
	var person: Dictionary = each.folk.person
	if walkers.size() >= MOST:
		prompt.say("%s the %s" % [person["name"], person["title"]], LootHud.GOLD, "Two already walk with you. Bring them home first")
		return
	prompt.offer(key, "Help %s Out" % person["name"], TINT, "%s. %s. They have no gun" % [person["title"], _first_up(person["past"])])
	if pressed and _ask_wait <= 0.0:
		_ask_wait = ASK_AGAIN
		player.act("loot")
		_free(each.number)


func _offer_up(walker: Walker, key: String, pressed: bool) -> void:
	prompt.offer(key, "Hold to Help %s Up" % walker.folk.person["name"], BAD, "%d seconds left" % ceili(walker.bleeds))
	if _held_down(pressed):
		walker.help_up()
		News.forget(_walk_id(walker.seed))
		_keep()


## True once the key has been held long enough.
func _held_down(pressed: bool) -> bool:
	if pressed:
		_held = 0.0
		player.act("loot", HOLD)
	elif _held >= 0.0 and Input.is_action_pressed("interact"):
		_held += get_process_delta_time()
		prompt.progress(_held / HOLD)
		if _held >= HOLD:
			_held = -1.0
			return true
	else:
		_held = -1.0
	return false


func _offer_chat(each: CampLife.Resident, life: CampLife, key: String, pressed: bool) -> void:
	var person: Dictionary = each.folk.person
	var row := each.row
	var state: String = "Hungry" if row[Household.FED] < 20.0 else "Hurt" if row[Household.HEALTH] < 60.0 else _first_up(person["past"])
	if person["trade"] == People.Trade.MEDIC and Household.able(row) and not life.base.embattled and _needs_care():
		prompt.offer(key, "Hold to Let %s Treat You" % person["name"], TINT, _care_words())
		if _held_down(pressed):
			_care(each)
		return
	if Household.able(row) and not life.base.embattled and each.task.get("kind", "") != "bed" and _offer_lesson(each, key, pressed):
		return
	prompt.offer(key, "Talk to %s" % person["name"], TINT, "%s. %s" % [person["title"], state])
	if pressed:
		life.chat(each.number)


# Whoever lives at a base can teach what they know, see progression/teachers.gd.
func _offer_lesson(each: CampLife.Resident, key: String, pressed: bool) -> bool:
	var teachers: Variant = world.skill_trees.teachers if world.get("skill_trees") else null
	if teachers == null:
		return false
	if teachers.is_with(each.folk):
		prompt.say("%s is Showing You" % each.folk.person["name"], TINT, "Stay close")
		prompt.progress(teachers.share())
		return true
	var lesson: Array = teachers.offer(each.number)
	# Now and again they talk of something else.
	if lesson.is_empty() or lesson[0] == "busy" and chats % 3 == 2:
		return false
	prompt.offer(key, lesson[1], TINT, lesson[2])
	if pressed:
		chats += 1
		each.chats = 4.5
		match lesson[0]:
			"ask":
				teachers.ask(each.number, each.folk)
			"busy":
				teachers.busy(each.number, each.folk, chats)
			"show":
				teachers.begin(each.number, each.folk, func(seconds: float) -> void:
					each.chats = maxf(each.chats, seconds)
					if each.row[Household.HEALTH] <= 0.0 or is_instance_valid(each.folk) and _embattled(each.folk):
						teachers.stop())
	return true


func _embattled(body: Node3D) -> bool:
	return lives.values().any(func(life: CampLife) -> bool: return life.is_ancestor_of(body) and life.base.embattled)


# A medic at a base closes wounds and sets legs for nothing. A bite takes antibiotics here as well.

func _wounds() -> Array:
	return world.survival.injuries() if world.get("survival") else []


func _can_cure() -> bool:
	return "bite" in _wounds() and world.survival.can_pay("bite")


func _needs_care() -> bool:
	return clock() >= _cared + CARE_AGAIN and player.health < player.max_health - 5.0 or _wounds().any(func(wound: String) -> bool: return wound != "bite") or _can_cure()


func _care_words() -> String:
	return "The bite takes one of your antibiotics" if _can_cure() else "They have no antibiotics for the bite" if "bite" in _wounds() else "Closes wounds and sets a broken leg"


func _care(each: CampLife.Resident) -> void:
	var bitten := "bite" in _wounds()
	for wound: String in _wounds():
		if wound != "bite" or world.survival.pay("bite"):
			world.survival.treat(wound, true)
	if clock() >= _cared + CARE_AGAIN:
		_cared = clock()
		player.heal(CARE)
	each.folk.says(People.line(People.NO_CURE if bitten and "bite" in _wounds() else People.PATCHED, each.number + chats))
	chats += 1


func _offer_walk(walker: Walker, key: String, pressed: bool) -> void:
	var name_of: String = walker.folk.person["name"]
	var state := "Hurt" if walker.health < 50.0 else "%s. %s" % [walker.folk.person["title"], _first_up(walker.folk.person["past"])]
	if zone.in_camp(walker.global_position):
		prompt.offer(key, "Let %s Stay at the Camp" % name_of, TINT, "They would rather come home with you, if you have a bed")
		if pressed:
			_leave_at_camp(walker)
		return
	prompt.offer(key, "Tell %s to Come Along" % name_of if walker.waits else "Tell %s to Wait Here" % name_of, TINT, state)
	if pressed:
		walker.waits = not walker.waits
		walker.says(People.WAITS if walker.waits else People.COMES)
		_keep()


# With everybody else in the world

func _runs_world() -> bool:
	return Net.is_online() and not Net.using_dedicated and world.get("is_keeper") == true


func _tick_shared(delta: float) -> void:
	var me := Net.local_id if Net.is_online() else 0
	var teller := int(world.get("_keeper")) if me != 0 and not Net.using_dedicated else 0
	if me != _me or teller != _teller:
		_me = me
		_teller = teller
		if not _runs_world():
			rules.forget()
			_hear([])
			_first = true
			if me != 0:
				_send({"do": "hello"}, _teller)
	if me != 0 and not _runs_world():
		return
	var spots: Array = [here()]
	for friend: Node3D in world.remotes.values():
		spots.append(to_local(friend.global_position))
	_flush(rules.tick(delta, spots))


func _flush(news: bool) -> void:
	var freed := rules.take_freed()
	for row: Array in freed:
		if world.stories:
			world.stories.rules.got_out(row[0])
	if not freed.is_empty():
		_hear_freed(freed)
	if news or not freed.is_empty():
		_hear(rules.pack())
		if _runs_world():
			_send({"rows": rules.pack(), "freed": freed})


func _free(number: int) -> void:
	if _me == 0 or _runs_world():
		rules.get_out(_me, number, here(), 0.5)
		_flush(false)
	else:
		_send({"do": "free", "id": number}, _teller)


func accept(from: int, data: Dictionary) -> void:
	match data.get("do"):
		"hello":
			if _runs_world():
				_send({"rows": rules.pack(), "freed": []}, from)
		"free":
			var body: Variant = world.remotes.get(from)
			if _runs_world() and ClanPass.number(data.get("id")) and is_instance_valid(body) and not body.is_down():
				rules.get_out(from, int(data["id"]), to_local(body.global_position), 1.4)
				_flush(false)
		"bit":
			# One of this player's, by the infected that somebody else runs.
			if (Net.using_dedicated or from == int(world._keeper)) and ClanPass.number(data.get("who")) and typeof(data.get("d")) in [TYPE_FLOAT, TYPE_INT]:
				for walker in walkers:
					if walker.seed == int(data["who"]):
						walker.take_bite(clampf(float(data["d"]), 0.0, 60.0))
		_:
			if data.has("rows") and (Net.using_dedicated or not _runs_world() and int(world._keeper) in [0, from]):
				_hear_freed(Rules.checked_freed(data.get("freed")))
				_hear(Rules.checked(data["rows"]))


func _send(words: Dictionary, to := 0) -> void:
	words.merge({"t": OP, "op": OP})
	if to != 0:
		Net.send_to(to, words)
	else:
		Net.send(words)


## This game has just become the one that runs the zombies.
func take_over() -> void:
	rules.adopt(told)


## Whom else the infected may go after, in the game that runs them.
func prey() -> Array[Node3D]:
	var found: Array[Node3D] = []
	for walker in walkers:
		if not (walker.down or walker.dead or walker.aboard) and not zone.in_camp(walker.global_position):
			found.append(walker)
	for rows: Array in guests.values():
		for guest: Guest in rows:
			if guest.how in [How.UP, How.LOW] and not zone.in_camp(guest.global_position):
				found.append(guest)
	return found


# How the others see them

func _say_walkers() -> void:
	# The server hears of them even when nobody is near, for its infected.
	if not Net.is_online() or world.remotes.is_empty() and not Net.using_dedicated or walkers.is_empty() and not _said_any:
		return
	_said_any = not walkers.is_empty()
	var near := walkers.filter(func(walker: Walker) -> bool: return walker.position.distance_to(here()) < WalkNet.LEASH * 0.8)
	Net.send({"op": WalkNet.OP, "t": WalkNet.OP, "d": near.slice(0, WalkNet.MOST_EACH).map(func(walker: Walker) -> Array:
		var at := walker.position
		return [walker.seed, snappedf(at.x, 0.01), snappedf(at.y, 0.01), snappedf(at.z, 0.01), snappedf(walker.rotation.y, 0.01), snappedf(walker.pace(), 0.1), walker.how(), walker.words])})


func hear_walkers(from: int, data: Dictionary) -> void:
	if from == Net.local_id or not world.remotes.has(from):
		return
	var by := to_local(world.remotes[from].global_position)
	var had: Array = guests.get(from, [])
	var kept: Array = []
	for row: Array in WalkNet.clean(data.get("d")):
		var at := Vector3(row[1], row[2], row[3])
		if at.distance_to(by) > WalkNet.LEASH:
			continue
		var guest: Guest = null
		for each: Guest in had:
			if each.who == row[0]:
				guest = each
		if guest == null:
			guest = Guest.new()
			guest.who = row[0]
			guest.peer = from
			guest.bitten = _pass_bite
			guest.position = at
			guest.rotation.y = row[4]
			guest.folk.setup(row[0])
			add_child(guest)
			guest.add_child(guest.folk)
		guest.goal = at
		guest.yaw = row[4]
		guest.pace = row[5]
		guest.how = row[6]
		if guest.words >= 0 and guest.words != row[7]:
			_repeat(guest, row)
		guest.words = row[7]
		kept.append(guest)
	for each: Guest in had:
		if each not in kept:
			each.queue_free()
	guests[from] = kept
	_heard[from] = 0.0


## What they just said is not sent, only that they did, and what it was about can be seen.
func _repeat(guest: Guest, row: Array) -> void:
	guest.folk.says(People.line(People.FALLS if row[6] == How.DOWN else People.COMES if row[6] == How.UP else People.WAITS, int(row[7]) + guest.who))


func _follow(delta: float, guest: Guest) -> void:
	guest.goal += Basis(Vector3.UP, guest.yaw) * Vector3.FORWARD * guest.pace * delta
	if guest.position.distance_to(guest.goal) > 8.0:
		guest.position = guest.goal
	guest.position = guest.position.lerp(guest.goal, 1.0 - exp(-10.0 * delta))
	guest.rotation.y = lerp_angle(guest.rotation.y, guest.yaw, 1.0 - exp(-10.0 * delta))
	guest.folk.visible = guest.how != How.AWAY
	guest.folk.set_down(guest.how == How.DOWN)
	guest.folk.thin_out(guest.global_position.distance_to(player.global_position))
	guest.folk.hold(delta, guest.pace, guest.how == How.LOW)


func _pass_bite(peer: int, who: int, harm: float) -> void:
	if _runs_world():
		_send({"do": "bit", "who": who, "d": snappedf(harm, 0.1)}, peer)


func _forget_guests(peer: int) -> void:
	for guest: Guest in guests.get(peer, []):
		guest.queue_free()
	guests.erase(peer)
	_heard.erase(peer)


# On disk

func _keep() -> void:
	Save.write({"with": walkers.map(func(walker: Walker) -> Array: return [walker.seed, roundi(walker.health)])})


## Whoever was on the way with this player still is.
func _load() -> void:
	var kept: Variant = Save.read().get("with")
	if kept is not Array:
		return
	for row: Variant in (kept as Array).slice(0, MOST):
		if row is Array and (row as Array).size() == 2 and People.is_one(row[0]) and ClanPass.number(row[1]):
			var walker := _lead(int(row[0]), here() + Vector3(1.2, 0, 1.2), 0.0)
			walker.health = clampf(float(row[1]), Walker.HELPED, Walker.HEALTH)

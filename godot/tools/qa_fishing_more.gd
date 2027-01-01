extends "res://tools/qa_fishing.gd"
## Fishing with somebody else on a real world server, from a boat, and with a controller.
## godot --headless --path godot --fixed-fps 60 res://tools/qa_fishing_more.tscn -- --no-signin --what=boat|pad|cost
## godot --headless --path godot res://tools/qa_fishing_more.tscn -- --no-signin --what=server --insecure --port=7823

const Friend := preload("res://tools/net_guest.gd")
const Dog := preload("res://scripts/wildlife/companion_dog.gd")

var friend: Friend
var server: Node
var _stand_friend := Vector3.INF  # World metres.
var _count := 0


func _ready() -> void:
	Engine.max_fps = 0
	_wipe()
	Creel.path = SAVES[0]
	KitSave.path = SAVES[1]
	SkillTrees.save_override = SAVES[2]
	Climate.hold(1.3)
	var what := "boat"
	var port := 7823
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--what="):
			what = arg.trim_prefix("--what=")
		if arg.begins_with("--port="):
			port = int(arg.trim_prefix("--port="))
	if what == "server":
		await _open_server(port)
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	for id: String in ["fishing_rod"]:
		preload("res://scripts/field_gear/field_gear.gd").give(p, id, 6 if id == "road_flare" else 1)  # Nobody starts with one.
	for i in 12:
		await get_tree().physics_frame
	f = p.fishing
	if what == "server":
		Net.world_ready()
		await _together(port)
	else:
		for i in p._packs.size():
			p._send_to_sleep(i)
			p._packs[i]["rest"] = 1e9
		if what == "boat":
			await _afloat()
		elif what == "cost":
			await _cost()
		else:
			await _with_pad()
	_wipe()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func ticks(count: int) -> void:
	for i in count:
		if p and p.player:
			p.player.health = maxf(p.player.health, 60.0)
		_count += 1
		if friend:
			_tick_friend()
		await get_tree().process_frame


func until(what: Callable, seconds := 8.0) -> bool:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		if what.call():
			return true
		await ticks(1)
	return false


# With somebody else

func _open_server(port: int) -> void:
	var apart := SubViewport.new()  # A world of its own, so that its walls are not in this game's way.
	apart.own_world_3d = true
	apart.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(apart)
	server = load("res://scripts/dedicated_server.gd").new()
	server.insecure = true
	server.auth_mode = "local"
	server.port = port
	apart.add_child(server)
	for i in 8:
		await get_tree().physics_frame
	Net.play_host = "127.0.0.1"
	Net.play_port = port
	Net.play_insecure = true
	Net.enter_shared()
	await until(func() -> bool: return Net.connected, 15.0)
	ok("joins the world server", Net.using_dedicated and Net.local_id > 0, Net.status)


func _tick_friend() -> void:
	friend.link.poll()
	for id: int in [friend.id, Net.local_id]:
		if server._by_id.has(id):
			server._by_id[id]["travel_grace"] = Time.get_ticks_msec() + 500
			server._by_id[id]["health"] = 100.0
	if friend.id > 0 and _stand_friend.is_finite() and _count % 3 == 0:
		friend.at = p.zone.to_global(_stand_friend) + p._frame
		friend.pose()


func _together(port: int) -> void:
	friend = Friend.new("f")
	friend.open(port)
	await until(func() -> bool: return friend.id > 0, 15.0)
	ok("so does the friend", friend.id > 0)
	await _stand_at(1500.0)
	var me: Vector3 = p.zone.to_local(p.player.global_position)
	_stand_friend = me + Vector3(0.6, 0.0, 2.4)
	ok("the friend stands beside us", await until(func() -> bool: return p.remotes.has(friend.id) and p.remotes[friend.id].global_position.distance_to(p.player.global_position) < 4.0, 15.0))
	var body: Node3D = p.remotes[friend.id]
	var out := Vector3(me.x - 14.0, f.waters.at(me.x - 14.0, me.z)["level"], me.z)
	var fish: Dictionary = f.waters.near(Vector2(out.x, out.z), 40.0)[0]
	var muskie := Catalog.order().find("muskie")
	var angler := func() -> RefCounted: return f._anglers.get(friend.id)
	friend.state = {"rod": [1, 0, 0, 0, 0, 0, -1, 0, "", 1, 0]}
	ok("their rod is in their hands", await until(func() -> bool: return angler.call() != null and angler.call()._rod != null and body.humanoid.burden.is_valid()))
	friend.state = {"rod": [4, out.x, out.y, out.z, 0, 0, -1, 0, "", 1, 0]}
	ok("their line runs out to the water", await until(func() -> bool: return angler.call()._end.distance_to(out) < 0.5 and angler.call()._rod.lure.visible))
	friend.state = {"rod": [5, out.x, out.y, out.z, 0.7, -0.5, muskie, 11.0, fish["key"], 1, 0]}
	ok("a fish on their hook is gone from our water", await until(func() -> bool: return not f.waters.near(Vector2(out.x, out.z), 40.0).any(func(row: Dictionary) -> bool: return row["key"] == fish["key"])))
	var dog := _dog()
	ok("our dog watches the fish on their line", await until(func() -> bool: return dog.doing == &"angle" and dog.speed < 0.1, 9.0), [dog.doing, dog.speed])
	p.player.weapon = ""
	await Facing.at(p, body.global_position + Vector3.UP * 1.1)
	ok("we may lend a hand", await until(func() -> bool: return "Lend a Hand" in str(f.offered()), 4.0), f.offered())
	await _tap("interact")
	ok("and do", await until(func() -> bool: return f.helping == friend.id, 2.0), f.helping)
	ok("the friend hears of it", await until(func() -> bool: return friend.row_of(Net.local_id).get("rod", []) as Array == [9, friend.id] or str(friend.row_of(Net.local_id).get("rod")).begins_with("[9"), 4.0), friend.row_of(Net.local_id).get("rod"))
	friend.state = {"rod": [6, me.x + 0.5, me.y + 1.0, me.z + 2.0, 0, 0, muskie, 11.0, fish["key"], 1, 0]}
	ok("what they land is there to see", await until(func() -> bool: return angler.call()._shown != null))
	ok("and our hands are free again", await until(func() -> bool: return f.helping == 0, 3.0))
	ok("our dog begs for it", await until(func() -> bool: return dog.pose == Dog.Pose.BEG or dog.pose == Dog.Pose.TRACK, 6.0), [dog.doing, dog.pose])
	friend.state = {"rod": [6, me.x + 0.5, me.y + 1.0, me.z + 2.0, 0, 0, muskie, 11.0, fish["key"], 1, 1]}
	ok("but not if it is infected", await until(func() -> bool: return dog.pose in [Dog.Pose.GUARD, Dog.Pose.COWER], 6.0), [dog.doing, dog.pose])
	p.get_node("Wildlife").crew.dogs.erase(dog)
	dog.queue_free()
	for junk: Variant in [[], "rod", [1], [5, "a", {}, 3, 4, 5, 6, 7, 8, 9, 10], [6, 1e30, 0, 0, 0, 0, 999, -4, [], "x", {}], [77, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0], [-3], [9, "me"], {"a": 1}]:
		friend.state = {"rod": junk}
		await ticks(12)
	friend.state = {}
	ok("nonsense breaks nothing, and the rod goes away", await until(func() -> bool: return angler.call() == null and not body.humanoid.burden.is_valid(), 4.0))
	await _ours()
	await _late(fish["key"], port)
	friend.close()
	await _gone()


func _dog() -> Dog:
	var wild: Node3D = p.get_node("Wildlife")
	var dog := Dog.new()
	dog.soul = 7
	dog.order = Dog.Order.FOLLOW
	dog.setup(wild, "lab", wild.here + Vector3(1.5, 0, 0), 0.0)
	dog.dog_name = "Biscuit"
	wild.add_child(dog)
	wild._take_on(dog)
	return dog


## The other way round: what the friend is told of our rod, and their hand on our line.
func _ours() -> void:
	var heard := func(at: int) -> Variant:
		var said: Variant = friend.row_of(Net.local_id).get("rod")
		return said[at] if said is Array and said.size() > at else null
	await _stand_at(1500.0)
	f.take_out()
	ok("the friend sees our rod", await until(func() -> bool: return heard.call(0) == Fishing.Phase.READY), friend.row_of(Net.local_id).get("rod"))
	await _cast()
	ok("and our line in the water", f.phase == Fishing.Phase.WAIT and await until(func() -> bool: return heard.call(0) == Fishing.Phase.WAIT and absf(heard.call(1) - f.lure.x) < 0.6), friend.row_of(Net.local_id).get("rod"))
	_send("pike", 6.0)
	ok("one bites", await _bite())
	var same: String = f.guest.fish["key"]
	friend.state = {"rod": [5, f.lure.x, f.lure.y, f.lure.z, 0.5, 0, Catalog.order().find("pike"), 6.0, same, 1, 0]}
	var theirs := await until(func() -> bool: return f.waters.is_gone(same), 1.0)
	await _tap("attack", 1)
	ok("but nobody can hook what a friend has on already", theirs and f.phase == Fishing.Phase.WAIT and (f.guest == null or f.guest.fish["key"] != same), [theirs, f.phase])
	friend.state = {}
	await ticks(20)
	if f.phase != Fishing.Phase.WAIT:
		await _cast()
	_send("pike", 6.0)
	ok("a pike bites", await _bite())
	await _tap("attack", 1)
	friend.state = {"rod": [9, Net.local_id]}
	ok("the friend has a hand on our line", await until(func() -> bool: return f._helped(), 4.0))
	await _play()
	ok("it is landed", f.phase == Fishing.Phase.SHOW, f.phase)
	ok("the friend sees which fish it is", await until(func() -> bool: return heard.call(0) == Fishing.Phase.SHOW and Catalog.order()[int(heard.call(6))] == "pike"), friend.row_of(Net.local_id).get("rod"))
	friend.state = {}
	f.stow()
	ok("and that the rod is put away", await until(func() -> bool: return heard.call(0) == null, 4.0))


## Who joins after a catch is told of it, and nobody can make up a catch far away.
func _late(caught: String, port: int) -> void:
	friend.state = {"rod": [5, 0, 0, 0, 0, 0, 0, 1, "the_deacon", 0, 0]}
	await ticks(20)
	friend.state = {"rod": [5, 0, 0, 0, 0, 0, 0, 1, "900.900.1.0", 0, 0]}
	await ticks(20)
	friend.state = {}
	var third := Friend.new("g")
	third.open(port)
	await until(func() -> bool:
		third.link.poll()
		return third.id > 0, 15.0)
	third.pose()
	var told := func() -> Array:
		third.link.poll()
		var all: Array = []
		for data in third.log:
			if data["op"] == "ow_fish":
				all.append_array(data["gone"].map(func(row: Array) -> String: return row[0]))
		return all
	ok("who joins later is told which fish are gone", await until(func() -> bool: return caught in told.call(), 5.0), told.call())
	ok("but not of made up ones", not "the_deacon" in told.call() and not "900.900.1.0" in told.call())
	third.close()


## Somebody who leaves the game in the middle of a fight leaves no rod behind.
func _gone() -> void:
	ok("nothing is left of a friend who leaves", await until(func() -> bool: return f._anglers.is_empty(), 25.0), f._anglers.keys())


# From a boat

func _afloat() -> void:
	var sea: Node3D = p.water
	var boat: Node3D = sea.boats["harbor_b"]
	var at: Vector3 = boat.position
	p.player.global_position = p.zone.to_global(at + Vector3.UP * 1.0)
	await ticks(60)
	ok("takes the helm", sea.board(boat))
	await ticks(20)
	Input.action_press("move_forward")
	for i in 60 * 14:
		await ticks(1)
		var here := f.waters.at(boat.position.x, boat.position.z)
		if here.get("kind", -1) == Catalog.Water.DEEP or boat.aground:
			break
	Input.action_release("move_forward")
	for i in 60 * 20:
		await ticks(1)
		if absf(boat.speed) < 0.4:
			break
	var water := f.waters.at(boat.position.x, boat.position.z)
	ok("lies still at sea", not water.is_empty() and absf(boat.speed) < 0.7, [boat.position, water])
	await _tap("reload")
	await ticks(40)
	ok("stands up with the rod", f.phase == Fishing.Phase.READY and sea.aboard() == null, [f.phase, p.zone.to_local(p.player.global_position) - boat.position, f.may_fish()])
	var low := INF
	var high := -INF
	var off := 0
	for i in 240:
		await ticks(1)
		var up: float = p.zone.to_local(p.player.global_position).y - boat.position.y
		low = minf(low, up)
		high = maxf(high, up)
		off += 0 if p.player.is_on_floor() else 1
	ok("stands firmly on the deck", high - low < 0.12 and off < 40, "%.3f m of play, %d of 240 ticks in the air" % [high - low, off])
	await Facing.at(p, p.zone.to_global(Vector3(boat.position.x + 12.0, boat.position.y, boat.position.z)))
	await _cast()
	ok("casts from the boat", f.phase == Fishing.Phase.WAIT, [f.phase, f.lure])
	_send("lingcod" if water["kind"] == Catalog.Water.DEEP else "striper", 12.0)
	ok("a big one bites", await _bite())
	await _tap("attack", 1)
	await _play()
	ok("and is landed", f.phase == Fishing.Phase.SHOW, f.phase)
	await ticks(90)
	ok("still on the boat", p.player.is_on_floor() or p.zone.to_local(p.player.global_position).distance_to(boat.position) < 2.5, p.zone.to_local(p.player.global_position) - boat.position)
	f.stow()
	await ticks(10)
	await Facing.about(p, "Drive Boat")
	await _tap("interact")
	await ticks(10)
	ok("and back to the helm", sea.aboard() == boat, sea.offers.offered())


# With a controller

func _button(which: JoyButton, frames := 4) -> void:
	for down: bool in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = which
		event.pressed = down
		event.pressure = 1.0 if down else 0.0
		Input.parse_input_event(event)
		await ticks(frames)


func _axis(which: JoyAxis, value: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.axis = which
	event.axis_value = value
	Input.parse_input_event(event)


func _with_pad() -> void:
	await _stand_at(1500.0)
	var pads := {}
	for action: String in ["interact", "attack", "reload", "kick", "weapon_aim"]:
		pads[action] = InputMap.action_get_events(action).filter(func(event: InputEvent) -> bool: return event is InputEventJoypadButton or event is InputEventJoypadMotion)
		ok("%s is on the controller" % action, not pads[action].is_empty())
	var hit := func(action: String, down: bool) -> void:
		var event: InputEvent = pads[action][0].duplicate()
		if event is InputEventJoypadMotion:
			event.axis_value = signf(event.axis_value) if down else 0.0
		else:
			event.pressed = down
		event.device = 0
		Input.parse_input_event(event)
	_axis(JOY_AXIS_RIGHT_X, 0.4)
	await ticks(3)
	_axis(JOY_AXIS_RIGHT_X, 0.0)
	await ticks(3)
	await Facing.at(p, p.zone.to_global(Vector3(p.zone.to_local(p.player.global_position).x - 11.0, p.zone.field.river_level(1500.0), 1500.0)))
	await ticks(20)
	hit.call("interact", true)
	await ticks(4)
	hit.call("interact", false)
	await ticks(30)
	ok("takes the rod out", f.phase == Fishing.Phase.READY, f.phase)
	print("keys: ", f.hud.keys)
	ok("and says the controller's buttons", not str(f.hud.keys).contains("Mouse"), f.hud.keys)
	var bait: String = f.bait
	hit.call("reload", true)
	await ticks(4)
	hit.call("reload", false)
	await ticks(4)
	ok("changes the bait", f.bait != bait, f.bait)
	hit.call("attack", true)
	await ticks(30)
	hit.call("attack", false)
	for i in 180:
		await ticks(1)
		if f.phase == Fishing.Phase.WAIT:
			break
	ok("casts", f.phase == Fishing.Phase.WAIT, f.phase)
	_send("pike", 5.0)
	ok("a pike bites", await _bite())
	hit.call("attack", true)
	await ticks(2)
	ok("hooks it", f.phase == Fishing.Phase.FIGHT, f.phase)
	for i in 60 * 120:
		if f.phase != Fishing.Phase.FIGHT:
			break
		hit.call("attack", f.fight.tension < 0.8 and f.fight.mood != Fight.Mood.LEAP)
		_axis(JOY_AXIS_LEFT_X, -signf(f.fight.pull_side))
		await ticks(1)
	hit.call("attack", false)
	_axis(JOY_AXIS_LEFT_X, 0.0)
	ok("and lands it", f.phase == Fishing.Phase.SHOW, f.phase)
	await ticks(60)
	hit.call("kick", true)
	await ticks(4)
	hit.call("kick", false)
	await ticks(6)
	ok("opens the fish log", f.log_view.is_open())
	await _button(JOY_BUTTON_B)
	await ticks(6)
	ok("and closes it", not f.log_view.is_open())


# What it costs

## Microseconds of script in a frame, away from water, beside it, waiting for a bite and in a fight.
func _cost() -> void:
	await _stand_at(1500.0)
	print("COST beside the water ", await _timed())
	f.take_out()
	await ticks(20)
	print("COST with the rod out ", await _timed())
	await _cast()
	print("COST waiting ", await _timed())
	_send("pike", 6.0)
	await _bite()
	await _tap("attack", 1)
	print("COST in a fight ", await _timed(90))
	f.stow()
	# Hurt and killed with the rod in hand.
	f.take_out()
	await ticks(20)
	p.player.take_damage(5.0)
	await ticks(20)
	ok("a knock doesn't take the rod away", f.phase == Fishing.Phase.READY, f.phase)
	p.player.health = 0.0
	p.player.dying = true
	for i in 30:
		await get_tree().process_frame
	ok("the dead don't fish", f.phase == Fishing.Phase.AWAY and not f.rod.visible, f.phase)
	p.player.dying = false
	p.player.health = 100.0
	p.player.global_position = p.zone.to_global(Vector3(0, 0, 0))
	await ticks(60)
	print("COST far from water ", await _timed())


func _timed(count := 240) -> String:
	f.set_process(false)
	var all: Array[int] = []
	for i in count:
		await ticks(1)
		var from := Time.get_ticks_usec()
		f._process(1.0 / 60.0)
		all.append(Time.get_ticks_usec() - from)
	f.set_process(true)
	all.sort()
	return "%d us usually, %d us at worst" % [all[all.size() / 2], all[-1]]

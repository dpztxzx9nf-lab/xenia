extends "res://tools/qa_open_world.gd"
## The hideout on the fire lookout, from the note by the door to waking up there again.
## godot --headless --path godot res://tools/qa_hideouts.tscn -- --no-signin
## With --shots=FOLDER and a screen it takes pictures on the way.

const Hideouts := preload("res://scripts/hideouts/hideouts.gd")
const Sites := preload("res://scripts/hideouts/hideout_sites.gd")
const Save := preload("res://scripts/hideouts/hideout_save.gd")
const Vaults := preload("res://scripts/world_gen/tunnel_vaults/tunnel_vaults.gd")
const Door := preload("res://scripts/world_gen/no_fake_props/hinged_door.gd")
const Zombie := preload("res://scripts/zombie.gd")

var safe: Hideouts
var shots := ""
var finished := false
var only := ""
var site := 0


func _ready() -> void:
	Engine.max_fps = 0
	seed(5)
	for word in OS.get_cmdline_user_args():
		if word.begins_with("--shots="):
			shots = word.trim_prefix("--shots=")
		if word.begins_with("--only="):
			only = word.trim_prefix("--only=")
	Save.path = "user://qa_hideouts_%d.json" % OS.get_process_id()
	Career.use_qa_account("qa_hideouts")
	Boot.player_skin = "drift"
	RenderingServer.render_loop_enabled = false
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	for pack in p._packs:
		pack["rest"] = 99999.0
	clear_all()
	p.zone.atmosphere.set_time_of_day(15.0)
	p.zone.atmosphere.climate.force_state(WorldWeather.State.CLEAR, 0.0)
	await ticks(30)
	safe = p.hideouts
	safe.stash_at = "user://qa_hideout_%s.json"
	if only == "" or only == "lookout":
		await _check_lookout()
	if only == "" or only == "vault":
		finished = false
		site = 1
		await _check_vault()
	if only == "" or only == "tower":
		finished = false
		site = 2
		await _check_tower()
	if only == "" or only == "light":
		finished = false
		site = 3
		await _check_light()
	ok("all of it was gone through", finished)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Save.path))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(safe.stash_at % "fire_lookout"))
	print("%s  qa_hideouts, %d failed" % ["PASS" if fails == 0 else "FAIL", fails])
	get_tree().quit(mini(fails, 1))


func inside(at: Vector3) -> Vector3:
	return Sites.frame_of(site) * at


func scene(at: Vector3) -> Vector3:
	return p.zone.to_global(inside(at))


func by_chest() -> void:
	put(inside(Vector3(1.0, 0.1, 0.8)))
	await ticks(20)
	await turn_to(scene(safe.rooms[0].CHEST))


func use() -> void:
	Input.action_press("interact")
	await ticks(3)
	await get_tree().process_frame
	Input.action_release("interact")
	await ticks(3)


func hold_key(seconds := 1.4) -> void:
	Input.action_press("interact")
	await ticks(int(seconds * 60.0))
	Input.action_release("interact")
	await ticks(3)


func shoot(title: String) -> void:
	if shots == "":
		return
	await get_tree().process_frame
	RenderingServer.render_loop_enabled = true
	for k in 3:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(shots.path_join(title + ".jpg"), 0.9)
	RenderingServer.render_loop_enabled = false
	print("shot ", title)
	for k in 4:
		await get_tree().process_frame
		await get_tree().physics_frame


func _check_lookout() -> void:
	var room: Node3D = safe.rooms[0]
	ok("nothing is anybody's to begin with", safe.held() == 0 and safe.beds().is_empty() and p.vaults.choices().all(func(row: Dictionary) -> bool: return row["kind"] != "hideout"))
	ok("the maps show it as open", safe.markers().size() == Sites.count() and not safe.markers()[0]["claimed"])
	put(inside(Vector3(-0.7, 0.1, 0.9)))
	await ticks(150)
	ok("the cab carries a player", p.player.is_on_floor() and safe.is_inside(0), here() - Sites.frame_of(0).origin)
	var door: Door = safe.door_of(0)
	ok("a door hangs in the doorway, and a stout one", door != null and door.health > 400.0, door.health if door else null)
	if door == null:
		return
	await turn_to(scene(room.NOTE))
	await ticks(4)
	ok("the note by the door can be read", safe.offered().contains("Read Note"), safe.offered())
	await shoot("1_note_on_wall")
	await use()
	ok("and is", safe.panel.mode == safe.Closeup.Mode.NOTE)
	await shoot("2_note")
	await use()
	ok("the same key puts it back", not safe.panel.is_open() and not p.player.overlay_locked)
	await by_chest()
	await ticks(4)
	ok("the footlocker is locked", safe.offered().contains("Padlock"), safe.offered())
	await shoot("3_footlocker")
	await use()
	ok("its dial comes up", safe.panel.mode == safe.Closeup.Mode.DIAL)
	await use()
	ok("nothing opens at zero", not room.opened and safe.panel.is_open())
	safe.panel.close()
	await ticks(4)
	put(inside(Vector3(0.2, 0.1, 1.1)))
	await ticks(20)
	await turn_to(scene(room.RING))
	await ticks(4)
	ok("the firefinder can be used", safe.offered().contains("Firefinder"), safe.offered())
	await use()
	ok("its ring comes up", safe.panel.mode == safe.Closeup.Mode.RING)
	Input.action_press("move_right")
	await ticks(40)
	Input.action_release("move_right")
	ok("and turns with the keys", safe.panel.bearing > 3.0 and safe.panel.bearing < 60.0, safe.panel.bearing)
	safe.panel.turn(room.number() - safe.panel.bearing)
	await ticks(2)
	await shoot("4_firefinder")
	safe.panel.close()
	await ticks(4)
	# Every place that a note may speak of is on the ring's map, and no two at one number.
	var seen := {}
	var sight: Array = room._sight
	for each: Array in room.SIGHTS:
		room._sight = each
		seen[room.number()] = true
		var pad: Dictionary = Places.field().poi(each[0])
		var gap := Vector2(pad["x"], pad["z"]).distance_to(Vector2(Sites.frame_of(0).origin.x, Sites.frame_of(0).origin.z))
		ok("%s is on the map, at %d" % [each[0], room.number()], gap < safe.Closeup.RANGE * 0.9, gap)
	ok("and each has a number of its own", seen.size() == room.SIGHTS.size(), seen.keys())
	room._sight = sight
	await by_chest()
	await ticks(4)
	await use()
	var number: int = room.number()
	for k in 3:
		for turn in [number / 100, number / 10 % 10, number % 10][k]:
			safe.panel.spin(k, 1)
	ok("the wheels say what they are turned to", safe.panel.number() == number, [safe.panel.number(), number])
	await shoot("5_padlock")
	await use()
	ok("the right number opens it", room.opened and not safe.panel.is_open())
	await ticks(60)
	await by_chest()
	await ticks(4)
	ok("the bar lies in it", safe.offered().contains("Take the Door Bar"), safe.offered())
	await shoot("6_open")
	await use()
	ok("and is taken", room.bar == room.Bar.IN_HAND)
	ok("nobody settles in before the door is barred", room.offer("chest").get("no", false) and room.offer("bed").get("no", false) and not safe.mine(0))
	# The door.
	if door.state == Door.State.SHUT:
		door.open(scene(Vector3(-0.95, 0, 0)))
		await ticks(40)
	ok("an open door is not barred", room.why_open() == "Shut the door first", room.why_open())
	door.close()
	await ticks(40)
	var intruder: Node3D = Node3D.new()
	intruder.add_to_group(&"zombies")
	add_child(intruder)
	intruder.global_position = scene(Vector3(1, 0.1, 1))
	ok("nor with infected in the room", room.why_open().contains("infected"), room.why_open())
	intruder.remove_from_group(&"zombies")
	put(inside(Vector3(-0.9, 0.1, 0.9)))
	await ticks(20)
	await turn_to(scene(Vector3(-0.95, 0.84, 2.1)))
	await ticks(4)
	ok("shut and empty, it is", safe.offered().contains("Bar the Door"), safe.offered())
	await hold_key()
	ok("the bar is across", room.bar == room.Bar.ACROSS)
	ok("and the hideout is this player's", safe.mine(0) and safe.held() == 1 and safe.markers()[0]["claimed"] and p.field_hud.bases.size() == 1)
	await ticks(20)
	await shoot("7_barred")
	# Sleep.
	put(inside(Vector3(0.85, 0.1, 0.4)))
	await ticks(20)
	await turn_to(scene(Vector3(1.6, 0.5, -0.9)))
	await ticks(4)
	ok("the bed is for sleeping now", safe.offered().contains("Sleep"), safe.offered())
	await shoot("8_bed")
	intruder.add_to_group(&"zombies")
	intruder.global_position = scene(Vector3(0, 0.1, 6))
	ok("not with infected at the door", room.why_awake("") != "")
	intruder.queue_free()
	await ticks(2)
	p.player.health = 30.0
	await hold_key()
	ok("the eyes fall shut", safe._sleeping == 0 and p.player.overlay_locked)
	await ticks(270)
	ok("and the player gets up whole", safe._sleeping < 0 and not p.player.overlay_locked and p.player.health >= p.player.max_health - 0.1, p.player.health)
	# The stash.
	p.player.take_weapon("m4", 2)
	await ticks(20)
	await by_chest()
	await ticks(4)
	ok("the footlocker is a stash", safe.offered().contains("Stash"), safe.offered())
	var elsewhere: int = p.stash.stash.size()
	await use()
	ok("it opens", safe.stash.ui_open())
	safe.stash.stash.clear()
	safe.stash.bank_held()
	await shoot("9_stash")
	ok("a gun lies in it, and in no other locker", safe.stash.stash.size() == 1 and p.stash.stash.size() == elsewhere, safe.stash.stash.size())
	for k in 6:
		p.player.take_weapon("m4", 1)
		safe.stash.bank_held()
	ok("four and no more", safe.stash.stash.size() == safe.GUNS, safe.stash.stash.size())
	safe.stash.close_ui()
	await ticks(4)
	# Somebody else opens the door.
	door.open(scene(Vector3(-0.95, 0, 4)))
	await ticks(30)
	ok("a door that is opened throws the bar off", room.bar == room.Bar.BY_DOOR)
	ok("the hideout stays theirs", safe.mine(0))
	# Kept.
	var again := Save.read(safe.who)
	ok("it is saved", again.get("fire_lookout", {}).get("mine", false) and again["fire_lookout"].get("open", false), again)
	# Waking up there.
	var beds: Array = p.vaults.choices()
	ok("it is a place to wake up at", beds.any(func(row: Dictionary) -> bool: return row["kind"] == "hideout" and row["name"] == "Lookout Cab"), beds)
	put(town(0, 20))
	await ticks(60)
	p.vaults._choices = beds
	p.vaults._choice = beds.find_custom(func(row: Dictionary) -> bool: return row["kind"] == "hideout")
	var wake: Vector3 = p.vaults.wake_spot(0)
	ok("in the room itself", wake.distance_to(Sites.wake_of(0)) < 0.01)
	put(wake)
	await ticks(90)
	ok("from far away too, on its floor", p.player.is_on_floor() and safe.is_inside(0), here() - Sites.frame_of(0).origin)
	# What a world server makes of it.
	var server := Vaults.new()
	var rec := {"vaults": true, "slot": 1}
	server.handle_home(rec, {"kind": "hideout", "i": 0, "of": 2})
	ok("a server sends them there", Vaults.spawn_for(rec).distance_to(Sites.wake_of(0, 1)) < 0.01, rec)
	for wrong: Variant in [-1, 99, "x", NAN, null]:
		server.handle_home(rec, {"kind": "hideout", "i": wrong})
	ok("and nowhere for nonsense", int(rec["home"]["i"]) == 0)
	server.free()
	finished = true


## Stand there, inside the site's own space, and look at something.
func at_it(stand: Vector3, what: Vector3) -> void:
	put(inside(stand))
	await ticks(20)
	await turn_to(what)
	await ticks(4)


func _check_vault() -> void:
	var room: Node3D = safe.rooms[1]
	put(inside(Vector3(0, 0.1, -9.6)))
	await ticks(200)
	ok("the vault carries a player", p.player.is_on_floor() and safe.is_inside(1), here() - Sites.frame_of(1).origin)
	var door: Door = room.door()
	ok("its door hangs, one leaf and thick", door != null and door.vault and door._leaves.size() == 1 and door.health > 3000.0)
	if door == null:
		return
	await shoot("v0_inside")
	await at_it(Vector3(2.4, 0.1, -8.9), scene(room.NOTE))
	ok("the guard's note can be read", safe.offered().contains("Read Note"), safe.offered())
	await use()
	await shoot("v1_note")
	await use()
	await at_it(Vector3(-0.2, 0.1, -8.9), room._on_leaf(room.WHEEL))
	ok("the wheel says that it is locked", safe.offered().contains("locked"), safe.offered())
	await shoot("v2_wheel_locked")
	await at_it(Vector3(-0.2, 0.1, -8.9), room._on_leaf(Vector3(0.35, 0.6, -0.1)))
	ok("nobody gets shut in", p.no_fake.offered().contains("Open Door"), p.no_fake.offered())
	door.open(p.player.global_position)
	await ticks(50)
	ok("it swings outward, away from the inside", door.state == Door.State.OPEN and door.went > 0.0)
	door.close()
	await ticks(40)
	door.open(scene(Vector3(0, 0, -4)))
	await ticks(50)
	ok("and outward too for somebody outside", door.went > 0.0)
	await at_it(Vector3(1.8, 0.1, -2.2), scene(Vector3(-0.4, 1.4, -6.4)))
	await shoot("v3_open")
	door.close()
	await ticks(40)
	await at_it(Vector3(-9.6, 0.1, -7.0) + Vector3(0.9, 0, 0), scene(room.MANAGER))
	ok("the manager's card lies on a desk", safe.offered().contains("Read Card"), safe.offered())
	await shoot("v4_manager")
	await use()
	await shoot("v5_card")
	await use()
	await at_it(Vector3(8.6, 0.1, -6.9), scene(room.TELLER))
	ok("the head teller's too", safe.offered().contains("Read Card"), safe.offered())
	await shoot("v6_teller")
	await at_it(Vector3(0.2, 0.1, -5.3), room._on_leaf(room.DIAL))
	ok("the dial can be turned", safe.offered().contains("Dial"), safe.offered())
	await shoot("v7_door")
	await use()
	ok("it comes up", safe.panel.mode == safe.Closeup.Mode.SAFE)
	var right: Array[int] = room.combination()
	ok("three numbers, well apart", right.size() == 3 and absi(right[0] - right[1]) >= 8 and right[2] == 38, right)
	# Wrong way first: the numbers in another order.
	_dial([right[1], right[0], right[2]])
	await use()
	ok("the wrong order does nothing", not room.opened and safe.panel.is_open(), safe.panel.numbers())
	safe.panel.show_safe()
	_dial(right)
	ok("the dial has them", safe.panel.numbers() == right, [safe.panel.numbers(), right])
	await shoot("v8_dial")
	await ticks(4)
	await use()
	ok("and the bolts are free", room.opened and not safe.panel.is_open())
	await at_it(Vector3(-0.2, 0.1, -8.9), room._on_leaf(room.WHEEL))
	ok("the wheel throws the bolts now", safe.offered().contains("Throw the Bolts"), safe.offered())
	await hold_key()
	ok("the vault is this player's", room.bolted and safe.mine(1))
	await shoot("v9_bolted")
	await at_it(Vector3(-3.2, 0.1, -8.9), scene(room.COT.get_center()))
	ok("they can sleep on the cot", safe.offered().contains("Sleep"), safe.offered())
	await shoot("va_cot")
	p.player.health = 60.0
	p.survival.bleeding = true
	p.survival.wounds.break_leg()
	p.survival.wounds.infect()
	await hold_key()
	await ticks(270)
	ok("and get up whole", p.player.health >= p.player.max_health - 0.1, p.player.health)
	ok("with wounds closed and the leg mended, but still bitten", not p.survival.wants_rest() and p.survival.wounds.bite > 0.0)
	p.survival.wounds.clear()
	await at_it(Vector3(3.2, 0.1, -9.2), scene(room.DRAWER.get_center()))
	ok("the drawer is the stash", safe.offered().contains("Stash"), safe.offered())
	await shoot("vb_drawer")
	door.open(p.player.global_position)
	await ticks(30)
	ok("an opened door has its bolts back", not room.bolted and safe.mine(1))
	put(Sites.wake_of(1))
	await ticks(40)
	ok("there is room to wake up", p.player.is_on_floor() and safe.is_inside(1) and here().distance_to(Sites.wake_of(1)) < 0.4, here() - Sites.wake_of(1))
	finished = true


func _dial(to: Array[int]) -> void:
	var way := -1.0
	for number in to:
		var gap := fposmod((number - safe.panel.stand) * way, 100.0)
		if gap < 4.0:
			gap += 100.0
		for k in int(roundf(gap)):
			safe.panel.roll(way)
		way = -way


func _check_tower() -> void:
	var room: Node3D = safe.rooms[2]
	put(inside(Vector3(0, 0.1, 0.6)))
	await ticks(200)
	ok("the cab carries a player", p.player.is_on_floor() and safe.is_inside(2), here() - Sites.frame_of(2).origin)
	var door: Door = room.door()
	ok("its door hangs", door != null and door._leaves.size() == 1)
	if door == null:
		return
	await shoot("t0_cab")
	await at_it(Vector3(0.1, 0.1, -1.3) + Vector3(0.1, 0, 0.1), scene(room.NOTE))
	ok("the note can be read", safe.offered().contains("Read Note"), safe.offered())
	await use()
	await shoot("t1_note")
	await use()
	await at_it(Vector3(1.4, 0.1, 0.5), scene(room.BOARD.get_center()))
	ok("so can the board", safe.offered().contains("Flight Board"), safe.offered())
	await use()
	await shoot("t2_board")
	await use()
	ok("and it goes away again", not safe.panel.is_open())
	var stayed: Array = room.flights.filter(func(row: Array) -> bool: return row[3] == "")
	stayed.sort_custom(func(a: Array, c: Array) -> bool: return a[2] > c[2])
	ok("the board gives one answer", room.flights.size() == 5 and stayed.size() == 2 and stayed[0][0] == room._answer and stayed[0][1] != stayed[1][1], room.flights)
	ok("for everybody", range(300).all(func(k: int) -> bool: return _day_is_fair("guest%d" % k)))
	await at_it(Vector3(0.0, 0.1, 1.8), room._on_leaf(room.LOCK))
	ok("the door asks for its key", safe.offered().contains("key"), safe.offered())
	await shoot("t3_no_key")
	for row: Array in [stayed[1], stayed[0]]:
		var spot: Vector3 = room.tin(int(row[1]) - 1)
		await at_it(spot + Vector3(-1.25, -1.0, 0.0), scene(spot))
		await ticks(120)
		await turn_to(scene(spot))
		await ticks(4)
		ok("the tin of hangar %d is locked" % row[1], safe.offered().contains("Padlock"), safe.offered())
		if row == stayed[0]:
			await shoot("t4_tin")
		await use()
		room._on_tried(999)
		ok("a wrong number does nothing", safe.panel.is_open())
		room._on_tried(row[0])
		await ticks(4)
		ok("its flight opens it", not safe.panel.is_open() and room.has_key == (row == stayed[0]))
	await at_it(Vector3(0.0, 0.1, 1.8), room._on_leaf(room.LOCK))
	await ticks(150)
	await turn_to(room._on_leaf(room.LOCK))
	await ticks(4)
	ok("now the door can be locked", safe.offered().contains("Lock the Door"), safe.offered())
	await hold_key()
	ok("and the tower is this player's", room.locked and safe.mine(2))
	await shoot("t5_locked")
	await at_it(Vector3(-0.9, 0.1, 0.8), scene(room.BED_AT + Vector3(0, 0.2, 0)))
	ok("they can sleep there", safe.offered().contains("Sleep"), safe.offered())
	await shoot("t6_bed")
	await at_it(Vector3(0.9, 0.1, 0.9), scene(room.STASH_AT + Vector3(0, 0.6, 0)))
	ok("the locker is the stash", safe.offered().contains("Stash"), safe.offered())
	await shoot("t7_locker")
	await at_it(Vector3(0.0, 0.1, 1.6), room._on_leaf(Vector3(0.4, 0.8, 0)))
	ok("the way out is never shut", p.no_fake.offered().contains("Open Door"), p.no_fake.offered())
	door.open(p.player.global_position)
	await ticks(50)
	ok("an opened door is unlocked", not room.locked and safe.mine(2))
	Input.action_press("move_forward")
	await turn_to(scene(Vector3(0, 1.5, 9)))
	await ticks(70)
	Input.action_release("move_forward")
	ok("and leads out onto the deck", (Sites.frame_of(2).affine_inverse() * here()).z > 3.5, Sites.frame_of(2).affine_inverse() * here())
	await at_it(Vector3(3.6, 0.1, 4.6), scene(Vector3(0, 1.4, 3.0)))
	await shoot("t8_outside")
	put(Sites.wake_of(2))
	await ticks(40)
	ok("there is room to wake up", p.player.is_on_floor() and safe.is_inside(2) and here().distance_to(Sites.wake_of(2)) < 0.4, here() - Sites.wake_of(2))
	finished = true


## Whether the board has the one answer for somebody else as well.
func _day_is_fair(who: String) -> bool:
	var was: String = safe.who
	safe.who = who
	var room: Node3D = safe.KINDS[&"tower"].new()
	room.setup(safe, 2, {})
	safe.who = was
	var stayed: Array = room.flights.filter(func(row: Array) -> bool: return row[3] == "")
	stayed.sort_custom(func(a: Array, c: Array) -> bool: return a[2] > c[2])
	var fair: bool = stayed.size() == 2 and stayed[0][0] == room._answer and stayed[0][2] > stayed[1][2] and stayed[0][1] != stayed[1][1]
	fair = fair and room.flights.all(func(row: Array) -> bool: return row[0] >= 100 and row[0] <= 999)
	room.free()
	return fair


func _check_light() -> void:
	var room: Node3D = safe.rooms[3]
	var flags: GDScript = room.Flags
	var drawn := {}
	for k in 26:
		drawn[str(flags.parts(char(65 + k)))] = true
	ok("every letter has a flag of its own", drawn.size() == 26)
	ok("no word needs a flag twice", room.WORDS.all(func(said: String) -> bool: return said.length() == 4 and range(4).all(func(k: int) -> bool: return said.find(said[k]) == k and said[k] >= "A" and said[k] <= "Z")))
	put(inside(Vector3(0, 0.3, 7.5)))
	await ticks(260)
	var door: Door = room.door()
	ok("the lighthouse has a door", door != null and door._leaves.size() == 1)
	if door == null:
		return
	await turn_to(scene(Vector3(0, 3.0, 4.9)))
	await shoot("l0_outside")
	await at_it(Vector3(0.1, 0.1, 6.3), door.to_global(Vector3(0, 1.1, 0)))
	ok("it opens from outside", p.no_fake.offered().contains("Open Door"), p.no_fake.offered())
	door.open(p.player.global_position)
	await ticks(50)
	Input.action_press("move_forward")
	await turn_to(scene(Vector3(0, 1.4, 0)))
	await ticks(75)
	Input.action_release("move_forward")
	ok("and lets somebody walk in", safe.is_inside(3) and (Sites.frame_of(3).affine_inverse() * here()).z < 3.2, Sites.frame_of(3).affine_inverse() * here())
	door.close()
	await ticks(50)
	put(inside(Vector3(0.9, 0.2, 1.4)))
	await ticks(20)
	ok("the floor carries them", p.player.is_on_floor() and safe.is_inside(3), here() - Sites.frame_of(3).origin)
	await turn_to(scene(Vector3(-1.5, 1.2, -2.0)))
	await shoot("l1_room")
	put(inside(Vector3(0.5, 0.2, -1.6)))
	await turn_to(scene(Vector3(0, 1.5, 4.5)))
	await ticks(20)
	await shoot("l2_to_door")
	await at_it(Vector3(0.9, 0.1, 1.9), scene(room.note().origin))
	ok("the note can be read", safe.offered().contains("Read Note"), safe.offered())
	await use()
	await shoot("l3_note")
	await use()
	await at_it(Vector3(-0.8, 0.1, 1.9), scene(room._bar.position))
	ok("the bar is chained", safe.offered().contains("Letter Lock"), safe.offered())
	await shoot("l4_bar")
	await use()
	ok("its lock has letters", safe.panel.is_open() and safe.panel.word() == "AAAA")
	await key("move_back")
	ok("they turn with the keys", safe.panel.word() == "ZAAA", safe.panel.word())
	await key("move_right")
	await key("move_right")
	await key("move_right")
	await key("move_right")
	await key("move_forward")
	ok("the last one too", safe.panel.word() == "ZAAB", safe.panel.word())
	await shoot("l5_lock")
	await use()
	ok("a wrong word does nothing", safe.panel.is_open() and not room.free)
	safe.panel.close()
	var card: Vector3 = room.card().origin
	var back: Vector3 = room.card().basis * Vector3(0, 0, -1)
	await at_it(card + back * 1.3 - Vector3(0, 1.4, 0), scene(card))
	await ticks(200)
	await turn_to(scene(card))
	await ticks(4)
	ok("the card is in the cottage", safe.offered().contains("Flag Card"), safe.offered())
	await shoot("l6_card")
	await use()
	await shoot("l7_flags")
	await use()
	var pole: Vector3 = room._hoist[1].position
	await at_it(pole + room.card().basis * Vector3(-2, 0, 9) * Vector3(1, 0, 1) - Vector3(0, 7.0, 0), scene(pole))
	await ticks(60)
	await turn_to(scene(pole))
	await shoot("l8_pole")
	await at_it(Vector3(-0.8, 0.1, 1.9), scene(room._bar.position))
	await ticks(200)
	await turn_to(scene(room._bar.position))
	await ticks(4)
	await use()
	for k in 4:
		safe.panel.letters[k] = room.word().unicode_at(k) - 65
	await use()
	ok("the word on the pole frees the bar", room.free and not safe.panel.is_open())
	await turn_to(scene(room._bar.position))
	await ticks(4)
	ok("now the door can be barred", safe.offered().contains("Bar the Door"), safe.offered())
	await hold_key()
	ok("and the lighthouse is this player's", room.barred and safe.mine(3))
	await at_it(Vector3(0.0, 0.1, 1.6), scene(Vector3(0, 1.2, 3.4)))
	await shoot("l9_barred")
	ok("the bar comes off again", safe.offered().contains("Lift the Bar"), safe.offered())
	await at_it(Vector3(-1.1, 0.1, -0.3), scene(room.BED_AT + Vector3(0, 0.4, 0)))
	ok("they can sleep there", safe.offered().contains("Sleep"), safe.offered())
	await at_it(Vector3(0.9, 0.1, -1.1), scene(room.CHEST_AT + Vector3(0, 0.4, 0)))
	ok("the chest is the stash", safe.offered().contains("Stash"), safe.offered())
	await shoot("m0_chest")
	door.open(p.player.global_position)
	await ticks(50)
	ok("an opened door is unbarred", not room.barred and safe.mine(3))
	put(Sites.wake_of(3))
	await ticks(40)
	ok("there is room to wake up", p.player.is_on_floor() and safe.is_inside(3) and here().distance_to(Sites.wake_of(3)) < 0.4, here() - Sites.wake_of(3))
	finished = true


func key(action: String) -> void:
	await ticks(2)
	Input.action_press(action)
	await ticks(2)
	Input.action_release(action)
	await ticks(4)

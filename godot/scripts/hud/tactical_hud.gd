extends CanvasLayer
## The player's own part of the HUD: the corner with the gun, rounds and health, the number keys
## and the wheel that choose what is held, and the Tab / I backpack.

const Beat := preload("res://scripts/beat.gd")
const Glass := preload("res://scripts/hud/glass.gd")
const Bag := preload("res://scripts/hud/tactical_bag.gd")
const CornerHud := preload("res://scripts/hud/corner_hud.gd")
const Sheet := preload("res://scripts/hud/backpack_sheet.gd")
const DogCard := preload("res://scripts/hud/dog_card.gd")
const POINTER := &"pointer_panels"
const LOOK_EVERY := 0.1
const Wheel := preload("res://scripts/hud/gadget_wheel.gd")

var _beat := Beat.new(1.0 / 60.0)
var bag: Bag
var world: Node
var player: Node
var corner: CornerHud
var sheet: Sheet
var dogs: DogCard

var _core_btn: Button
var _paint := ""
var _hands := ""  # What is held and what is left in it.
var _look_wait := 0.0
var _owed := 0.0  # Time the corner has not been told of yet.
var _open_nodes := 0
## A key of a weapon slot, or Y, that is down: [slot or -1, its key, its button, its device, whether a tap still has to act].
var _press: Array = []
var _pressed_for := 0.0


func setup(host: Node) -> void:
	world = host
	player = host.get("player")
	name = "TacticalHud"
	layer = 11
	bag = Bag.new()
	var box: Variant = null
	if host.get("logistics"):
		box = host.logistics.pack
	bag.setup(host, player, box)
	if player:
		player.set_meta("tactical_hotbar", true)
	_open_nodes = _count_nodes()


func _ready() -> void:
	corner = CornerHud.new()
	corner.setup(world, player, bag)
	add_child(corner)
	sheet = Sheet.new()
	sheet.setup(world, player, bag)
	sheet.closed.connect(_close_pack)
	dogs = DogCard.new()
	dogs.setup(world)
	add_child(sheet)
	add_child(dogs)  # Over it, since the sheet takes every click.
	_core_btn = sheet.core_btn
	_core_btn.pressed.connect(_place_core)
	_hide_old_hud()
	_open_nodes = _count_nodes()
	get_viewport().size_changed.connect(_fit)
	Settings.changed.connect(_fit)
	_fit()
	_refresh(true)


func is_open() -> bool:
	return bag != null and bag.open


func node_count() -> int:
	return _count_nodes()


func closed_node_count() -> int:
	return _open_nodes


func _fit() -> void:
	corner.fit()
	sheet.fit()


func _process(delta: float) -> void:
	var hide := player == null or Boot.map_open or bool(player.get("dying")) and not bool(player.get("last_stand")) \
			or bool(player.get("chat_controls_locked")) and not dogs.typing() or bool(player.get("match_controls_locked"))
	visible = not hide
	if hide:
		_press = []
		if bag.open:
			_close_pack()
		return
	_tick_press(delta)
	_owed += delta
	delta = _beat.due(delta)
	if delta <= 0.0:
		# What glides does so in every frame, or it would stutter on a fast screen.
		if corner.moving():
			_tick_corner()
		return
	# What is in the hands shows at once. The rest is only looked over a few times a second.
	_look_wait -= delta
	var hands := "%s %s %d" % [player.get("weapon"), player.ammo_text() if player.has_method("ammo_text") else "", bag.active]
	if hands != _hands or _look_wait <= 0.0:
		_hands = hands
		_look_wait = LOOK_EVERY
		_refresh(false)
	_tick_corner()
	dogs.present(bag.open, delta)


func _tick_corner() -> void:
	corner.tick(_owed, bag.open or _driving())
	_owed = 0.0


## How high what stands on top of the corner has to be, at the normal size. At the wheel the speed is there.
func reach() -> float:
	return CornerHud.TALL if _driving() else corner.reach()


## The driver has the corner for the speed.
func _driving() -> bool:
	return is_instance_valid(player.get("ride_vehicle")) or is_instance_valid(player.get("gun_post")) or world != null and world.has_method("_riding") and world._riding()


func _refresh(force: bool) -> void:
	var view := bag.hotbar_view()
	var wallet: Variant = world.get("trading") if world else null
	var key := "%s %s %s %s %s %s" % [bag.active, view, bag.tiles if bag.open else [], bag.room(), bag.hardware(), wallet.get("scrap") if wallet else 0]
	if not force and key == _paint:
		return
	_paint = key
	corner.show_slots(view)
	if bag.open:
		sheet.refresh()


func _input(event: InputEvent) -> void:
	if player == null or Boot.map_open or Settings.menu_open():
		return
	if world and world.get("hud") and world.hud.has_method("paused") and world.hud.paused():
		return
	if dogs.take_key(event):
		return
	if _emote_open():
		return
	if player.overlay_locked and not bag.open:
		return  # Another menu, such as a market stall, has the keys.
	if _keys_elsewhere():
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode in [KEY_TAB, KEY_I] or event.is_action_pressed("inventory_toggle"):
			_toggle_pack()
			get_viewport().set_input_as_handled()
			return
		if bag.open and (event.physical_keycode == KEY_ESCAPE or event.is_action_pressed("ui_cancel")):
			_close_pack()
			get_viewport().set_input_as_handled()
			return
		if bag.open:
			if sheet.take_key(event):
				get_viewport().set_input_as_handled()
			return
		if is_instance_valid(player.get("ride_vehicle")):
			return  # A passenger's numbers are the seats.
		for i in Bag.SLOTS:
			if event.is_action_pressed("hotbar_%d" % (i + 1)) or event.physical_keycode == KEY_1 + i:
				_weapon_key(i, event.physical_keycode)
				get_viewport().set_input_as_handled()
				return
	if bag.open:
		if event is InputEventKey and event.echo or event is InputEventJoypadButton or event is InputEventJoypadMotion:
			sheet.take_key(event)
			get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("weapon_next") and event is InputEventJoypadButton and not bag.spares().is_empty():
		_press = [-1, KEY_NONE, event.button_index, event.device, true]
		_pressed_for = 0.0
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("weapon_next"):
		bag.cycle(1)
		corner.wake_keys()
		_refresh(true)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("weapon_prev"):
		bag.cycle(-1)
		corner.wake_keys()
		_refresh(true)
		get_viewport().set_input_as_handled()


## 1, 2 and 3 bring up their weapon at once. Pressed again they bring up the next of its kind, and
## held they show every weapon there is.
func _weapon_key(slot: int, key: Key) -> void:
	if slot > 2 or bag.spares().is_empty():
		choose(slot)
		return
	var there: bool = bag.active == slot and String(player.get("weapon")) == [bag.primary, bag.secondary, bag.melee][slot]
	if not there:
		choose(slot)
	_press = [slot, key, -1, 0, there]
	_pressed_for = 0.0


func _tick_press(delta: float) -> void:
	if _press.is_empty():
		return
	var down: bool = Input.is_physical_key_pressed(_press[1]) if _press[2] < 0 else Input.is_joy_button_pressed(_press[3], _press[2])
	_pressed_for += delta
	if down and _pressed_for < Wheel.HOLD:
		return
	var was := _press
	_press = []
	if bag.open or player.overlay_locked or _keys_elsewhere():
		return
	if down:
		var wheel := Wheel.of(world)
		if wheel:
			wheel.open(was[1], was[2], was[3], true)
	elif was[4]:
		if was[0] < 0:
			bag.cycle(1)
		else:
			bag.turn(was[0])
		corner.wake_keys()
		_refresh(true)


## A number key. While the corner offers to heal, its key does so at once.
func choose(slot: int) -> void:
	# Pressed again, the slot uses one by itself.
	var heals: bool = slot == 3 and bag.active != 3 and corner.offers_heal()
	bag.select(slot)
	if heals:
		bag.equip(bag._find_id(Bag.HEAL_IDS))
	corner.wake_keys()
	_refresh(true)


## Whoever types in the chat or lies bleeding changes nothing. The recon drone has the wheel for its zoom, a driver the numbers for the seats, and an open
## dashboard the wheel for its list. The backpack stays shut for as long.
func _keys_elsewhere() -> bool:
	if bag.open:
		return false
	if player.dying or player.chat_controls_locked:
		return true
	var gear: Node = world.get_node_or_null(^"AerialGear") if world else null
	if gear and gear.piloting():
		return true
	var ride: Variant = player.get("ride_vehicle")
	if not is_instance_valid(ride):
		return world != null and world.has_method("_riding") and world._riding()
	var dash: Variant = ride.get("hud")
	return is_instance_valid(dash) and dash.get("is_open") == true


func _toggle_pack() -> void:
	if bag.open:
		_close_pack()
	else:
		_open_pack()


func _open_pack() -> void:
	if player and player.get("in_match") == true:
		return  # Nothing changes hands in the middle of a match.
	bag.open = true
	bag.sync()
	var bases: Variant = world.get("player_bases") if world else null
	_core_btn.visible = is_instance_valid(bases)
	if _core_btn.visible:
		_core_btn.text = Glass.calm(bases.place_words())
	add_to_group(POINTER)
	if player:
		player.overlay_locked = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	sheet.open()
	_refresh(true)


func _close_pack() -> void:
	bag.close()
	sheet.shut()
	if is_in_group(POINTER):
		remove_from_group(POINTER)
	if player:
		player.overlay_locked = false
	if not Boot.map_open:
		Input.mouse_mode = Boot.gameplay_mouse_mode()
	_refresh(true)


func _place_core() -> void:
	_close_pack()
	world.player_bases.start_placing()


func _emote_open() -> bool:
	if world == null:
		return false
	var emotes: Variant = world.get("emotes")
	if emotes == null:
		emotes = world.get("player_emotes")
	return emotes != null and bool(emotes.get("wheel_open"))


func _hide_old_hud() -> void:
	if world == null:
		return
	for group_name in ["_hud_left", "_hud_right"]:
		var group: Variant = world.get(group_name)
		if group is CanvasItem:
			group.visible = false
	for child in world.find_children("*", "Control", true, false):
		var script: Script = child.get_script()
		if script and String(script.resource_path).ends_with("stamina_bar.gd"):
			child.visible = false
			child.set_process(false)


func _count_nodes() -> int:
	return get_tree().get_node_count() if is_inside_tree() else 0

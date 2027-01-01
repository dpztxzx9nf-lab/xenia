extends CanvasLayer
## Work on the vehicle that stands on a garage pad. On the left are the places on it for a part and what
## there is to put there: on the shelf of the garage, in the trunk of the vehicle, or made from scrap.
## The view goes round the vehicle, so that one sees what every part does to it.

const Parts := preload("res://scripts/vehicle_gear/car_parts.gd")
const Glass := preload("res://scripts/hud/glass.gd")
const Sheet := preload("res://scripts/hud/sheet.gd")
const Prefs := preload("res://scripts/hud_preferences.gd")

const SHELF := "shelf"
const WIDE := 620.0
const FROM_LEFT := 56.0
const SLOTS_WIDE := 196.0
const REACH := 12.0  # Further from the vehicle than this, they have left.
const GOES := 5.0  # How fast the view gets to where it is going.
const FOV := 48.0
const OPTION_TALL := 84.0
## Where one looks at each place from: how far round to the right of its nose, how high, how near.
const VIEWS := {
	"front": Vector3(0.62, 0.22, 0.80), "armor": Vector3(1.35, 0.18, 0.86), "roof": Vector3(1.05, 0.50, 0.95), "tank": Vector3(2.45, 0.30, 0.86),
	"engine": Vector3(0.50, 0.42, 0.78), "tires": Vector3(1.05, 0.08, 0.72), "exhaust": Vector3(2.60, 0.10, 0.74), "shelf": Vector3(0.80, 0.30, 1.0),
}

## And at what of it, as a share of the way from its middle to its nose.
const LOOKS := {"front": 0.75, "engine": 0.55, "tank": -0.5, "exhaust": -0.6}

var craft: Node3D
var spot := ""  # The place that is shown, or SHELF.
var eye: Camera3D

var _world: Node
var _player: CharacterBody3D
var _open := false
var _was_mouse := Input.MOUSE_MODE_CAPTURED
var _panel: PanelContainer
var _title: Label
var _purse: Label
var _slots: VBoxContainer
var _options: VBoxContainer
var _lamp: OmniLight3D
var _yaw := 0.0
var _high := 0.3
var _near := 1.0
var _ahead := 0.0
var _to := Vector3.ZERO


func setup(world: Node, player: CharacterBody3D) -> void:
	name = "GarageScreen"
	layer = 12
	visible = false
	_world = world
	_player = player


func _ready() -> void:
	# What nobody else handles turns the view.
	var back := Control.new()
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	back.gui_input.connect(_turned)
	add_child(back)
	_panel = PanelContainer.new()
	_panel.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	_panel.offset_left = FROM_LEFT
	_panel.offset_right = FROM_LEFT + WIDE
	_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	add_child(_panel)
	Sheet.frost(_panel)
	_panel.resized.connect(func() -> void: _panel.pivot_offset = Vector2(0.0, _panel.size.y * 0.5))
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 16)
	_panel.add_child(stack)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 14)
	stack.add_child(top)
	_title = Sheet.words("", 26, Glass.INK, 700)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_title)
	_purse = Sheet.words("", 16, Glass.SOFT)
	_purse.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(_purse)
	var shut := Sheet.button("Close", close)
	shut.set_meta(&"spot", "close")
	shut.custom_minimum_size.y = 38.0
	top.add_child(shut)
	var halves := HBoxContainer.new()
	halves.add_theme_constant_override("separation", 18)
	stack.add_child(halves)
	_slots = VBoxContainer.new()
	_slots.custom_minimum_size.x = SLOTS_WIDE
	_slots.add_theme_constant_override("separation", 6)
	halves.add_child(_slots)
	_options = VBoxContainer.new()
	_options.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_options.add_theme_constant_override("separation", 10)
	halves.add_child(_options)
	_world.fittings.changed.connect(refresh)


func is_open() -> bool:
	return _open


func open(what: Node3D) -> void:
	if _open or what == null or _world.fittings.vehicle_id(what) == "":
		return
	craft = what
	_open = true
	visible = true
	_was_mouse = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_player.overlay_locked = true
	_own_eye(true)
	show_spot(Parts.slots_of(_kind())[0])
	_near = _to.z
	_high = _to.y
	_yaw = _to.x
	_place(1.0)
	_focus(spot)


func close() -> void:
	if not _open:
		return
	_open = false
	visible = false
	_own_eye(false)
	if is_instance_valid(_player):
		_player.overlay_locked = false
	Input.mouse_mode = _was_mouse


func _exit_tree() -> void:
	close()


func _kind() -> String:
	return _world.fittings.kind_of(_world.fittings.vehicle_id(craft))


# The view

func _own_eye(on: bool) -> void:
	var rig: Variant = _player.get("camera_rig") if is_instance_valid(_player) else null
	if not is_instance_valid(rig):
		return
	rig.visible = not on
	if on:
		eye = Camera3D.new()
		eye.top_level = true
		eye.near = 0.05
		eye.far = rig.camera.far
		eye.fov = FOV
		eye.cull_mask = rig.camera.cull_mask
		eye.environment = rig.camera.environment
		eye.attributes = rig.camera.attributes
		_player.add_child(eye)
		_lamp = OmniLight3D.new()
		_lamp.omni_range = 11.0
		_lamp.light_color = Color("FFE9CC")
		_lamp.position = Vector3(1.2, 0.9, 0.0)
		eye.add_child(_lamp)
		eye.make_current()
		return
	if rig.is_inside_tree():
		rig.camera.make_current()
	if is_instance_valid(eye):
		eye.queue_free()
	eye = null


func _turned(event: InputEvent) -> void:
	if event is InputEventMouseMotion and event.button_mask & (MOUSE_BUTTON_MASK_LEFT | MOUSE_BUTTON_MASK_RIGHT) != 0:
		turn(event.relative * 0.006)
	elif event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		_to.z = clampf(_to.z + (0.08 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -0.08), 0.6, 1.5)


func turn(by: Vector2) -> void:
	_to.x += by.x
	_to.y = clampf(_to.y + by.y, 0.02, 1.1)


func _process(delta: float) -> void:
	if not _open:
		return
	if not is_instance_valid(craft) or Boot.map_open or _player.dying or _player.in_match or craft.global_position.distance_to(_player.global_position) > REACH \
			or craft.velocity.length() > 1.0 or craft.has_method("occupant") and craft.occupant(0) != null:
		close()
		return
	turn(Vector2(Input.get_axis("pad_look_left", "pad_look_right"), Input.get_axis("pad_look_up", "pad_look_down")) * delta * 2.4)
	_place(1.0 - exp(-delta * GOES))


func _place(share: float) -> void:
	if eye == null:
		return
	_yaw = lerp_angle(_yaw, _to.x, share)
	_high = lerpf(_high, _to.y, share)
	_near = lerpf(_near, _to.z, share)
	var up: Vector3 = craft.global_basis.y.normalized()
	_ahead = lerpf(_ahead, LOOKS.get(spot, 0.0), share)
	var middle := _middle(_ahead)
	var way := _way(_yaw, _high)
	var wanted := _far(_near)
	# In a narrow garage the view opens wider instead of losing the vehicle.
	var far := _room(way, wanted, middle)
	eye.fov = clampf(rad_to_deg(atan(tan(deg_to_rad(FOV * 0.5)) * wanted / far)) * 2.0, FOV, 74.0)
	eye.global_position = middle + way * far
	eye.look_at(middle, up)
	# The sheet covers the left, so the vehicle stands to the right of the middle.
	eye.h_offset = -wanted * 0.24
	_lamp.light_energy = lerpf(0.9, 2.2, clampf(WorldStimuli.darkness, 0.0, 1.0))


func _far(near: float) -> float:
	return (_long() * 1.75 + 2.0) * near


func _long() -> float:
	return 2.3 if craft.get("profile") is not Dictionary else float(craft.profile["nose"])


func _middle(ahead: float) -> Vector3:
	return craft.global_position + craft.global_basis.y.normalized() * 0.75 - craft.global_basis.z.normalized() * _long() * ahead


## From the vehicle to an eye this far round from its nose and this high.
func _way(yaw: float, high: float) -> Vector3:
	var up: Vector3 = craft.global_basis.y.normalized()
	return (-craft.global_basis.z.normalized()).rotated(up, -yaw) * cos(high) + up * sin(high)


## How far off an eye can be that way before a wall is behind it.
func _room(way: Vector3, wanted: float, middle: Vector3) -> float:
	var ray := PhysicsRayQueryParameters3D.create(middle, middle + way * (wanted + 0.3), 1, [craft.get_rid(), _player.get_rid()])
	var hit := craft.get_world_3d().direct_space_state.intersect_ray(ray)
	return wanted if hit.is_empty() else maxf(middle.distance_to(hit["position"]) - 0.3, 0.6)


# What is on the sheet

func show_spot(slot: String) -> void:
	spot = slot
	_to = VIEWS[slot]
	# From the side that is nearest to where one looks from already, unless a wall is in the way there.
	var side := -1.0 if wrapf(_yaw, -PI, PI) < 0.0 else 1.0
	var most := -1.0
	var wanted := _far(_to.z)
	var middle := _middle(LOOKS.get(slot, 0.0))
	for round: float in [_to.x, _to.x + 0.35, _to.x - 0.35, _to.x + 0.7, _to.x - 0.7, _to.x + 1.0]:
		for turned: float in [side, -side]:
			var far := _room(_way(round * turned, _to.y), wanted, middle)
			if far > most + 0.4:
				most = far
				_to.x = round * turned
				if far > wanted * 0.95:
					refresh()
					return
	refresh()


func refresh() -> void:
	if not _open:
		return
	_panel.scale = Vector2.ONE * Prefs.hud_scale()
	var fit: Node = _world.fittings
	var id: String = fit.vehicle_id(craft)
	var build: int = fit.build_of(id)
	_title.text = craft.class_title()
	_purse.text = "%d scrap" % scrap()
	var focused := _focused()
	for list: Node in [_slots, _options]:
		for old in list.get_children():
			list.remove_child(old)
			old.queue_free()
	for slot in Parts.slots_of(_kind()):
		var on := Parts.at(build, slot)
		_slot_row(slot, Parts.SLOT_NAMES[slot], Parts.label_of(on) if on != "" else "Stock", on != "")
	_slot_row(SHELF, "Shelf", "%d spare part%s" % [fit.shelf.size(), "" if fit.shelf.size() == 1 else "s"] if not fit.shelf.is_empty() else "Empty", false)
	if spot == SHELF:
		_list_shelf()
	else:
		for part: String in Parts.choices_of(spot, _kind()):
			_option(part, build)
	_focus(focused)


func scrap() -> int:
	var trade: Variant = _world.get("trading")
	return trade.within_reach().y if is_instance_valid(trade) else 0


func _slot_row(slot: String, title: String, what: String, filled: bool) -> void:
	var row := Sheet.button("", func() -> void: show_spot(slot))
	row.custom_minimum_size = Vector2(SLOTS_WIDE, 46.0)
	row.set_meta(&"spot", slot)
	Sheet.dress(row, slot == spot)
	# A controller goes through them, and the view goes along.
	row.focus_entered.connect(func() -> void:
		if slot != spot and Controller.in_hand():
			show_spot.call_deferred(slot))
	var words := VBoxContainer.new()
	words.set_anchors_preset(Control.PRESET_FULL_RECT)
	words.offset_left = 14.0
	words.offset_right = -10.0
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.add_theme_constant_override("separation", -3)
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(words)
	words.add_child(Sheet.words(title, 13, Glass.SOFT, 500))
	words.add_child(Sheet.words(what, 16, Glass.INK if filled else Color(1, 1, 1, 0.55)))
	_slots.add_child(row)


func _option(part: String, build: int) -> void:
	var fit: Node = _world.fittings
	var on := Parts.at(build, Parts.slot_of(part)) == part
	var line := _card(part, on)
	var trunk: int = craft.trunk.find(Parts.ITEM + part)
	var cost := price_of(part)
	if on:
		var why: String = fit.why_keep(craft, Parts.slot_of(part))
		_act(line, "Take off" if why == "" else why, why == "", take_off.bind(Parts.slot_of(part)), part, false)
	elif part in fit.shelf or trunk >= 0:
		var why: String = fit.why_not(craft, part, part not in fit.shelf)
		_act(line, "Bolt on" if why == "" else why, why == "", bolt_on.bind(part), part, true)
	elif cost > 0:
		_act(line, "Make  %d scrap" % cost, scrap() >= cost, make.bind(part), part, true)
	else:
		var found := Sheet.words("Not found yet", 14, Color(1, 1, 1, 0.5), 500)
		found.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		line.add_child(found)


func _list_shelf() -> void:
	var fit: Node = _world.fittings
	if fit.shelf.is_empty():
		var none := Sheet.words("Parts turn up in wrecks by the road. Carry one here, or bring it in a trunk.", 15, Glass.SOFT, 500)
		none.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_options.add_child(none)
		return
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.y = (OPTION_TALL + 10.0) * minf(fit.shelf.size(), 4.0)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	_options.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 10)
	scroll.add_child(list)
	var said: Array[String] = []
	for part: String in fit.shelf:
		if part not in said:
			said.append(part)
			var line := _card(part, false, list, fit.shelf.count(part))
			_act(line, "Carry", _world.part_carrier.hands_free(), carry.bind(part), part, false)


func _card(part: String, on: bool, into: Control = _options, many := 1) -> HBoxContainer:
	var card := PanelContainer.new()
	card.custom_minimum_size.y = OPTION_TALL
	card.add_theme_stylebox_override("panel", Glass.pane(Glass.CELL_ON if on else Glass.CELL, 14, Vector2(14, 10)))
	into.add_child(card)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 12)
	card.add_child(line)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.add_theme_constant_override("separation", 1)
	line.add_child(words)
	words.add_child(Sheet.words(Parts.label_of(part) + ("" if many < 2 else "  ×%d" % many), 17))
	for good in Parts.good_of(part):
		words.add_child(Sheet.words(good, 14, Glass.SOFT, 500))
	return line


func _act(line: HBoxContainer, said: String, can: bool, deed: Callable, part: String, main: bool) -> void:
	# After this frame, because it writes the list that the button is in.
	var button := Sheet.button(said, func() -> void: deed.call_deferred())
	button.set_meta(&"spot", "do_" + part)
	button.disabled = not can
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.custom_minimum_size = Vector2(112.0, 40.0)
	if main and can:
		Sheet.main(button)
	line.add_child(button)


func _focused() -> String:
	var held := get_viewport().gui_get_focus_owner()
	return String(held.get_meta(&"spot", "")) if held and is_ancestor_of(held) else ""


func _focus(wanted: String) -> void:
	if wanted == "":
		return
	var other: Button = null
	for button: Button in _panel.find_children("*", "Button", true, false):
		if button.is_queued_for_deletion():
			continue
		var is_it := String(button.get_meta(&"spot", ""))
		if is_it == wanted and not button.disabled:
			button.grab_focus()
			return
		if is_it == spot:
			other = button
	if other:
		other.grab_focus()


# What the buttons do

func price_of(part: String) -> int:
	var cost := int(Parts.PARTS[part]["scrap"])
	return SkillTrees.scaled_cost(cost) if cost > 0 else 0


## From the shelf, or else out of the trunk.
func bolt_on(part: String) -> bool:
	var fit: Node = _world.fittings
	if fit.why_not(craft, part, part not in fit.shelf) != "":
		return false
	if part in fit.shelf:
		fit.shelf.erase(part)
	else:
		if craft.trunk.take(craft.trunk.find(Parts.ITEM + part)).is_empty():
			return false
		_world.logistics._changed()
	fit.bolt_on(craft, part)
	return true


func make(part: String) -> bool:
	var fit: Node = _world.fittings
	var trade: Variant = _world.get("trading")
	if fit.why_not(craft, part) != "" or price_of(part) <= 0 or not is_instance_valid(trade) or not trade.spend_scrap(price_of(part)):
		return false
	fit.bolt_on(craft, part)
	return true


func take_off(slot: String) -> void:
	_world.fittings.take_off(craft, slot)


func carry(part: String) -> void:
	if _world.part_carrier.hands_free() and _world.fittings.take_down(part):
		close()
		_world.part_carrier.take(part)


func _input(event: InputEvent) -> void:
	if _open and (event.is_action_pressed("ui_cancel") or event.is_action_pressed("pad_back")):
		close()
		get_viewport().set_input_as_handled()

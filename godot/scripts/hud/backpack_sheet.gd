extends Control
## The backpack: one sheet of dark glass on the right, with the world and the player still in view
## beside it. Money first, then what is in the hands, what the number keys use, and the pack.
##
## It is drawn by one control and works on a list of cells. The pointer or the stick chooses one,
## and a card beside the sheet says in words what it is and whether it is better than what is held.

signal closed

const Glass := preload("res://scripts/hud/glass.gd")
const Bag := preload("res://scripts/hud/tactical_bag.gd")
const Rarity := preload("res://scripts/world_gen/loot_rarity.gd")
const Prefs := preload("res://scripts/hud_preferences.gd")
const Logistics := preload("res://scripts/vehicles/vehicle_logistics.gd")
const Materials := preload("res://scripts/trade/materials.gd")

const WIDE := 542.0
const PAD := 25.0
const GAP := 8.0
const ACROSS := 6
const MARGIN := 38.0
const HANDS := 94.0
const QUICK := 74.0
const CELL := 66.0
const SPARE := 50.0  # A weapon that is carried but in none of the slots.
const LEAST_SPARE := 36.0  # With a great many of them the whole sheet gets smaller instead.
const MONEY := 78.0
const PART := 18.0  # Between the parts of the sheet.
const HEAD := 25.0
const DRAG_FROM := 9.0
const CARD := 330.0
const STICK := 0.55
const BOTTLE := "part_bottle"

enum Kind { HAND, QUICK, PACK, SPARE }

const ABOUT := {
	"medkit": "Gives back health", "armor": "Adds armor", "fuel_can": "Fills the tank of a vehicle",
	"repair_kit": "Mends a vehicle", "barricade": "Blocks a door or a path", "roadblock": "Stops vehicles",
	"road_flare": "Light that draws the infected", 	"salvage": "Break it up for building materials", "steel": "Break it up for building materials",
	"ingot": "Break it up for building materials", "marine_part": "Break it up for building materials", "parcel": "For the stall that the bounty names", "medicine": "Insulin and antibiotics, for the hospital in Kelp Bay", "keepsake": "A ring and a tape, for Ada on the Marguerite", "envelopes": "Forty-one of them, for the board in Main Town", "horn_reed": "For the horn beside Kelp Bay Light", "marble": "One marble. It is not yours to open",
	"book_guns": "How to tune a gun past its limits", "book_cars": "How to keep a wrecked engine turning", "book_locks": "How a lock feels from the inside",
	"lockpick": "Opens padlocks and safes without a sound",
	"grapple": "Pulls you up to what the hook holds", "drone": "Flies ahead and marks what it sees", "drone_wreck": "Building materials make it fly again", "handset": "Music, weather, distress calls and your squad",
	"fishing_rod": "For anywhere there is water", "parachute": "Opens when you fall a long way", "siege_kit": "Planks, steel, breaching charges and cameras", "noisemaker": "Draws the infected to where it lands",
	"dog_tags": "Adair, Thomas. For Wren, at the farm", "vet_kit": "For Wren, at the farm north of Main Town", "headset": "It was Henry Okafor's. For Ada",
	"town_corn": "From the Hales, for the church in Silver Gulch", "town_fish": "From the crew in Gull Cove, for the Hales. It keeps for half an hour", "town_water": "From the church in Silver Gulch, for the crew in Gull Cove",
	"painkillers": "No limp and a steady hand for three minutes. They mend nothing", "adrenaline": "Runs you hard for 20 seconds, and then you are worn out",
	"duct_tape": "Holds a flat tire, a leaking tank or a cracked plate", "poncho": "Smear it over a dead infected and the others walk past. Rain or a shot ends it",
	"nails": "For a nail bat", "pipe": "For a pipe shotgun", "soda_bottle": "For a silencer that lasts a few shots",
	"banknotes": "Nobody takes them any more. A wad lights a fire where you stand",
	"bundle": "A magazine and a bandage, for you or for a supply shelf",
	"molotov": "Burns a patch of ground", "frag": "Blows up after a moment", "c4": "Sticks, and goes off when you say",
	"tripwire": "Lights up when something walks into it", "smoke": "Nobody sees through the cloud, for 20 seconds",
}
const MAKES := {"armor": "Three of them patch your armor", "rounds": "Three of them make a magazine", "special": "Three of them make a handful of special rounds"}
const USES := {"book_guns": "Read", "book_cars": "Read", "book_locks": "Read", "weapon": "Equip", "ammo": "Load", "medkit": "Use", "armor": "Wear", "bundle": "Unpack", "barricade": "Place", "roadblock": "Place", "ingot": "Break up", "marine_part": "Break up", "salvage": "Break up", "steel": "Break up",
	"drone": "Launch", "drone_wreck": "Mend", "handset": "Switch on or off", "fishing_rod": "Take out", "siege_kit": "Take out", "road_flare": "Throw", "noisemaker": "Throw",
	"painkillers": "Take", "adrenaline": "Inject", "duct_tape": "Tape up", "poncho": "Cover in blood", "banknotes": "Light a fire",
	"town_corn": "Open it yourself", "town_fish": "Open it yourself", "town_water": "Open it yourself"}
const GEAR: Array[String] = ["drone", "drone_wreck", "handset", "fishing_rod", "siege_kit", "road_flare", "noisemaker"]

var world: Node
var player: Node
var bag: Bag
var core_btn := Button.new()

var at := 0  # The chosen cell.
var _cells: Array[Dictionary] = []  # {"kind", "index", "box"}
var _spares: Array[String] = []
var _view: Array[Dictionary] = []
var _back := ColorRect.new()
var _card_back := ColorRect.new()
var _face := Control.new()
var _shade := TextureRect.new()
var _tall := 0.0
var _food_y := 0.0
var _slide := 0.0
var _grab := -1  # The pack cell the button went down on.
var _grab_at := Vector2.ZERO
var _dragging := false
var _pointer := Vector2.ZERO
var _pad := false
var _stick_free := true


func setup(host: Node, body: Node, pack: Bag) -> void:
	world = host
	player = body
	bag = pack
	name = "Backpack"
	visible = false
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	var fall := Gradient.new()
	fall.colors = PackedColorArray([Color(0.03, 0.024, 0.047, 0.0), Color(0.03, 0.024, 0.047, 0.5)])
	var ramp := GradientTexture2D.new()
	ramp.gradient = fall
	ramp.width = 128
	ramp.height = 4
	_shade.texture = ramp
	_shade.stretch_mode = TextureRect.STRETCH_SCALE
	_shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_shade.mouse_filter = MOUSE_FILTER_IGNORE
	_shade.set_anchors_preset(PRESET_FULL_RECT)
	_shade.anchor_left = 0.35
	add_child(_shade)
	_back.material = Glass.frost(Glass.SHEET, 30.0)
	_card_back.material = Glass.frost(Glass.PANE, 22.0)
	for plate: ColorRect in [_back, _card_back]:
		plate.mouse_filter = MOUSE_FILTER_IGNORE
		add_child(plate)
	_face.mouse_filter = MOUSE_FILTER_IGNORE
	_face.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_face.set_anchors_preset(PRESET_FULL_RECT)
	_face.draw.connect(_draw_face)
	add_child(_face)
	core_btn.focus_mode = FOCUS_NONE
	core_btn.add_theme_font_size_override("font_size", 17)
	for state: String in ["normal", "hover", "pressed"]:
		core_btn.add_theme_stylebox_override(state, Glass.pane(Glass.CELL_ON if state == "normal" else Color(1, 1, 1, 0.3), 14, Vector2(14, 4)))
	add_child(core_btn)


func open() -> void:
	visible = true
	_slide = 0.0 if not Prefs.reduced_flashes() else 1.0
	_grab = -1
	_dragging = false
	refresh()
	at = _first_filled()
	fit()


func shut() -> void:
	visible = false
	_grab = -1
	_dragging = false


## What is in the slots and the pack may have changed.
func refresh() -> void:
	_view = bag.hotbar_view()
	var was := _tall
	_lay_cells()
	if visible and _tall != was:
		_place()  # A row more or less.
	_face.queue_redraw()


func fit() -> void:
	_lay_cells()
	_place()


func _first_filled() -> int:
	for i in _cells.size():
		if _cells[i]["kind"] == Kind.PACK and not _item(i).is_empty():
			return i
	return 0


func _size_now() -> float:
	return minf(Prefs.hud_scale(), (size.y - 24.0) / maxf(_tall, 1.0)) if size.y > 0.0 else 1.0


func _lay_cells() -> void:
	_cells.clear()
	var inner := WIDE - PAD * 2.0
	var y := PAD + MONEY + PART + HEAD
	var half := (inner - GAP * 2.0) / 4.0
	var x := PAD
	for i in 3:
		var wide := half * 2.0 if i == 0 else half
		_cells.append({"kind": Kind.HAND, "index": i, "box": Rect2(x, y, wide, HANDS)})
		x += wide + GAP
	y += HANDS
	_spares = bag.spares()
	var others: Array[Dictionary] = []
	if not _spares.is_empty():
		y += GAP
		var per := ACROSS if _spares.size() <= ACROSS * 3 else 9
		var lines := ceili(_spares.size() / float(per))
		var wide := (inner - GAP * (per - 1)) / per
		var high := clampf((3.0 * SPARE + 2.0 * GAP + GAP) / lines - GAP, LEAST_SPARE, SPARE)
		for i in _spares.size():
			others.append({"kind": Kind.SPARE, "index": i, "box": Rect2(PAD + i % per * (wide + GAP), y + i / per * (high + GAP), wide, high)})
		y += lines * (high + GAP) - GAP
	y += PART + HEAD
	var quick := (inner - GAP * 3.0) / 4.0
	for i in 3:
		_cells.append({"kind": Kind.QUICK, "index": 3 + i, "box": Rect2(PAD + i * (quick + GAP), y, quick, QUICK)})
	y += QUICK + PART + HEAD
	var cell := (inner - GAP * (ACROSS - 1)) / ACROSS
	var there := bag.room()
	for i in Bag.MOST:
		if i >= there and not bag.tile(i).is_empty():
			there = i + 1
	var rows := ceili(there / float(ACROSS))
	var tall := minf(CELL, (5.0 * CELL + 5.0 * GAP) / rows - GAP)
	for i in there:
		_cells.append({"kind": Kind.PACK, "index": i, "box": Rect2(PAD + i % ACROSS * (cell + GAP), y + i / ACROSS * (tall + GAP), cell, tall)})
	_cells.append_array(others)
	y += rows * (tall + GAP) - GAP + PART
	_food_y = y + HEAD - 10.0
	y += HEAD + 12.0 + 22.0 * maxi(1, _food_lines().size() + (1 if _aid_line() != "" else 0))
	_tall = y + 26.0 + PAD
	at = clampi(at, 0, _cells.size() - 1)


func _origin() -> Vector2:
	var by := _size_now()
	var eased := 1.0 - pow(1.0 - _slide, 3.0)
	return Vector2(size.x - (WIDE + MARGIN) * by + (1.0 - eased) * 70.0, (size.y - _tall * by) * 0.5).round()


func _place() -> void:
	var by := _size_now()
	_back.position = _origin()
	_back.scale = Vector2.ONE * by
	_back.size = Vector2(WIDE, _tall)
	(_back.material as ShaderMaterial).set_shader_parameter("size", _back.size)
	modulate.a = clampf(_slide * 1.6, 0.0, 1.0)
	core_btn.reset_size()
	core_btn.scale = Vector2.ONE * by
	core_btn.position = _back.position + Vector2(WIDE - PAD - core_btn.size.x, _tall - PAD - 13.0 - core_btn.size.y * 0.5) * by
	_lay_card()
	_face.queue_redraw()


func _process(delta: float) -> void:
	if not visible:
		return
	if _slide < 1.0:
		_slide = minf(1.0, _slide + delta * 6.0)
		_place()
	for device in Input.get_connected_joypads():
		var stick := Vector2(Input.get_joy_axis(device, JOY_AXIS_LEFT_X), Input.get_joy_axis(device, JOY_AXIS_LEFT_Y))
		if stick.length() < STICK * 0.7:
			_stick_free = true
		elif stick.length() > STICK and _stick_free:
			_stick_free = false
			_pad = true
			step(Vector2(signf(stick.x), 0) if absf(stick.x) > absf(stick.y) else Vector2(0, signf(stick.y)))


# What a cell holds

## The thing in a cell as the pack writes it, or {}.
func _item(cell: int) -> Dictionary:
	if cell < 0 or cell >= _cells.size():
		return {}
	var index: int = _cells[cell]["index"]
	if _cells[cell]["kind"] == Kind.PACK:
		return bag.tile(index)
	if _cells[cell]["kind"] == Kind.SPARE:
		return {"id": "weapon", "weapon": _spares[index], "rarity": bag.rarity_of(_spares[index]), "n": 1}
	if index >= _view.size() or String(_view[index].get("id", "")) == "":
		return {}
	var slot := _view[index]
	if slot["id"] == "weapon":
		return {"id": "weapon", "weapon": slot["kind"], "rarity": slot["rarity"], "n": 1}
	return {"id": slot["id"], "n": int(String(slot["ammo"]).trim_prefix("×")), "label": slot["label"]}


static func _picture_of(item: Dictionary) -> Texture2D:
	return Glass.picture(String(item["weapon"]) if item["id"] == "weapon" else String(item["id"]))


func _count_of(cell: int, item: Dictionary) -> String:
	if item["id"] == "weapon":
		return bag.ammo_of(String(item["weapon"])).get_slice("/", 0).strip_edges() if _cells[cell]["kind"] == Kind.HAND or _cells[cell]["kind"] == Kind.SPARE and _cells[cell]["box"].size.y > 40.0 else ""
	return str(int(item.get("n", 1))) if int(item.get("n", 1)) > 1 or item["id"] == "ammo" or _cells[cell]["kind"] == Kind.QUICK else ""


## What E does with it, or nothing.
func use_words(cell: int) -> String:
	var item := _item(cell)
	if item.is_empty():
		return ""
	match int(_cells[cell]["kind"]):
		Kind.HAND, Kind.SPARE:
			return "Hold" if String(player.get("weapon")) != String(item["weapon"]) else ""
		Kind.QUICK:
			return USES.get(item["id"], "Hold" if int(_cells[cell]["index"]) == 4 else "")
	if item["id"] == "salvage":
		match Logistics.salvage_makes(player):
			"armor":
				return "Patch armor"
			"rounds":
				return "Load rounds"
			"special":
				return "Load %s" % AmmoTypes.short(Logistics.hand_loads(player)).to_lower()
	if Homemade.STARTS.has(item["id"]) or item["id"] == BOTTLE:
		return Homemade.offer(item["id"], player, bag.pack, _scrap())
	if AmmoTypes.is_item(item["id"]):
		return "Load" if not AmmoTypes.guns_for(item["id"], player.owned_weapons).is_empty() else ""
	return USES.get(item["id"], "")


func _about(item: Dictionary) -> String:
	var makes := Logistics.salvage_makes(player) if item["id"] == "salvage" else ""
	if SkillTrees.live() and SkillTrees.live().has_read(item["id"]):
		return "You have read it. A friend might want to"
	if AmmoTypes.is_item(item["id"]):
		return AmmoTypes.about(item["id"])
	var weighs := ". Each weighs %s lb" % Carry.said(Carry.PLATE) if item["id"] == "armor" else ""
	return MAKES[makes] if makes != "" else String(ABOUT.get(item["id"], "")) + weighs


func _can_drop(cell: int) -> bool:
	if cell < 0 or cell >= _cells.size() or _item(cell).is_empty():
		return false
	match int(_cells[cell]["kind"]):
		Kind.HAND, Kind.SPARE:
			return bag.can_drop_gun(_item(cell)["weapon"])
	return _cells[cell]["kind"] == Kind.PACK


func _can_grab(cell: int) -> bool:
	return _can_drop(cell) or cell >= 0 and _cells[cell]["kind"] in [Kind.HAND, Kind.SPARE] and not _item(cell).is_empty()


# Doing something with it

func use(cell: int) -> void:
	if use_words(cell) == "":
		return
	var index: int = _cells[cell]["index"]
	match int(_cells[cell]["kind"]):
		Kind.HAND:
			bag.select(index)
		Kind.SPARE:
			bag.take_up(_spares[index])
		Kind.QUICK:
			if index == 4:
				bag.select(index)
			else:
				_use_tile(bag._find_id(Bag.HEAL_IDS if index == 3 else Bag.KIT_IDS))
		Kind.PACK:
			_use_tile(index)
	WorldSfx.play_2d("ui_click", -14.0)
	refresh()


func _use_tile(index: int) -> void:
	var id := String(bag.tile(index).get("id", ""))
	if id in GEAR:
		closed.emit()
		_work.call_deferred(id)  # Once the hands are free again.
		return
	if id in ["painkillers", "adrenaline", "duct_tape", "poncho", "banknotes"]:
		closed.emit()
		bag.use(index)
		return
	if Homemade.STARTS.has(id) or id == BOTTLE:
		closed.emit()
		world.survival.quick.make(Homemade.STARTS.get(id, Homemade.TAPE_ON))
		return
	if id.begins_with("town_"):
		closed.emit()
		world.settlements.parcels.open(id)
		return
	if id in ["barricade", "roadblock"]:
		closed.emit()  # The hands are needed to place it.
	if id in ["barricade", "roadblock", "ingot", "marine_part", "bundle", "salvage", "steel"] or id.begins_with("book_"):
		bag.use(index)
	else:
		bag.equip(index)


func _work(id: String) -> void:
	var siege: Node = world.get_node_or_null(^"SiegeTactics")
	match id:
		"siege_kit":
			if siege and siege.can_use():
				siege.take_out(siege.ORDER[0])
		"noisemaker":
			world.stealth.decoys.selected = "noisemaker"
			world.stealth.decoys.start_throw()
		"road_flare":
			world.field_kit.start_flare()
		"fishing_rod":
			world.fishing.wheel()
		"handset":
			world.radio._tap()
		_:
			world.get_node(^"AerialGear").press_drone()


func drop(cell: int) -> void:
	if _can_drop(cell):
		if _cells[cell]["kind"] == Kind.PACK:
			bag.drop(_cells[cell]["index"])
		else:
			bag.drop_gun(_item(cell)["weapon"])
		WorldSfx.play_2d("ui_hover", -12.0)
		refresh()


## To the next cell that way, as they lie on the sheet.
func step(way: Vector2) -> void:
	var from: Vector2 = _cells[at]["box"].get_center()
	var best := -1
	var least := INF
	for i in _cells.size():
		var gap: Vector2 = _cells[i]["box"].get_center() - from
		var along := gap.dot(way)
		if i == at or along < 8.0:
			continue
		var cost := along + absf(gap.dot(way.orthogonal())) * 2.2
		if cost < least:
			least = cost
			best = i
	if best >= 0:
		_choose(best)


func _choose(cell: int) -> void:
	if cell == at:
		return
	at = cell
	WorldSfx.play_2d("ui_hover", -20.0)
	_lay_card()
	_face.queue_redraw()


func cell_at(spot: Vector2) -> int:
	var here := (spot - _origin()) / _size_now()
	for i in _cells.size():
		if (_cells[i]["box"] as Rect2).grow(GAP * 0.5).has_point(here):
			return i
	return -1


func _on_sheet(spot: Vector2) -> bool:
	return Rect2(_origin(), Vector2(WIDE, _tall) * _size_now()).has_point(spot)


## Keys and buttons while it is open. True when one was for it.
func take_key(event: InputEvent) -> bool:
	if event is InputEventKey:
		_pad = false
		if not event.pressed:
			return false
		match event.physical_keycode:
			KEY_UP, KEY_W: step(Vector2.UP)
			KEY_DOWN, KEY_S: step(Vector2.DOWN)
			KEY_LEFT, KEY_A: step(Vector2.LEFT)
			KEY_RIGHT, KEY_D: step(Vector2.RIGHT)
			KEY_E, KEY_ENTER:
				if not event.echo:
					use(at)
			KEY_G, KEY_DELETE:
				if not event.echo:
					drop(at)
			_:
				if event.physical_keycode >= KEY_1 and event.physical_keycode < KEY_1 + Bag.SLOTS and not event.echo:
					_choose(event.physical_keycode - KEY_1)
					return true
				return false
		return true
	if event is InputEventJoypadButton:
		_pad = true
		if event.pressed:
			match event.button_index:
				JOY_BUTTON_DPAD_UP: step(Vector2.UP)
				JOY_BUTTON_DPAD_DOWN: step(Vector2.DOWN)
				JOY_BUTTON_DPAD_LEFT: step(Vector2.LEFT)
				JOY_BUTTON_DPAD_RIGHT: step(Vector2.RIGHT)
				JOY_BUTTON_A: use(at)
				JOY_BUTTON_X: drop(at)
				JOY_BUTTON_B, JOY_BUTTON_BACK, JOY_BUTTON_START: closed.emit()
		_face.queue_redraw()
		return true
	return false


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_pad = false
		_pointer = event.position
		if _grab >= 0 and not _dragging and _pointer.distance_to(_grab_at) > DRAG_FROM:
			_dragging = true
			_face.queue_redraw()
		var over := cell_at(_pointer)
		if over >= 0:
			_choose(over)
		if _dragging:
			_face.queue_redraw()
	elif event is InputEventMouseButton:
		_pointer = event.position
		var over := cell_at(_pointer)
		if event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			drop(over)
		elif event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			if over >= 0:
				_choose(over)
				if event.double_click:
					use(over)
				elif _can_grab(over):
					_grab = over
					_grab_at = _pointer
			elif not _on_sheet(_pointer):
				closed.emit()
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if _dragging:
				_let_go(over)
			_grab = -1
			_dragging = false
			_face.queue_redraw()
	accept_event()


func _let_go(over: int) -> void:
	if over < 0:
		if not _on_sheet(_pointer):
			drop(_grab)
		return
	if _cells[_grab]["kind"] in [Kind.HAND, Kind.SPARE]:
		# A weapon goes to the slot it is let go over, if it fits there.
		if over != _grab and _cells[over]["kind"] == Kind.HAND and bag.assign(_cells[over]["index"], _item(_grab)["weapon"]):
			WorldSfx.play_2d("ui_click", -18.0)
		refresh()
		return
	match int(_cells[over]["kind"]):
		Kind.PACK:
			if over != _grab:
				bag.swap(_cells[_grab]["index"], _cells[over]["index"])
				WorldSfx.play_2d("ui_click", -18.0)
		_:
			use(_grab)
	refresh()


# Drawing

func _draw_face() -> void:
	var by := _size_now()
	_face.draw_set_transform(_origin(), 0.0, Vector2.ONE * by)
	_draw_money()
	var filled := 0
	for i in _cells.size():
		_draw_cell(i)
		if _cells[i]["kind"] == Kind.PACK and not _item(i).is_empty():
			filled += 1
	var heads := [["In your hands", "" if _spares.is_empty() else "Hold Y for all" if _pad else "Hold 1 for all", 0], ["Quick use", "", 3], ["Backpack", "%d of %d" % [filled, bag.room()], 6]]
	for head: Array in heads:
		var y: float = _cells[head[2]]["box"].position.y - 10.0
		if head[2] == 0:
			_draw_weight(y)
		var x := PAD + Glass.write(_face, Vector2(PAD, y), head[0], 16, Glass.SOFT, 0.0, 600, false)
		Glass.write(_face, Vector2(x + 8.0, y), head[1], 16, Glass.SOFT, 0.0, 400, false)
	_draw_food()
	_draw_keys()
	_draw_card(by)
	if _dragging and _grab >= 0:
		var item := _item(_grab)
		var shown: Texture2D = _picture_of(item) if not item.is_empty() else null
		if shown:
			_face.draw_set_transform(_pointer, 0.0, Vector2.ONE * by)
			_face.draw_texture_rect(shown, Glass.fitted(shown, Rect2(-56, -34, 112, 68)), false, Color(1.15, 1.15, 1.15, 0.95))
	_face.draw_set_transform(Vector2.ZERO)


## What the weapons and plates weigh, against what this player can lift.
func _draw_weight(y: float) -> void:
	var carry: Variant = player.get("carry")
	if carry == null or player.get("in_match") == true or DevMode.enabled():
		return
	var full: bool = carry.left() < 2.0
	var x := WIDE - PAD
	x -= Glass.write(_face, Vector2(x, y), carry.words(), 16, Glass.GOLD if full else Glass.INK, 1.0, 600, false) + 8.0
	Glass.write(_face, Vector2(x, y), "Weapons and plates", 16, Glass.SOFT, 1.0, 400, false)


## 1240 as "1,240".
static func grouped(amount: int) -> String:
	var said := str(absi(amount))
	for i in range(said.length() - 3, 0, -3):
		said = said.insert(i, ",")
	return ("-" if amount < 0 else "") + said


func _draw_money() -> void:
	var wallet: Variant = world.get("trading") if world else null
	if wallet == null:
		return
	var box := Rect2(PAD, PAD, WIDE - PAD * 2.0, MONEY)
	Glass.fill(_face, box, Glass.CELL, 17.0)
	var banks: bool = wallet.get("banked_hardware") != null
	var x := box.position.x + 17.0
	var y := box.position.y + (38.0 if banks else 50.0)
	_face.draw_texture_rect(Glass.icon("hardware"), Rect2(x, y - 20.0, 23, 23), false, Glass.INK)
	x += 29.0
	x += Glass.write(_face, Vector2(x, y), grouped(int(wallet.get("hardware"))), 27, Glass.INK, 0.0, 700, false) + 14.0
	if wallet.get("scrap") != null:
		_face.draw_texture_rect(Glass.picture("nails"), Rect2(x, y - 19.0, 21, 21), false, Glass.SOFT)
		var held: String = Materials.short_words(wallet.materials) if wallet.get("materials") != null else ""
		Glass.write(_face, Vector2(x + 25.0, y), "%s   %s / %s" % [held if held != "" else "Nothing to build with", grouped(int(wallet.scrap)), grouped(int(wallet.CARRY))], 18, Glass.INK if not wallet.scrap_full() else Glass.GOLD, 0.0, 600, false)
	if not banks:
		return
	var right := box.end.x - 17.0
	Glass.write(_face, Vector2(right, y), "%s hardware" % grouped(int(wallet.banked_hardware)), 23, Glass.INK, 1.0, 600, false)
	Glass.write(_face, Vector2(box.position.x + 17.0, y + 25.0), "On you. Drops if you die.", 16, Glass.RED, 0.0, 600, false)
	Glass.write(_face, Vector2(right, y + 25.0), "Safe in the strongroom", 16, Glass.GREEN, 1.0, 600, false)


func _kit() -> Variant:
	var kit: Variant = world.get("survival") if world else null
	return kit if is_instance_valid(kit) and kit.get("needs") != null else null


## What there is to eat and drink, in one line or two.
func _food_lines() -> PackedStringArray:
	var lines := PackedStringArray()
	var kit: Variant = _kit()
	if kit == null:
		return lines
	var line := ""
	var words: Array[String] = []
	if kit.satchel.pounds() > 0.0:
		# How much food is carried comes first, and what of it.
		words.append("%s of %d lb%s" % [String.num(kit.satchel.pounds(), 1), roundi(kit.Catalog.CARRY), ", full" if kit.satchel.full() else ""])
	for id: String in kit.satchel.have():
		words.append("%s %d" % [kit.Catalog.label(id), kit.satchel.count(id)])
	if kit.satchel.count(kit.Catalog.RAW) > 0:
		words.append("%s %d" % [kit.Catalog.label(kit.Catalog.RAW), kit.satchel.count(kit.Catalog.RAW)])
	for word in words:
		var more := word if line == "" else line + "    " + word
		if line != "" and Glass.font(500).get_string_size(more, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x > WIDE - PAD * 2.0:
			if lines.size() == 1:
				return PackedStringArray([lines[0], line + "  …"])
			lines.append(line)
			more = word
		line = more
	lines.append(line if line != "" else "Nothing to eat or drink")
	return lines


## What there is for a wound, or "".
func _aid_line() -> String:
	var kit: Variant = _kit()
	var parts := PackedStringArray()
	if kit and kit.satchel.bandages > 0:
		parts.append("Bandages %d" % kit.satchel.bandages)
	if kit and kit.satchel.antibiotics > 0:
		parts.append("Antibiotics %d" % kit.satchel.antibiotics)
	return "    ".join(parts)


func _draw_food() -> void:
	var kit: Variant = _kit()
	if kit == null:
		return
	var x := PAD
	for need: Array in [["Food", kit.needs.food], ["Water", kit.needs.water]]:
		x += Glass.write(_face, Vector2(x, _food_y), need[0], 16, Glass.SOFT, 0.0, 600, false) + 8.0
		x += Glass.write(_face, Vector2(x, _food_y), "%d%%" % ceili(need[1]), 16, Glass.RED if need[1] < kit.Needs.LOW else Glass.INK, 0.0, 600, false) + 24.0
	if kit.get("lining") or kit.get("leather"):
		Glass.write(_face, Vector2(x, _food_y), kit.Fur.worn_words(kit.lining, kit.leather), 16, Glass.SOFT, 0.0, 600, false)
	var lines := _food_lines()
	if _aid_line() != "":
		lines.append(_aid_line())
	for i in lines.size():
		Glass.write(_face, Vector2(PAD, _food_y + 28.0 + i * 22.0), lines[i], 16, Glass.INK, 0.0, 500, false)


func _draw_cell(i: int) -> void:
	var box: Rect2 = _cells[i]["box"]
	var item := _item(i)
	var chosen := i == at
	var slotted: bool = _cells[i]["kind"] in [Kind.HAND, Kind.QUICK]
	var held: bool = slotted and _cells[i]["index"] == bag.active
	if chosen:
		Glass.fill(_face, box, Glass.INK, 15.0)
		Glass.fill(_face, box.grow(-2.0), Color(0.2, 0.19, 0.225), 13.0)
	Glass.fill(_face, box, Glass.CELL_EMPTY if item.is_empty() else (Glass.CELL_ON if chosen or held else Glass.CELL), 15.0)
	# A weapon's cell is filled with the colour of its condition, brightest behind its picture.
	if item.get("id", "") == "weapon":
		var tier := int(item.get("rarity", 0))
		var colour := Rarity.color_of(tier)
		var strong := (0.78 if chosen or held else 0.6) * (0.7 if tier == 1 else 1.0)
		Glass.shine(_face, box.grow(-2.0) if chosen else box, Color(colour, strong), 13.0 if chosen else 15.0)
		Glass.halo(_face, box.grow_individual(-box.size.x * 0.1, 0.0, -box.size.x * 0.1, 0.0), Color(colour, strong * 0.5))
	if slotted:
		Glass.write(_face, box.position + Vector2(9, 19), str(int(_cells[i]["index"]) + 1), 15, (Glass.INK if item.get("id", "") == "weapon" else Glass.GOLD) if held else Glass.SOFT, 0.0, 700, false)
	if item.is_empty():
		return
	var lifted := _dragging and i == _grab
	var room := box.grow_individual(-box.size.x * 0.09, -box.size.y * 0.15, -box.size.x * 0.09, -box.size.y * 0.15)
	if _cells[i]["kind"] == Kind.HAND:
		room = box.grow_individual(-14.0, -20.0, -14.0, -20.0)
	var shown := _picture_of(item)
	if shown:
		_face.draw_texture_rect(shown, Glass.fitted(shown, room), false, Color(1.4, 1.4, 1.4, 0.3 if lifted else 1.0) if item["id"] == "weapon" else Color(1, 1, 1, 0.3 if lifted else 1.0))
	else:
		Glass.write(_face, box.get_center() + Vector2(0, 5), bag.short_name(item), 13, Glass.INK, 0.5, 600, false)
	Glass.write(_face, box.end - Vector2(9, 9), _count_of(i, item), 17, Glass.INK, 1.0, 700)


func _draw_keys() -> void:
	var list: Array[Array] = []
	var use_word := use_words(at)
	if use_word != "":
		list.append(["A" if _pad else "E", use_word])
	if _can_drop(at):
		list.append(["X" if _pad else "G", "Drop"])
	list.append(["B" if _pad else "Tab", "Close"])
	if not core_btn.visible:
		list.append(["Hold Left" if _pad else "Hold X", "Gadgets"])
	var x := PAD
	var y := _tall - PAD - 13.0
	for row in list:
		x += Glass.key(_face, Vector2(x, y), row[0]) + 8.0
		x += Glass.write(_face, Vector2(x, y + 6.5), row[1], 18, Glass.INK, 0.0, 500, false) + 18.0


# The card beside the sheet

## Rows of [words, size, tint, weight, sign], and the height they take.
func _card_rows() -> Array[Array]:
	var item := _item(at)
	var rows: Array[Array] = []
	if item.is_empty():
		return rows
	if item["id"] != "weapon":
		var said := bag.short_name(item)
		if item["id"] == "ammo":
			said = Glass.title(String(item["weapon"])) + " ammo"
		rows.append([said, 25, Glass.INK, 700, ""])
		rows.append(["Rounds for your %s" % Glass.title(String(item["weapon"])) if item["id"] == "ammo" else _about(item), 17, Glass.SOFT, 500, ""])
		if GunParts.is_item(item["id"]):
			var part := GunParts.part_of(item["id"])
			rows[1][0] = GunParts.effect_words(part)
			var guns := bag.guns_for(part)
			rows.append(["Fits your %s" % ", ".join(guns.map(func(gun: String) -> String: return Glass.title(gun))) if not guns.is_empty() else "Fits none of your guns", 16, Glass.GREEN if not guns.is_empty() else Glass.SOFT, 500, ""])
			rows.append(["Tape it on from here. It lasts a few shots" if part == Homemade.BOTTLE else "Fit it at a Gunsmith or a weapon bench", 15, Glass.SOFT, 500, ""])
		elif Homemade.STARTS.has(item["id"]):
			for each in Homemade.list(Homemade.STARTS[item["id"]], player, bag.pack, _scrap()):
				var enough: bool = each[1] >= each[2]
				rows.append(["%s  %d of %d" % [each[0], mini(each[1], each[2]), each[2]], 16, Glass.GREEN if enough else Glass.RED, 600, ""])
		elif AmmoTypes.is_item(item["id"]):
			var fires := AmmoTypes.guns_for(item["id"], player.owned_weapons)
			rows.append(["For your %s" % ", ".join(fires.map(func(gun: String) -> String: return Glass.title(gun))) if not fires.is_empty() else "For none of your guns", 16, Glass.GREEN if not fires.is_empty() else Glass.SOFT, 500, ""])
			if not fires.is_empty():
				rows.append(["Or aim and press Reload to change what is loaded", 15, Glass.SOFT, 500, ""])
		return rows
	var kind := String(item["weapon"])
	var tier := int(item.get("rarity", 0))
	rows.append([Glass.title(kind), 27, Glass.INK, 700, ""])
	rows.append(["Weighs %s lb" % Carry.said(Carry.weight_of(kind)), 16, Glass.SOFT, 500, ""])
	if _cells[at]["kind"] in [Kind.PACK, Kind.SPARE]:
		var held := bag.melee if Weapons.is_melee(kind) else (String(player.get("weapon")) if not Weapons.is_melee(String(player.get("weapon"))) and String(player.get("weapon")) != "" else bag.primary)
		if held != "" and held != kind:
			rows.append(["Next to your " + Glass.title(held), 16, Glass.SOFT, 500, ""])
		for line in Glass.compared(kind, tier, held, bag.rarity_of(held)):
			rows.append([line[1], 18, Glass.GREEN if line[0] else Glass.RED, 600, "better" if line[0] else "worse"])
		var fitted := GunParts.in_row(kind, item)
		if not fitted.is_empty():
			rows.append([", ".join(fitted.map(GunParts.label_of)), 16, Glass.SOFT, 500, ""])
	else:
		var parts := PackedStringArray(GunParts.on(kind).map(GunParts.label_of))
		var dirty := _dirt_words(kind)
		if Homemade.state(kind) != "":
			rows.append([Homemade.state(kind), 16, Glass.SOFT, 600, ""])
		if dirty != "":
			rows.append([dirty, 16, Glass.RED if player.wear.is_dirty(kind) else Glass.SOFT, 600, ""])
		rows.append([", ".join(parts) if not parts.is_empty() else ("In your hands" if String(player.get("weapon")) == kind else "On you"), 16, Glass.SOFT, 500, ""])
	return rows


func _scrap() -> int:
	var wallet: Variant = world.get("trading") if world else null
	return wallet.within_reach().y if is_instance_valid(wallet) else 0


## How clean a gun on the body is, or nothing while it is spotless.
func _dirt_words(kind: String) -> String:
	if player.get("wear") == null or not player.wear.wants_cleaning(kind):
		return ""
	return "Dirty, and it may jam. Hold Reload to clean it" if player.wear.is_dirty(kind) else "A little dirty"


func _lay_card() -> void:
	var rows := _card_rows()
	_card_back.visible = not rows.is_empty() and not _dragging
	if rows.is_empty():
		return
	var by := _size_now()
	var tall := 16.0
	var wide := 0.0
	for row in rows:
		tall += float(row[1]) + 11.0
		wide = maxf(wide, Glass.wide(row[0], row[1], row[3]) + (22.0 if row[4] != "" else 0.0))
	if _item(at)["id"] == "weapon":
		wide = maxf(wide, Glass.wide(rows[0][0], rows[0][1], 700) + Glass.wide(Rarity.tier_name(int(_item(at).get("rarity", 0))).capitalize(), 19) + 10.0)
	_card_back.size = Vector2(maxf(wide + 44.0, 210.0), tall + 8.0)
	_card_back.scale = Vector2.ONE * by
	(_card_back.material as ShaderMaterial).set_shader_parameter("size", _card_back.size)
	var level: float = _origin().y + (_cells[at]["box"] as Rect2).get_center().y * by - _card_back.size.y * by * 0.5
	_card_back.position = Vector2(_origin().x - (_card_back.size.x + 14.0) * by, clampf(level, _origin().y, _origin().y + (_tall - _card_back.size.y) * by)).round()


func _draw_card(by: float) -> void:
	_card_back.visible = _card_back.visible and not _dragging
	if not _card_back.visible:
		return
	_face.draw_set_transform(_card_back.position, 0.0, Vector2.ONE * by)
	var y := 12.0
	for row in _card_rows():
		var x := 22.0
		y += float(row[1]) + 11.0
		var foot := y - 9.0
		if row[4] != "":
			_face.draw_texture_rect(Glass.icon(row[4]), Rect2(x, foot - 13.0, 14, 14), false, row[2])
			x += 22.0
		x += Glass.write(_face, Vector2(x, foot), row[0], row[1], row[2], 0.0, row[3], false)
		if row[3] == 700 and _item(at)["id"] == "weapon":
			var tier := int(_item(at).get("rarity", 0))
			Glass.write(_face, Vector2(x + 9.0, foot), Rarity.tier_name(tier).capitalize(), 19, Rarity.word_of(tier), 0.0, 600, false)

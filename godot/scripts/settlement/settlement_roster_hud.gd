extends CanvasLayer
## The Compound Roster on the clan terminal and the shortwave set: who lives here, how they are,
## what keeps them and what each of them does. The same screen shows one person when they are
## spoken to, and what can be done with a raider who has gone down.

const HUD_PREFS := preload("res://scripts/hud_preferences.gd")
const Terminal := preload("res://scripts/world_gen/clan_base_terminal.gd")
const Stations := preload("res://scripts/settlement/settlement_stations.gd")
const Beacon := preload("res://scripts/settlement/settlement_beacon.gd")

const Role := Stations.Role

enum Page { ROSTER, PERSON, RAIDER }

const INK := Color("FFF4D6")
const DIM := Color("9AA7B8")
const AMBER := Color("E2B02A")
const GREEN := Color("7BC96F")
const RED := Color("FF6A55")
const WIDE := 860.0
const TALL := 560.0
const REFRESH := 0.5
const LEAVE := 5.0

var town: Node3D
var page := Page.ROSTER
var base := -1
var person: Node3D
var raider: Node3D

var _panel: PanelContainer
var _title: Label
var _facts: Label
var _note: Label
var _list: VBoxContainer
var _actions: HFlowContainer
var _refresh_in := 0.0
var _was_mouse := Input.MOUSE_MODE_CAPTURED
var _opened_at := Vector3.ZERO  # World metres.
var _rows: Dictionary[int, Array] = {}  # Survivor id -> its labels.
var _shape := ""


func _ready() -> void:
	name = "CompoundRoster"
	layer = 12
	visible = false
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.05, 0.5)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	_panel = PanelContainer.new()
	_panel.set_anchors_preset(Control.PRESET_CENTER)
	_panel.offset_left = -WIDE * 0.5
	_panel.offset_right = WIDE * 0.5
	_panel.offset_top = -TALL * 0.5
	_panel.offset_bottom = TALL * 0.5
	_panel.pivot_offset = Vector2(WIDE, TALL) * 0.5
	var skin := StyleBoxFlat.new()
	skin.bg_color = Terminal.PLATE
	skin.set_corner_radius_all(10)
	skin.border_width_left = 5
	skin.border_color = AMBER
	skin.set_content_margin_all(18)
	_panel.add_theme_stylebox_override("panel", skin)
	add_child(_panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	_panel.add_child(column)
	_title = Terminal._label(column, 26, AMBER)
	_facts = Terminal._label(column, 17, INK)
	_facts.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note = Terminal._label(column, 15, DIM)
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	column.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 8)
	scroll.add_child(_list)
	_actions = HFlowContainer.new()
	_actions.add_theme_constant_override("h_separation", 8)
	_actions.add_theme_constant_override("v_separation", 8)
	column.add_child(_actions)


func open_for(which: int) -> void:
	page = Page.ROSTER
	base = which
	_open()


func open_person(who: Node3D) -> void:
	page = Page.PERSON
	person = who
	base = who.base
	_open()


func open_raider(who: Node3D) -> void:
	page = Page.RAIDER
	raider = who
	_open()


func _open() -> void:
	_shape = ""
	if not visible:
		_was_mouse = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	town.player.overlay_locked = true
	_opened_at = town.world_of(town.player.global_position)
	visible = true
	_panel.scale = Vector2.ONE * HUD_PREFS.hud_scale()
	refresh()


func close() -> void:
	if not visible:
		return
	visible = false
	person = null
	raider = null
	town.player.overlay_locked = false
	Input.mouse_mode = _was_mouse


func _process(delta: float) -> void:
	if not visible:
		return
	if Boot.map_open or town.player.dying or town.world_of(town.player.global_position).distance_to(_opened_at) > LEAVE:
		close()
		return
	_refresh_in -= delta
	if _refresh_in <= 0.0:
		refresh()


## Before the pause menu gets to hear of it.
func _input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


## Numbers change in place. Buttons are only made anew when there are others to show, so that the
## one in focus stays in focus.
func refresh() -> void:
	_refresh_in = REFRESH
	match page:
		Page.ROSTER:
			_show_roster()
		Page.PERSON:
			_show_person()
		Page.RAIDER:
			_show_raider()


func _remake(shape: String) -> bool:
	if shape == _shape:
		return false
	_shape = shape
	_rows.clear()
	for part: Control in [_list, _actions]:
		for old in part.get_children():
			part.remove_child(old)
			old.queue_free()
	return true


func _grab_first() -> void:
	for button in _actions.get_children() + _list.find_children("*", "Button", true, false):
		if button is Button:
			(button as Button).grab_focus()
			return


## A press, and then whatever it changed.
func _do(call: Callable) -> void:
	call.call()
	if visible:
		refresh()


# The roster

func _show_roster() -> void:
	if not town.havens.has(base):
		close()
		return
	var haven: Beacon = town.havens[base]
	var store: Dictionary = town.larder(base)
	var here: Array = town.expected(base)
	_title.text = "COMPOUND ROSTER  ·  %s" % String(town.clan.bases[base]["name"]).to_upper()
	_facts.text = "Bunks %d / %d     Power %s     Rations %d     Cash $%d     Scrap %d" % [mini(town.people(base).size(), Beacon.BEDS), Beacon.BEDS, "ON" if haven.powered() else "OFF", town.rations(base), town.world.trading.cash, town.world.trading.scrap]
	var air := "The beacon is ON AIR. Survivors and raiders can both hear it." if haven.on_air else "The beacon is off the air. It needs compound power." if not haven.powered() else "The beacon is off the air."
	_note.text = "%s   Next meal %s   Next payday %s, $%d each" % [air, _clock(store["meal"]), _clock(store["pay"]), town.WAGE]
	if _remake("roster/%d/%s/%s/%s" % [base, haven.on_air, haven.powered(), here.map(func(who: Node3D) -> Array: return [who.survivor_id, who.role, who.state, who.down])]):
		Terminal._button(_actions, "Stop Beacon" if haven.on_air else "Start Beacon", func() -> void: _do(town.set_beacon.bind(base, not haven.on_air)))
		Terminal._button(_actions, "Stock a Meal", func() -> void: _do(town.stock_meal.bind(base)))
		Terminal._button(_actions, "Close", close)
		if here.is_empty():
			Terminal._label(_list, 18, DIM).text = "Nobody lives here yet. Put the beacon on the air and somebody will answer."
		for who: Node3D in here:
			_add_row(who)
		_grab_first()
	for who: Node3D in here:
		if _rows.has(who.survivor_id):
			_fill_row(who, _rows[who.survivor_id])


func _add_row(who: Node3D) -> void:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 12)
	_list.add_child(line)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.add_theme_constant_override("separation", 0)
	line.add_child(words)
	var head := Terminal._label(words, 19, Stations.job(who.role)["tint"].lightened(0.35))
	var vitals := Terminal._label(words, 15, INK)
	var needs := Terminal._label(words, 14, DIM)
	_rows[who.survivor_id] = [head, vitals, needs]
	if who.resident() and not who.down:
		Terminal._button(line, "Next Station", func() -> void: _do(town.assign.bind(who, next_role(who.role))))
	Terminal._button(line, "Details", func() -> void: _do(func() -> void:
		if is_instance_valid(who):
			open_person(who)))


func _fill_row(who: Node3D, labels: Array) -> void:
	labels[0].text = "%s  ·  %s" % [who.full_name, who.title()]
	labels[1].text = vitals_of(who)
	labels[2].text = needs_of(who)
	labels[2].add_theme_color_override("font_color", RED if who.down or not who.fed or not who.paid else DIM)


func vitals_of(who: Node3D) -> String:
	return "Health %d   Stamina %d   Morale %d   %s" % [ceili(who.health), roundi(who.stamina), roundi(who.morale), who.condition()]


func needs_of(who: Node3D) -> String:
	var bed: int = town.bed_of(who)
	var sleeps := "Bunk %d, %s" % [bed + 1, "powered" if town.clan.powered(who.base) else "no power"] if bed >= 0 else "No bunk"
	return "%s   ·   %s   ·   %s%s" % [sleeps, "Fed" if who.fed else "HUNGRY", "Paid" if who.paid else "UNPAID", "   ·   Plated" if who.plated else ""]


static func next_role(role: int) -> int:
	return Stations.ORDER[(Stations.ORDER.find(role) + 1) % Stations.ORDER.size()]


static func _clock(seconds: float) -> String:
	return "%d:%02d" % [int(seconds) / 60, int(seconds) % 60]


# One of them

func _show_person() -> void:
	if not is_instance_valid(person) or person.dead or person.state == person.State.LEAVING:
		close()
		return
	var who := person
	_title.text = "%s  ·  %s" % [who.full_name.to_upper(), who.title()]
	_facts.text = vitals_of(who)
	_note.text = needs_of(who)
	if not _remake("person/%d/%d/%d/%s/%s" % [who.survivor_id, who.role, who.state, who.down, who.plated]):
		return
	if not who.down:
		Terminal._label(_list, 17, DIM).text = "STATION"
		for role in Stations.ORDER:
			var button := Terminal._button(_list, "%s%s" % ["●  " if role == who.role else "     ", Stations.title(role)], func() -> void: _do(town.assign.bind(who, role)))
			button.alignment = HORIZONTAL_ALIGNMENT_LEFT
			button.disabled = not who.resident() and who.state != who.State.ESCORT
	if who.resident() and not who.down:
		if who.state == who.State.REST:
			Terminal._button(_actions, "Back to Work", func() -> void: _do(who.settle))
		else:
			Terminal._button(_actions, "Get Some Rest", func() -> void: _do(who.rest))
		Terminal._button(_actions, "Follow Me", func() -> void: _do(who.follow))
	elif who.state == who.State.ESCORT and town.in_yard(who.base, who.global_position):
		Terminal._button(_actions, "Stay Here", func() -> void: _do(town.came_in.bind(who)))
	if not who.down:
		Terminal._button(_actions, "Treat Wounds", func() -> void: _do(town.treat.bind(who)))
		if not who.plated:
			Terminal._button(_actions, "Give Armor Plate", func() -> void: _do(town.give_plate.bind(who)))
	Terminal._button(_actions, "Send Away", func() -> void:
		var gone := who
		close()
		town.dismiss(gone))
	Terminal._button(_actions, "Roster", func() -> void: _do(open_for.bind(base)))
	Terminal._button(_actions, "Close", close)
	_grab_first()


# A raider on the ground

func _show_raider() -> void:
	if not is_instance_valid(raider) or raider.spare_left <= 0.0:
		close()
		return
	_title.text = "DOWNED %s" % raider.title().to_upper()
	_facts.text = "\"Don't shoot. I'm done with them.\"   %d s" % ceili(raider.spare_left)
	_note.text = "Spared, they work for a bunk and a meal, but trust you little. Bought out for $%d, they are loyal from the first day. You have $%d." % [town.BUYOUT, town.world.trading.cash]
	if not _remake("raider/%d" % raider.get_instance_id()):
		return
	for row: Array in [["Spare and Recruit", Role.GUARD, false], ["Buy Out as Watchtower Guard  $%d" % town.BUYOUT, Role.GUARD, true], ["Buy Out as Garage Mechanic  $%d" % town.BUYOUT, Role.MECHANIC, true]]:
		Terminal._button(_list, row[0], take_raider.bind(row[1], row[2]))
	Terminal._button(_actions, "Leave Them", func() -> void:
		if is_instance_valid(raider):
			raider.spare_left = 0.0
		close())
	Terminal._button(_actions, "Close", close)
	_list.get_child(0).grab_focus()


func take_raider(role: int, pay: bool) -> bool:
	var why: String = town.turn_raider(raider, role, pay)
	if why != "":
		town.toast(why, RED)
		return false
	close()
	return true

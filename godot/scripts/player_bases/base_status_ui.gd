extends CanvasLayer
## Perks, production rates, and what is running low. Opened at the Base Core or the board in the yard.

const Glass := preload("res://scripts/hud/glass.gd")
const Sheet := preload("res://scripts/hud/sheet.gd")
const UiKit := preload("res://scripts/hud/ui_kit.gd")
const Perks := preload("res://scripts/player_bases/base_perks.gd")
const Prod := preload("res://scripts/player_bases/base_production.gd")
const Farm := preload("res://scripts/player_bases/player_base_farm.gd")
const Catalog := preload("res://scripts/player_bases/player_base_catalog.gd")
const Tiers := preload("res://scripts/player_bases/base_tiers.gd")
const HUD_PREFS := preload("res://scripts/hud_preferences.gd")
const PadFocus := preload("res://scripts/hud/pad_focus.gd")

const SIZE := Vector2(720.0, 520.0)
const REACH := 8.0

var host: Node3D
var base: Node3D
var _open := false
var _was_mouse := Input.MOUSE_MODE_CAPTURED
var _from := Vector3.ZERO
var _seen := ""
var _panel: PanelContainer
var _title: Label
var _perks: Label
var _lines: VBoxContainer
var _low: Label
var _hint: Label


func setup(manager: Node3D) -> void:
	host = manager
	name = "BaseStatusUi"
	layer = 16
	visible = false


func _ready() -> void:
	_build()
	Settings.changed.connect(_scale)
	_scale()


func is_open() -> bool:
	return _open


func open(at: Node3D) -> void:
	if _open:
		return
	base = at
	_open = true
	visible = true
	_from = host._player.global_position
	_was_mouse = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	host._player.overlay_locked = true
	_seen = ""
	refresh()
	if Controller.in_hand():
		var pad := _panel.get_node_or_null("PadFocus")
		if pad:
			pad.first()


func close() -> void:
	if not _open:
		return
	_open = false
	visible = false
	base = null
	if is_instance_valid(host._player):
		host._player.overlay_locked = false
	Input.mouse_mode = _was_mouse


func _process(_delta: float) -> void:
	if not _open:
		return
	var player: Node3D = host._player
	if not is_instance_valid(base) or not base._planted or Boot.map_open or player.dying or player.in_match \
			or player.global_position.distance_to(_from) > REACH:
		close()
		return
	if _seen != _state():
		refresh()


func _state() -> String:
	return "%s|%s|%s" % [base.prod, base.shut_down, Prod.now()]


func _input(event: InputEvent) -> void:
	if not _open:
		return
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pad_back"):
		close()
		get_viewport().set_input_as_handled()


func refresh() -> void:
	if not _open or not is_instance_valid(base):
		return
	_seen = _state()
	var hour: float = host.hour_now()
	var sky: Dictionary = Prod.sky_of(base, hour)
	var row: Dictionary = Prod.stand(base.prod, Prod.now(), sky)
	var rates: Dictionary = Prod.rates(row, sky)
	var perks: Dictionary = sky["perks"]
	_title.text = "Base Status"
	_perks.text = Perks.line(perks)
	for child in _lines.get_children():
		_lines.remove_child(child)
		child.queue_free()
	var money: Vector2i = base.trade.within_reach() if base.get("trade") != null else Vector2i.ZERO
	_add("%s  ·  %d snap slots" % [Tiers.name_of(int(base.rank)), Tiers.slots(int(base.rank))], Tiers.goal_words(int(base.rank), money.x, money.y, base.raid_held == true), UiKit.AMBER)
	_add("Generator", _gen_words(base, row, sky, rates), _gen_tint(base, row, sky))
	_add("Fuel tank", "%d of %d" % [roundi(row["fuel"]), roundi(Prod.holds(maxi(int(sky["gen"]), 1)))], UiKit.AMBER if float(row["fuel"]) < Prod.holds(maxi(int(sky["gen"]), 1)) * Prod.LOW else UiKit.INK)
	_add("Greenhouse", _grow_words(base, "greenhouse"), UiKit.INK)
	_add("Garden", _grow_words(base, "garden"), UiKit.INK)
	_add("Water", "%d drinks in the barrels" % base.water_left(), UiKit.BAD if base.water_left() < 2 else UiKit.INK)
	_add("Workbench", "%d parts ready  ·  %d scrap on the bench  ·  %.1f a minute" % [floori(row["parts"]), floori(row["scrap"]), rates["parts"]], UiKit.AMBER if float(row["scrap"]) < Prod.PARTS_SCRAP else UiKit.INK)
	if perks.get("forest") == true:
		_add("Woodpile", "%d wood  ·  %.1f a minute" % [floori(row["wood"]), rates["wood"]], UiKit.INK)
	if perks.get("water") == true:
		_add("Fishing dock", "Stand on it and cast. The water is the same as anywhere else.", UiKit.INK)
	if String(perks.get("station", "")) != "":
		_add("Pumps", "%s feeds the tank, %.1f fuel a minute" % [perks["station_name"], rates["pumps"]], UiKit.GOOD)
	if perks.get("desert") == true:
		_add("Solar", "Daylight runs the generator without fuel" if Prod._day(hour) else "The panels rest until morning", UiKit.GOOD if Prod._day(hour) else UiKit.MUTED)
	var low := Prod.low(row, sky)
	_low.text = "Running low: %s" % ", ".join(low) if not low.is_empty() else "Nothing is running low"
	_low.add_theme_color_override("font_color", UiKit.BAD if not low.is_empty() else UiKit.GOOD)
	_hint.text = "B or Esc closes this. Pour fuel, bottles or a 20 lb tank at the generator."


func _add(title: String, words: String, tint: Color) -> void:
	var row := VBoxContainer.new()
	row.add_theme_constant_override("separation", 2)
	row.add_child(Sheet.words(title, 14, Glass.SOFT, 600))
	var line := Sheet.words(words, 17, tint, 600)
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.add_child(line)
	_lines.add_child(row)


func _gen_words(base: Node, row: Dictionary, sky: Dictionary, rates: Dictionary) -> String:
	if int(sky["gen"]) <= 0:
		return "No generator yet"
	if not base.works("generator"):
		return "Broken"
	if base.shut_down:
		return "Shut down"
	if not Prod.can_run(row, sky):
		return "Stalled. Pour fuel, a propane bottle or a 20 lb tank"
	var bits := PackedStringArray()
	bits.append("Running")
	if rates["burn"] > 0.0:
		bits.append("burns %.1f a minute" % rates["burn"])
	if rates["solar"] > 0.0:
		bits.append("sun %.1f" % rates["solar"])
	if rates["pumps"] > 0.0:
		bits.append("pumps %.1f" % rates["pumps"])
	return "  ·  ".join(bits)


func _gen_tint(base: Node, row: Dictionary, sky: Dictionary) -> Color:
	if int(sky["gen"]) <= 0 or base.shut_down:
		return UiKit.MUTED
	return UiKit.GOOD if Prod.can_run(row, sky) and base.works("generator") else UiKit.BAD


func _grow_words(base: Node, kind: String) -> String:
	var n := 0
	var ready := 0
	var dry := 0
	for i in Catalog.BAYS:
		if String(base.bay_of(i).get("kind", "")) != kind:
			continue
		n += 1
		var stood: Dictionary = base.growth(i)
		for bed: Array in stood.get("beds", []):
			if bed[0] >= 0 and float(bed[1]) >= 1.0:
				ready += 1
			elif bed[0] >= 0 and float(bed[2]) <= 1.0:
				dry += 1
	if n == 0:
		return "None built"
	if ready > 0:
		return "%d ready to pick" % ready
	if dry > 0:
		return "Beds are dry. Water them from the barrels"
	return "Growing"


func _build() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.45)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)
	_panel = PanelContainer.new()
	_panel.custom_minimum_size = SIZE
	_panel.set_anchors_preset(Control.PRESET_CENTER)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	add_child(_panel)
	Sheet.frost(_panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	_panel.add_child(col)
	_title = Sheet.words("Base Status", 26, Glass.INK, 700)
	col.add_child(_title)
	_perks = Sheet.words("", 16, Glass.GOLD, 600)
	_perks.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_perks)
	_lines = VBoxContainer.new()
	_lines.add_theme_constant_override("separation", 8)
	col.add_child(_lines)
	_low = Sheet.words("", 16, UiKit.BAD, 700)
	col.add_child(_low)
	_hint = Sheet.words("", 14, Glass.SOFT, 500)
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_hint)
	PadFocus.new().attach(_panel, close)
	var row := HBoxContainer.new()
	row.name = "Acts"
	row.add_theme_constant_override("separation", 8)
	row.add_child(Sheet.button("Take wood", func() -> void: host._prod_act(base, "wood")))
	row.add_child(Sheet.button("Take parts", func() -> void: host._prod_act(base, "parts")))
	row.add_child(Sheet.button("Feed scrap", func() -> void: host._prod_act(base, "scrap")))
	col.add_child(row)
	var shut := Sheet.button("Close", close)
	col.add_child(shut)


func _scale() -> void:
	if _panel:
		_panel.scale = Vector2.ONE * HUD_PREFS.hud_scale()

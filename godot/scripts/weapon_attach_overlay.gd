extends CanvasLayer
## Fast field overlay for the firearm in hand: muzzle, optic, magazine and grip.
## Choices write straight through WeaponBuild so the next session keeps them.

## Someone wants the blueprint mods instead. Only the benches of the open world listen.
signal mods_wanted
## Someone wants the full Gunsmith studio. Only the bench at the Gun Range listens.
signal studio_wanted

const UiKit := preload("res://scripts/hud/ui_kit.gd")
const HUD_PREFS := preload("res://scripts/hud_preferences.gd")

const INK := UiKit.INK
const GOLD := UiKit.AMBER
const MUTED := UiKit.MUTED
const PLATE := Color(UiKit.PLATE, 0.94)
const FIELD: Array[Dictionary] = [
	{"id": "muzzle", "label": "MUZZLE", "want": ["flash_hider", "suppressor", "compensator"]},
	{"id": "optic", "label": "OPTIC", "want": ["iron", "factory", "red_dot", "reflex", "holo2", "holo"]},
	{"id": "magazine", "label": "MAGAZINE", "want": ["standard", "extended"]},
	{"id": "underbarrel", "label": "GRIP", "want": ["bare", "angled", "vertical"]},
]

var player: Node
var kind := ""
var _open := false
var _was_mouse := Input.MOUSE_MODE_CAPTURED
var _panel: PanelContainer
var _title: Label
var _stats: Label
var _rows: VBoxContainer
var _close: Button
var _mods: Button
var _studio: Button


func _init() -> void:
	name = "WeaponAttachOverlay"
	layer = 12
	visible = false


func _ready() -> void:
	_build()
	Settings.changed.connect(_refresh)
	WeaponBuild.changed.connect(_refresh)


func is_open() -> bool:
	return _open


func open_for(who: Node) -> bool:
	player = who
	if player == null:
		return false
	kind = String(player.get("weapon"))
	if kind == "" or Weapons.is_melee(kind) or not WeaponBuild.supports(kind):
		return false
	_open = true
	visible = true
	_was_mouse = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if player.get("overlay_locked") != null:
		player.overlay_locked = true
	_refresh()
	if _studio.visible and not Input.get_connected_joypads().is_empty():
		_studio.grab_focus()
	return true


func close() -> void:
	if not _open:
		return
	_open = false
	visible = false
	if player and player.get("overlay_locked") != null:
		player.overlay_locked = false
	Input.mouse_mode = _was_mouse


func _process(_delta: float) -> void:
	if not _open:
		return
	if Boot.map_open or (player and (player.get("dying") == true or player.get("in_match") == true)):
		close()
		return
	if Input.is_action_just_pressed("ui_cancel"):
		close()


func _build() -> void:
	var dim := ColorRect.new()
	dim.color = Color(UiKit.NIGHT, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)
	_panel = PanelContainer.new()
	_panel.set_anchors_preset(Control.PRESET_CENTER)
	_panel.offset_left = -340
	_panel.offset_right = 340
	_panel.offset_top = -250
	_panel.offset_bottom = 250
	var skin := StyleBoxFlat.new()
	skin.bg_color = PLATE
	skin.border_color = GOLD
	skin.set_border_width_all(2)
	skin.set_content_margin_all(18)
	_panel.add_theme_stylebox_override("panel", skin)
	add_child(_panel)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 10)
	_panel.add_child(stack)
	_title = _label("WEAPON BENCH", 26, GOLD)
	stack.add_child(_title)
	_stats = _label("", 15, MUTED)
	_stats.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	stack.add_child(_stats)
	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", 8)
	stack.add_child(_rows)
	_mods = Button.new()
	_mods.text = "BLUEPRINT MODS"
	_mods.custom_minimum_size.y = 36
	_mods.pressed.connect(func() -> void: mods_wanted.emit())
	stack.add_child(_mods)
	_studio = Button.new()
	_studio.name = "OpenStudio"
	_studio.text = "GUNSMITH STUDIO  ·  INSPECT AND SKINS"
	_studio.custom_minimum_size.y = 44
	_studio.pressed.connect(func() -> void: studio_wanted.emit())
	stack.add_child(_studio)
	_close = Button.new()
	_close.text = "CLOSE"
	_close.custom_minimum_size.y = 36
	_close.pressed.connect(close)
	stack.add_child(_close)


func _refresh() -> void:
	if not _open or _rows == null:
		return
	_panel.scale = Vector2.ONE * HUD_PREFS.hud_scale()
	var gun: Dictionary = Weapons.spec(kind)
	_title.text = "%s  ·  WEAPON BENCH" % String(gun.get("label", kind)).to_upper()
	_stats.text = _stat_line()
	_mods.visible = not mods_wanted.get_connections().is_empty()
	_studio.visible = not studio_wanted.get_connections().is_empty()
	for child in _rows.get_children():
		child.queue_free()
	for field: Dictionary in FIELD:
		var category := String(field["id"])
		if category not in WeaponBuild.slots(kind):
			continue
		var row := VBoxContainer.new()
		row.add_theme_constant_override("separation", 4)
		# A blueprint mod covers what is fitted under it.
		var over := WeaponBuild.Mods.holding(kind, category)
		row.add_child(_label(String(field["label"]) + ("" if over == "" else "  ·  UNDER THE %s" % WeaponBuild.Mods.SPECS[over]["short"]), 14, GOLD))
		var picks := HBoxContainer.new()
		picks.add_theme_constant_override("separation", 6)
		var chosen := WeaponBuild.part_id(kind, category)
		var shown := 0
		var wants: Array = _optic_wants(kind) if category == "optic" else field["want"]
		for want: String in wants:
			var part := _part_named(kind, category, want)
			if part.is_empty():
				continue
			picks.add_child(_chip(category, String(part["id"]), _chip_label(category, part), String(part["id"]) == chosen))
			shown += 1
		if shown == 0:
			continue
		row.add_child(picks)
		_rows.add_child(row)


func _chip(category: String, part: String, words: String, on: bool) -> Button:
	var button := Button.new()
	button.text = words
	button.custom_minimum_size = Vector2(140, 34)
	button.toggle_mode = true
	button.button_pressed = on
	button.pressed.connect(func() -> void: _pick(category, part))
	return button


func _pick(category: String, part: String) -> void:
	WeaponBuild.apply_part(kind, category, part)
	_refresh()


func _optic_wants(kind_id: String) -> Array[String]:
	var iron := "iron" if not _part_named(kind_id, "optic", "iron").is_empty() else "factory"
	var dot := "red_dot" if not _part_named(kind_id, "optic", "red_dot").is_empty() else "reflex"
	var holo := "holo2" if not _part_named(kind_id, "optic", "holo2").is_empty() else "holo"
	var made: Array[String] = []
	for want: String in [iron, dot, holo]:
		if want != "" and want not in made and not _part_named(kind_id, "optic", want).is_empty():
			made.append(want)
	return made


func _chip_label(category: String, part: Dictionary) -> String:
	if category == "optic":
		match String(part["id"]):
			"iron", "factory":
				return "IRON SIGHTS"
			"red_dot", "reflex":
				return "RED-DOT SIGHT"
			"holo2", "holo":
				return "2X TACTICAL HOLO"
	if category == "muzzle" and String(part["id"]) == "flash_hider":
		return "STANDARD"
	if category == "magazine" and String(part["id"]) == "extended":
		return "EXTENDED MAG"
	if category == "underbarrel":
		match String(part["id"]):
			"bare":
				return "NO GRIP"
			"angled":
				return "ANGLED GRIP"
			"vertical":
				return "VERTICAL GRIP"
	return String(part["label"])


func _part_named(kind_id: String, category: String, want: String) -> Dictionary:
	for part: Dictionary in WeaponBuild.parts(kind_id, category):
		if String(part["id"]) == want:
			return part
	return {}


func _stat_line() -> String:
	var mag := WeaponBuild.mag_size(kind, int(Weapons.spec(kind).get("mag", 0)))
	var bits: PackedStringArray = [
		"Mag %d" % mag,
		"Reload x%.2f" % WeaponBuild.reload_scale(kind),
		"Recoil x%.2f" % WeaponBuild.recoil_scale(kind),
		"Spread x%.2f" % WeaponBuild.spread_scale(kind),
		"Attract x%.2f" % WeaponBuild.stimuli_scale(kind),
	]
	var sight: Dictionary = WeaponSights.gun(kind)
	if not sight.is_empty():
		bits.append("ADS x%.2f" % float(sight.get("zoom", 1.0)))
	return "   ".join(bits)


func _label(words: String, size: int, tint: Color) -> Label:
	var label := Label.new()
	label.text = words
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", tint)
	return label

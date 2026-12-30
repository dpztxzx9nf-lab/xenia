extends CanvasLayer
## Fast field overlay for the firearm in hand: muzzle, optic, magazine and grip.
## Choices write straight through WeaponBuild so the next session keeps them.

## Someone wants the blueprint mods instead. Only the benches of the open world listen.
signal mods_wanted
## Someone wants the full Gunsmith studio. Only the bench at the Gun Range listens.
signal studio_wanted

const HUD_PREFS := preload("res://scripts/hud_preferences.gd")

const Glass := preload("res://scripts/hud/glass.gd")
const Sheet := preload("res://scripts/hud/sheet.gd")

const WIDE := 510.0
const FROM_LEFT := 72.0  # It stands to the side, so that the gun in hand shows what each part does to it.
const FIELD: Array[Dictionary] = [
	{"id": "muzzle", "label": "Muzzle", "want": ["flash_hider", "suppressor", "compensator"]},
	{"id": "optic", "label": "Sight", "want": ["iron", "factory", "red_dot", "reflex", "holo2", "holo"]},
	{"id": "magazine", "label": "Magazine", "want": ["standard", "extended"]},
	{"id": "underbarrel", "label": "Grip", "want": ["bare", "angled", "vertical"]},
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
	if _studio.visible and Controller.in_hand():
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
	dim.color = Color(0.03, 0.024, 0.047, 0.12)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)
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
	stack.add_child(top)
	_title = Sheet.words("", 26, Glass.INK, 700)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_title)
	_close = Sheet.button("Close", close)
	_close.custom_minimum_size.y = 38.0
	top.add_child(_close)
	_stats = Sheet.words("", 15, Glass.SOFT, 500)
	_stats.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	stack.add_child(_stats)
	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", 14)
	stack.add_child(_rows)
	_mods = Sheet.button("Blueprint mods", func() -> void: mods_wanted.emit())
	stack.add_child(_mods)
	_studio = Sheet.button("Gunsmith studio", func() -> void: studio_wanted.emit())
	_studio.name = "OpenStudio"
	Sheet.main(_studio)
	stack.add_child(_studio)


func _refresh() -> void:
	if not _open or _rows == null:
		return
	_panel.scale = Vector2.ONE * HUD_PREFS.hud_scale()
	var gun: Dictionary = Weapons.spec(kind)
	_title.text = String(gun.get("label", kind))
	_stats.text = _stat_line()
	_mods.visible = not mods_wanted.get_connections().is_empty()
	_studio.visible = not studio_wanted.get_connections().is_empty()
	var held := get_viewport().gui_get_focus_owner()
	var spot := String(held.get_meta(&"spot", "")) if held and _rows.is_ancestor_of(held) else ""
	for child in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()
	for field: Dictionary in FIELD:
		var category := String(field["id"])
		if category not in WeaponBuild.slots(kind):
			continue
		var row := VBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		# A blueprint mod covers what is fitted under it.
		var over := WeaponBuild.Mods.holding(kind, category)
		row.add_child(Sheet.words(String(field["label"]) + ("" if over == "" else "  ·  under the %s" % String(WeaponBuild.Mods.SPECS[over]["short"]).to_lower()), 14, Glass.SOFT))
		var picks := HFlowContainer.new()
		picks.add_theme_constant_override("h_separation", 6)
		picks.add_theme_constant_override("v_separation", 6)
		var chosen := WeaponBuild.part_id(kind, category)
		var shown := 0
		var wants: Array = _optic_wants(kind) if category == "optic" else (field["want"] as Array).duplicate()
		if chosen not in wants:  # From the Gunsmith, which has more of them.
			wants.insert(maxi(wants.size() - 1, 0), chosen)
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
		for chip: Button in picks.get_children():
			if spot != "" and chip.get_meta(&"spot") == spot:
				chip.grab_focus()


func _chip(category: String, part: String, words: String, on: bool) -> Button:
	var button := Sheet.button(words, func() -> void: _pick(category, part))
	button.custom_minimum_size = Vector2(104.0, 40.0)
	button.set_meta(&"spot", category + part)
	Sheet.dress(button, on)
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
				return "Iron sights"
			"red_dot":
				return "Red dot"
			"holo":
				return "Holo"
			"holo2":
				return "2× holo"
	if category == "muzzle" and String(part["id"]) == "flash_hider":
		return "Standard"
	if category == "magazine" and String(part["id"]) == "extended":
		return "Extended"
	if category == "underbarrel":
		match String(part["id"]):
			"bare":
				return "None"
			"angled":
				return "Angled"
			"vertical":
				return "Vertical"
	return "Standard" if String(part["id"]) == "standard" else Glass.calm(part["label"])


func _part_named(kind_id: String, category: String, want: String) -> Dictionary:
	for part: Dictionary in WeaponBuild.parts(kind_id, category):
		if String(part["id"]) == want:
			return part
	return {}


## What it holds, and what the parts on it change. Nothing is said of what they leave alone.
func _stat_line() -> String:
	var bits: PackedStringArray = ["%d rounds" % WeaponBuild.mag_size(kind, int(Weapons.spec(kind).get("mag", 0)))]
	var sight: Dictionary = WeaponSights.gun(kind)
	if not sight.is_empty():
		bits.append("%s× zoom" % String.num(float(sight.get("zoom", 1.0)), 2))
	for row: Array in [
		["Recoil", WeaponBuild.recoil_scale(kind)], ["Spread", WeaponBuild.spread_scale(kind)],
		["Reload time", WeaponBuild.reload_scale(kind)], ["Noise", WeaponBuild.stimuli_scale(kind)],
	]:
		var change := roundi((float(row[1]) - 1.0) * 100.0)
		if change != 0:
			bits.append("%s %s%d%%" % [row[0], "+" if change > 0 else "−", absi(change)])
	return "   ·   ".join(bits)

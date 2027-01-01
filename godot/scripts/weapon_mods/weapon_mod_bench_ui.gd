extends CanvasLayer
## The blueprint side of the Weapon Bench, for the weapon in hand: a card for each mod it can
## carry, with what it does, what it costs and one button that buys the blueprint, builds the
## part, bolts it on or takes it off, whichever is next.

## Back to the ordinary attachments.
signal parts_wanted

const PadFocus := preload("res://scripts/hud/pad_focus.gd")
const HUD_PREFS := preload("res://scripts/hud_preferences.gd")
const Registry := preload("res://scripts/weapon_mods/blueprint_registry.gd")
const Icons := preload("res://scripts/weapon_mods/weapon_mod_icons.gd")
const Glass := preload("res://scripts/hud/glass.gd")
const Sheet := preload("res://scripts/hud/sheet.gd")

const SIZE := Vector2(760.0, 560.0)

var player: Node
var kind := ""

var _open := false
var _was_mouse := Input.MOUSE_MODE_CAPTURED
var _mods: Node3D
var _panel: PanelContainer
var _title: Label
var _purse: Label
var _cards: VBoxContainer
var _parts: Button
var _buttons: Dictionary[String, Button] = {}


func _init() -> void:
	name = "WeaponModBench"
	layer = 12
	visible = false


func _ready() -> void:
	_build()
	PadFocus.new().attach(_panel, close)
	Settings.changed.connect(_refresh)


func is_open() -> bool:
	return _open


## With the weapon in hand, or with another one that is carried.
func open_for(who: Node, gun := "") -> bool:
	player = who
	_mods = get_tree().get_first_node_in_group("weapon_mods") as Node3D
	if player == null or _mods == null or _open:
		return false
	kind = gun if gun != "" else String(player.get("weapon"))
	if Registry.for_weapon(kind).is_empty():
		return false
	_open = true
	visible = true
	_was_mouse = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	player.overlay_locked = true
	_deal()
	_refresh()
	for id in _buttons:
		if not _buttons[id].disabled:
			_buttons[id].grab_focus()
			break
	return true


func close() -> void:
	if not _open:
		return
	_open = false
	visible = false
	if is_instance_valid(player):
		player.overlay_locked = false
	Input.mouse_mode = _was_mouse


func _process(_delta: float) -> void:
	if _open and (Boot.map_open or player.get("dying") == true or player.get("in_match") == true or Input.is_action_just_pressed("ui_cancel")):
		close()


## What the button of a mod does next, and whether it can: [words, enabled].
func offer(id: String) -> Array:
	var spec: Dictionary = Registry.SPECS[id]
	if not Registry.fits(kind, id):
		return ["Does not fit", false]
	if not _mods.knows(id) and not _mods.built(kind, id):
		return ["Buy blueprint\n%d hardware + %d scrap" % spec["price"], _mods.can_pay(spec["price"])]
	if not _mods.built(kind, id):
		return ["Build\n%d hardware + %d scrap" % _mods.craft_price(id), _mods.can_pay(_mods.craft_price(id))]
	return ["Take off" if _mods.is_fitted(kind, id) else "Bolt on", true]


func press(id: String) -> bool:
	var done := false
	if not _mods.knows(id) and not _mods.built(kind, id):
		done = Registry.fits(kind, id) and _mods.buy(id)
	elif not _mods.built(kind, id):
		done = _mods.craft(kind, id)
	elif _mods.is_fitted(kind, id):
		done = _mods.take_off(kind, id)
	else:
		done = _mods.fit(kind, id)
	if player.get("_audio"):
		player._audio.play_cue("buy" if done else "deny")
	_refresh()
	return done


## The Black Market parts that this weapon already has.
func bought() -> Array[String]:
	return Registry.MARKET.filter(func(id: String) -> bool: return _mods.built(kind, id))


func _build() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.024, 0.047, 0.35)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)
	_panel = PanelContainer.new()
	_panel.set_anchors_preset(Control.PRESET_CENTER)
	_panel.offset_left = -SIZE.x * 0.5
	_panel.offset_right = SIZE.x * 0.5
	_panel.offset_top = -SIZE.y * 0.5
	_panel.offset_bottom = SIZE.y * 0.5
	_panel.pivot_offset = SIZE * 0.5
	add_child(_panel)
	Sheet.frost(_panel)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 14)
	_panel.add_child(stack)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	stack.add_child(top)
	_title = Sheet.words("", 26, Glass.INK, 700)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_title)
	_purse = Sheet.words("", 17)
	top.add_child(_purse)
	_parts = Sheet.button("Attachments", func() -> void: parts_wanted.emit())
	top.add_child(_parts)
	top.add_child(Sheet.button("Close", close))
	_cards = VBoxContainer.new()
	_cards.add_theme_constant_override("separation", 8)
	_cards.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	scroll.add_child(_cards)
	stack.add_child(scroll)


func _deal() -> void:
	_buttons.clear()
	for old in _cards.get_children():
		_cards.remove_child(old)
		old.queue_free()
	for id: String in Registry.for_weapon(kind) + bought():
		var spec: Dictionary = Registry.SPECS[id]
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", Glass.pane(Glass.CELL, 16, Vector2(18, 14)))
		_cards.add_child(card)
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 14)
		card.add_child(line)
		var icon := Control.new()
		icon.custom_minimum_size = Vector2(56, 56)
		icon.draw.connect(func() -> void: Icons.draw(icon, id, icon.size * 0.5, 22.0, spec["tint"]))
		line.add_child(icon)
		var words := VBoxContainer.new()
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(words)
		words.add_theme_constant_override("separation", 2)
		words.add_child(Sheet.words(spec["label"], 18))
		var effect := Sheet.words(spec["effect"], 15, Glass.SOFT, 500)
		effect.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		words.add_child(effect)
		var button := Sheet.button("", press.bind(id))
		button.custom_minimum_size = Vector2(168.0, 44.0)
		button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		line.add_child(button)
		_buttons[id] = button


func _refresh() -> void:
	if not _open:
		return
	_panel.scale = Vector2.ONE * HUD_PREFS.hud_scale()
	_title.text = "%s mods" % String(Weapons.spec(kind).get("label", kind))
	var held: Array = _mods.wallet()
	_purse.text = "%d hardware   ·   %d scrap" % [held[0], held[1]]
	_parts.visible = not Weapons.is_melee(kind)
	for id in _buttons:
		var next := offer(id)
		_buttons[id].text = next[0]
		_buttons[id].disabled = not next[1]
		if next[1] and not _mods.is_fitted(kind, id):
			Sheet.main(_buttons[id])
		else:
			Sheet.dress(_buttons[id])

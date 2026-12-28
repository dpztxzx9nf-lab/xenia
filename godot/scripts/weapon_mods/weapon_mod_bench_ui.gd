extends CanvasLayer
## The blueprint side of the Weapon Bench, for the weapon in hand: a card for each mod it can
## carry, with what it does, what it costs and one button that buys the blueprint, builds the
## part, bolts it on or takes it off, whichever is next.

## Back to the ordinary attachments.
signal parts_wanted

const UiKit := preload("res://scripts/hud/ui_kit.gd")
const HUD_PREFS := preload("res://scripts/hud_preferences.gd")
const Registry := preload("res://scripts/weapon_mods/blueprint_registry.gd")
const Icons := preload("res://scripts/weapon_mods/weapon_mod_icons.gd")

const INK := UiKit.INK
const GOLD := UiKit.AMBER
const MUTED := UiKit.MUTED
const PLATE := Color(UiKit.PLATE, 0.94)
const CARD := Color(UiKit.CARD, 0.95)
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
	Settings.changed.connect(_refresh)


func is_open() -> bool:
	return _open


func open_for(who: Node) -> bool:
	player = who
	_mods = get_tree().get_first_node_in_group("weapon_mods") as Node3D
	if player == null or _mods == null or _open:
		return false
	kind = String(player.get("weapon"))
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
		return ["DOES NOT FIT THIS WEAPON", false]
	if not _mods.knows(id) and not _mods.built(kind, id):
		return ["BUY BLUEPRINT   $%d + %d SCRAP" % spec["price"], _mods.can_pay(spec["price"])]
	if not _mods.built(kind, id):
		return ["BUILD   $%d + %d SCRAP" % spec["craft"], _mods.can_pay(spec["craft"])]
	return ["TAKE OFF" if _mods.is_fitted(kind, id) else "BOLT ON", true]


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
	dim.color = Color(UiKit.NIGHT, 0.55)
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
	_panel.add_theme_stylebox_override("panel", _skin(PLATE, GOLD, 18))
	add_child(_panel)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 10)
	_panel.add_child(stack)
	_title = _label("", 26, GOLD)
	stack.add_child(_title)
	_purse = _label("", 17, INK)
	stack.add_child(_purse)
	_cards = VBoxContainer.new()
	_cards.add_theme_constant_override("separation", 10)
	_cards.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	scroll.add_child(_cards)
	stack.add_child(scroll)
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 10)
	stack.add_child(foot)
	_parts = _button("ATTACHMENTS", func() -> void: parts_wanted.emit())
	foot.add_child(_parts)
	foot.add_child(_button("CLOSE", close))


func _deal() -> void:
	_buttons.clear()
	for old in _cards.get_children():
		_cards.remove_child(old)
		old.queue_free()
	for id: String in Registry.for_weapon(kind) + bought():
		var spec: Dictionary = Registry.SPECS[id]
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", _skin(CARD, spec["tint"], 12))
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
		words.add_child(_label(String(spec["label"]).to_upper(), 19, spec["tint"]))
		words.add_child(_label(spec["blurb"], 15, MUTED))
		var effect := _label(spec["effect"], 16, INK)
		effect.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		words.add_child(effect)
		var button := _button("", press.bind(id))
		words.add_child(button)
		_buttons[id] = button


func _refresh() -> void:
	if not _open:
		return
	_panel.scale = Vector2.ONE * HUD_PREFS.hud_scale()
	_title.text = "%s  ·  BLUEPRINT MODS" % String(Weapons.spec(kind).get("label", kind)).to_upper()
	var held: Array = _mods.wallet()
	_purse.text = "$ %d      SCRAP  %d" % [held[0], held[1]]
	_parts.visible = not Weapons.is_melee(kind)
	for id in _buttons:
		var next := offer(id)
		_buttons[id].text = next[0]
		_buttons[id].disabled = not next[1]


static func _skin(back: Color, edge: Color, margin: int) -> StyleBoxFlat:
	var skin := StyleBoxFlat.new()
	skin.bg_color = back
	skin.border_color = edge
	skin.set_border_width_all(2)
	skin.set_corner_radius_all(6)
	skin.set_content_margin_all(margin)
	return skin


static func _button(words: String, press_it: Callable) -> Button:
	var button := Button.new()
	button.text = words
	button.custom_minimum_size.y = 36
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pressed.connect(press_it)
	return button


static func _label(words: String, size: int, tint: Color) -> Label:
	var label := Label.new()
	label.text = words
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", tint)
	return label

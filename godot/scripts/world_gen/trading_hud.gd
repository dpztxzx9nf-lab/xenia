extends CanvasLayer
## Cash and Scrap chips, live bounty strip, completion banner, and the Trading Post / Bounties overlays.

const TopBanners := preload("res://scripts/hud/top_banners.gd")
const HUD_PREFS := preload("res://scripts/hud_preferences.gd")

const INK := Color("FFF4D6")
const GOLD := Color("F7B317")
const CASH := Color("E8C547")
const EMERALD := Color("3DDC97")
const SCRAP := Color("D4A054")
const STEEL := Color("9AA7B8")
const GREEN := Color("6FE07F")
const AMBER := Color("FFB03A")
const MUTED := Color("B4BDC8")
const SLATE := Color(0.06, 0.08, 0.11, 0.92)
const PLATE := Color(0.045, 0.07, 0.10, 0.94)
## The key for each row of the shop, from the top.
const ROW_KEYS: Array[Key] = [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9, KEY_0, KEY_MINUS, KEY_EQUAL]
const ROW_NAMES := "1234567890-="

var keeper: Node
var _chip: Label
var _scrap_chip: Label
var _strip: VBoxContainer
var _tracked: Array = []
var _banner: Control
var _big: Label
var _small: Label
var _fade: Tween
var _shop: PanelContainer
var _board: PanelContainer
var _shop_note: Label
var _board_note: Label
var _shop_rows: VBoxContainer
var _board_rows: VBoxContainer
var _scrap_shop: Label
var _open := ""
var _filled: Variant = null  # What the open list was last written from, so that it is only written again for something new.
var _was_mouse := Input.MOUSE_MODE_CAPTURED


func _init() -> void:
	name = "TradingHud"
	layer = 8


func _ready() -> void:
	_chip = _label(16, CASH)
	_chip.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_chip.position = Vector2(18, 18)
	add_child(_chip)
	_scrap_chip = _label(16, SCRAP)
	_scrap_chip.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_scrap_chip.position = Vector2(18, 40)
	add_child(_scrap_chip)
	_strip = VBoxContainer.new()
	_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_strip.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	_strip.position = Vector2(18, -40)
	_strip.add_theme_constant_override("separation", 4)
	add_child(_strip)
	_banner = Control.new()
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_banner.offset_top = 86.0
	_banner.modulate.a = 0.0
	add_child(_banner)
	TopBanners.join(_banner, TopBanners.Row.TRADE)
	_big = _label(26, GOLD)
	_big.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_big.position = Vector2(-360, 0)
	_big.size = Vector2(720, 32)
	_banner.add_child(_big)
	_small = _label(16, INK)
	_small.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_small.position = Vector2(-360, 30)
	_small.size = Vector2(720, 24)
	_banner.add_child(_small)
	_shop = _panel()
	_board = _panel()
	_shop_rows = _shop.get_node("Body/Scroll/Rows")
	_board_rows = _board.get_node("Body/Scroll/Rows")
	_shop_note = _shop.get_node("Body/Note")
	_board_note = _board.get_node("Body/Note")
	_scrap_shop = _shop.get_node("Body/Head")
	_apply_settings()
	Settings.changed.connect(_apply_settings)


func _process(_delta: float) -> void:
	visible = not Boot.map_open
	if keeper:
		_chip.text = "$  %d" % int(keeper.cash)
		_tint(_chip, EMERALD if int(keeper.cash) > 0 else CASH)
		_scrap_chip.text = "SCRAP  %d" % int(keeper.scrap)
		_tint(_scrap_chip, SCRAP if int(keeper.scrap) > 0 else STEEL)


## Setting a theme colour lays the label out again, even when it is the one it has.
static func _tint(label: Label, tint: Color) -> void:
	if label.get_theme_color("font_color") != tint:
		label.add_theme_color_override("font_color", tint)


func ui_open() -> bool:
	return _open != ""


## Cash and Scrap, for the corner they share with other widgets.
func money_chips() -> Array:
	return [_chip, _scrap_chip]


func chip_text() -> String:
	return "%s\n%s" % [_chip.text if _chip else "", _scrap_chip.text if _scrap_chip else ""]


func showing_banner() -> String:
	return _big.text if _banner.modulate.a > 0.05 else ""


func tracker_text() -> String:
	var lines: PackedStringArray = []
	for child in _strip.get_children():
		if child is Label:
			lines.append((child as Label).text)
	return "\n".join(lines)


## Asked every frame, so the lines are only made again when they say something new.
func refresh_tracker(rows: Array) -> void:
	var said: Array = rows.map(func(row: Dictionary) -> Array: return [String(row.get("line", "")), bool(row.get("done", false))])
	if said == _tracked:
		return
	_tracked = said
	for child in _strip.get_children():
		child.queue_free()
	if rows.is_empty():
		return
	var head := _label(13, AMBER)
	head.text = "BOUNTIES"
	_strip.add_child(head)
	for row: Dictionary in rows:
		var line := _label(14, GREEN if bool(row.get("done", false)) else INK)
		line.text = String(row.get("line", ""))
		_strip.add_child(line)


func announce(title: String, note: String) -> void:
	_big.text = title
	_small.text = note
	_banner.modulate.a = 1.0
	if _fade:
		_fade.kill()
	_fade = create_tween()
	_fade.tween_interval(2.4)
	_fade.tween_property(_banner, "modulate:a", 0.0, 0.45)


func open_shop(who: Node, cash: int, scrap: int, goods: Array) -> void:
	_open_panel("shop", who)
	_scrap_shop.text = "TRADING POST    $ %d    SCRAP  %d" % [cash, scrap]
	_shop_note.text = "Row key to buy    X exchange Scrap    H harvest    I sell Ingot    E or ESC close"
	_filled = null
	_fill_shop(goods, cash, scrap)


func open_board(who: Node, rows: Array) -> void:
	_open_panel("board", who)
	_board.get_node("Body/Head").text = "BOUNTIES BOARD"
	_board_note.text = "Claim a finished bounty    E or ESC close"
	_fill_board(rows)


func close() -> void:
	if _open == "":
		return
	_open = ""
	_shop.visible = false
	_board.visible = false
	visible = not Boot.map_open
	if keeper and keeper.player and keeper.player.get("overlay_locked") != null:
		keeper.player.overlay_locked = false
	Input.mouse_mode = _was_mouse


func refresh_shop(cash: int, scrap: int, goods: Array) -> void:
	if _open != "shop":
		return
	_scrap_shop.text = "TRADING POST    $ %d    SCRAP  %d" % [cash, scrap]
	_fill_shop(goods, cash, scrap)


func refresh_board(rows: Array) -> void:
	if _open != "board":
		return
	_fill_board(rows)


func note(text: String) -> void:
	if _open == "shop":
		_shop_note.text = text
	elif _open == "board":
		_board_note.text = text


func _open_panel(which: String, who: Node) -> void:
	_open = which
	_filled = 0
	_shop.visible = which == "shop"
	_board.visible = which == "board"
	_was_mouse = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if who and who.get("overlay_locked") != null:
		who.overlay_locked = true


func _fill_shop(goods: Array, cash: int, scrap: int) -> void:
	# This is asked every frame. Made again each time, a button would be gone before the click ends.
	var offers: Array = keeper.sell_rows() if keeper.has_method("sell_rows") else []
	var held: Array = keeper.SCRAP_BUYS.keys().map(keeper.pack_stock)
	var wanted := "%d %d %s %s %s %s" % [cash, scrap, goods, offers, held, keeper.botany_page]
	if wanted == _filled:
		return
	_filled = wanted
	for child in _shop_rows.get_children():
		child.queue_free()
	for i in goods.size():
		var item: Dictionary = goods[i]
		var row := Button.new()
		row.text = "%s   %s" % [ROW_NAMES[i], String(item.get("line", "%s    $%d" % [item["label"], int(item["price"])]))]
		row.disabled = bool(item.get("off", cash < int(item["price"])))
		row.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var id := String(item["id"])
		row.pressed.connect(func() -> void: keeper.buy(id))
		_shop_rows.add_child(row)
	if keeper.botany_page:
		return
	var swap := Button.new()
	swap.text = "X   Exchange %d Scrap for $%d" % [keeper.EXCHANGE_SCRAP, keeper.EXCHANGE_CASH]
	swap.disabled = scrap < int(keeper.EXCHANGE_SCRAP)
	swap.alignment = HORIZONTAL_ALIGNMENT_LEFT
	swap.pressed.connect(func() -> void: keeper.exchange())
	_shop_rows.add_child(swap)
	if keeper._market() != null:
		var harvest := Button.new()
		harvest.text = "H   %s" % keeper.Botany.DOOR["line"]
		harvest.alignment = HORIZONTAL_ALIGNMENT_LEFT
		harvest.pressed.connect(func() -> void: keeper.buy(keeper.Botany.PAGE))
		_shop_rows.add_child(harvest)
	for offer: Dictionary in offers:
		var sell := Button.new()
		sell.text = "Sell  %s    $%d" % [String(offer["label"]), int(offer["price"])]
		sell.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var slot := int(offer["slot"])
		sell.pressed.connect(func() -> void: keeper.sell_slot(slot))
		_shop_rows.add_child(sell)
	for id: String in keeper.SCRAP_BUYS:
		var stock: int = keeper.pack_stock(id)
		if stock < 1:
			continue
		var trade := Button.new()
		trade.text = "I   Sell  %s  (%d held)    +%d Scrap" % [keeper.SCRAP_BUYS[id]["label"], stock, keeper.SCRAP_BUYS[id]["price"]]
		trade.alignment = HORIZONTAL_ALIGNMENT_LEFT
		trade.pressed.connect(func() -> void: keeper.sell_for_scrap(id))
		_shop_rows.add_child(trade)


func _fill_board(rows: Array) -> void:
	var now := hash(rows)
	if now == _filled:
		return
	_filled = now
	for child in _board_rows.get_children():
		child.queue_free()
	for i in rows.size():
		var item: Dictionary = rows[i]
		var row := Button.new()
		if not bool(item.get("done", false)):
			row.text = "%d   %s" % [i + 1, String(item.get("line", item.get("title", "")))]
			row.disabled = true
		else:
			var extra := ""
			if int(item.get("scrap", 0)) > 0:
				extra = "  +%d Scrap" % int(item["scrap"])
			row.text = "%d   CLAIM  %s    +$%d  +%d XP%s" % [i + 1, String(item.get("title", "")), int(item.get("cash", 0)), int(item.get("xp", 0)), extra]
		var slot := i
		row.pressed.connect(func() -> void: keeper.claim(slot))
		_board_rows.add_child(row)


func _unhandled_input(event: InputEvent) -> void:
	if _open == "":
		return
	if event.is_action_pressed("interact") or event.is_action_pressed("ui_cancel") or event.is_action_pressed("pad_back"):
		keeper.close_ui()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_X and _open == "shop":
			if not keeper.botany_page:
				keeper.exchange()
			get_viewport().set_input_as_handled()
			return
		if event.physical_keycode == KEY_H and _open == "shop":
			keeper.buy(keeper.Botany.BACK if keeper.botany_page else keeper.Botany.PAGE)
			get_viewport().set_input_as_handled()
			return
		if event.physical_keycode == KEY_I and _open == "shop":
			keeper.sell_for_scrap("ingot")
			get_viewport().set_input_as_handled()
			return
		var n := ROW_KEYS.find(event.physical_keycode)
		if n >= 0:
			var goods: Array = keeper.goods()
			if _open == "shop" and n < goods.size():
				keeper.buy(String(goods[n]["id"]))
			elif _open == "board":
				keeper.claim(n)
			get_viewport().set_input_as_handled()


func _panel() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.visible = false
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -300
	panel.offset_right = 300
	panel.offset_top = -280
	panel.offset_bottom = 280
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	var style := StyleBoxFlat.new()
	style.bg_color = PLATE
	style.set_corner_radius_all(8)
	style.set_content_margin_all(16)
	style.border_color = GOLD
	style.set_border_width_all(1)
	panel.add_theme_stylebox_override("panel", style)
	add_child(panel)
	var body := VBoxContainer.new()
	body.name = "Body"
	body.add_theme_constant_override("separation", 8)
	panel.add_child(body)
	var head := _label(20, GOLD)
	head.name = "Head"
	body.add_child(head)
	var scroll := ScrollContainer.new()
	scroll.name = "Scroll"
	scroll.custom_minimum_size = Vector2(0, 360)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(scroll)
	var rows := VBoxContainer.new()
	rows.name = "Rows"
	rows.add_theme_constant_override("separation", 6)
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(rows)
	var note := _label(14, MUTED)
	note.name = "Note"
	body.add_child(note)
	return panel


func _label(size: int, tint: Color) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", tint)
	return label


func _apply_settings() -> void:
	HUD_PREFS.contrast_label(_chip)
	HUD_PREFS.contrast_label(_scrap_chip)
	HUD_PREFS.contrast_label(_big)
	HUD_PREFS.contrast_label(_small)

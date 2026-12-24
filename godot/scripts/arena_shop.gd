extends PanelContainer

## The supply counter: prices, what each player has bought, and the buying screen.

signal buy(item: String)
signal closed

const GUNS := {
	"uzi": 500, "sawed_off": 600, "deagle": 750, "mossberg": 900,
	"mpx": 1000, "rattler": 1300, "ak": 1400, "m4": 1500, "scar": 1700,
	"bolt": 1100, "svch": 2000, "mac1014": 2000, "chainsaw": 2200,
	"lmg_tan": 3000, "cal50": 3600, "rpg": 4000, "revolver": 950, "crossbow": 1250,
	"combat_knife": 300, "camp_hatchet": 450, "crowbar": 500, "iron_club": 550,
	"baseball_bat": 700, "machete": 900, "fire_axe": 1400,
}
const UPGRADES := {
	"ammo": {"name": "FULL AMMO", "note": "Refill every gun you own", "price": 400, "step": 0, "max": 0},
	"medkit": {"name": "MEDKIT", "note": "Restore full health", "price": 300, "step": 0, "max": 0},
	"damage": {"name": "HARD HITTER", "note": "+20% damage", "price": 1200, "step": 1200, "max": 3},
	"armor": {"name": "PLATE VEST", "note": "+30 maximum health", "price": 1000, "step": 1000, "max": 3},
	"reload": {"name": "FAST HANDS", "note": "20% faster reloads", "price": 900, "step": 900, "max": 2},
}

## A mode may describe an upgrade in its own words.
var notes: Dictionary = {}
var _points: Label
var _note: Label
var _buttons: Dictionary = {}
var _state: Dictionary = {}


static func fresh_player() -> Dictionary:
	return {"points": 500, "kills": 0, "heads": 0, "guns": ["glock"], "damage": 0, "armor": 0, "reload": 0, "plates": 0.0}


## Price now, or -1 when it cannot be bought (again).
static func price(item: String, who: Dictionary) -> int:
	if GUNS.has(item):
		return -1 if item in who["guns"] else int(GUNS[item])
	if not UPGRADES.has(item):
		return -1
	var entry: Dictionary = UPGRADES[item]
	if entry["max"] == 0:
		return entry["price"]
	return -1 if who[item] >= entry["max"] else entry["price"] + entry["step"] * who[item]


static func grant(item: String, who: Dictionary) -> void:
	if GUNS.has(item):
		who["guns"].append(item)
	elif UPGRADES[item]["max"] > 0:
		who[item] += 1


static func max_health(who: Dictionary) -> float:
	return 100.0 + 30.0 * who["armor"]


func _ready() -> void:
	set_anchors_preset(Control.PRESET_CENTER)
	offset_left = -500
	offset_right = 500
	offset_top = -306
	offset_bottom = 306
	var skin := StyleBoxFlat.new()
	skin.bg_color = Color("171A21F5")
	skin.set_corner_radius_all(12)
	skin.set_content_margin_all(24)
	add_theme_stylebox_override("panel", skin)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 12)
	add_child(page)
	var top := HBoxContainer.new()
	page.add_child(top)
	var title := _text("SUPPLIES", 30, Color.WHITE)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	_points = _text("", 30, Color("FFC23D"))
	top.add_child(_points)
	page.add_child(_text("UPGRADES", 15, Color("B9B2B0")))
	var extras := GridContainer.new()
	extras.columns = 5
	_space(extras)
	page.add_child(extras)
	for item: String in UPGRADES:
		extras.add_child(_tile(item, 92))
	page.add_child(_text("WEAPONS", 15, Color("B9B2B0")))
	var guns := GridContainer.new()
	guns.columns = 7
	_space(guns)
	page.add_child(guns)
	var order := GUNS.keys()
	order.sort_custom(func(a: String, b: String) -> bool: return GUNS[a] < GUNS[b])
	for item: String in order:
		guns.add_child(_tile(item, 60))
	var foot := HBoxContainer.new()
	page.add_child(foot)
	_note = _text("The round keeps going while you shop.", 15, Color("B9B2B0"))
	_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(_note)
	var done := Button.new()
	done.text = "DONE"
	done.custom_minimum_size = Vector2(150, 44)
	done.pressed.connect(func() -> void: closed.emit())
	foot.add_child(done)
	hide()


func open(state: Dictionary) -> void:
	refresh(state)
	show()
	for item: String in _buttons:
		if not _buttons[item].disabled:
			_buttons[item].grab_focus()
			return
	_buttons["ammo"].grab_focus()


func refresh(state: Dictionary) -> void:
	_state = state
	_points.text = "%d POINTS" % state["points"]
	for item: String in _buttons:
		var button: Button = _buttons[item]
		var cost := price(item, state)
		var name: String = Weapons.spec(item)["label"] if GUNS.has(item) else UPGRADES[item]["name"]
		var lower := "%d" % cost if cost >= 0 else ("OWNED" if GUNS.has(item) else "MAXED")
		if UPGRADES.has(item):
			lower = "%s\n%s" % [notes.get(item, UPGRADES[item]["note"]), lower]
		button.text = "%s\n%s" % [name, lower]
		# Keep unaffordable items focusable so a controller can still move past them.
		button.disabled = cost < 0
		button.modulate.a = 1.0 if cost >= 0 and cost <= state["points"] else 0.45


func _tile(item: String, height: float) -> Button:
	var button := Button.new()
	button.custom_minimum_size = Vector2(0, height)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.add_theme_font_size_override("font_size", 15)
	for state: String in ["normal", "hover", "pressed", "focus", "disabled"]:
		var box := StyleBoxFlat.new()
		box.bg_color = {"hover": Color("3B414F"), "pressed": Color("6B4527"), "disabled": Color("23262E")}.get(state, Color("2B303B"))
		box.set_corner_radius_all(7)
		if state == "focus":
			box.draw_center = false
			box.border_color = Color("FFC23D")
			box.set_border_width_all(2)
		button.add_theme_stylebox_override(state, box)
	button.pressed.connect(func() -> void: buy.emit(item))
	_buttons[item] = button
	return button


func _space(grid: GridContainer) -> void:
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)


func _text(value: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label

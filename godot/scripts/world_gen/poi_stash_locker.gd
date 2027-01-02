extends Node3D
## Armoured stash lockers at the open-world places.
##
## Walk up, press the interact key, and a metal door swings open on a personal stash.
## Once opened, the door stays swung and the fresh-loot lamp goes dark, so a searched locker
## reads as used from a distance. Weapons keep the rarity they were found with. The stash
## lives in user://xenia_stash.json, scoped to the signed-in name when there is one.

const Aim := preload("res://scripts/aim_use.gd")
const Camp := preload("res://scripts/world_gen/props/camp_shapes.gd")
const Box := preload("res://scripts/audio/sound_box.gd")
const WorldTag := preload("res://scripts/hud/world_tag.gd")
const UiKit := preload("res://scripts/hud/ui_kit.gd")
const PadFocus := preload("res://scripts/hud/pad_focus.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const LootHud := preload("res://scripts/world_gen/loot_hud.gd")
const Rarity := preload("res://scripts/world_gen/loot_rarity.gd")
const HUD_PREFS := preload("res://scripts/hud_preferences.gd")

const SLOTS := 8
const MOST := 40  # What was carried over from the old camps may be more than one can put in.
const OPEN_ANGLE := deg_to_rad(102.0)
const OPEN_TIME := 0.42
const STASH_PATH := "user://xenia_stash.json"
const SEEN_FROM := 120.0

## [pad, x, z, yaw degrees]. Hub spots clear of loot crates, wrecks and camp supplies.
const SPOTS: Array[Array] = [
	[&"main_street", -16.2, -8.6, 180.0],
	[&"camp", 10.4, 6.2, -40.0],
	[&"timber_lodge", -18.6, -6.4, 90.0],
	[&"fire_lookout", 10.2, -6.8, 20.0],
	[&"desert_rose_motel", 14.0, 10.5, 0.0],
	[&"airfield", -38.0, -68.0, 0.0],
	[&"kelp_bay_port", 20.0, 18.0, 180.0],
	[&"lighthouse", 14.0, 22.0, -30.0],
	[&"kelp_bay_city", 57.0, -100.1, 0.0],
	[&"maple_heights", -58.5, 28.0, 150.0],
	[&"millbrook", 13.0, -28.6, 180.0],
	[&"cinder_ridge", -17.0, 62.0, 90.0],
	[&"silver_gulch", 14.4, -24.0, 0.0],
	[&"gull_cove", 9.0, 5.0, -90.0],
]

const AMBER := UiKit.AMBER
const INK := UiKit.INK

var lockers: Array[Dictionary] = []
var hud: LootHud
var stash: Array[Dictionary] = []
var supplies: Dictionary = {"ammo": 0, "armor": 0, "meds": 0}
static var first_path := STASH_PATH  # Tests put this elsewhere before the world is made.
var stash_path := first_path
## True while the file on disk could not be read and could not be moved aside.
var _unread := false
## When set, used instead of Account so a check can sign a name in.
var owner_name := ""
## What the prompt and the panel call it.
var title := "Stash Locker"
var room := SLOTS  # Guns that one can put in.
## Optional POI generators. Hubs with a generator only open while that set is running.
var generators = null

var _zone: Node3D
var _player: CharacterBody3D
var _open_i := -1
var _closes: Label
var _ui: CanvasLayer
var _panel: PanelContainer
var _heading: Label
var _list: VBoxContainer
var _held: Label
var _note: Label
var _voices: Array[AudioStreamPlayer3D] = []
var _next_voice := 0
var _ui_open := false
var _was_mouse := Input.MOUSE_MODE_CAPTURED


func setup(zone: Node3D, player: CharacterBody3D) -> void:
	name = "PoiStashLockers"
	_zone = zone
	_player = player


func _ready() -> void:
	if _zone:
		global_transform = _zone.global_transform
	hud = LootHud.new()
	hud.name = "StashHud"
	add_child(hud)
	Box.takes("locker")
	if not WorldSfx.silent:
		for i in 3:
			var voice := AudioStreamPlayer3D.new()
			voice.bus = WorldSfx.effects_bus()
			voice.max_distance = 28.0
			voice.unit_size = 6.0
			add_child(voice)
			_voices.append(voice)
	_build_ui()
	load_stash()
	if _zone:
		for i in SPOTS.size():
			lockers.append(_raise(i, SPOTS[i]))


func _process(_delta: float) -> void:
	if _ui_open and (Boot.map_open or (_player and (_player.dying or _player.in_match))):
		close_ui()


func tick(free: bool, key: String, pressed: bool) -> void:
	if _ui_open:
		hud.offer("", "")
		# On a controller the interact button is also "up", which moves through the list.
		if pressed and not Controller.in_hand() or Input.is_action_just_pressed("ui_cancel"):
			close_ui()
		return
	if not free:
		hud.offer("", "")
		return
	var locker := _near()
	if locker.is_empty():
		hud.offer("", "")
		return
	if not _powered(locker):
		hud.offer(key, title + " needs power")
		return
	hud.offer(key, "Open " + title)
	if pressed:
		open_locker(int(locker["id"]))
		hud.offer("", "")


func offered() -> String:
	return hud.offered() if hud else ""


func ui_open() -> bool:
	return _ui_open


func locker_count() -> int:
	return lockers.size()


func locker_at(i: int) -> Vector3:
	return lockers[i]["spot"] if i >= 0 and i < lockers.size() else Vector3.ZERO


func open_locker(i: int) -> void:
	if i < 0 or i >= lockers.size():
		return
	if not _powered(lockers[i]):
		return
	_mark_searched(lockers[i])
	_swing(lockers[i], true)
	if _player and _player.has_method("act"):
		_player.act("loot")
	_play(lockers[i]["node"].position + Vector3.UP * 1.1)
	_open_i = i
	_show_ui()


func close_ui() -> void:
	if not _ui_open:
		return
	_ui_open = false
	if _ui:
		_ui.visible = false
	if _player:
		_player.overlay_locked = false
	Input.mouse_mode = _was_mouse
	if _open_i >= 0 and _open_i < lockers.size() and not lockers[_open_i].get("searched", false):
		_swing(lockers[_open_i], false)
	_open_i = -1
	save_stash()


## Put the gun in hand into the stash, keeping its rarity. False if there is no room or no gun.
func bank_held() -> bool:
	if _player == null or _player.weapon == "" or Weapons.is_melee(_player.weapon):
		_say("No firearm to bank")
		return false
	if stash.size() >= room:
		_say("Stash is full")
		return false
	var kind: String = _player.weapon
	_player.unload_special(kind)
	var row := {
		"weapon": kind,
		"rarity": _player.loot_rarity_of(kind),
		"mag": int(_player._ammo.get(kind, {}).get("mag", 0)),
		"reserve": _player.spare_with(kind),
		"parts": GunParts.on(kind).duplicate(),
		"dirt": Carry.dirt_on(_player, kind),
	}
	stash.append(row)
	_player.drop_weapon(kind)
	save_stash()
	_refresh_ui()
	_say("Banked %s [%s]" % [Weapons.spec(kind).get("label", kind), Rarity.tier_name(row["rarity"])])
	return true


func withdraw(index: int) -> bool:
	if _player == null or index < 0 or index >= stash.size():
		return false
	var row: Dictionary = stash[index]
	var kind := String(row.get("weapon", "glock"))
	if _player.get("carry") and not _player.carry.can_take(kind):
		_say(_player.carry.refusal(kind))
		return false
	stash.remove_at(index)
	var tier := int(row.get("rarity", 0))
	Carry.take_used(_player, kind, tier, float(row.get("dirt", 0.0)), GunParts.in_row(kind, row))
	if _player._ammo.has(kind):
		# A gun of the same kind that is carried stays as it is, and may have a smaller magazine.
		var loaded := int(row.get("mag", _player._ammo[kind]["mag"]))
		var fits: int = mini(loaded, _player.mag_capacity(kind))
		_player._ammo[kind]["mag"] = fits
		_player._ammo[kind]["reserve"] = int(row.get("reserve", _player._ammo[kind]["reserve"])) + loaded - fits
	save_stash()
	_refresh_ui()
	_say("Withdrew %s [%s]" % [Weapons.spec(kind).get("label", kind), Rarity.tier_name(tier)])
	return true


func bank_supplies() -> bool:
	if _player == null:
		return false
	var moved := false
	if _player.armor >= 10.0:
		_player.give_up(0.0, 10.0)
		supplies["armor"] = int(supplies["armor"]) + 1
		moved = true
	if _player.health > 40.0:
		_player.give_up(15.0, 0.0)
		supplies["meds"] = int(supplies["meds"]) + 1
		moved = true
	var kind: String = _player.weapon
	if kind != "" and _player._ammo.has(kind) and int(_player._ammo[kind]["reserve"]) >= 10:
		_player._ammo[kind]["reserve"] = int(_player._ammo[kind]["reserve"]) - 10
		supplies["ammo"] = int(supplies["ammo"]) + 1
		moved = true
	if not moved:
		_say("Nothing spare to bank")
		return false
	save_stash()
	_refresh_ui()
	_say("Supplies banked")
	return true


func withdraw_supplies() -> bool:
	if _player == null:
		return false
	var moved := false
	if int(supplies["armor"]) > 0:
		_player.add_armor(10.0)
		supplies["armor"] = int(supplies["armor"]) - 1
		moved = true
	if int(supplies["meds"]) > 0:
		_player.heal(15.0)
		supplies["meds"] = int(supplies["meds"]) - 1
		moved = true
	if int(supplies["ammo"]) > 0:
		_player.add_ammo()
		supplies["ammo"] = int(supplies["ammo"]) - 1
		moved = true
	if not moved:
		_say("No supplies stashed")
		return false
	save_stash()
	_refresh_ui()
	_say("Supplies withdrawn")
	return true


## Copy carried guns and spare supplies into the stash without taking them off the survivor.
## Used when an airlift extracts. Returns how many items were secured.
func secure_extract() -> int:
	if _player == null:
		return 0
	var moved := 0
	for kind: String in _player.owned_weapons:
		if Weapons.is_melee(kind) or stash.size() >= room:
			continue
		var already := false
		for row: Dictionary in stash:
			if String(row.get("weapon", "")) == kind:
				already = true
				break
		if already:
			continue
		stash.append({
			"weapon": kind,
			"rarity": _player.loot_rarity_of(kind),
			"mag": int(_player._ammo.get(kind, {}).get("mag", 0)) if _player.loaded_round(kind) == "" else 0,
			"reserve": int(_player._ammo.get(kind, {}).get("reserve", 0)),
			"parts": [],  # Its parts stay on the one that is carried.
			"dirt": Carry.dirt_on(_player, kind),
		})
		moved += 1
	if _player.armor >= 10.0:
		supplies["armor"] = int(supplies["armor"]) + 1
		moved += 1
	if _player.health > 40.0:
		supplies["meds"] = int(supplies["meds"]) + 1
		moved += 1
	var held: String = _player.weapon
	if held != "" and _player._ammo.has(held) and int(_player._ammo[held]["reserve"]) >= 10:
		supplies["ammo"] = int(supplies["ammo"]) + 1
		moved += 1
	if moved > 0:
		save_stash()
	return moved


func save_stash() -> void:
	var blob := _read_file()
	if _unread:
		push_error("The stash save could not be read. It is kept as it was.")
		return
	blob[_slot_key()] = {"weapons": stash.duplicate(true), "supplies": supplies.duplicate()}
	var file := FileAccess.open(stash_path, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(blob, "\t"))


func load_stash() -> void:
	stash.clear()
	supplies = {"ammo": 0, "armor": 0, "meds": 0}
	var blob := _read_file()
	var mine: Variant = blob.get(_slot_key(), {})
	if typeof(mine) != TYPE_DICTIONARY:
		return
	var guns: Variant = mine.get("weapons", [])
	if typeof(guns) == TYPE_ARRAY:
		for row in guns:
			if typeof(row) != TYPE_DICTIONARY:
				continue
			var kind := Weapons.resolve(String(row.get("weapon", "")))
			if kind == "" or Weapons.spec(kind).is_empty():
				continue  # Blades are let through: some came here from the old camps, see old_camps.gd.
			stash.append({
				"weapon": kind,
				"rarity": Rarity.clamp_tier(int(row.get("rarity", 0))),
				"mag": maxi(0, int(row.get("mag", 0))),
				"reserve": maxi(0, int(row.get("reserve", 0))),
				"parts": GunParts.in_row(kind, row),
				"dirt": clampf(float(row.get("dirt", 0.0)), 0.0, 1.0),
			})
			if stash.size() >= MOST:
				break
	var bag: Variant = mine.get("supplies", {})
	if typeof(bag) == TYPE_DICTIONARY:
		supplies["ammo"] = maxi(0, int(bag.get("ammo", 0)))
		supplies["armor"] = maxi(0, int(bag.get("armor", 0)))
		supplies["meds"] = maxi(0, int(bag.get("meds", 0)))


## Guns and supplies that come from elsewhere, all of them, whether there is room or not.
func take_in(guns: Array, more: Dictionary) -> void:
	stash.append_array(guns)
	for kind: String in more:
		supplies[kind] = int(supplies.get(kind, 0)) + int(more[kind])
	save_stash()


func _slot_key() -> String:
	var who := owner_name
	if who == "" and Account.signed_in:
		who = Account.player_name
	who = who.strip_edges()
	return who if who != "" else "local"


func _read_file() -> Dictionary:
	if not FileAccess.file_exists(stash_path):
		_unread = false
		return {}
	var file := FileAccess.open(stash_path, FileAccess.READ)
	if file == null:
		_unread = true
		push_error("The stash save could not be read. It is kept as it was.")
		return {}
	var words := file.get_as_text()
	file.close()
	var parsed: Variant = JSON.parse_string(words)
	if typeof(parsed) == TYPE_DICTIONARY:
		_unread = false
		return parsed
	# Never write over something that could not be read. The file is closed first, or Windows will not rename it.
	push_error("The stash save could not be read. It is kept as it was.")
	var kept := "%s.bad-%d" % [stash_path, int(Time.get_unix_time_from_system())]
	_unread = DirAccess.rename_absolute(ProjectSettings.globalize_path(stash_path), ProjectSettings.globalize_path(kept)) != OK
	return {}


func _powered(locker: Dictionary) -> bool:
	if generators == null or locker.is_empty():
		return true
	var i: int = generators.index_of(locker["pad"])
	return i < 0 or generators.powered(i)


func _near() -> Dictionary:
	var look := Aim.new(_player)
	for locker in lockers:
		look.thing(locker, locker["node"])
	var found: Variant = look.take()
	return found if found != null else {}


func _raise(index: int, row: Array) -> Dictionary:
	var pad: Dictionary = _zone.field.poi(row[0])
	var at := Vector3(pad["x"] + row[1], Places.height_at(pad["x"] + row[1], pad["z"] + row[2]), pad["z"] + row[2])
	var node := Node3D.new()
	node.name = "StashLocker%d" % index
	node.position = at
	node.rotation.y = deg_to_rad(float(row[3]))
	add_child(node)
	_show(node, Camp.stash_locker())
	var hinge := Node3D.new()
	hinge.name = "Door"
	hinge.position = Vector3(-0.40, 1.05, 0.30)
	node.add_child(hinge)
	_show(hinge, Camp.stash_door())
	WorldTag.over(node, "STASH", Vector3(0, 2.22, 0))
	var lamp := MeshInstance3D.new()
	var bulb := SphereMesh.new()
	bulb.radius = 0.045
	bulb.height = 0.09
	lamp.mesh = bulb
	lamp.position = Vector3(0.28, 1.92, 0.30)
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = AMBER
	glow.emission_enabled = true
	glow.emission = AMBER
	glow.emission_energy_multiplier = 1.3
	lamp.material_override = glow
	lamp.name = "Lamp"
	lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lamp.visibility_range_end = SEEN_FROM
	node.add_child(lamp)
	var body := StaticBody3D.new()
	body.name = "Solid"
	var shape := CollisionShape3D.new()
	var block := BoxShape3D.new()
	block.size = Vector3(0.92, 2.05, 0.64)
	shape.shape = block
	shape.position.y = 1.02
	body.add_child(shape)
	node.add_child(body)
	return {"id": index, "pad": row[0], "spot": at, "yaw": deg_to_rad(float(row[3])), "node": node, "door": hinge, "lamp": lamp, "open": false, "searched": false}


func _show(into: Node3D, piece: MeshInstance3D) -> void:
	piece.visibility_range_end = SEEN_FROM
	into.add_child(piece)


func door_open(i: int) -> bool:
	if i < 0 or i >= lockers.size():
		return false
	return bool(lockers[i]["open"]) and absf(lockers[i]["door"].rotation.y) > 1.0


func _mark_searched(locker: Dictionary) -> void:
	locker["searched"] = true
	var lamp: MeshInstance3D = locker.get("lamp")
	if lamp:
		lamp.visible = false
		var glow := lamp.material_override as StandardMaterial3D
		if glow:
			glow.emission_enabled = false
			glow.emission_energy_multiplier = 0.0


func _swing(locker: Dictionary, open: bool) -> void:
	locker["open"] = open
	var door: Node3D = locker["door"]
	var prior: Variant = locker.get("swing")
	if prior is Tween and (prior as Tween).is_valid():
		(prior as Tween).kill()
	var tween := create_tween()
	locker["swing"] = tween
	tween.tween_property(door, "rotation:y", -OPEN_ANGLE if open else 0.0, OPEN_TIME).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _play(at: Vector3) -> void:
	if _voices.is_empty():
		return
	var voice := _voices[_next_voice]
	_next_voice = (_next_voice + 1) % _voices.size()
	voice.stream = Box.take("locker")
	voice.position = at
	voice.volume_db = -6.0
	voice.play()



func _build_ui() -> void:
	_ui = CanvasLayer.new()
	_ui.name = "StashUi"
	_ui.layer = 12
	_ui.visible = false
	add_child(_ui)
	var dim := ColorRect.new()
	dim.color = Color(UiKit.NIGHT, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_ui.add_child(dim)
	_panel = PanelContainer.new()
	_panel.set_anchors_preset(Control.PRESET_CENTER)
	_panel.offset_left = -280
	_panel.offset_right = 280
	_panel.offset_top = -230
	_panel.offset_bottom = 230
	_panel.add_theme_stylebox_override("panel", UiKit.plate())
	_ui.add_child(_panel)
	PadFocus.new().attach(_panel, close_ui)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	_panel.add_child(col)
	_heading = Label.new()
	_heading.add_theme_font_size_override("font_size", 26)
	_heading.add_theme_color_override("font_color", AMBER)
	col.add_child(_heading)
	_held = Label.new()
	_held.add_theme_font_size_override("font_size", 16)
	_held.add_theme_color_override("font_color", INK)
	col.add_child(_held)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 4)
	var roll := ScrollContainer.new()
	roll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	roll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	roll.follow_focus = true
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	roll.add_child(_list)
	col.add_child(roll)
	_note = Label.new()
	_note.add_theme_font_size_override("font_size", 15)
	_note.add_theme_color_override("font_color", UiKit.MUTED)
	col.add_child(_note)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	col.add_child(row)
	_button(row, "Bank Weapon", bank_held)
	_button(row, "Bank Supplies", bank_supplies)
	_button(row, "Take Supplies", withdraw_supplies)
	_button(row, "Close", close_ui)
	_closes = Label.new()
	var hint := _closes
	hint.add_theme_font_size_override("font_size", 13)
	hint.add_theme_color_override("font_color", UiKit.MUTED)
	col.add_child(hint)


func _button(into: Control, words: String, call: Callable) -> void:
	var button := Button.new()
	button.text = words
	button.focus_mode = Control.FOCUS_ALL
	button.pressed.connect(call)
	into.add_child(button)


## Open one that somebody else has built, with what lies in the file at `path`.
func open_kept(called: String, path: String) -> void:
	title = called
	stash_path = path
	load_stash()
	_show_ui()


func _show_ui() -> void:
	_ui_open = true
	_heading.text = title.to_upper()
	_was_mouse = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if _player:
		_player.overlay_locked = true
	_ui.visible = true
	_closes.text = Controller.either("E or Esc closes the locker", "B closes the locker")
	_refresh_ui()
	_panel.scale = Vector2.ONE * HUD_PREFS.hud_scale()


func _refresh_ui() -> void:
	if _held == null:
		return
	if _player and _player.weapon != "":
		var kind: String = _player.weapon
		var tier: int = _player.loot_rarity_of(kind)
		_held.text = "In hand: %s [%s]" % [Weapons.spec(kind).get("label", kind), Rarity.tier_name(tier)]
		_held.add_theme_color_override("font_color", Rarity.word_of(tier))
	else:
		_held.text = "In hand: empty"
		_held.add_theme_color_override("font_color", INK)
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	if stash.is_empty():
		var empty := Label.new()
		empty.text = "No weapons stashed"
		empty.add_theme_color_override("font_color", UiKit.MUTED)
		_list.add_child(empty)
	else:
		for i in stash.size():
			var row: Dictionary = stash[i]
			var line := HBoxContainer.new()
			var words := Label.new()
			var tier := int(row["rarity"])
			words.text = "%s [%s]" % [Weapons.spec(String(row["weapon"])).get("label", row["weapon"]), Rarity.tier_name(tier)]
			words.add_theme_color_override("font_color", Rarity.word_of(tier))
			words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			line.add_child(words)
			var take := Button.new()
			take.text = "Withdraw"
			var slot := i
			take.pressed.connect(func() -> void: withdraw(slot))
			line.add_child(take)
			_list.add_child(line)
	_note.text = "Supplies  ammo %d   armor %d   meds %d" % [int(supplies["ammo"]), int(supplies["armor"]), int(supplies["meds"])]


func _say(words: String) -> void:
	if hud:
		hud.toast(words, AMBER)
	if _note:
		_note.text = words

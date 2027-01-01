extends Node
## Where a new player goes first, one thing at a time: a gun, the pod to the first town, a crate, a
## holdout and a base. One line under the compass and one mark in the world. Each step ends when the
## player has done it, in whatever order, and after the last of them this is never seen again.
##
## Whoever has been in this world before does not get it. The pause menu can skip it.

const UiKit := preload("res://scripts/hud/ui_kit.gd")
const TopBanners := preload("res://scripts/hud/top_banners.gd")
const HudCurtain := preload("res://scripts/hud/hud_curtain.gd")
const HUD_PREFS := preload("res://scripts/hud_preferences.gd")
const Waypoint := preload("res://scripts/supply_run_view.gd").Waypoint
const Vaults := preload("res://scripts/world_gen/tunnel_vaults/vault_sites.gd")
const Transit := preload("res://scripts/tunnel_transit/transit_sites.gd")
const QuietSave := preload("res://scripts/quiet_save.gd")

enum Step { GUN, UP, LOOT, HOLDOUT, BASE, DONE }

const SAVE := "user://first_steps.json"
const TITLES: Array[String] = ["TAKE A GUN FROM THE RACK", "RIDE A POD TO MAIN TOWN", "SEARCH A SUPPLY CRATE", "START A GENERATOR", "PLACE YOUR BASE CORE"]
const MARKS: Array[String] = ["GUN RACK", "MAIN TOWN POD", "CRATE", "GENERATOR", ""]
const TINT := UiKit.AMBER
const NOTE := UiKit.MUTED
const LOOK_EVERY := 0.25
const BASE_FOR := 40.0  # Seconds. A base can wait, so its line goes by itself.
const CLOSE := 4.0  # Metres. The prompt for the key takes over from the mark.

## A check points this somewhere else before the world is made.
static var path := SAVE

var step := Step.GUN

var _world: Node
var _zone: Node3D
var _player: CharacterBody3D
var _layer: CanvasLayer
var _panel: Control
var _title: Label
var _note: Label
var _mark: Waypoint
var _wait := 0.0
var _goal := Vector3.INF  # In world metres.
var _looted := 0
var _base_left := BASE_FOR


## Once the world has made everything that is pointed at. Null for somebody who knows their way.
static func boot(world: Node) -> Node:
	var at := _read()
	if at >= Step.DONE or at < 0 and _knows(world):
		return null
	var made := new()
	made.name = "FirstSteps"
	made._world = world
	made._zone = world.zone
	made._player = world.player
	made.step = maxi(at, 0) as Step
	return made


## Somebody from before there was a list of first steps.
static func _knows(world: Node) -> bool:
	return not world.field_hud.found.is_empty() or world.player_bases.planted() or DevMode.carried().size() > 1


static func _who() -> String:
	var who := Account.player_name.strip_edges() if Account.signed_in else ""
	return who if who != "" else "local"


static func _all() -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var kept: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return kept if kept is Dictionary else {}


## The step this player is at, or -1 if they have never been asked.
static func _read() -> int:
	var at: Variant = _all().get(_who(), -1)
	return int(at) if at is float or at is int else -1


func _ready() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 4
	add_child(_layer)
	_mark = Waypoint.new()
	_layer.add_child(_mark)
	_panel = Control.new()
	_panel.name = "FirstStep"
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_layer.add_child(_panel)
	_title = _words(0.0, 21, TINT)
	_note = _words(28.0, 15, NOTE)
	TopBanners.join(_panel, TopBanners.Row.FIRST)
	_apply_settings()
	Settings.changed.connect(_apply_settings)
	_looted = _loot_count()
	_world._run_view.hushed = true
	_keep()


func _words(top: float, size: int, tint: Color) -> Label:
	var label := Label.new()
	label.position = Vector2(-450, top)
	label.size = Vector2(900, size + 8)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", tint)
	_panel.add_child(label)
	return label


func _apply_settings() -> void:
	_mark.scale = Vector2.ONE * HUD_PREFS.hud_scale()
	for label: Label in [_title, _note]:
		HUD_PREFS.contrast_label(label)


func skip() -> void:
	_go_to(Step.DONE)


func _go_to(next: Step) -> void:
	if next == step:
		return
	step = next
	_keep()
	if step == Step.DONE:
		_world._run_view.hushed = false
		_world.first_steps = null
		queue_free()


func _keep() -> void:
	var all := _all()
	all[_who()] = int(step)
	if not QuietSave.put(path, JSON.stringify(all, "\t")):
		push_warning("Could not save the first steps")


func _process(delta: float) -> void:
	_wait -= delta
	if _wait <= 0.0:
		_wait = LOOK_EVERY
		_look()
	if is_queued_for_deletion():
		return
	var busy: bool = _player.dying or _world._riding() or _world.tunnel_transit.busy or _world.hud.paused() or Boot.map_open
	_panel.visible = not busy
	if step == Step.BASE and not busy:
		_base_left -= delta
		if _base_left <= 0.0:
			_go_to(Step.DONE)
			return
	var camera := get_viewport().get_camera_3d()
	var there := _zone.to_global(_goal) if _goal.is_finite() else Vector3.INF
	var gap := there.distance_to(_player.global_position) if _goal.is_finite() else 0.0
	if camera == null or busy or TopBanners.pressing() or not _goal.is_finite() or gap < CLOSE:
		_mark.visible = false
	else:
		_mark.point(camera, there + Vector3.UP * 1.6, "%s  %d m" % [_mark_words(), roundi(gap)], TINT)


# What the mark says: the way out comes first for somebody who is still underground.
func _mark_words() -> String:
	var here := _zone.to_local(_player.global_position)
	if step == Step.GUN:
		return MARKS[step]
	if Vaults.inside(here):
		return MARKS[Step.UP]
	return "STAIRS" if Transit.inside(here) >= 0 else MARKS[step]


# What has been done, and what is nearest.
func _look() -> void:
	var here := _zone.to_local(_player.global_position)
	var below := Vaults.inside(here) or Transit.inside(here) >= 0
	while step < Step.DONE and _is_done(below):
		_go_to(step + 1 as Step)
	if step == Step.DONE:
		return
	_goal = _where(here, below)
	_title.text = TITLES[step] if step != Step.UP or Vaults.inside(here) else "UP THE STAIRS TO THE TOWN"
	_note.text = _keys(below, here)


func _is_done(below: bool) -> bool:
	match step:
		Step.GUN:
			return not below or _player.owned_weapons.any(func(kind: String) -> bool: return kind != DevMode.STARTER)
		Step.UP:
			return not below
		Step.LOOT:
			return _loot_count() > _looted
		Step.HOLDOUT:
			return _world.holdouts.crate_open
		Step.BASE:
			return _world.player_bases.planted() or _world.player_bases.placing
	return false


func _loot_count() -> int:
	return Career.loot_crates + Career.wrecks_looted


func _where(here: Vector3, below: bool) -> Vector3:
	if step == Step.GUN:
		return Vaults.HUB + Vaults.RACK
	if step == Step.BASE:
		return Vector3.INF
	if below:
		var under := Transit.inside(here)
		return Transit.street_of(under) if under >= 0 else Transit.bay_of(Transit.by_id("main_town"), true).origin
	var spots: Array[Vector3] = []
	if step == Step.LOOT:
		for crate: Node3D in _world.loot.crates:
			if not crate.is_open:
				spots.append(_zone.to_local(crate.global_position))
	elif _world.holdouts.running():
		return Vector3.INF
	else:
		for i: int in _world.holdouts.site_count():
			spots.append(_world.holdouts.generator_at(i))
	# One at the top of a tower is a long way round.
	var best := Vector3.INF
	var least := INF
	for spot in spots:
		var far := here.distance_to(spot) + absf(spot.y - here.y) * 4.0
		if far < least:
			least = far
			best = spot
	return best


# The keys that this step needs, as this player has them.
func _keys(below: bool, here: Vector3) -> String:
	if below and step > Step.UP:
		return "Any pod leads out" if Vaults.inside(here) else "The stairs lead up"
	match step:
		Step.GUN:
			return "[%s] take it" % _use()
		Step.UP:
			var bay := Transit.by_id("main_town") + 1
			return "[%s] at bay %02d      [%s] sprint" % [_use(), bay, _key("sprint")] if Vaults.inside(here) else "[%s] sprint" % _key("sprint")
		Step.LOOT:
			return "[%s] aim      [%s] reload      [%s] crouch, to stay quiet" % [_key("weapon_aim"), _key("reload"), _key("crouch")]
		Step.HOLDOUT:
			return "Hold off the infected for hardware and goods      [%s] map" % ("View" if _pad() else "M")
	return "Your home, and where you wake up      [%s], then Place Base Core" % ("Menu" if _pad() else "Tab")


func _use() -> String:
	return _world._key_name()


static func _pad() -> bool:
	return Controller.in_hand()


static func _key(action: String) -> String:
	return Settings.pad_binding_label(action, Settings.values) if _pad() else Settings.binding_label(action, Settings.values)

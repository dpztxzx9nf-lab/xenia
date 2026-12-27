extends Node3D

const HUD_PREFS = preload("res://scripts/hud_preferences.gd")
var _top_hud: Control
var _bottom_hud: Control
var _hud_labels: Array[Label] = []

const TARGET := preload("res://scripts/range_target.gd")
const SPRINT := preload("res://scripts/checkpoint_sprint.gd")
const SITE := preload("res://scripts/range_site.gd")
const YARD := preload("res://scripts/range_yard.gd")
const RACK := preload("res://scripts/range_rack.gd")
const RAIL := preload("res://scripts/range_rail.gd")
const GONG := preload("res://scripts/range_gong.gd")
const TELEMETRY := preload("res://scripts/range_telemetry.gd")
const PAPER := preload("res://scripts/range_paper.gd")
const POPUP := preload("res://scripts/range_popup.gd")
const BUTTON := preload("res://scripts/range_button.gd")
const DRILL := preload("res://scripts/gun_range_drill.gd")
const WALL := preload("res://scripts/gun_range_wall.gd")
const BEST_FILE := "user://local_game_bests.cfg"
const COURSE_LIMIT := 90.0
const RUN_PLATES: Array[Vector3] = [
	Vector3(2.35, 1.64, -5.9), Vector3(2.55, 1.71, -9.7),
	Vector3(-7.65, 1.58, -14.1), Vector3(-1.55, 1.96, -19.7),
	Vector3(4.2, 1.68, -24.35),
]
const STEEL_SPOTS: Array[Vector3] = [
	Vector3(-2.7, 1.45, -5.0), Vector3(2.0, 2.1, -5.8),
	Vector3(-5.1, 1.85, -9.0), Vector3(5.0, 1.25, -9.8),
	Vector3(0.7, 1.55, -10.2), Vector3(-1.9, 2.65, -13.2),
	Vector3(4.8, 2.75, -15.6), Vector3(-5.4, 1.35, -16.4),
]
const PLAYER := preload("res://scenes/player.tscn")
const FLOOR_Y := Boot.PLANET_RADIUS
const SHOT_MASK := 2
const MAX_MARKS := 40
const HEAD_TINT := Color("FFC23D")
const ROUND_LENGTH := 30.0
const FREE_BAYS := [
	["close", "01", "PAPER + KNOCKDOWN RACK", Color("4FC98A")],
	["flick", "02", "SWITCHING + POP-UP STEEL", Color("FF9A4D")],
	["standard", "03", "30 S DRILL + RACK + RAIL", Color("FFC93C")],
	["track", "04", "MOVING RAIL TARGETS", Color("3FB4F0")],
	["long", "05", "GONGS OUT TO 180 M", Color("B58CF2")],
]
const BAY_WIDTH := 18.0
## The bay with the drill console, and where the weapon wall stands.
const DRILL_BAY := 2
const WEAPON_WALL := Vector3(0.0, 0.0, 11.76)
## Paper silhouettes and pop-up steel in each bay, as (across, down the lane). Each has its own
## line from the middle of the firing line, so nothing hides anything else.
const PAPER_SPOTS := {
	"close": [Vector2(-7.3, -7.4), Vector2(7.3, -7.4)],
	"flick": [Vector2(-7.4, -7.6), Vector2(7.4, -7.6)],
	"standard": [Vector2(-7.2, -11.0), Vector2(7.2, -11.0)],
	"track": [Vector2(-7.6, -7.6), Vector2(7.6, -7.6)],
	"long": [Vector2(-4.4, -15.0), Vector2(-2.2, -35.0), Vector2(-1.6, -75.0)],
}
const POPUP_SPOTS := {
	"flick": [Vector2(-5.6, -9.0), Vector2(5.6, -9.0), Vector2(-4.6, -10.9), Vector2(4.6, -10.9)],
	"track": [Vector2(-6.2, -7.4), Vector2(6.2, -7.4)],
	"long": [Vector2(3.6, -35.0), Vector2(-5.0, -118.0)],
}
const MODE_NAMES := {
	"free": "GUN RANGE",
	"standard": "STANDARD RANGE",
	"close": "CLOSE RANGE",
	"long": "LONG RANGE",
	"flick": "FLICK SWITCH",
	"track": "MOVING TARGETS",
	"steel": "STEEL CLEAR",
	"sprint": "CHECKPOINT SPRINT",
	"runshot": "SHOOT & SPRINT",
}
const FLICK_SPOTS: Array[Vector3] = [
	Vector3(0.25, 1.55, -7.0), Vector3(-3.5, 2.25, -7.5),
	Vector3(3.6, 1.48, -8.0), Vector3(-1.4, 1.05, -7.1),
	Vector3(2.1, 2.85, -8.2), Vector3(-3.9, 1.30, -8.1),
	Vector3(0.9, 2.45, -6.8), Vector3(4.4, 2.05, -8.4),
]

var player: CharacterBody3D
var _loadout: CenterContainer
var _picker: OptionButton
var _ammo: Label
var _hit_count: Label
const DYNAMIC_RETICLE:=preload("res://scripts/dynamic_reticle.gd")
var _crosshair: Control
var _hits := 0
var _shots := 0
var _mode := "standard"
var _is_challenge := false
var _round_active := false
var _free_bay := -2
var _free_directory: Label
var _gunsmith_prompt: Label
var _attach_overlay: CanvasLayer
enum { USE_NONE = -1, USE_START = -2, USE_CANCEL = -3 }  # Zero and up is a slot on the weapon wall.
var _gunsmith_bench := Vector3(-4.4, 0.0, 3.4)
const GUNSMITH_REACH := 2.15
var _free_time := 0.0
var _free_flick: TARGET
var _free_track: TARGET
var _round_left := ROUND_LENGTH
var _elapsed := 0.0
var _steel_remaining: Dictionary = {}
var _route: SPRINT
var _run_plates: Array[TARGET] = []
var _armed_plate := -1
var _result_title: Label
var _count_in := 3.0
var _round_label: Label
var _start_prompt: Label
var _results: CenterContainer
var _result_stats: Label
var _retry: Button
var _challenge_target: TARGET
var _next_flick := false
var _flick_index := 0
## Bullet marks are made once each and then reused, oldest first.
var _marks: Array[MeshInstance3D] = []
var _next_mark := 0
var _mark_mesh: CylinderMesh
var _plate_mark: StandardMaterial3D
var _wall_mark: StandardMaterial3D
var _boards: Array[TELEMETRY] = []
var _racks: Array[RACK] = []
var _rails: Array[RAIL] = []
var _popups: Array[POPUP] = []
var _drill: DRILL
var _weapon_wall: WALL
var _shots_seen := 0
var _swings := 0
## A shot at a paddle is not a miss.
var _paddle_shot := false
var _shown_weapon := "?"
var _use := USE_NONE
var _use_panel: PanelContainer
var _use_text: Label
var _sparks: Array[CPUParticles3D] = []
var _next_spark := 0
# What the current trigger pull is really worth, with headshots and shotgun falloff.
var _shot_total := 0.0
var _shot_head := false
var _range_viewport: Viewport
var _previous_msaa := Viewport.MSAA_DISABLED


func _enter_tree() -> void:
	_range_viewport = get_viewport()
	_previous_msaa = _range_viewport.msaa_3d
	if _previous_msaa < Viewport.MSAA_4X:
		_range_viewport.msaa_3d = Viewport.MSAA_4X


func _exit_tree() -> void:
	if is_instance_valid(_range_viewport) and _previous_msaa < Viewport.MSAA_4X and _range_viewport.msaa_3d == Viewport.MSAA_4X:
		_range_viewport.msaa_3d = _previous_msaa


func _ready() -> void:
	_mode = Boot.range_mode if MODE_NAMES.has(Boot.range_mode) else "standard"
	_is_challenge = _mode in ["flick", "track", "steel", "sprint", "runshot"]
	Boot.map_open = _is_challenge
	_build_range()
	player = PLAYER.instantiate()
	player.practice_range = true
	# At planet height, the default margin is below one position step and the floor can trap the capsule.
	player.safe_margin = 0.012
	player.practice_challenge = _is_challenge and _mode != "sprint"
	player.practice_movement_only = _mode == "sprint"
	player.practice_mobile_challenge = _mode == "runshot"
	player.practice_round_fired.connect(_record_shot)
	player.practice_shot = _trace_practice_shot
	player.position = Vector3(0.0, FLOOR_Y + 0.05, 5.0 if _mode == "free" else 1.0)
	add_child(player)
	if _mode != "sprint":
		# Free practice hands over whatever was last on the Gunsmith bench.
		player.equip_weapon(WeaponBuild.bench if _mode == "free" else "m4")

	var rig := Node3D.new()
	rig.set_script(preload("res://scripts/orbit_camera.gd"))
	rig.target = player
	rig.pitch = -0.035
	var camera := Camera3D.new()
	camera.name = "Camera3D"
	camera.current = true
	rig.add_child(camera)
	player.camera_rig = rig
	add_child(rig)
	_build_ui()
	if _is_challenge:
		_update_course_progress()
		_update_round_label()
		_crosshair.hide()
		Input.mouse_mode = Boot.gameplay_mouse_mode()


func _process(_delta: float) -> void:
	var weapon := String(player.weapon)
	var name_text := String(Weapons.spec(weapon).get("label", "UNARMED"))
	var ammo_text: String = player.ammo_text()
	if _mode == "sprint":
		_ammo.text = "REACH EACH GATE IN ORDER"
	else:
		_ammo.text = "M4  /  UNLIMITED AMMO" if _is_challenge else (name_text if ammo_text.is_empty() else "%s   %s" % [name_text, ammo_text])
	var show_hit: bool = player.hit_marker > 0.0 and not HUD_PREFS.reduced_flashes()
	_crosshair.hit_tint=show_hit
	_crosshair.modulate.a=0.0 if _crosshair.ads_hidden() else 1.0


func _physics_process(delta: float) -> void:
	if _mode == "free":
		_update_free_practice(delta)
		return
	if not _is_challenge or _results.visible:
		return
	if not _round_active:
		_count_in = maxf(0.0, _count_in - delta)
		if _count_in > 0.0:
			_start_prompt.text = str(ceili(_count_in))
			return
		_round_active = true
		Boot.map_open = false
		_start_prompt.hide()
		_crosshair.visible = _mode != "sprint"
		return
	if _mode in ["steel", "sprint", "runshot"]:
		_elapsed = minf(COURSE_LIMIT, _elapsed + delta)
		if _elapsed >= COURSE_LIMIT:
			_finish_round(false)
		elif _mode in ["sprint", "runshot"] and _tick_route():
			_update_course_progress()
			_finish_round()
		else:
			_update_course_progress()
			_update_round_label()
		return
	_round_left = maxf(0.0, _round_left - delta)
	if _round_left <= 0.0:
		_finish_round()
		return
	if _mode == "flick" and _next_flick:
		_next_flick = false
		_flick_index = (_flick_index + 1) % FLICK_SPOTS.size()
		_challenge_target.position = Vector3.UP * FLOOR_Y + FLICK_SPOTS[_flick_index]
	elif _mode == "track":
		var elapsed := ROUND_LENGTH - _round_left
		_challenge_target.position.x = 3.65 * sin(elapsed * 1.5)
		_challenge_target.position.y = FLOOR_Y + 1.80 + 0.44 * sin(elapsed * 2.35)
	_update_round_label()


func _input(event: InputEvent) -> void:
	if (_loadout and _loadout.visible) or (_results and _results.visible):
		Controller.consume_gameplay_button(event)
	# Handle Tab or View before GUI focus navigation can consume it.
	var context := event.is_action_pressed("pad_context")
	if event is InputEventKey and event.pressed and not event.echo:
		var tab: bool = event.physical_keycode == KEY_TAB or event.keycode == KEY_TAB
		context = context or (tab and not (event.shift_pressed or event.ctrl_pressed or event.alt_pressed or event.meta_pressed))
	if not _is_challenge and context:
		get_viewport().set_input_as_handled()
		_set_loadout(not _loadout.visible)
		return
	if _attach_overlay and _attach_overlay.is_open():
		if event.is_action_pressed("interact") or event.is_action_pressed("ui_cancel"):
			get_viewport().set_input_as_handled()
			_attach_overlay.close()
		return
	if _mode == "free" and not _loadout.visible and event.is_action_pressed("interact") and _near_gunsmith():
		get_viewport().set_input_as_handled()
		_open_attach_overlay()
		return
	if _mode == "free" and not _loadout.visible and _use != USE_NONE and event.is_action_pressed("interact"):
		get_viewport().set_input_as_handled()
		_use_station()
		return
	# With a full magazine there is nothing to reload, so the same press clears the board instead.
	# The press itself is left alone: the player still sees every one.
	if _mode == "free" and not _loadout.visible and event.is_action_pressed("reload") and _magazine_full():
		_reset_board(_player_bay())
	var pad_modal_back := event.is_action_pressed("pad_back") and (_loadout.visible or (_is_challenge and _results.visible))
	if not event.is_action_pressed("ui_cancel") and not pad_modal_back:
		return
	if _loadout.visible and _picker.get_popup().visible:
		if pad_modal_back:
			_picker.get_popup().hide()
			_picker.grab_focus()
			get_viewport().set_input_as_handled()
		return # Escape and Menu can close the dropdown using its usual handling.
	get_viewport().set_input_as_handled()
	if _loadout.visible:
		_set_loadout(false)
	else:
		_go_back()


func _on_picker_input(event: InputEvent) -> void:
	# The PopupMenu owns its viewport while open, so the Range scene does
	# not receive its button presses.
	Controller.consume_gameplay_button(event)
	if event.is_action_pressed("pad_back"):
		_picker.get_popup().set_input_as_handled()
		_picker.get_popup().hide()
		_picker.grab_focus.call_deferred()


func _record_shot() -> void:
	if _round_active:
		_shots += 1


func _accuracy() -> int:
	return roundi(100.0 * float(_hits) / float(maxi(1, _shots)))


func _tick_route() -> bool:
	if _mode == "runshot" and _armed_plate >= 0:
		return false
	var previous := _route.reached
	var finished := _route.update_runner(player.position - Vector3.UP * FLOOR_Y)
	if _mode == "runshot" and _route.reached > previous and not finished:
		_armed_plate = previous
		var plate := _run_plates[_armed_plate]
		plate.show()
		plate.collision_layer = SHOT_MASK
		_route.set_plate_pending(true)
	return finished


func _update_course_progress() -> void:
	if _mode == "steel":
		_hit_count.text = "%d / %d PLATES CLEARED" % [_hits, STEEL_SPOTS.size()]
	elif _mode == "sprint":
		_hit_count.text = "%d / %d GATES" % [_route.reached, SPRINT.TOTAL]
	elif _mode == "runshot":
		if _route.reached == SPRINT.TOTAL:
			_hit_count.text = "%d / %d PLATES   /   FINISH" % [_hits, RUN_PLATES.size()]
		elif _armed_plate >= 0:
			_hit_count.text = "HIT PLATE %02d   /   %d OF %d CLEARED" % [_armed_plate + 1, _hits, RUN_PLATES.size()]
		else:
			var cue := "FINISH GATE" if _route.reached == SPRINT.TOTAL - 1 else "GATE %02d" % (_route.reached + 1)
			_hit_count.text = "%s   /   %d OF %d PLATES CLEARED" % [cue, _hits, RUN_PLATES.size()]


func _update_round_label() -> void:
	if _mode in ["steel", "runshot"]:
		_round_label.text = "%05.2fs    +%ds MISSES" % [_elapsed, maxi(0, _shots - _hits)]
	elif _mode == "sprint":
		_round_label.text = "%05.2fs    /    90s LIMIT" % _elapsed
	else:
		_round_label.text = "%02ds    %d%% ACCURACY" % [ceili(_round_left), _accuracy()]


func _finish_round(completed: bool = true) -> void:
	_round_active = false
	Boot.map_open = true
	_crosshair.hide()
	_update_round_label()
	_result_title.text = "ROUND COMPLETE" if completed else "TIME EXPIRED"
	if _mode in ["steel", "sprint", "runshot"]:
		var detail := _hit_count.text
		if completed:
			var penalty := maxi(0, _shots - _hits) if _mode in ["steel", "runshot"] else 0
			var centis := roundi(_elapsed * 100.0) + 100 * penalty
			if _mode in ["steel", "runshot"]:
				FriendsRecords.record(FriendsRecords.board(_mode), centis * 10)
			var best := _save_course_best(centis)
			detail = "%.2fs  +  %ds  =  %.2fs" % [_elapsed, penalty, centis / 100.0] if _mode in ["steel", "runshot"] else "%.2fs  /  %s" % [_elapsed, detail]
			detail += "\nBEST  %.2fs" % (best / 100.0)
		_result_stats.text = detail
	else:
		if completed and _mode in ["flick","track"]:
			FriendsRecords.record(FriendsRecords.board(_mode), _hits)
		_result_stats.text = "%d HITS   /   %d SHOTS   /   %d%% ACCURACY" % [_hits, _shots, _accuracy()]
	_results.show()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_retry.grab_focus()


func _save_course_best(centis: int) -> int:
	var save := ConfigFile.new()
	save.load(BEST_FILE)
	var previous := int(save.get_value("best_centiseconds", _mode, 0))
	if previous <= 0 or centis < previous:
		save.set_value("best_centiseconds", _mode, centis)
		save.save(BEST_FILE)
		return centis
	return previous


func _retry_round() -> void:
	get_tree().reload_current_scene()


func _set_loadout(open: bool) -> void:
	if open:
		for i in _picker.item_count:
			if _picker.get_item_metadata(i) == player.weapon:
				_picker.select(i)
				break
	else:
		_picker.get_popup().hide()
	_loadout.visible = open
	if open:
		_picker.grab_focus()
	_crosshair.visible = not open
	Boot.map_open = open
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if open else Boot.gameplay_mouse_mode()


func _go_back() -> void:
	Boot.map_open = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().change_scene_to_file("res://scenes/range_select.tscn" if _is_challenge else "res://scenes/lobby.tscn")


func _build_range() -> void:
	var length := 36.0
	if _mode == "close" or (_is_challenge and _mode not in ["sprint", "runshot"]):
		length = 25.0
	elif _mode == "long":
		length = 62.0
	# The site draws the place and brings its light; the boxes below are what it stands on.
	add_child(SITE.for_mode(_mode, length))

	if _mode == "free":
		_build_free_practice()
		return

	var middle := 7.0 - length * 0.5
	_wall(Vector3(0, -0.30, middle), Vector3(22, 0.6, length))
	_wall(Vector3(0, 2.4, 7.0 - length), Vector3(22, 4.8, 0.5))
	for side in [-1.0, 1.0]:
		_wall(Vector3(side * 11, 1.9, middle), Vector3(0.5, 3.8, length))
	_wall(Vector3(0, 1.9, 7), Vector3(22, 3.8, 0.5))
	if _mode in ["sprint", "runshot"]:
		_route = SPRINT.new()
		add_child(_route)
		_route.build(self)
		if _mode == "runshot":
			assert(RUN_PLATES.size() == SPRINT.TOTAL - 1)
			var plate_ping := _make_plate_ping()
			for i in RUN_PLATES.size():
				var plate := _add_target(RUN_PLATES[i], plate_ping)
				plate.hide()
				plate.collision_layer = 0
				plate.struck.connect(_clear_run_plate.bind(i))
				_run_plates.append(plate)
		return
	var ping := _make_plate_ping()
	if _mode == "steel":
		for at in STEEL_SPOTS:
			var target := _add_target(at, ping)
			_steel_remaining[target] = true
			target.struck.connect(_clear_steel_plate.bind(target))
		return
	if _is_challenge:
		var start := FLICK_SPOTS[0] if _mode == "flick" else Vector3(0, 1.80, -8.6)
		_challenge_target = _add_target(start, ping, false)
		return
	for at in _plate_spots(_mode):
		_add_target(at, ping)


func _plate_spots(mode: String) -> Array[Vector3]:
	var spots: Array[Vector3] = [
		Vector3(0.65, 1.43, -5.5), Vector3(-3.9, 1.55, -9.0), Vector3(5.3, 1.63, -12.0),
		Vector3(-1.80, 2.05, -17.0), Vector3(-7.4, 1.75, -23.0), Vector3(6.25, 2.32, -25.0),
	]
	if mode == "close":
		spots.assign([
			Vector3(0.35, 1.55, -3.8), Vector3(-2.9, 1.18, -4.5), Vector3(3.25, 1.65, -4.8),
			Vector3(-5.4, 2.2, -7.5), Vector3(5.7, 1.32, -8.0), Vector3(-0.65, 2.55, -9.8),
		])
	elif mode == "long":
		spots.assign([
			Vector3(-1.10, 1.55, -16.0), Vector3(3.8, 1.92, -23.0), Vector3(-6.4, 2.40, -29.0),
			Vector3(6.9, 1.67, -35.5), Vector3(-3.6, 1.47, -43.0), Vector3(1.6, 2.4, -50.0),
		])
	return spots


## The walkable bays keep the middle of each lane clear for the racks, rails and gongs.
func _free_spots(mode: String) -> Array[Vector3]:
	if mode == "close":
		return [
			Vector3(-4.0, 1.50, -4.8), Vector3(4.0, 1.50, -4.8), Vector3(-5.0, 2.15, -9.4),
			Vector3(5.0, 1.40, -9.4), Vector3(-2.2, 2.75, -11.0), Vector3(2.2, 2.75, -11.0),
		]
	if mode == "standard":
		return [
			Vector3(-5.6, 1.50, -6.5), Vector3(5.6, 1.50, -6.5), Vector3(-4.6, 1.75, -12.0),
			Vector3(4.6, 1.75, -12.0), Vector3(-4.6, 2.90, -25.0), Vector3(4.6, 2.90, -25.0),
		]
	# Set between the distance boards, so every one can be read from the line.
	return [
		Vector3(5.4, 1.55, -16.0), Vector3(3.8, 1.92, -23.0), Vector3(-4.3, 2.40, -29.0),
		Vector3(6.9, 1.67, -35.5), Vector3(-4.6, 1.47, -43.0), Vector3(1.6, 2.40, -50.0),
	]


func _build_free_practice() -> void:
	var width := BAY_WIDTH * FREE_BAYS.size()
	var ping := _make_plate_ping()
	var long_x := _free_bay_x(4)
	var long_middle := (YARD.LONG_END - 58.0) * 0.5
	var long_run := -58.0 - YARD.LONG_END
	_wall(Vector3(0.0, -0.30, -23.0), Vector3(width, 0.60, 70))
	_wall(Vector3(long_x, -0.30, long_middle), Vector3(BAY_WIDTH, 0.60, long_run))
	for side in [-1.0, 1.0]:
		_wall(Vector3(side * 0.5 * width, 1.35, -23.0), Vector3(0.40, 2.7, 70))
		_wall(Vector3(long_x + side * BAY_WIDTH * 0.5, 1.35, long_middle), Vector3(0.40, 2.7, long_run))
	_wall(Vector3(-BAY_WIDTH * 0.5, 2.5, -58), Vector3(width - BAY_WIDTH, 5.0, 0.55))
	_wall(Vector3(0, 1.35, 12), Vector3(width, 2.7, 0.45))
	for bay in FREE_BAYS.size():
		var spec: Array = FREE_BAYS[bay]
		var mode: String = spec[0]
		var x := _free_bay_x(bay)
		_wall(Vector3(x, 2.2, float(YARD.BAYS[bay][1]) - 0.25), Vector3(BAY_WIDTH, 4.4, 0.5))
		if bay > 0:
			# The front concourse stays open; these walls only separate active bays.
			_wall(Vector3(x - BAY_WIDTH * 0.5, 1.45, -29.0), Vector3(0.40, 2.9, 58.0))
		# A clear sign over each entrance, with no obstacle across the floor.
		_world_label("%s   %s" % [spec[1], MODE_NAMES[mode]], Vector3(x, YARD.SIGN.y + 0.17, YARD.SIGN.z + 0.02), spec[3], 58, 0.0078)
		_world_label(spec[2], Vector3(x, YARD.SIGN.y - 0.38, YARD.SIGN.z + 0.02), Color("FFFFFF"), 43, 0.0058)
		if mode == "flick":
			_free_flick = _add_target(Vector3.RIGHT * x + FLICK_SPOTS[0], ping, false)
			_free_flick.struck.connect(func() -> void: _next_flick = true)
		elif mode == "track":
			_free_track = _add_target(Vector3(x, 1.80, -8.6), ping, false)
			_add_rail(Vector3(x, 0, -10.4), 5.4, 2.4, 0.35, 0.0, ping)
			_add_rail(Vector3(x, 0, -11.9), 6.4, 4.6, 1.75, 1.7, ping)
		else:
			for at in _free_spots(mode):
				_add_target(Vector3.RIGHT * x + at, ping)
		for at: Vector2 in PAPER_SPOTS.get(mode, []):
			var paper := PAPER.new()
			_add_silhouette(paper, Vector3(x + at.x, paper.height, at.y))
		for at: Vector2 in POPUP_SPOTS.get(mode, []):
			var popup := POPUP.new()
			popup.tint = spec[3]
			popup.ping = ping
			_add_silhouette(popup, Vector3(x + at.x, popup.height, at.y))
			_popups.append(popup)
		_add_board(bay, mode in ["close", "standard"], ping)
		match mode:
			"close":
				_add_rack(bay, Vector3(x, 0, -8.5), ping)
			"standard":
				_add_rack(bay, Vector3(x, 0, -10.0), ping)
				# High enough to stay in view over a standing rack.
				_add_rail(Vector3(x, 0, -20.0), 6.2, 3.2, 1.45, 0.0, ping)
			"long":
				_add_gong(Vector3(x + 6.4, 2.1, -100.0), 0.95, ping)
				# Past the reach of everything but the .50 CAL at 185 m.
				_add_gong(Vector3(x, 2.6, -180.0), 1.5, ping)
	_build_sparks()
	_build_gunsmith_bench()
	_drill = DRILL.new()
	_drill.ping = ping
	_drill.position = Vector3(_free_bay_x(DRILL_BAY), FLOOR_Y, 0)
	add_child(_drill)
	for popup in _drill.popups:
		popup.damaged.connect(_log_hit.bind(popup))
	_drill.started.connect(_clear_drill_bay)
	_drill.ended.connect(func(_completed: bool) -> void: _stand_drill_rack())
	_weapon_wall = WALL.new()
	_weapon_wall.position = WEAPON_WALL + Vector3.UP * FLOOR_Y
	_weapon_wall.rotation.y = PI
	add_child(_weapon_wall)


func _add_silhouette(target: TARGET, at: Vector3) -> void:
	target.position = at + Vector3.UP * FLOOR_Y
	target.damaged.connect(_log_hit.bind(target))
	add_child(target)


func _add_board(bay: int, has_rack: bool, ping: AudioStreamWAV) -> void:
	var board := TELEMETRY.new()
	board.bay = bay
	board.tint = FREE_BAYS[bay][3]
	board.has_rack = has_rack
	board.position = Vector3(_free_bay_x(bay), FLOOR_Y, 0) + YARD.BOARD
	board.rotation.x = YARD.BOARD_TILT
	board.scale = Vector3.ONE * YARD.BOARD_SCALE
	add_child(board)
	_boards.append(board)
	var paddle := BUTTON.new()
	paddle.label = "CLEAR\nSTATS"
	paddle.tint = Color("2C74C9")
	paddle.ping = ping
	paddle.position = Vector3(_free_bay_x(bay), FLOOR_Y, 0) + YARD.BOARD_RESET
	paddle.rotation.x = YARD.BOARD_TILT
	paddle.struck.connect(_reset_board.bind(bay))
	add_child(paddle)


func _add_rack(bay: int, at: Vector3, ping: AudioStreamWAV) -> void:
	var rack := RACK.new()
	rack.ping = ping
	rack.position = at + Vector3.UP * FLOOR_Y
	add_child(rack)
	for plate in rack.plates:
		plate.damaged.connect(_log_hit.bind(plate))
	rack.progressed.connect(_boards[bay].rack_progress)
	rack.reset.connect(_boards[bay].clear_rack)
	_racks.append(rack)


func _add_rail(at: Vector3, span: float, speed: float, height: float, offset: float, ping: AudioStreamWAV) -> void:
	var rail := RAIL.new()
	rail.span = span
	rail.speed = speed
	rail.height = height
	rail.offset = offset
	rail.ping = ping
	rail.position = at + Vector3.UP * FLOOR_Y
	add_child(rail)
	rail.runner.damaged.connect(_log_hit.bind(rail.runner))
	_rails.append(rail)


func _add_gong(at: Vector3, size: float, ping: AudioStreamWAV) -> void:
	var gong := GONG.new()
	gong.size = size
	gong.ping = ping
	gong.position = at + Vector3.UP * FLOOR_Y
	add_child(gong)
	gong.damaged.connect(_log_hit.bind(gong))
	# Low, and loud enough to come back from the far end.
	gong._voice.pitch_scale = 0.62 if size < 1.2 else 0.46
	gong._voice.unit_size = 60.0
	gong._voice.max_distance = 320.0


func _log_hit(amount: float, zone: String, target: Node3D) -> void:
	if _boards.is_empty():
		return
	var weapon := String(player.weapon)
	var cycle := Weapons.cycle_time(weapon)
	# A single-shot weapon is only as fast as its reload.
	if int(Weapons.spec(weapon).get("mag", 0)) == 1:
		cycle = maxf(cycle, player.reload_time())
	var bay := clampi(roundi(target.global_position.x / BAY_WIDTH) + 2, 0, _boards.size() - 1)
	var away: float = player.global_position.distance_to(target.global_position)
	_boards[bay].record(amount, away, zone, weapon, cycle, _free_time)


func _free_bay_x(bay: int) -> float:
	return (float(bay) - 2.0) * BAY_WIDTH


func _world_label(value: String, at: Vector3, color: Color, font_size: int, pixel_size: float) -> void:
	var label := Label3D.new()
	label.position = at + Vector3.UP * FLOOR_Y
	label.text = value
	label.modulate = color
	label.outline_size = 0
	label.font_size = font_size
	label.pixel_size = pixel_size
	add_child(label)


func _update_free_practice(delta: float) -> void:
	if not is_instance_valid(player):
		return
	_update_gunsmith_prompt()
	_update_use()
	_count_shots()
	if not Boot.map_open:
		_free_time += delta
		if _next_flick:
			_next_flick = false
			_flick_index = (_flick_index + 1) % FLICK_SPOTS.size()
			_free_flick.position = Vector3(_free_bay_x(1), FLOOR_Y, 0) + FLICK_SPOTS[_flick_index]
		for rack in _racks:
			rack.advance(delta)
		for rail in _rails:
			rail.advance(_free_time)
		for popup in _popups:
			popup.advance(delta)
		_drill.advance(delta)
		_free_track.position.x = _free_bay_x(3) + 3.65 * sin(_free_time * 1.5)
		_free_track.position.y = FLOOR_Y + 1.80 + 0.44 * sin(_free_time * 2.35)
	for board in _boards:
		board.tick(_free_time)
	if _shown_weapon != player.weapon:
		_shown_weapon = player.weapon
		var gun := Weapons.spec(_shown_weapon)
		for board in _boards:
			board.show_weapon(String(gun.get("label", "")), float(gun.get("range", 0.0)))
	var bay := -1
	if player.position.z < 0.60:
		bay = clampi(roundi(player.position.x / BAY_WIDTH) + 2, 0, FREE_BAYS.size() - 1)
	if bay == _free_bay:
		return
	_free_bay = bay
	_free_directory.visible = bay < 0
	_hit_count.text = "FREE PRACTICE  /  WALK TO ANY BAY" if bay < 0 else "%s  /  NO TIMER" % MODE_NAMES[FREE_BAYS[bay][0]]


func _player_bay() -> int:
	return clampi(roundi(player.position.x / BAY_WIDTH) + 2, 0, FREE_BAYS.size() - 1)


## Rounds since the last tick go to the bay the player stands in, and to a drill if one is on.
func _count_shots() -> void:
	var fired: int = player.shots_fired - _shots_seen + _swings
	_shots_seen = player.shots_fired
	_swings = 0
	if _paddle_shot:
		_paddle_shot = false
		fired -= 1
	if fired <= 0:
		return
	_boards[_player_bay()].count_shots(fired)
	_drill.count_shots(fired)


func _magazine_full() -> bool:
	if Boot.map_open or player._reloading:
		return false
	var size := WeaponBuild.mag_size(player.weapon, int(Weapons.spec(player.weapon).get("mag", 0)))
	return size > 0 and player._mag() >= size


func _reset_board(bay: int) -> void:
	_boards[bay].reset()


func _clear_drill_bay() -> void:
	_reset_board(DRILL_BAY)
	_stand_drill_rack()


func _stand_drill_rack() -> void:
	for rack in _racks:
		if absf(rack.position.x - _free_bay_x(DRILL_BAY)) < 1.0:
			rack.stand_up()


# --- Things to walk up to and use -----------------------------------------------------------------

func _update_use() -> void:
	if _use_panel == null:
		return
	var found := USE_NONE
	if not Boot.map_open and not _loadout.visible and not _near_gunsmith():
		var camera := get_viewport().get_camera_3d()
		if camera:
			found = _weapon_wall.pick(player.global_position, camera.global_position, -camera.global_basis.z)
		if found == USE_NONE:
			if _drill.running():
				found = USE_CANCEL
			elif _drill.near(player.global_position):
				found = USE_START
	if found != _use:
		_use = found
		_show_use()


## The reload action has a second, unnamed event for other layouts. One name is enough here.
func _first_name(binding: String) -> String:
	return binding.get_slice(" / ", 0).to_upper()


func _use_key() -> String:
	return (Settings.pad_binding_label("interact", Settings.values) if not Input.get_connected_joypads().is_empty() else Settings.binding_label("interact", Settings.values)).to_upper()


func _show_use() -> void:
	# On the firing line the drill panel names the cancel key, so nothing covers the lane.
	_use_panel.visible = _use != USE_NONE and _use != USE_CANCEL
	if not _use_panel.visible:
		return
	var action := "START 30 S DRILL"
	if _use >= 0:
		var kind: String = _weapon_wall.kinds[_use]
		var label := String(Weapons.spec(kind)["label"])
		if kind != player.weapon:
			action = "TAKE " + label
		elif Weapons.is_melee(kind):
			action = label + " IN HAND"
		else:
			action = "REFILL %s" % label
	_use_text.text = "%s    %s" % [_use_key(), action]


func _use_station() -> void:
	match _use:
		USE_START:
			_drill.cancel_key = _use_key()
			_drill.start()
		USE_CANCEL:
			_drill.cancel()
		_:
			# Fresh from the rack, a weapon is always loaded. Its saved build and finish come with it.
			player.equip_weapon(_weapon_wall.kinds[_use])
			player.resupply_practice_ammo()
			WorldSfx.play_pickup(player.global_position)
	_show_use()


func _build_use_prompt(hud: CanvasLayer) -> void:
	var middle := CenterContainer.new()
	middle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(middle)
	middle.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	middle.anchor_top = 0.62
	middle.anchor_bottom = 0.76
	_use_panel = PanelContainer.new()
	_use_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(Color("172636"), 0.90)
	style.set_corner_radius_all(6)
	style.border_width_left = 5
	style.border_color = HEAD_TINT
	style.content_margin_left = 18
	style.content_margin_right = 18
	style.content_margin_top = 9
	style.content_margin_bottom = 9
	_use_panel.add_theme_stylebox_override("panel", style)
	middle.add_child(_use_panel)
	_use_text = _label("", 22)
	_use_panel.add_child(_use_text)
	_hud_labels.append(_use_text)
	_use_panel.hide()


func _add_target(at: Vector3, ping: AudioStreamWAV, stand: bool = true) -> TARGET:
	var target := TARGET.new()
	target.position = at + Vector3.UP * FLOOR_Y
	target.ping = ping
	target.show_stand = stand
	target.struck.connect(_record_hit)
	if _mode == "free":
		target.damaged.connect(_log_hit.bind(target))
	add_child(target)
	return target


func _box(at: Vector3, size: Vector3, material: Material, _solid: bool = false) -> void:
	var mesh := MeshInstance3D.new()
	var shape := BoxMesh.new()
	shape.size = size
	mesh.mesh = shape
	mesh.material_override = material
	mesh.position = at + Vector3.UP * FLOOR_Y
	add_child(mesh)


## A solid block for bodies and shots. The site draws its face.
func _wall(at: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.position = at + Vector3.UP * FLOOR_Y
	body.collision_layer = 1 | SHOT_MASK
	if size.y <= 0.7 and at.y < 0.0:
		body.name = "RangeFloor"
		body.add_to_group("step_dirt")
	elif size.x <= 0.55 or size.z <= 0.55:
		body.name = "RangeSteel"
		body.add_to_group("step_metal")
	var collision := CollisionShape3D.new()
	var bounds := BoxShape3D.new()
	bounds.size = size
	collision.shape = bounds
	body.add_child(collision)
	add_child(body)


func _trace_practice_shot(from: Vector3, direction: Vector3, reach: float, amount: float) -> Dictionary:
	var to := from + direction * reach
	# Start level with the player, so a post behind the shoulder camera does not stop the shot.
	var start := from + direction * maxf(0.0, (player.global_position - from).slide(Vector3.UP).dot(direction))
	var space := get_world_3d().direct_space_state
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(start, to, SHOT_MASK))
	if hit.is_empty():
		return {"position": to, "hit": false}
	var at: Vector3 = hit["position"]
	var normal: Vector3 = hit["normal"]
	var target := hit["collider"] as TARGET
	if _mode == "free":
		_paddle_shot = _paddle_shot or target is BUTTON
		if Weapons.is_melee(String(player.weapon)):
			_swings += 1
	if target:
		var head := target.zone_at(at) == "HEADSHOT"
		var worth := _shot_worth(amount, from.distance_to(at)) * (float(player.HEADSHOT) if head else 1.0)
		_shot_total += worth
		_shot_head = _shot_head or head
		target.strike(at, worth)
		if target.surface == "steel":
			_spark(at, normal)
		WorldSfx.play_impact("steel" if target.surface == "steel" else "dirt", at)
	else:
		WorldSfx.play_impact("dirt", at)
	_add_impact_mark(at, normal, target)
	player.show_impact(at, normal)
	return {"position": at, "hit": target != null, "target": target}


## Shotgun pellets lose damage past the same distance here as they do in play.
func _shot_worth(amount: float, away: float) -> float:
	var gun := Weapons.spec(String(player.weapon))
	if int(gun.get("pellets", 1)) < 2:
		return amount
	var start := float(gun.get("falloff", 8.0))
	var fade := clampf((away - start) / maxf(float(gun["range"]) - start, 0.01), 0.0, 1.0)
	return amount * lerpf(1.0, 0.18, fade)


## The number beside the crosshair matches the board, and a headshot reads as one.
func _show_damage(amount: float, tint: Color, combat: Control) -> void:
	if _shot_total > 0.0:
		amount = _shot_total
		if _shot_head:
			tint = HEAD_TINT
			player.hit_marker_tint = tint
			WorldSfx.headshot_tick()
	_shot_total = 0.0
	_shot_head = false
	combat._on_damage(amount, tint)


## A few bursts made once and reused, so automatic fire never builds particles mid-spray.
func _build_sparks() -> void:
	var streak := BoxMesh.new()
	streak.size = Vector3(0.018, 0.13, 0.018)
	streak.material = Boot.unshaded(Color("FFD04A"))
	for i in 6:
		var burst := CPUParticles3D.new()
		burst.mesh = streak
		burst.emitting = false
		burst.one_shot = true
		burst.explosiveness = 1.0
		burst.amount = 14
		burst.lifetime = 0.26
		burst.spread = 62.0
		burst.initial_velocity_min = 2.5
		burst.initial_velocity_max = 7.5
		burst.scale_amount_min = 0.5
		burst.gravity = Vector3.DOWN * 12.0
		burst.particle_flag_align_y = true
		burst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(burst)
		_sparks.append(burst)


func _spark(at: Vector3, normal: Vector3) -> void:
	if _sparks.is_empty() or HUD_PREFS.reduced_flashes():
		return
	var burst := _sparks[_next_spark]
	_next_spark = (_next_spark + 1) % _sparks.size()
	burst.global_position = at + normal * 0.03
	burst.direction = normal
	burst.restart()


func _add_impact_mark(at: Vector3, normal: Vector3, target: TARGET) -> void:
	if _mark_mesh == null:
		_mark_mesh = CylinderMesh.new()
		_mark_mesh.top_radius = 0.055
		_mark_mesh.bottom_radius = 0.055
		_mark_mesh.height = 0.008
		_mark_mesh.radial_segments = 9
		_plate_mark = Boot.unshaded(Color("F8D996"))
		_wall_mark = Boot.matte(Color("202833"))
	var steel := target != null and target.surface == "steel"
	var mark := _take_mark()
	mark.material_override = _plate_mark if steel else _wall_mark
	if target:
		target.place_impact(mark, at, normal)
	else:
		mark.position = at + normal * 0.012
		mark.quaternion = Quaternion(Vector3.UP, normal)
		add_child(mark)
	mark.fade = mark.create_tween()
	mark.fade.tween_interval(target.mark_time if target else 4.0)
	mark.fade.tween_property(mark, "scale", Vector3(0.04, 0.04, 0.04), 0.20)
	mark.fade.tween_callback(mark.hide)


class Mark extends MeshInstance3D:
	var fade: Tween


## A new mark until there are enough, then the oldest one again, lifted off whatever it was on.
func _take_mark() -> Mark:
	var mark: Mark = null
	if _marks.size() >= MAX_MARKS:
		_next_mark = (_next_mark + 1) % MAX_MARKS
		if is_instance_valid(_marks[_next_mark]):
			mark = _marks[_next_mark]
	if mark:
		if mark.fade:
			mark.fade.kill()
		mark.get_parent().remove_child(mark)
		mark.transform = Transform3D.IDENTITY
		mark.show()
		return mark
	mark = Mark.new()
	mark.mesh = _mark_mesh
	mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if _marks.size() < MAX_MARKS:
		_marks.append(mark)
		_next_mark = _marks.size() - 1
	else:
		_marks[_next_mark] = mark
	return mark


func _make_plate_ping() -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = 22050
	var pcm := PackedByteArray()
	var count := int(0.23 * wav.mix_rate)
	pcm.resize(count * 2)
	for i in count:
		var t := float(i) / float(wav.mix_rate)
		var attack := minf(t * 2100.0, 1.0)
		var strike := sin(TAU * 2690.0 * t) * exp(-t * 66.0)
		var ring := sin(TAU * 1420.0 * t) * exp(-t * 21.0)
		var overtone := sin(TAU * 2143.0 * t) * exp(-t * 34.0)
		var tick := sin(TAU * 3940.0 * t) * exp(-t * 180.0)
		var sample := attack * (strike * 0.31 + ring * 0.27 + overtone * 0.18 + tick * 0.12)
		pcm.encode_s16(i * 2, int(sample * 32767.0))
	wav.data = pcm
	return wav


func _clear_steel_plate(target: TARGET) -> void:
	if not _round_active or not _steel_remaining.erase(target):
		return
	_hits += 1
	target.collision_layer = 0
	# Let the impact ping and plate motion read before it drops from view.
	var drop := target.create_tween()
	drop.tween_property(target, "scale", Vector3(0.85, 0.04, 0.85), 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	drop.tween_callback(target.hide)
	_update_course_progress()
	if _steel_remaining.is_empty():
		_finish_round()


func _clear_run_plate(index: int) -> void:
	if not _round_active or index != _armed_plate:
		return
	_armed_plate = -1
	_hits += 1
	var plate := _run_plates[index]
	plate.collision_layer = 0
	var drop := plate.create_tween()
	drop.tween_property(plate, "scale", Vector3(0.85, 0.04, 0.85), 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	drop.tween_callback(plate.hide)
	_route.set_plate_pending(false)
	_update_course_progress()


func _record_hit() -> void:
	if _mode in ["free", "steel", "runshot"]:
		return
	if _is_challenge and not _round_active:
		return
	_hits += 1
	if _mode == "flick":
		_next_flick = true
	_hit_count.text = "HITS  %d" % _hits


func _build_ui() -> void:
	var hud := CanvasLayer.new()
	add_child(hud)
	_top_hud = HUD_PREFS.anchored_group(hud, Control.PRESET_TOP_LEFT, Vector2(38, 28))
	_bottom_hud = HUD_PREFS.anchored_group(hud, Control.PRESET_BOTTOM_LEFT, Vector2(40, -26))
	var title := _label(MODE_NAMES[_mode], 34)
	_top_hud.add_child(title)
	_hud_labels.append(title)
	_hit_count = _label("FREE PRACTICE  /  WALK TO ANY BAY" if _mode == "free" else "HITS  0", 20)
	_hit_count.position = Vector2(2, 47)
	_top_hud.add_child(_hit_count)
	_hud_labels.append(_hit_count)
	if _mode == "free":
		_free_directory = _label("← CLOSE • FLICK     |     STANDARD     |     MOVING • LONG →", 16)
		_free_directory.position = Vector2(2, 76)
		_top_hud.add_child(_free_directory)
		_hud_labels.append(_free_directory)
		_gunsmith_prompt = _label("", 18)
		_gunsmith_prompt.position = Vector2(2, 102)
		_top_hud.add_child(_gunsmith_prompt)
		_hud_labels.append(_gunsmith_prompt)
		_gunsmith_prompt.hide()
		_raise_attach_overlay()
		_hud_labels.append_array(_drill.build_hud(hud))
		_build_use_prompt(hud)

	if _is_challenge:
		_round_label = _label("30s    0% ACCURACY", 20)
		_round_label.position = Vector2(2, 80)
		_top_hud.add_child(_round_label)
		_hud_labels.append(_round_label)
	_crosshair=DYNAMIC_RETICLE.new()
	_crosshair.player=player
	hud.add_child(_crosshair)
	hud.add_child(preload("res://scripts/stamina_bar.gd").new(player))
	var combat: Control = preload("res://scripts/combat_hud.gd").new(player)
	hud.add_child(combat)
	player.hit_damage.disconnect(combat._on_damage)
	player.hit_damage.connect(_show_damage.bind(combat))

	var footer := VBoxContainer.new()
	footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bottom_hud.add_child(footer)
	footer.position = Vector2(0, -64)
	_ammo = _label("", 24)
	footer.add_child(_ammo)
	var show_pad := not Input.get_connected_joypads().is_empty()
	var keyboard_hint := "ESC  LOCAL GAMES" if _is_challenge else "TAB  LOADOUT     %s  USE     %s (FULL MAG)  CLEAR STATS     ESC  LOBBY" % [Settings.binding_label("interact", Settings.values).to_upper(), _first_name(Settings.binding_label("reload", Settings.values))]
	var pad_hint := "MENU  LOCAL GAMES" if _is_challenge else "%s  LOADOUT     %s  USE     %s (FULL MAG)  CLEAR STATS     MENU  LOBBY" % [Settings.pad_binding_label("pad_context", Settings.values).to_upper(), Settings.pad_binding_label("interact", Settings.values).to_upper(), Settings.pad_binding_label("reload", Settings.values).to_upper()]
	var range_help := _label(pad_hint if show_pad else keyboard_hint, 17)
	footer.add_child(range_help)
	_hud_labels.append_array([_ammo, range_help])

	_loadout = CenterContainer.new()
	hud.add_child(_loadout)
	_loadout.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Boot.PANEL
	style.set_corner_radius_all(8)
	style.set_content_margin_all(24)
	panel.add_theme_stylebox_override("panel", style)
	_loadout.add_child(panel)
	var col := VBoxContainer.new()
	col.custom_minimum_size.x = 320
	col.add_theme_constant_override("separation", 10)
	panel.add_child(col)
	col.add_child(_label("RANGE LOADOUT", 24))
	_picker = OptionButton.new()
	for kind in Weapons.ORDER:
		var label_text := String(Weapons.spec(kind).get("label", "UNARMED"))
		_picker.add_item(label_text)
		_picker.set_item_metadata(_picker.item_count - 1, kind)
	_picker.get_popup().max_size = Vector2i(0, 420)
	_picker.get_popup().window_input.connect(_on_picker_input)
	_picker.item_selected.connect(func(index: int) -> void: player.equip_weapon(_picker.get_item_metadata(index)))
	col.add_child(_picker)
	col.add_child(_label("Click to fire  ·  R to reload  ·  Wheel to switch", 14))
	_add_button(col, "RESUPPLY", func() -> void: player.resupply_practice_ammo())
	_add_button(col, "GUNSMITH", _open_gunsmith)
	_add_button(col, "RESUME PRACTICE", _set_loadout.bind(false))
	_add_button(col, "BACK TO LOBBY", _go_back)
	_loadout.hide()

	if _is_challenge:
		_start_prompt = _label("3", 72)
		hud.add_child(_start_prompt)
		_start_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_start_prompt.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
		_build_results(hud)
		_hud_labels.append(_start_prompt)
	Settings.changed.connect(_apply_range_hud_settings)
	_apply_range_hud_settings()


func _apply_range_hud_settings() -> void:
	_top_hud.scale = Vector2.ONE * HUD_PREFS.hud_scale()
	_bottom_hud.scale = Vector2.ONE * HUD_PREFS.hud_scale()
	if _drill:
		_drill.hud.scale = Vector2.ONE * HUD_PREFS.hud_scale()
	for label in _hud_labels:
		HUD_PREFS.contrast_label(label)


func _build_results(hud: CanvasLayer) -> void:
	_results = CenterContainer.new()
	hud.add_child(_results)
	_results.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Boot.PANEL
	style.set_corner_radius_all(8)
	style.set_content_margin_all(28)
	panel.add_theme_stylebox_override("panel", style)
	_results.add_child(panel)
	var col := VBoxContainer.new()
	col.custom_minimum_size.x = 360
	col.add_theme_constant_override("separation", 13)
	panel.add_child(col)
	_result_title = _label("ROUND COMPLETE", 27)
	col.add_child(_result_title)
	_result_stats = _label("", 17)
	col.add_child(_result_stats)
	_retry = _add_button(col, "RETRY CHALLENGE", _retry_round)
	_add_button(col, "BACK TO LOCAL GAMES", _go_back)
	_results.hide()


func _near_gunsmith() -> bool:
	if _mode != "free" or not is_instance_valid(player):
		return false
	var bench := _gunsmith_bench + Vector3.UP * FLOOR_Y
	return player.global_position.distance_to(bench) <= GUNSMITH_REACH


func _update_gunsmith_prompt() -> void:
	if _gunsmith_prompt == null:
		return
	var near := _near_gunsmith() and not (_loadout and _loadout.visible)
	_gunsmith_prompt.visible = near
	if near:
		var use := Settings.pad_binding_label("interact", Settings.values) if not Input.get_connected_joypads().is_empty() else Settings.binding_label("interact", Settings.values)
		_gunsmith_prompt.text = "%s   USE WEAPON BENCH" % use.to_upper()


func _open_gunsmith() -> void:
	WeaponBuild.open_from("range", String(player.weapon) if is_instance_valid(player) else "")
	Boot.map_open = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().change_scene_to_file("res://scenes/gunsmith.tscn")


func _open_attach_overlay() -> void:
	if _attach_overlay == null:
		_raise_attach_overlay()
	# A weapon the overlay has no parts for goes straight to the studio.
	if not _attach_overlay.open_for(player):
		_open_gunsmith()


func _raise_attach_overlay() -> void:
	_attach_overlay = preload("res://scripts/weapon_attach_overlay.gd").new()
	_attach_overlay.studio_wanted.connect(_open_gunsmith)
	add_child(_attach_overlay)


func _build_gunsmith_bench() -> void:
	var at := _gunsmith_bench
	_wall(at + Vector3(0.0, 0.46, 0.0), Vector3(1.55, 0.92, 0.72))
	_box(at + Vector3(0.0, 0.94, 0.0), Vector3(1.62, 0.06, 0.78), Boot.matte(Color("3A3328")))
	_box(at + Vector3(0.0, 0.48, 0.0), Vector3(1.48, 0.86, 0.66), Boot.matte(Color("241E18")))
	_box(at + Vector3(0.0, 1.34, -0.30), Vector3(1.56, 0.56, 0.05), Boot.matte(Color("20272E")))
	for x in [-0.62, 0.62]:
		_box(at + Vector3(x, 1.02, -0.30), Vector3(0.06, 0.12, 0.04), Boot.matte(Color("3A3328")))
	_world_label("WEAPON BENCH", at + Vector3(0.0, 1.43, -0.26), Color("9BE7B0"), 56, 0.0046)
	_world_label("FIT ATTACHMENTS", at + Vector3(0.0, 1.19, -0.26), Color("E6ECF0"), 28, 0.0036)


func _label(value: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = value
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_shadow_color", Color(0.03, 0.04, 0.05, 0.85))
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 1)
	return label


func _add_button(parent: VBoxContainer, value: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = value
	button.custom_minimum_size.y = 38
	button.pressed.connect(action)
	parent.add_child(button)
	return button

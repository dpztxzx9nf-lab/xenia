extends "res://scripts/play.gd"

const MAP := preload("res://scripts/pillars_map.gd")
const BOT := preload("res://scripts/pillars_bot.gd")
const GEAR := preload("res://scripts/pillar_gear.gd")
const FIGHTER := preload("res://scripts/pillars_player.gd")
const BACKING := preload("res://scripts/hud_backing.gd")
const FLOOR := Boot.PLANET_RADIUS
const COUNT := 8
const ARMOR := 45.0
const DROP_BEAT := 6.0
const SLOT_LIMIT := 3
const DAMAGE_SCALE := 18.0
const LOOT: Array[Array] = [
	["grappler","zipline","launch_pad","glider"],
	["cover","medkit","armor"],
	["smoke","flash","concussion"],
]
const LOOT_NAMES := {"grappler":"Grappler","zipline":"Zipline","launch_pad":"Launch Pad","glider":"Glider","cover":"Portable Cover","medkit":"Medkit","armor":"Body Armor","smoke":"Smoke","flash":"Flash","concussion":"Concussion"}
const CATEGORY := ["TRAVERSAL","SURVIVAL","UTILITY"]
const AQUA := Color("93E1E9")
const AMBER := Color("FFD29A")

var centers: Array[Vector3] = []
var bots: Array[BOT] = []
var _gear: GEAR
var _map: MAP
var phase := "waiting"
var _paused := false
var _countdown := 0.0
var _drop_left := DROP_BEAT
var _drop_index := 0
var _bot_think := 0.0
var _elapsed := 0.0
var _inventory: Dictionary = {}
var _selected := 0
var _eliminated: Dictionary = {}
var _difficulty := 1
var _notice := ""
var _notice_left := 0.0
var _winner := ""
var _score: Label
var _next_drop: Label
var _notice_label: Label
var _armor_label: Label
var _gear_hint: Label
var _slots: Array[Label] = []
var _gear_panel: PanelContainer
var _flash_layer: ColorRect
var _panel: CenterContainer
var _heading: Label
var _description: Label
var _difficulty_picker: OptionButton
var _difficulty_row: HBoxContainer
var _start: Button
var _resume: Button
var _back: Button
var _round_overlay: Label


func _ready() -> void:
	Net.leave()
	Boot.map_open = false
	_map = MAP.new()
	add_child(_map)
	centers = MAP.centers()
	assert(centers.size() == COUNT + 1)
	_gear = GEAR.new()
	add_child(_gear)

	player = CharacterBody3D.new()
	player.set_script(FIGHTER)
	player.name = "Player"
	player.position = centers[0]
	player.flat_ground = true
	player.safe_margin = 0.012
	player.manual_respawn = true
	player.damage_scale = DAMAGE_SCALE
	add_child(player)
	player.add_to_group("pillars_fighters")
	player.spawn_point = centers[0]
	player.match_hit = _hurt_rival
	player.gear = _gear

	var rig := Node3D.new()
	rig.set_script(preload("res://scripts/orbit_camera.gd"))
	rig.target = player
	var camera := Camera3D.new()
	camera.name = "Camera3D"
	camera.current = true
	rig.add_child(camera)
	player.camera_rig = rig
	add_child(rig)
	_build_hud()
	_setup_online()
	_build_pillars_ui()

	for i in range(1, COUNT):
		var bot := BOT.new()
		bot.name = "PillarRival%02d" % i
		bot.position = centers[i]
		bot.home_center = centers[i]
		bot.target = player
		bot.gear = _gear
		bot.damage_scale = DAMAGE_SCALE
		add_child(bot)
		bots.append(bot)
	_reset_match()
	_show_phase("waiting")
	_start.grab_focus()


func _update_net_label() -> void:
	_net_label.text = "PILLARS    /    OFFLINE"


func _fighters() -> Array:
	var result: Array = [player]
	result.append_array(bots)
	return result


func _alive(actor: CharacterBody3D) -> bool:
	return is_instance_valid(actor) and not _eliminated.has(actor) and actor.health > 0.0


func _alive_fighters() -> Array:
	return _fighters().filter(func(actor): return _alive(actor))


func _nearest_rival(actor: CharacterBody3D) -> CharacterBody3D:
	var rival: CharacterBody3D
	var nearest := INF
	for other: CharacterBody3D in _alive_fighters():
		if other == actor:
			continue
		var d := actor.global_position.distance_squared_to(other.global_position)
		if d < nearest:
			rival = other
			nearest = d
	return rival


func _reset_match() -> void:
	_inventory.clear()
	_eliminated.clear()
	_drop_index = 0
	_drop_left = DROP_BEAT
	_selected = 0
	_bot_think = 0.0
	_elapsed = 0.0
	_notice = ""
	_notice_left = 0.0
	_paused = false
	_winner = ""
	# Recreate the effect node so no old cover, smoke or traversals leak across retries.
	if is_instance_valid(_gear):
		_gear.free()
	_gear = GEAR.new()
	add_child(_gear)
	player.gear = _gear
	player.owned_weapons.assign(["glock"])
	player.equip_weapon("glock")
	player.resupply_match_ammo()
	player.respawn()
	player.kills = 0
	player.camera_rig.yaw = 0.0
	player.camera_rig.pitch = -0.035
	Boot.face_direction(player,Vector3.UP,Vector3.FORWARD)
	for i in bots.size():
		var bot := bots[i]
		bot.show()
		bot.gear = _gear
		bot.target = player
		bot.reset_for_round(centers[i+1],"glock",_difficulty)
		bot.home_center = centers[i+1]
		bot.supported_radius = MAP.DECK_RADIUS
	for actor: CharacterBody3D in _fighters():
		actor.set_meta("pillar_armor", ARMOR)
		for key: String in ["pillar_flash_until","pillar_slow_until","pillar_traverse_until"]:
			actor.set_meta(key,0)
		_inventory[actor] = []


func _start_match() -> void:
	_difficulty = _difficulty_picker.selected
	_reset_match()
	_countdown = 3.0
	_show_phase("countdown")


func _hurt_rival(node: Node, amount: float, zone: int) -> bool:
	if phase != "active" or _paused or not node is BOT or not _alive(node) or not is_finite(amount) or amount <= 0.0:
		return false
	if node.take_hit(amount,zone):
		player.kills += 1
		_safe_kill_cue.call_deferred()
	return true


func _safe_kill_cue() -> void:
	if is_inside_tree() and is_instance_valid(player):
		player.confirm_kill()


func _roll_loot() -> void:
	var category_index := _drop_index % LOOT.size()
	var options: Array = LOOT[category_index]
	_drop_index += 1
	for actor: CharacterBody3D in _alive_fighters():
		var item: String = options.pick_random()
		var box: Array = _inventory[actor]
		if box.size() >= SLOT_LIMIT:
			box.pop_front()
			if actor == player:
				_selected = maxi(0,_selected-1)
		box.append(item)
		if actor == player:
			_notice_for("NEW %s  /  %s" % [CATEGORY[category_index],LOOT_NAMES[item]], 2.0)
		if _drop_index % 3 == 0:
			if actor == player:
				player.grant_round_ammo("glock")
			else:
				actor.reserve_ammo = int(Weapons.spec("glock")["reserve"])


func _notice_for(value: String, seconds: float) -> void:
	_notice = value
	_notice_left = seconds


func _aim_point() -> Vector3:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return player.position + Vector3.FORWARD * 15.0
	var center := get_viewport().get_visible_rect().size * 0.5
	var start := cam.project_ray_origin(center)
	var end := start + cam.project_ray_normal(center)*46.0
	var query := PhysicsRayQueryParameters3D.create(start,end,1,[player.get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(query).get("position",end)


func _try_item(actor: CharacterBody3D, index: int, aim: Vector3) -> bool:
	var items: Array = _inventory[actor]
	if index < 0 or index >= items.size() or not _alive(actor):
		return false
	var item: String = items[index]
	if not _gear.use_item("grapple" if item == "grappler" else item,actor,aim,_alive_fighters(),centers):
		return false
	if actor == player and item in ["medkit", "smoke"]:
		player.act("wrap" if item == "medkit" else "throw")
	items.remove_at(index)
	if actor == player:
		_selected = clampi(_selected,0,maxi(0,items.size()-1))
		_notice_for("%s USED" % LOOT_NAMES[item].to_upper(),1.35)
	return true


func _bot_try_equipment() -> void:
	for bot: BOT in bots:
		if not _alive(bot) or randf() < 0.34:
			continue
		var items: Array = _inventory[bot]
		var opponent := _nearest_rival(bot)
		if not is_instance_valid(opponent):
			continue
		for i in items.size():
			var item: String = items[i]
			var aim := opponent.global_position
			var want := false
			match item:
				"medkit": want = bot.health < 65.0
				"armor": want = float(bot.get_meta("pillar_armor",0.0)) < 35.0
				"cover": want = bot.health < 85.0
				"smoke","flash","concussion": want = randf() > 0.6
				"grappler","zipline","launch_pad":
					want = randf() < 0.16 and bot.is_on_floor()
					aim = centers.filter(func(at:Vector3): return at.distance_to(bot.position)>5.0).pick_random()
				"glider": want = not bot.is_on_floor() and bot.velocity.y < 0.0
			if want and _try_item(bot,i,aim):
				break


func _track_loss() -> void:
	for actor: CharacterBody3D in _fighters():
		if _eliminated.has(actor):
			continue
		if actor.position.y < FLOOR - 6.5 and actor.health > 0.0:
			actor.take_damage(actor.health + float(actor.get_meta("pillar_armor",0.0)) + 1.0)
		if actor.health <= 0.0 or actor.position.y < FLOOR-6.5:
			_gear.cancel_traversal(actor)
			_eliminated[actor] = true
			if actor != player:
				actor.enabled = false
				actor.dead = true
				actor.hide()
			# No dropped items or resurrections in this mode.
	var left := _alive_fighters()
	if not _alive(player):
		_winner = "MATCH DRAW" if left.is_empty() else "ELIMINATED"
		_show_phase("result")
	elif left.size() == 1:
		_winner = "LAST ONE STANDING"
		if _difficulty == 1:
			FriendsRecords.record(FriendsRecords.board("pillars"), clampi(roundi(100.0 * player.health / player.max_health), 0, 100))
		_show_phase("result")


func _process(delta: float) -> void:
	if player == null:
		return
	super._process(delta)
	_count_label.hide()
	_died_label.hide()
	_weapon_label.text = "GLOCK"
	if phase == "countdown" and not _paused:
		_countdown -= delta
		if _countdown <= 0.0:
			_show_phase("active")
	elif phase == "active" and not _paused:
		_elapsed += delta
		_notice_left = maxf(0.0,_notice_left-delta)
		_drop_left -= delta
		if _drop_left <= 0.0:
			_drop_left += DROP_BEAT
			_roll_loot()
		_bot_think -= delta
		if _bot_think <= 0.0:
			_bot_think = 0.85
			_think_pending = true
		for bot: BOT in bots:
			if _alive(bot):
				bot.target = _nearest_rival(bot)
				if bot.is_on_floor():
					for at: Vector3 in centers:
						if bot.position.distance_to(at) < MAP.radius_at(at) + 0.10:
							bot.home_center = at
							bot.supported_radius = MAP.radius_at(at)
							break
		_track_loss()
	_refresh_hud()


func _show_phase(value: String) -> void:
	phase = value
	var playing := value == "active" and not _paused
	var modal := _paused or value in ["waiting","result"]
	Boot.map_open = modal
	player.match_controls_locked = not playing
	_gear.set_physics_process(playing)
	if playing:
		_gear.refresh_motion_locks()
	for bot: BOT in bots:
		bot.enabled = playing and _alive(bot)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if modal else Boot.gameplay_mouse_mode()
	_panel.visible = modal
	_difficulty_row.visible = phase == "waiting" or phase == "result"
	_start.visible = not _paused
	_resume.visible = _paused
	_start.text = "PLAY AGAIN" if phase == "result" else "START MATCH"
	if _paused:
		_heading.text = "PAUSED"
		_description.text = "The match is on hold."
		_resume.grab_focus()
	elif value == "waiting":
		_heading.text = "PILLARS"
		_description.text = "Eight outer pillars and a larger central hub. Gear drops every six seconds.\nUse items to move between platforms or protect yourself.\nFall or lose all health and you're out."
	elif value == "result":
		_heading.text = _winner
		_description.text = "%d eliminations  /  %s elapsed" % [player.kills,_clock_text()]
		_start.grab_focus()


func _clock_text() -> String:
	var whole := floori(_elapsed)
	return "%d:%02d" % [int(whole/60.0),whole%60]


func _refresh_hud() -> void:
	var left := _alive_fighters().size()
	_score.text = "%d / %d FIGHTERS LEFT" % [left,COUNT]
	_next_drop.text = "NEXT %s DROP   %ds" % [CATEGORY[_drop_index%LOOT.size()],maxi(0,ceili(_drop_left))]
	_gear_panel.visible = phase == "active" and not _paused
	_armor_label.text = "ARMOR  %d" % ceili(float(player.get_meta("pillar_armor",0.0)))
	_notice_label.visible = _notice_left > 0.0 and phase == "active"
	_notice_label.text = _notice
	_round_overlay.visible = phase=="countdown" and not _paused
	_round_overlay.text = str(maxi(1,ceili(_countdown)))
	var items: Array = _inventory.get(player,[])
	for i in _slots.size():
		_slots[i].text = "%d   %s" % [i+1,LOOT_NAMES.get(items[i],"") if i<items.size() else "—"]
		_slots[i].add_theme_color_override("font_color",AMBER if i==_selected and i<items.size() else Boot.TEXT)
	var input_name := Settings.pad_binding_label("interact",Settings.values) if not Input.get_connected_joypads().is_empty() else Settings.binding_label("interact",Settings.values)
	var cycle := Settings.pad_binding_label("pad_context",Settings.values) if not Input.get_connected_joypads().is_empty() else "Tab"
	_gear_hint.text = "%s   CYCLE     %s   USE" % [cycle.to_upper(),input_name.to_upper()]
	var disoriented := int(player.get_meta("pillar_flash_until",0))>Time.get_ticks_msec()
	_flash_layer.visible = disoriented and phase=="active" and not _paused
	_flash_layer.color = Color(0.42,0.46,0.53,0.30) if HUD_PREFS.reduced_flashes() else Color(0.64,0.66,0.69,0.58)
	_crosshair.visible = phase=="active" and not _paused


func _input(event: InputEvent) -> void:
	if event.is_echo():
		return
	if _panel.visible:
		Controller.consume_gameplay_button(event)
	if event.is_action_pressed("ui_cancel") or (_panel.visible and event.is_action_pressed("pad_back")):
		get_viewport().set_input_as_handled()
		if phase in ["waiting","result"]:
			_leave()
		else:
			_paused = not _paused
			_show_phase(phase)
		return
	if phase!="active" or _paused:
		return
	var cycle: bool = event.is_action_pressed("pad_context") or (event is InputEventKey and event.pressed and event.physical_keycode==KEY_TAB)
	if cycle:
		var items: Array = _inventory[player]
		if not items.is_empty():
			_selected = (_selected+1)%items.size()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("interact"):
		# Process the actual world query in the physics step.
		_use_pending = true
		get_viewport().set_input_as_handled()


var _use_pending := false
var _think_pending := false

func _physics_process(_delta: float) -> void:
	if _think_pending:
		_think_pending = false
		if phase == "active" and not _paused:
			_bot_try_equipment()
	if _use_pending:
		_use_pending = false
		if phase=="active" and not _paused:
			if not _try_item(player,_selected,_aim_point()):
				_notice_for("CAN'T USE THIS ITEM HERE",1.2)


func _unhandled_input(_event: InputEvent) -> void:
	pass


func _leave() -> void:
	Boot.map_open = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().change_scene_to_file("res://scenes/range_select.tscn")


func _exit_tree() -> void:
	Boot.map_open = false
	super._exit_tree()


func _build_pillars_ui() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 7
	add_child(layer)
	_flash_layer = ColorRect.new()
	layer.add_child(_flash_layer)
	_flash_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_flash_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash_layer.hide()
	_score = _center_text(layer,31,AQUA,Control.PRESET_CENTER_TOP,22)
	_next_drop = _center_text(layer,17,Color.WHITE,Control.PRESET_CENTER_TOP,66)
	_notice_label = _center_text(layer,22,AMBER,Control.PRESET_CENTER_TOP,101)
	_round_overlay = _center_text(layer,54,AMBER,Control.PRESET_CENTER,-90)
	# In the health block, so both lines grow together with the HUD size setting.
	_armor_label = Label.new()
	_armor_label.position = Vector2(0,-143)
	_armor_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_armor_label.add_theme_font_size_override("font_size",18)
	_armor_label.add_theme_color_override("font_color",AQUA)
	HUD_PREFS.contrast_label(_armor_label)
	_hud_left.add_child(_armor_label)
	BACKING.behind([_score,_next_drop],false,Vector2(12,8),400.0)
	BACKING.behind([_net_label])
	BACKING.behind([_health_label,_health_fill,_armor_label],true,Vector2(10,5),280.0)
	BACKING.behind([_weapon_label])
	BACKING.behind([_ammo_label,_action_hint])
	_gear_panel = PanelContainer.new()
	_gear_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_gear_panel)
	_gear_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_gear_panel.offset_left = -328
	_gear_panel.offset_right = 328
	_gear_panel.offset_top = -93
	var skin := StyleBoxFlat.new()
	skin.bg_color = Color(0.06,0.10,0.15,0.90)
	skin.set_corner_radius_all(8)
	skin.set_content_margin_all(10)
	_gear_panel.add_theme_stylebox_override("panel",skin)
	var queue := VBoxContainer.new()
	queue.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_gear_panel.add_child(queue)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation",20)
	queue.add_child(row)
	for i in SLOT_LIMIT:
		var slot := Label.new()
		slot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slot.add_theme_font_size_override("font_size",17)
		row.add_child(slot)
		_slots.append(slot)
	_gear_hint = Label.new()
	_gear_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_gear_hint.add_theme_font_size_override("font_size",14)
	queue.add_child(_gear_hint)

	var modal_layer := CanvasLayer.new()
	modal_layer.layer = 8
	add_child(modal_layer)
	_panel = CenterContainer.new()
	modal_layer.add_child(_panel)
	_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var box := PanelContainer.new()
	var box_skin := StyleBoxFlat.new()
	box_skin.bg_color = Color("222A37")
	box_skin.set_corner_radius_all(12)
	box_skin.set_content_margin_all(26)
	box.add_theme_stylebox_override("panel",box_skin)
	_panel.add_child(box)
	var stack := VBoxContainer.new()
	stack.custom_minimum_size.x = 540
	stack.add_theme_constant_override("separation",12)
	box.add_child(stack)
	_heading = Label.new()
	_heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_heading.add_theme_font_size_override("font_size",32)
	stack.add_child(_heading)
	_description = Label.new()
	_description.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	stack.add_child(_description)
	_difficulty_row = HBoxContainer.new()
	stack.add_child(_difficulty_row)
	var title := Label.new()
	title.text = "BOT DIFFICULTY"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_difficulty_row.add_child(title)
	_difficulty_picker = OptionButton.new()
	for val in ["Easy","Normal","Hard","Expert"]:
		_difficulty_picker.add_item(val)
	_difficulty_picker.select(1)
	_difficulty_row.add_child(_difficulty_picker)
	_start = _button(stack,"START MATCH",_start_match)
	_resume = _button(stack,"RESUME",func():
		_paused = false
		_show_phase(phase))
	Settings.add_pause_button(_resume)
	_back = _button(stack,"BACK TO LOCAL GAMES",_leave)


func _center_text(layer:CanvasLayer, font_size:int, ink:Color, anchor:int, top:float) -> Label:
	var label := Label.new()
	layer.add_child(label)
	label.set_anchors_preset(anchor)
	label.offset_left = -345
	label.offset_right = 345
	label.offset_top = top
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size",font_size)
	label.add_theme_color_override("font_color",ink)
	HUD_PREFS.contrast_label(label)
	return label


func _button(parent: VBoxContainer, text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text=text
	b.custom_minimum_size.y=44
	b.pressed.connect(action)
	parent.add_child(b)
	return b


extends Node
## The open world's HUD layout, what hides behind photo mode, the map and the pause menu, the
## pause menu itself, the Career key, and the click that brings the player back to the window.
## godot --headless --path godot res://tools/qa_hud_controls.tscn -- --no-signin
## Add --part=layout, --part=screens, --part=pause or --part=clicks to run a part of it, side by
## side. On a real display it also takes pictures, when --shots=<folder> is given.

const HudCurtain := preload("res://scripts/hud/hud_curtain.gd")
const SIZES: Array[Vector2i] = [Vector2i(1280, 800), Vector2i(1920, 1080)]

var fails := 0
var w: Node
var shots := ""


func ok(what: String, good: bool, note: Variant = "") -> void:
	fails += 0 if good else 1
	print("PASS " if good else "FAIL ", what, "  ", note)


func frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame
		await get_tree().process_frame


func _ready() -> void:
	if get_tree().current_scene == self:
		# The world has to be the current scene, as it is in play.
		get_tree().root.add_child.call_deferred(get_script().new())
		return
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shots="):
			shots = arg.trim_prefix("--shots=")
	get_viewport().disable_3d = true  # Only the HUD matters here.
	get_tree().change_scene_to_file("res://scenes/play.tscn")
	while get_tree().current_scene == null or get_tree().current_scene.get("_corner_map") == null:
		await get_tree().process_frame
	w = get_tree().current_scene
	for view: SubViewport in w._corner_map.find_children("*", "SubViewport", true, false):
		view.render_target_update_mode = SubViewport.UPDATE_DISABLED  # Slow without a graphics card.
	await frames(20)
	for i in w._packs.size():
		w._send_to_sleep(i)
		w._packs[i].rest = 999.0
	if _part("layout"):
		await _check_layout()
	if _part("screens"):
		await _check_photo()
		await _check_map()
	if _part("pause"):
		await _check_pause()
		await _check_career()
	if _part("clicks"):
		await _check_clicks()
		await _check_leaving()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func _part(named: String) -> bool:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--part="):
			return arg == "--part=" + named
	return true


func key(code: Key, pressed := true) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func tap(code: Key) -> void:
	key(code)
	await frames(2)
	key(code, false)
	await frames(2)


func pad(button: JoyButton) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = button
		event.pressed = pressed
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		await frames(2)


func mouse(button: MouseButton, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = pressed
	event.position = get_viewport().get_visible_rect().size * 0.5
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func click(button := MOUSE_BUTTON_LEFT) -> void:
	mouse(button, true)
	await frames(3)
	mouse(button, false)
	await frames(6)


func shot(named: String) -> void:
	if shots == "" or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(shots.path_join(named + ".png"))


## Every word of the gameplay HUD on screen: name -> rectangle.
func words_shown() -> Dictionary[String, Rect2]:
	var found: Dictionary[String, Rect2] = {}
	for label: Label in w.find_children("*", "Label", true, false):
		if label.text.strip_edges() != "" and HudCurtain.is_shown(label) and label.get_viewport() == get_viewport() \
				and label.modulate.a > 0.0 and not _over_the_hud(label):
			found["%s [%s]" % [label.text, label.get_instance_id()]] = ink(label)
	var squad: CanvasLayer = w.squad_hud
	if squad.visible and HudCurtain.is_shown(squad._root):
		for i in squad._fitting().size():
			found["plate %d" % i] = squad._root.get_global_transform() * Rect2(squad.plate_at(i, squad._rows()), squad.PLATE)
	return found


## The part of a label its words take up.
func ink(label: Label) -> Rect2:
	var box := label.get_global_rect()
	if label.autowrap_mode != TextServer.AUTOWRAP_OFF:
		return box
	var wide := minf(box.size.x, label.get_theme_font("font").get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size")).x * box.size.x / maxf(label.size.x, 1.0))
	var slack := box.size.x - wide
	var shift := slack * 0.5 if label.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER else (slack if label.horizontal_alignment == HORIZONTAL_ALIGNMENT_RIGHT else 0.0)
	return Rect2(box.position + Vector2(shift, 0), Vector2(wide, box.size.y))


func _over_the_hud(node: Node) -> bool:
	while node:
		if node.is_in_group(HudCurtain.KEEP):
			return true
		node = node.get_parent()
	return false


func clashes(found: Dictionary[String, Rect2]) -> Array:
	var bad := []
	var names := found.keys()
	for i in names.size():
		for j in range(i + 1, names.size()):
			if found[names[i]].grow(-1.0).intersects(found[names[j]].grow(-1.0)):
				bad.append([names[i], found[names[i]], names[j], found[names[j]]])
	return bad


func _check_layout() -> void:
	w._net_label.text = "ONLINE WORLD    YOU ARE THE ONLY SURVIVOR HERE"
	w.trading.cash = 123456
	w.trading.scrap = 98765
	for size in SIZES:
		get_window().size = size
		for factor: float in [1.0, 0.8, 1.3]:
			Settings.preview({"hud_scale": factor}.merged(Settings.values))
			await frames(4)
			var room := get_viewport().get_visible_rect().size
			var left: Dictionary[String, Rect2] = {}
			var all := words_shown()
			for named in all:
				if all[named].position.x < room.x * 0.3:
					left[named] = all[named]
			var tag := "%dx%d at %d%%" % [size.x, size.y, roundi(factor * 100)]
			var bad := clashes(left)
			ok("nothing on the left overlaps, " + tag, bad.is_empty() and left.size() >= 9, [left.size(), bad])
			var strip: Rect2 = w.field_hud._strip.get_global_rect()
			var dock: Rect2 = w.hud.dock._column.get_global_rect()
			ok("the corner stays clear of the compass, " + tag, dock.end.x <= strip.position.x and dock.position.x > 0.0, [dock, strip])
			var plate: Rect2 = all["plate 0"]
			var health: Rect2 = w._health_label.get_global_rect()
			ok("the YOU plate stands over the health bar, " + tag, plate.end.y <= health.position.y and plate.position.y > 0.0, [plate, health])
			await shot("layout_%d_%d" % [size.x, roundi(factor * 100)])
	Settings.preview(Settings.values)
	await frames(3)
	var squad: CanvasLayer = w.squad_hud
	var many: Array[Dictionary] = []
	for i in 12:
		many.append({"id": i, "name": "ALLY%d" % i, "hp": 80.0, "downed": i == 11, "gap": i * 10.0})
	squad._plates = many
	var fit: Array[Dictionary] = squad._fitting()
	ok("a crowd keeps this player first, then the downed", fit.size() < 12 and fit.size() >= 3 and fit[0]["id"] == 0 and fit[1]["id"] == 11 and fit[2]["id"] == 1, fit.size())
	get_window().size = SIZES[0]
	await frames(3)


## What each widget wanted before, so it can be compared after.
func wanted() -> Dictionary:
	var state := {}
	for layer: CanvasLayer in w.find_children("*", "CanvasLayer", true, false):
		state[layer] = layer.visible
		for item in layer.get_children():
			if item is CanvasItem:
				state[item] = [item.visible, item.visibility_layer, HudCurtain.is_shown(item)]
	return state


func changed(before: Dictionary, after: Dictionary) -> Array:
	return before.keys().filter(func(at: Variant) -> bool: return after.get(at) != before[at]).map(func(at: Node) -> String: return str(at.get_path()))


func _check_photo() -> void:
	w._map_hint.visible = false  # Hidden by the player's own doing, so it has to stay hidden.
	w.survival.chill = 0.6
	await frames(3)
	var before := wanted()
	ok("the HUD is up before photo mode", words_shown().size() > 10)
	await tap(KEY_P)
	await frames(3)
	var photo: Node = w.get_node("PhotoMode")
	ok("P opens photo mode", photo.active)
	ok("photo mode hides every gameplay word", words_shown().is_empty(), words_shown().keys())
	ok("the photo controls show", HudCurtain.is_shown(photo.hud._hint) and HudCurtain.is_shown(photo.hud._filter))
	await shot("photo")
	await tap(KEY_M)
	ok("M waits while photo mode is on", photo.active and not Boot.map_open and not w._full_map.visible)
	await tap(KEY_F2)
	ok("so does Career", not Career.ensure_overlay().open)
	var late := CanvasLayer.new()
	var word := Label.new()
	word.text = "LATE"
	late.add_child(word)
	w.add_child(late)
	ok("a widget made meanwhile is hidden too", not HudCurtain.is_shown(word))
	late.free()
	await tap(KEY_ESCAPE)
	ok("Esc leaves photo mode and nothing else", not photo.active and not w.hud.paused() and get_tree().current_scene == w)
	await frames(3)
	var off := changed(before, wanted())
	ok("leaving puts back exactly what was there", off.is_empty(), off)
	ok("the player has their controls back", not w.player.overlay_locked and not w.player.chat_controls_locked)
	w._map_hint.visible = true


func _check_map() -> void:
	w.survival.chill = 0.6
	await frames(3)
	var before := wanted()
	await tap(KEY_M)
	await frames(3)
	var map: Control = w._full_map
	ok("M opens the map", Boot.map_open and HudCurtain.is_shown(map))
	var over := words_shown()
	ok("no gameplay word is left over the map", over.is_empty(), over.keys())
	ok("the pills on the map can be clicked", map._globe.is_visible_in_tree() and map.mouse_behavior_recursive == Control.MOUSE_BEHAVIOR_INHERITED)
	await shot("map")
	await tap(KEY_P)
	ok("P waits while the map is open", not w.get_node("PhotoMode").active)
	await tap(KEY_ESCAPE)
	ok("Esc closes the map without pausing", not Boot.map_open and not w.hud.paused())
	await frames(3)
	var off := changed(before, wanted())
	ok("closing the map puts back exactly what was there", off.is_empty(), off)


func _check_pause() -> void:
	var pause: CanvasLayer = w.hud.pause
	var before := wanted()
	await tap(KEY_ESCAPE)
	ok("Esc pauses and stays in the world", pause.is_open and pause.visible and get_tree().current_scene == w)
	ok("the pointer is free", DisplayServer.get_name() == "headless" or Input.mouse_mode == Input.MOUSE_MODE_VISIBLE)
	ok("only the menu shows", words_shown().is_empty(), words_shown().keys())
	await shot("pause")
	var at: Vector3 = w.player.global_position
	var rounds: float = w.player._ammo[w.player.weapon]["mag"]
	key(KEY_W)
	mouse(MOUSE_BUTTON_LEFT, true)
	await frames(20)
	mouse(MOUSE_BUTTON_LEFT, false)
	key(KEY_W, false)
	await frames(2)
	ok("no walking or firing while paused", w.player.global_position.distance_to(at) < 0.05 and w.player._ammo[w.player.weapon]["mag"] == rounds and pause.is_open)
	await tap(KEY_M)
	ok("M does not open the map from the pause menu", not w._full_map.visible and pause.is_open)
	pause._settings.pressed.emit()
	await frames(3)
	ok("Settings opens over it", Settings.menu_open() and pause.is_open)
	await shot("pause_settings")
	await tap(KEY_ESCAPE)
	ok("Esc closes only the settings", not Settings.menu_open() and pause.is_open)
	await tap(KEY_F10)
	ok("F10 opens them from here as well", Settings.menu_open())
	await tap(KEY_ESCAPE)
	await tap(KEY_ESCAPE)
	ok("the next Esc resumes", not pause.is_open and not Boot.map_open and not Settings.menu_open())
	ok("the pointer is the game's again", DisplayServer.get_name() == "headless" or Input.mouse_mode == Boot.gameplay_mouse_mode())
	await frames(3)
	var off := changed(before, wanted())
	ok("the HUD is back as it was", off.is_empty(), off)
	await tap(KEY_F10)
	ok("F10 still opens settings during play", Settings.menu_open() and not pause.is_open)
	await tap(KEY_ESCAPE)
	ok("and Esc returns to play", not Settings.menu_open() and not pause.is_open and not Boot.map_open)
	await pad(JOY_BUTTON_START)
	ok("Start pauses", pause.is_open)
	await pad(JOY_BUTTON_B)
	ok("B resumes", not pause.is_open)
	await pad(JOY_BUTTON_START)
	await pad(JOY_BUTTON_START)
	ok("Start resumes", not pause.is_open)
	await pad(JOY_BUTTON_START)
	Settings.open_menu(pause._settings)
	await frames(2)
	w.get_node("PhotoMode")._pause_layer.get_child(0).pressed.emit()
	await frames(2)
	ok("Photo Mode from the settings closes both menus", w.get_node("PhotoMode").active and not pause.is_open and not Settings.menu_open())
	await tap(KEY_P)


func _check_career() -> void:
	var career: CanvasLayer = Career.ensure_overlay()
	await tap(KEY_C)
	ok("C no longer opens Career", not career.open)
	await tap(KEY_F2)
	ok("F2 opens Career", career.open)
	ok("its hint says F2", career._hint.text == "F2  CAREER", career._hint.text)
	await tap(KEY_ESCAPE)
	ok("Esc closes Career without pausing", not career.open and not w.hud.paused())


func rounds() -> float:
	return w.player._ammo[w.player.weapon]["mag"]


func _check_clicks() -> void:
	w.player.equip_weapon("glock")
	await frames(60)
	var had := rounds()
	await click()
	ok("a click fires in play", rounds() == had - 1.0, [had, rounds()])
	await frames(30)
	for way: String in ["while the window has no focus", "just after the focus", "with the pointer free"]:
		if way == "with the pointer free":
			if DisplayServer.get_name() == "headless":
				continue
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			await frames(2)
		else:
			get_window().focus_exited.emit()
			await frames(1)
			if way == "just after the focus":
				get_window().focus_entered.emit()
		had = rounds()
		await click()
		get_window().focus_entered.emit()
		await get_tree().create_timer(0.3).timeout
		ok("the first click fires nothing, " + way, rounds() == had and not w.player.chat_controls_locked, [had, rounds()])
		ok("and the game has the pointer, " + way, DisplayServer.get_name() == "headless" or Input.mouse_mode == Boot.gameplay_mouse_mode())
		await click()
		ok("the second click fires, " + way, rounds() == had - 1.0, [had, rounds()])
		await frames(30)
	get_window().focus_exited.emit()
	get_window().focus_entered.emit()
	mouse(MOUSE_BUTTON_RIGHT, true)
	await frames(4)
	ok("the first click does not aim", not w.player.is_aiming())
	mouse(MOUSE_BUTTON_RIGHT, false)
	await get_tree().create_timer(0.3).timeout
	mouse(MOUSE_BUTTON_RIGHT, true)
	await frames(4)
	ok("the second aims", w.player.is_aiming())
	mouse(MOUSE_BUTTON_RIGHT, false)


func _check_leaving() -> void:
	await tap(KEY_ESCAPE)
	w.hud.pause.return_to_lobby()
	await frames(6)
	var scene := get_tree().current_scene
	ok("Return to Lobby leaves the world", scene != null and scene.scene_file_path == "res://scenes/lobby.tscn" and not Boot.map_open)

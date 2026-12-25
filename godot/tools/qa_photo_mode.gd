extends Node3D
## Free-cam photo mode, highlight ring buffer and the gallery, without the live world.
## godot --headless --path godot res://tools/qa_photo_mode.tscn -- --no-signin

const Mode := preload("res://scripts/photo_mode/photo_mode_manager.gd")
const HudCurtain := preload("res://scripts/hud/hud_curtain.gd")
const Recorder := preload("res://scripts/photo_mode/highlight_recorder.gd")

var fails := 0
var player: CharacterBody3D
var mode: Mode
var gameplay: CanvasLayer
var gameplay_label: Label


func ok(what: String, good: bool, note: Variant = "") -> void:
	fails += 0 if good else 1
	print("%s  %s  %s" % ["PASS" if good else "FAIL", what, note])


func ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame
		await get_tree().process_frame


func _ready() -> void:
	Engine.max_fps = 0
	_wipe()
	_build_stage()
	await ticks(6)
	_check_toggle()
	await ticks(2)
	_check_fly_and_radius()
	_check_fov_and_tilt()
	_check_filters()
	_check_hud()
	await _check_snap()
	_check_ring_and_triggers()
	_check_highlight_save()
	_check_gallery()
	mode.set_active(false)
	mode.queue_free()
	player.queue_free()
	await ticks(2)
	_wipe()
	ok("qa leaves no photo or highlight files", _folder_empty(Recorder.FOLDER) and _folder_empty("user://photos"))
	print("%s  qa_photo_mode fails=%d" % ["PASS" if fails == 0 else "FAIL", fails])
	get_tree().quit(0 if fails == 0 else 1)


func _build_stage() -> void:
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(80, 1, 80)
	shape.shape = box
	shape.position = Vector3(0, -0.5, 0)
	ground.add_child(shape)
	add_child(ground)

	var wall := StaticBody3D.new()
	var wall_shape := CollisionShape3D.new()
	var wall_box := BoxShape3D.new()
	wall_box.size = Vector3(1, 8, 12)
	wall_shape.shape = wall_box
	wall_shape.position = Vector3(6, 4, 0)
	wall.add_child(wall_shape)
	add_child(wall)

	player = load("res://scenes/player.tscn").instantiate()
	player.position = Vector3(0, 0.1, 0)
	add_child(player)

	var rig := Node3D.new()
	rig.set_script(load("res://scripts/orbit_camera.gd"))
	var cam := Camera3D.new()
	cam.name = "Camera3D"
	cam.fov = 80.0
	cam.current = true
	rig.add_child(cam)
	rig.target = player
	player.camera_rig = rig
	add_child(rig)

	gameplay = CanvasLayer.new()
	gameplay.name = "GameplayHud"
	gameplay.layer = 2
	gameplay_label = Label.new()
	gameplay_label.text = "GAMEPLAY HUD"
	gameplay.add_child(gameplay_label)
	add_child(gameplay)

	mode = Mode.new()
	mode.listen_keys = false
	mode.setup(self, null, player)
	add_child(mode)
	mode.recorder.listen = false


func _check_toggle() -> void:
	ok("photo mode starts off", not mode.active)
	mode.set_active(true)
	ok("photo mode turns on", mode.active and mode.camera.current)
	ok("player controls lock in photo mode", player.overlay_locked)
	mode.set_active(false)
	ok("photo mode turns off", not mode.active)
	ok("gameplay camera returns", get_viewport().get_camera_3d() != mode.camera)
	mode.toggle()
	ok("toggle enters photo mode", mode.active)
	mode.toggle()
	ok("toggle leaves photo mode", not mode.active)


func _check_fly_and_radius() -> void:
	mode.set_active(true)
	var start := mode.camera.global_position
	mode.fly(Vector3(1, 0.2, 0), 0.4)
	ok("6-DOF fly moves the free camera", mode.camera.global_position.distance_to(start) > 0.4, mode.camera.global_position)
	mode.camera.global_position = player.global_position + Vector3(0, 4, 80)
	mode.nudge(Vector3.ZERO)
	ok("camera stays inside the 35 m radius", mode.radius_to_player() <= Mode.RADIUS + 0.05 and mode.radius_to_player() >= Mode.RADIUS - 0.2, mode.radius_to_player())
	mode.camera.global_position = player.global_position + Vector3(0, 1.6, 3.0)
	mode.nudge(Vector3(12, 0, 0))
	ok("soft collision keeps the camera on the near side of a wall", mode.camera.global_position.x < 6.2, mode.camera.global_position)


func _check_fov_and_tilt() -> void:
	mode.set_fov(10.0)
	ok("FOV clamps to 35 degrees", is_equal_approx(mode.fov(), Mode.FOV_MIN), mode.fov())
	mode.set_fov(140.0)
	ok("FOV clamps to 95 degrees", is_equal_approx(mode.fov(), Mode.FOV_MAX), mode.fov())
	mode.set_fov(72.0)
	ok("FOV accepts a value inside the band", is_equal_approx(mode.fov(), 72.0), mode.fov())
	mode.set_roll_degrees(40.0)
	ok("tilt clamps to +25 degrees", is_equal_approx(mode.roll_degrees(), Mode.TILT_MAX), mode.roll_degrees())
	mode.set_roll_degrees(-40.0)
	ok("tilt clamps to -25 degrees", is_equal_approx(mode.roll_degrees(), -Mode.TILT_MAX), mode.roll_degrees())
	mode.set_roll_degrees(8.0)
	ok("tilt accepts a value inside the band", is_equal_approx(mode.roll_degrees(), 8.0), mode.roll_degrees())


func _check_filters() -> void:
	mode.set_filter(0)
	ok("starts on Natural", mode.filter_name() == "Natural")
	var seen: Array[String] = [mode.filter_name()]
	for i in 4:
		mode.cycle_filter()
		seen.append(mode.filter_name())
	ok("cycles Crisp V1 Daylight", "Crisp V1 Daylight" in seen)
	ok("cycles Golden Hour Contrast", "Golden Hour Contrast" in seen)
	ok("cycles Noir Tactical", "Noir Tactical" in seen)
	ok("cycles Night Vision Green", "Night Vision Green" in seen)
	mode.cycle_filter()
	ok("filter cycle wraps to Natural", mode.filter_name() == "Natural", mode.filter_name())


func _check_hud() -> void:
	mode.set_active(true)
	ok("gameplay HUD hides in photo mode", not HudCurtain.is_shown(gameplay_label) and mode.gameplay_hud_hidden())
	ok("photo HUD shows", mode.hud.visible and mode.hud.chrome_visible())
	mode.hud.toggle_chrome()
	ok("H hides the photo HUD chrome", not mode.hud.chrome_visible())
	mode.hud.toggle_chrome()
	ok("photo HUD chrome returns", mode.hud.chrome_visible())
	mode.set_active(false)
	ok("gameplay HUD restores after photo mode", HudCurtain.is_shown(gameplay_label))
	ok("photo HUD hides after leaving", not mode.hud.visible)


func _check_snap() -> void:
	mode.set_active(true)
	var path := mode.snap()
	await ticks(1)
	ok("snap writes a PNG under user://photos", path.begins_with("user://photos/xenia_photo_") and FileAccess.file_exists(path), path)
	ok("headless snap does not crash", path != "")
	mode.set_active(false)


func _check_ring_and_triggers() -> void:
	var rec: Recorder = mode.recorder
	rec.frames.clear()
	rec.events.clear()
	for i in 160:
		rec.tick(0.1)
	ok("ring buffer keeps about 15 s of frames", rec.frames.size() >= 140 and rec.frames.size() <= 160, rec.frames.size())
	ok("ring buffer span stays near 15 s", rec.frame_span() <= Recorder.WINDOW + 0.2 and rec.frame_span() >= 13.5, rec.frame_span())
	rec.note_event("kill")
	rec.note_event("kill")
	rec.note_event("kill")
	ok("auto-detects a multi-kill", rec.last_trigger == "multi_kill", rec.last_trigger)
	rec.note_event("boss")
	ok("auto-detects a boss takedown", rec.last_trigger == "boss", rec.last_trigger)
	rec.note_event("clutch")
	ok("auto-detects a clutch escape", rec.last_trigger == "clutch", rec.last_trigger)
	rec.note_event("explosion")
	rec.note_event("extract")
	rec.note_event("hit", {"amount": 12.0})
	ok("records combat hits, explosions and extracts", rec.events.size() >= 6, rec.events.size())


func _check_highlight_save() -> void:
	var path := mode.save_highlight()
	ok("F9-style save writes highlight JSON", path.begins_with("user://highlights/highlight_") and path.ends_with(".json") and FileAccess.file_exists(path), path)
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	ok("highlight JSON holds frames and events", parsed is Dictionary and parsed.has("frames") and parsed.has("events"))
	ok("highlight toast path is remembered", mode.recorder.last_saved == path)


func _check_gallery() -> void:
	mode.gallery.refresh()
	ok("gallery lists the saved photo and highlight", mode.gallery.entry_count() >= 2, mode.gallery.entry_count())
	var clips: Array = mode.recorder.list_highlights()
	ok("gallery can read a highlight row", not clips.is_empty())
	if not clips.is_empty():
		var text: String = mode.gallery.play_summary(clips[0])
		ok("highlight playback returns a timeline summary", text.contains("Highlight") or text.contains("t="), text)
		var json_path := String(clips[0].get("path", ""))
		ok("gallery deletes a highlight", mode.gallery.delete_entry(json_path) and not FileAccess.file_exists(json_path))
	var photos: Array = mode.gallery.list_photos()
	if not photos.is_empty():
		var photo_path := String(photos[0].get("path", ""))
		ok("gallery deletes a photo", mode.gallery.delete_entry(photo_path) and not FileAccess.file_exists(photo_path))
	mode.gallery.refresh()
	ok("gallery is empty after deletes", mode.gallery.entry_count() == 0, mode.gallery.entry_count())


func _wipe() -> void:
	_wipe_folder("user://photos")
	_wipe_folder(Recorder.FOLDER)


func _wipe_folder(folder: String) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	var dir := DirAccess.open(folder)
	if dir == null:
		return
	dir.list_dir_begin()
	var name := dir.get_next()
	while name != "":
		if not dir.current_is_dir():
			DirAccess.remove_absolute(ProjectSettings.globalize_path(folder.path_join(name)))
		name = dir.get_next()
	dir.list_dir_end()


func _folder_empty(folder: String) -> bool:
	var dir := DirAccess.open(folder)
	if dir == null:
		return true
	dir.list_dir_begin()
	var name := dir.get_next()
	while name != "":
		if not dir.current_is_dir():
			dir.list_dir_end()
			return false
		name = dir.get_next()
	dir.list_dir_end()
	return true

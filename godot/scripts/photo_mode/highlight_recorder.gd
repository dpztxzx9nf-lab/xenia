extends Node
## Rolling 15-second telemetry of pose, camera and combat events, with automatic highlight
## triggers for multi-kills, boss takedowns and clutch escapes.

const WINDOW := 15.0
const HZ := 10.0
const STEP := 1.0 / HZ
const MULTI_WINDOW := 4.0
const MULTI_KILLS := 3
const CLUTCH_LOW := 22.0
const CLUTCH_BACK := 45.0
const FOLDER := "user://highlights"

var world: Node
var player: CharacterBody3D
var zone: Node3D
var listen := true

var frames: Array[Dictionary] = []
var events: Array[Dictionary] = []
var last_saved := ""
var last_trigger := ""
var auto_saves := 0

var _clock := 0.0
var _sample_wait := 0.0
var _kills_seen := 0
var _health_seen := 100.0
var _low_health := false
var _extract_live := false
var _dead_ids: Dictionary = {}
var _recent_kills: Array[float] = []
var _voice: AudioStreamPlayer
var _Sounds := preload("res://scripts/photo_mode/photo_sounds.gd")


func setup(host: Node, who: CharacterBody3D, live_zone: Node3D = null) -> void:
	world = host
	player = who
	zone = live_zone
	name = "HighlightRecorder"
	if player:
		_kills_seen = int(player.kills)
		_health_seen = float(player.health)


func _ready() -> void:
	_voice = AudioStreamPlayer.new()
	_voice.bus = "Master"
	add_child(_voice)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(FOLDER))


func _process(delta: float) -> void:
	if listen:
		tick(delta)


func tick(delta: float) -> void:
	_clock += delta
	_sample_wait += delta
	_watch_world()
	_trim()
	while _sample_wait >= STEP:
		_sample_wait -= STEP
		_capture_frame()


func note_event(kind: String, extra: Dictionary = {}) -> void:
	var row := extra.duplicate()
	row["t"] = _clock
	row["kind"] = kind
	events.append(row)
	_trim()
	_detect(kind)


func save_highlight(reason: String = "manual") -> String:
	_trim()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(FOLDER))
	var stamp := _stamp()
	var path := FOLDER.path_join("highlight_%s.json" % stamp)
	var tags := _tags()
	if reason != "" and reason not in tags:
		tags.append(reason)
	var payload := {
		"stamp": stamp,
		"seconds": WINDOW,
		"reason": reason,
		"tags": tags,
		"frames": frames.duplicate(true),
		"events": events.duplicate(true),
		"summary": summary_text(),
	}
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return ""
	file.store_string(JSON.stringify(payload, "\t"))
	file.close()
	_save_thumb(FOLDER.path_join("highlight_%s.png" % stamp))
	last_saved = path
	last_trigger = reason
	if _voice:
		_voice.stream = _Sounds.saved()
		_voice.play()
	return path


func list_highlights() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var dir := DirAccess.open(FOLDER)
	if dir == null:
		return rows
	dir.list_dir_begin()
	var name := dir.get_next()
	while name != "":
		if not dir.current_is_dir() and name.begins_with("highlight_") and name.ends_with(".json"):
			var path := FOLDER.path_join(name)
			var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
			if parsed is Dictionary:
				var row: Dictionary = parsed
				row["path"] = path
				row["thumb"] = path.replace(".json", ".png")
				rows.append(row)
		name = dir.get_next()
	dir.list_dir_end()
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return String(a.get("stamp", "")) > String(b.get("stamp", "")))
	return rows


func delete_highlight(path: String) -> bool:
	if path.is_empty() or not FileAccess.file_exists(path):
		return false
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var thumb := path.replace(".json", ".png")
	if FileAccess.file_exists(thumb):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(thumb))
	return not FileAccess.file_exists(path)


func summary_text() -> String:
	var lines: PackedStringArray = []
	lines.append("Highlight  %.1fs  frames %d  events %d" % [WINDOW, frames.size(), events.size()])
	for row: Dictionary in events:
		lines.append("  t=%.1f  %s" % [float(row.get("t", 0.0)), String(row.get("kind", "event"))])
	if events.is_empty():
		lines.append("  no combat events in this window")
	return "\n".join(lines)


func frame_span() -> float:
	if frames.size() < 2:
		return 0.0
	return float(frames[-1].get("t", 0.0)) - float(frames[0].get("t", 0.0))


func _capture_frame() -> void:
	var cam := get_viewport().get_camera_3d() if get_viewport() else null
	var pose := {
		"t": _clock,
		"px": 0.0, "py": 0.0, "pz": 0.0,
		"yaw": 0.0,
		"health": 0.0,
		"cx": 0.0, "cy": 0.0, "cz": 0.0,
		"cfov": 70.0,
	}
	if player:
		pose["px"] = player.global_position.x
		pose["py"] = player.global_position.y
		pose["pz"] = player.global_position.z
		pose["yaw"] = player.look_yaw
		pose["health"] = player.health
	if cam:
		pose["cx"] = cam.global_position.x
		pose["cy"] = cam.global_position.y
		pose["cz"] = cam.global_position.z
		pose["cfov"] = cam.fov
	frames.append(pose)


func _watch_world() -> void:
	if player:
		if int(player.kills) > _kills_seen:
			var gained := int(player.kills) - _kills_seen
			_kills_seen = int(player.kills)
			for i in gained:
				note_event("kill")
		if float(player.health) < _health_seen - 0.5:
			note_event("hit", {"amount": _health_seen - float(player.health)})
		_health_seen = float(player.health)
		if player.health > 0.0 and player.health <= CLUTCH_LOW:
			_low_health = true
		elif _low_health and player.health >= CLUTCH_BACK:
			_low_health = false
			note_event("clutch")
	if world:
		_watch_zombies()
		_watch_extract()


func _watch_zombies() -> void:
	var pack: Variant = world.get("_zombies")
	if pack == null or not (pack is Dictionary):
		return
	for id: Variant in pack.keys():
		var zombie: Node = pack[id]
		if zombie == null or not is_instance_valid(zombie):
			continue
		var dead := float(zombie.get("health")) <= 0.0 if zombie.get("health") != null else false
		if dead and not _dead_ids.has(id):
			_dead_ids[id] = true
			var kind := int(zombie.get("kind")) if zombie.get("kind") != null else 0
			if kind >= 3:
				note_event("boss")
			elif kind >= 2:
				note_event("kill", {"heavy": true})
		elif not dead:
			_dead_ids.erase(id)


func _watch_extract() -> void:
	var beacons: Variant = world.get("extract_beacons") if world else null
	if beacons == null:
		return
	var phase := int(beacons.get("phase")) if beacons.get("phase") != null else 0
	var live := phase == 1 or phase == 2
	if _extract_live and phase == 3:
		note_event("extract")
		if player and player.health <= CLUTCH_BACK:
			note_event("clutch")
	_extract_live = live


func _detect(kind: String) -> void:
	if kind == "kill":
		_recent_kills.append(_clock)
		_recent_kills = _recent_kills.filter(func(at: float) -> bool: return _clock - at <= MULTI_WINDOW)
		if _recent_kills.size() >= MULTI_KILLS:
			last_trigger = "multi_kill"
			_auto_save("multi_kill")
	elif kind == "boss":
		last_trigger = "boss"
		_auto_save("boss")
	elif kind == "clutch":
		last_trigger = "clutch"
		_auto_save("clutch")
	elif kind == "explosion":
		last_trigger = "explosion"


func _auto_save(reason: String) -> void:
	# Keep a bookmark ready; the player still presses F9 to write the clip, unless QA asks.
	if OS.get_cmdline_user_args().has("--photo-autosave"):
		save_highlight(reason)
		auto_saves += 1


func _trim() -> void:
	var cut := _clock - WINDOW
	while not frames.is_empty() and float(frames[0].get("t", 0.0)) < cut:
		frames.pop_front()
	while not events.is_empty() and float(events[0].get("t", 0.0)) < cut:
		events.pop_front()
	_recent_kills = _recent_kills.filter(func(at: float) -> bool: return _clock - at <= MULTI_WINDOW)


func _tags() -> Array[String]:
	var tags: Array[String] = []
	for row: Dictionary in events:
		var kind := String(row.get("kind", ""))
		if kind != "" and kind not in tags:
			tags.append(kind)
	if last_trigger != "" and last_trigger not in tags:
		tags.append(last_trigger)
	return tags


func _stamp() -> String:
	var now := Time.get_datetime_dict_from_system()
	return "%04d%02d%02d_%02d%02d%02d_%d" % [now.year, now.month, now.day, now.hour, now.minute, now.second, Time.get_ticks_msec() % 1000]


func _save_thumb(path: String) -> void:
	var img := Image.create(16, 9, false, Image.FORMAT_RGB8)
	img.fill(Color(0.12, 0.14, 0.16))
	if DisplayServer.get_name() != "headless" and get_viewport():
		var tex := get_viewport().get_texture()
		if tex:
			var shot := tex.get_image()
			if shot:
				img = shot
	img.save_png(path)

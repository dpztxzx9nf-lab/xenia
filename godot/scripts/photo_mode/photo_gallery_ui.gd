extends CanvasLayer
## Lists saved photos and highlight clips, with delete and a highlight timeline summary.

signal closed

const PHOTOS := "user://photos"

var manager: Node
var recorder: Node

var _root: Control
var _list: VBoxContainer
var _summary: Label
var _open := false


func setup(owner: Node, clips: Node) -> void:
	manager = owner
	recorder = clips
	name = "PhotoGallery"
	layer = 26
	add_to_group(&"over_the_hud")


func _ready() -> void:
	_root = ColorRect.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.color = Color(0.04, 0.05, 0.07, 0.88)
	add_child(_root)

	var title := Label.new()
	title.text = "HIGHLIGHTS & PHOTOS"
	title.position = Vector2(40, 28)
	title.add_theme_font_size_override("font_size", 28)
	title.add_theme_color_override("font_color", Color.WHITE)
	_root.add_child(title)

	var close := Button.new()
	close.text = "CLOSE"
	close.position = Vector2(40, 72)
	close.custom_minimum_size = Vector2(120, 36)
	close.pressed.connect(hide_gallery)
	_root.add_child(close)

	var scroll := ScrollContainer.new()
	scroll.position = Vector2(40, 124)
	scroll.size = Vector2(620, 520)
	_root.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 8)
	scroll.add_child(_list)

	_summary = Label.new()
	_summary.position = Vector2(690, 124)
	_summary.size = Vector2(520, 520)
	_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_summary.add_theme_font_size_override("font_size", 16)
	_summary.add_theme_color_override("font_color", Color("E8EEF5"))
	_summary.text = "Pick a highlight to read its camera and event timeline."
	_root.add_child(_summary)
	visible = false


func is_open() -> bool:
	return _open


func show_gallery() -> void:
	_open = true
	visible = true
	refresh()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func hide_gallery() -> void:
	_open = false
	visible = false
	closed.emit()


func refresh() -> void:
	for child in _list.get_children():
		child.queue_free()
	var photos := list_photos()
	var clips: Array = recorder.list_highlights() if recorder else []
	_add_heading("PHOTOS  %d" % photos.size())
	if photos.is_empty():
		_add_note("No photos yet.")
	for row: Dictionary in photos:
		_add_row(row, false)
	_add_heading("HIGHLIGHTS  %d" % clips.size())
	if clips.is_empty():
		_add_note("No highlights yet. Press F9 after a fight.")
	for row: Dictionary in clips:
		_add_row(row, true)


func list_photos() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var dir := DirAccess.open(PHOTOS)
	if dir == null:
		return rows
	dir.list_dir_begin()
	var name := dir.get_next()
	while name != "":
		if not dir.current_is_dir() and name.begins_with("xenia_photo_") and name.ends_with(".png"):
			rows.append({
				"path": PHOTOS.path_join(name),
				"stamp": name.trim_prefix("xenia_photo_").trim_suffix(".png"),
				"tags": ["photo"],
				"summary": "Photo  %s" % name,
			})
		name = dir.get_next()
	dir.list_dir_end()
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return String(a.get("stamp", "")) > String(b.get("stamp", "")))
	return rows


func delete_entry(path: String) -> bool:
	if path.ends_with(".json") and recorder:
		return recorder.delete_highlight(path)
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
		return not FileAccess.file_exists(path)
	return false


func play_summary(row: Dictionary) -> String:
	var text := String(row.get("summary", ""))
	if text.is_empty():
		text = "Highlight  %s\nTags  %s" % [String(row.get("stamp", "")), ", ".join(PackedStringArray(row.get("tags", [])))]
	_summary.text = text
	return text


func entry_count() -> int:
	return list_photos().size() + (recorder.list_highlights().size() if recorder else 0)


func _add_heading(text: String) -> void:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 18)
	label.add_theme_color_override("font_color", Color("FFD060"))
	_list.add_child(label)


func _add_note(text: String) -> void:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 14)
	label.add_theme_color_override("font_color", Color("C5CED8"))
	_list.add_child(label)


func _add_row(row: Dictionary, highlight: bool) -> void:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 8)
	var tags: Array = row.get("tags", [])
	var tag_text := ", ".join(PackedStringArray(tags)) if not tags.is_empty() else ("highlight" if highlight else "photo")
	var label := Label.new()
	label.text = "%s    %s" % [String(row.get("stamp", "")), tag_text]
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.add_theme_font_size_override("font_size", 15)
	label.add_theme_color_override("font_color", Color.WHITE)
	line.add_child(label)
	if highlight:
		var play := Button.new()
		play.text = "PLAY"
		play.pressed.connect(func() -> void: play_summary(row))
		line.add_child(play)
	var wipe := Button.new()
	wipe.text = "DELETE"
	wipe.pressed.connect(func() -> void:
		delete_entry(String(row.get("path", "")))
		refresh()
	)
	line.add_child(wipe)
	_list.add_child(line)

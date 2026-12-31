extends CanvasLayer
## What is on the screen in the motion gym: the figures at the top left, the sheet with the sliders,
## the picture from the side, and the bar under a replay.

const Glass := preload("res://scripts/hud/glass.gd")
const KickPicture := preload("res://scripts/gym/kick_picture.gd")
const Sheet := preload("res://scripts/hud/sheet.gd")
const PadFocus := preload("res://scripts/hud/pad_focus.gd")
const Feel := preload("res://scripts/gym/feel_values.gd")
const Presets := preload("res://scripts/gym/gym_presets.gd")
const Course := preload("res://scripts/gym/gym_course.gd")
const Dummies := preload("res://scripts/gym/gym_dummies.gd")
const Replay := preload("res://scripts/gym/gym_replay.gd")
const ROOM := "Room"
const GUN := "Gun"
const CARS := "Cars"
const PRESETS := "Presets"
const WIDE := 520.0
const SIDES: Array[String] = ["Off", "Side", "Front", "Behind", "Feet"]
const SIDE_SIZE := Vector2i(380, 420)

var gym: Node3D
var open := false
var side := "Off"

var _figures: Label
var _hint: Label
var _note: Label
var _note_left := 0.0
var _plate: PanelContainer
var _sheet: PanelContainer
var _tabs := {}
var _tab := ROOM
var _rows: VBoxContainer
var _scroll: ScrollContainer
var _count: Label
var _feels: Array[Button] = []  # With the changes, and the real game.
var _about: Label
var _kick_path: Control
var _name: LineEdit
var _keep: Button
var _next: Button
var _doomed := ""  # The one that a second press deletes.
var _sliders := {}  # id: [slider, reading, reset]
var _picks := {}  # What is chosen, by name: {option: button}
var _view_box: PanelContainer
var _view: SubViewport
var _view_camera: Camera3D
var _bar: PanelContainer
var _scrub: HSlider
var _scrub_words: Label
var _play: Button
var _setting := false
var _was_driving := false
var _held := 0.0
var _run := 0.0


func _ready() -> void:
	layer = 8
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 150
	_build_figures()
	_build_side()
	_build_sheet()
	_build_bar()


# --- The figures ----------------------------------------------------------------------

func _build_figures() -> void:
	_plate = PanelContainer.new()
	_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_plate.add_theme_stylebox_override("panel", Glass.pane(Glass.PANE, 16, Vector2(16, 12)))
	_plate.position = Vector2(24, 24)
	add_child(_plate)
	_figures = Sheet.words("", 16)
	_figures.custom_minimum_size.x = 300.0
	_plate.add_child(_figures)
	_hint = Sheet.words("", 15, Glass.SOFT)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.add_theme_color_override("font_shadow_color", Glass.SHADE)
	_hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_hint.offset_left = -400.0
	_hint.offset_right = 400.0
	_hint.offset_top = 22.0
	add_child(_hint)
	_note = Sheet.words("", 20)
	_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_note.add_theme_color_override("font_shadow_color", Glass.SHADE)
	_note.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_note.offset_left = -400.0
	_note.offset_right = 400.0
	_note.offset_top = 52.0
	add_child(_note)


func say(words: String) -> void:
	_note.text = words
	_note_left = 2.5


func _write_figures() -> void:
	var car: Node3D = gym.course.track.car_of(gym.player)
	if car:
		_write_car(car)
		return
	var f: RefCounted = gym.figures
	var lines := ["%s   %.1f m/s" % [f.state, f.speed]]
	lines.append("Start %.2f s    Stop %.2f s, %.2f m" % [f.start_time, f.stop_time, f.stop_far])
	if not f.jump.is_empty():
		lines.append("Last jump  %.2f m up, %.1f m far, %.2f s" % [f.jump["high"], f.jump["far"], f.jump["long"]])
	if not f.slide.is_empty():
		lines.append("Last slide  %.1f m, %.2f s, from %.1f m/s" % [f.slide["far"], f.slide["long"], f.slide["from"]])
	if gym.foot_drag >= 0.0:
		lines.append("Feet slide  %.1f cm a step" % (gym.foot_drag * 100.0))
	lines.append("%d frames a second" % Engine.get_frames_per_second())
	if gym.pace < 1.0:
		lines.append("Slow motion  %d%%" % roundi(gym.pace * 100.0))
	lines.append(_feel_line())
	_figures.text = "\n".join(lines)
	_plate.reset_size()


func _feel_line() -> String:
	var now := Presets.current()
	return "%d CHANGED BY YOU" % Feel.count() if now == Presets.UNSAVED else name_of(now)


## What something that can be compared is called on the screen.
func name_of(stop: String) -> String:
	return "REAL GAME" if stop == Presets.REAL else "YOUR CHANGES" if stop == Presets.UNSAVED else stop.to_upper()


## Something else is being played: the sliders and the list say so too.
func compared() -> void:
	if not open:
		refresh()
		return
	var on_next := is_instance_valid(_next) and _next.has_focus()
	var down := _scroll.scroll_vertical
	show_tab(_tab)
	if on_next:
		_next.grab_focus()
	elif get_viewport().gui_get_focus_owner() == null:
		_tabs[_tab].grab_focus()
	_scroll.set_deferred("scroll_vertical", down)


func _write_car(car: Node3D) -> void:
	var body: RefCounted = car.body
	var out := rad_to_deg(atan2(car.slip, maxf(car.speed, 0.1))) if car.speed > 3.0 else 0.0
	var across: float = car.speed * car.yaw_rate
	var lines := ["%s   %d mph" % [car.class_title(), roundi(absf(car.speed) * 2.23694)]]
	lines.append("Tail out  %d°   longest slide %.1f s" % [roundi(absf(out)), gym.course.track.longest])
	lines.append("Grip used  %.1f m/s² to the side" % absf(across))
	lines.append("Steering  %d%%   front wheels %d°" % [roundi(car.steer * 100.0), roundi(rad_to_deg(body.steer_angle))])
	var loads: Array = body.load.map(func(one: float) -> int: return roundi(one / 98.0))
	lines.append("Weight on the tires  %s" % "  ".join(loads.map(func(one: int) -> String: return str(one))))
	var lap: Array = gym.course.track.laps
	if lap[1] > 0.0:
		lines.append("Lap  %.1f s   best %.1f s" % [lap[0], lap[1]])
	lines.append("%d frames a second" % Engine.get_frames_per_second())
	lines.append(_feel_line())
	_figures.text = "\n".join(lines)
	_plate.reset_size()


# --- The picture from the side --------------------------------------------------------

func _build_side() -> void:
	_view_box = PanelContainer.new()
	_view_box.add_theme_stylebox_override("panel", Glass.pane(Glass.PANE, 16, Vector2(6, 6)))
	_view_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_view_box)
	_view_box.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_view_box.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_view_box.offset_right = -24.0
	_view_box.offset_top = 24.0
	var holder := SubViewportContainer.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view_box.add_child(holder)
	_view = SubViewport.new()
	_view.size = SIDE_SIZE
	_view.own_world_3d = false
	_view.handle_input_locally = false
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	holder.add_child(_view)
	_view_camera = Camera3D.new()
	_view_camera.fov = 34.0
	_view_camera.near = 0.05
	_view_camera.far = 120.0
	_view_camera.cull_mask = 1 | gym.HIDDEN_BODY
	_view_camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_view.add_child(_view_camera)
	_view_box.hide()


func set_side(to: String) -> void:
	side = to
	_view_box.visible = to != "Off"
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS if to != "Off" else SubViewport.UPDATE_DISABLED
	if to != "Off":
		_view_camera.make_current()
	_light_picks("side", to)


func next_side() -> void:
	set_side(SIDES[(SIDES.find(side) + 1) % SIDES.size()])


func _aim_side() -> void:
	var frame: Transform3D = gym.player.humanoid.get_parent().global_transform
	var turn: float = {"Side": PI * 0.5, "Front": PI, "Behind": 0.0, "Feet": PI * 0.4}[side]
	var feet := side == "Feet"
	var middle := frame.origin + Vector3.UP * (0.22 if feet else 0.95)
	_view_camera.global_position = middle + (frame.basis.orthonormalized() * Vector3(sin(turn), 0.08, cos(turn))) * (1.7 if feet else 4.0)
	_view_camera.look_at(middle)


# --- The sheet ------------------------------------------------------------------------

func _build_sheet() -> void:
	_sheet = PanelContainer.new()
	_sheet.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	_sheet.offset_left = 24.0
	_sheet.offset_right = 24.0 + WIDE
	_sheet.offset_top = 24.0
	_sheet.offset_bottom = -24.0
	add_child(_sheet)
	Sheet.frost(_sheet, Vector2(24, 20))
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	_sheet.add_child(column)
	column.add_child(Sheet.words("Motion gym", 26, Glass.INK, 700))
	var feels := HBoxContainer.new()
	feels.add_theme_constant_override("separation", 6)
	column.add_child(feels)
	for real: bool in [false, true]:
		var button := Sheet.button("Real game" if real else "Your changes", gym.compare.bind(real))
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		feels.add_child(button)
		_feels.append(button)
	_about = Sheet.words("", 14, Glass.SOFT)
	_about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_about)
	var tabs := HFlowContainer.new()
	tabs.add_theme_constant_override("h_separation", 6)
	tabs.add_theme_constant_override("v_separation", 6)
	column.add_child(tabs)
	for title: String in [ROOM, PRESETS] + Feel.GROUPS.keys() + [GUN]:
		var tab := Sheet.button(title, show_tab.bind(title))
		tab.add_theme_font_size_override("font_size", 15)
		tab.custom_minimum_size.y = 36.0
		tabs.add_child(tab)
		_tabs[title] = tab
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	column.add_child(_scroll)
	_rows = VBoxContainer.new()
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.add_theme_constant_override("separation", 8)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_right", 14)
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(margin)
	margin.add_child(_rows)
	_count = Sheet.words("", 15, Glass.SOFT)
	column.add_child(_count)
	var last := HBoxContainer.new()
	last.add_theme_constant_override("separation", 8)
	column.add_child(last)
	var copy := Sheet.button("Copy changes", copy_changes)
	Sheet.main(copy)
	last.add_child(copy)
	last.add_child(Sheet.button("Reset all", reset_all))
	PadFocus.new().attach(_sheet, gym.set_panel.bind(false))
	_sheet.hide()
	_sheet.get_parent().get_node("Glass").hide()
	show_tab(ROOM)


func set_open(on: bool) -> void:
	open = on
	_sheet.visible = on
	get_node("Glass").visible = on
	_plate.visible = not on
	if on:
		# What is being done is most likely what is to be tuned.
		var driving: bool = gym.course.track.car_of(gym.player) != null
		if driving != _was_driving:
			_was_driving = driving
			_tab = CARS if driving else ROOM
		show_tab(_tab)


func show_tab(title: String) -> void:
	_tab = title
	for each: String in _tabs:
		Sheet.dress(_tabs[each], each == title)
	for old in _rows.get_children():
		_rows.remove_child(old)
		old.queue_free()
	_sliders.clear()
	_picks.clear()
	_scroll.scroll_vertical = 0
	match title:
		ROOM:
			_fill_room()
		PRESETS:
			_fill_presets()
		GUN:
			_fill_gun()
		_:
			if title == CARS:
				_fill_cars()
			for row: Array in Feel.GROUPS[title]:
				_slider(row[0], Feel.id_of(row), row[3], row[4], row[5], row[6])
	refresh()


func _fill_room() -> void:
	_heading("Go to")
	var places := HFlowContainer.new()
	places.add_theme_constant_override("h_separation", 6)
	places.add_theme_constant_override("v_separation", 6)
	_rows.add_child(places)
	for i in Course.STATIONS.size():
		var to := Sheet.button(Course.STATIONS[i][0], gym.go_to.bind(i))
		to.add_theme_font_size_override("font_size", 15)
		places.add_child(to)
	_choice("Slow motion", "pace", gym.PACES.map(func(each: float) -> String: return "%d%%" % roundi(each * 100.0)),
		"%d%%" % roundi(gym.pace * 100.0), func(said: String) -> void: gym.set_pace(float(said) / 100.0))
	_choice("Second camera", "side", SIDES, side, set_side)
	_choice("Infected", "dummies", Dummies.MODES, gym.dummies.mode, gym.set_dummies)
	_heading("Look closely")
	var close := HBoxContainer.new()
	close.add_theme_constant_override("separation", 6)
	_rows.add_child(close)
	close.add_child(Sheet.button("Replay the last 6 seconds", gym.start_replay))
	close.add_child(Sheet.button("Animation court", gym.open_court))
	_rows.add_child(Sheet.button("Leave the gym", gym.leave))


func _fill_presets() -> void:
	var about := Sheet.words("A %s keeps all your slider changes together: moving, camera, cars and guns." % Presets.WORD, 14, Glass.SOFT)
	about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_rows.add_child(about)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	_rows.add_child(row)
	_name = LineEdit.new()
	_name.text = Presets.active if Presets.active not in ["", Presets.LEFT_OVER] else Presets.free_name()
	_name.max_length = Presets.LONGEST
	_name.select_all_on_focus = true
	_name.accessibility_name = "Name"
	_name.custom_minimum_size.y = 40.0
	_name.add_theme_font_size_override("font_size", 16)
	_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name.text_submitted.connect(func(_said: String) -> void: keep_preset())
	_name.text_changed.connect(func(_said: String) -> void: refresh())
	row.add_child(_name)
	_keep = Sheet.button("Save", keep_preset)
	row.add_child(_keep)
	_heading("Compare with X")
	var how := HBoxContainer.new()
	how.add_theme_constant_override("separation", 6)
	_rows.add_child(how)
	for ticked: bool in [false, true]:
		var button := Sheet.button("Only ticked" if ticked else "All", _compare_only.bind(ticked))
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		Sheet.dress(button, Presets.only_ticked == ticked)
		how.add_child(button)
	_next = Sheet.button("Next", gym.compare_next)
	how.add_child(_next)
	_heading("Load")
	_preset_row("Real game", Presets.current() == Presets.REAL, clear_preset, "")
	for name: String in Presets.all:
		_preset_row(name, Presets.current() == name, load_preset.bind(name), name)


func _preset_row(title: String, on: bool, use: Callable, name: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	_rows.add_child(row)
	if Presets.only_ticked:
		var box := Sheet.button("✓" if Presets.is_ticked(name) else " ", Callable())
		box.custom_minimum_size.x = 44.0
		box.accessibility_name = "Compare %s" % title
		Sheet.dress(box, Presets.is_ticked(name))
		box.pressed.connect(func() -> void:
			Presets.tick(name, not Presets.is_ticked(name))
			box.text = "✓" if Presets.is_ticked(name) else " "
			Sheet.dress(box, Presets.is_ticked(name)))
		row.add_child(box)
	var button := Sheet.button(title, use)
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	Sheet.dress(button, on)
	row.add_child(button)
	if name == "":
		return
	var gone := Sheet.button("Delete", Callable())
	gone.pressed.connect(func() -> void:
		if _doomed != name:
			_doomed = name
			gone.text = "Really?"
			return
		_doomed = ""
		Presets.drop(name)
		say("%s is deleted" % name)
		_presets_again.call_deferred())
	gone.focus_exited.connect(func() -> void:
		if _doomed == name:
			_doomed = ""
			gone.text = "Delete")
	row.add_child(gone)


func _compare_only(ticked: bool) -> void:
	Presets.set_only_ticked(ticked)
	_presets_again.call_deferred()


func keep_preset() -> void:
	if Feel.count() == 0:
		say("Nothing changed yet. Move a slider first")
	elif Presets.tidy(_name.text) == "":
		say("Give it a name first")
	elif Presets.keep(_name.text):
		say("%s is saved" % Presets.active)
		_presets_again.call_deferred()
	else:
		say("It could not be saved")


func load_preset(name: String) -> void:
	if Feel.comparing:
		gym.compare(false)
	Presets.load_up(name)
	say(name.to_upper())
	_presets_again.call_deferred()


func clear_preset() -> void:
	Presets.clear()
	say("REAL GAME")
	_presets_again.call_deferred()


## The list anew, with a controller still somewhere in it.
func _presets_again() -> void:
	show_tab(PRESETS)
	_tabs[PRESETS].grab_focus()


## Whether the keys are for a name just now.
func typing() -> bool:
	return open and is_instance_valid(_name) and _name.is_visible_in_tree() and _name.is_editing()


func _fill_cars() -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	_rows.add_child(row)
	row.add_child(Sheet.button("Go to the track", gym.go_to.bind(gym.CAR_TRACK)))
	row.add_child(Sheet.button("Go to the drift area", gym.go_to.bind(gym.CAR_TRACK + 1)))
	_choice("The ground is", "weather", gym.course.track.WEATHER.keys(), gym.course.track.weather, gym.course.track.set_weather)
	_heading("Start from")
	var moods := HBoxContainer.new()
	moods.add_theme_constant_override("separation", 6)
	_rows.add_child(moods)
	for mood: String in Feel.CAR_MOODS:
		moods.add_child(Sheet.button(mood, func() -> void:
			Feel.set_mood(mood)
			show_tab.call_deferred(CARS)))


func _fill_gun() -> void:
	var guns := OptionButton.new()
	guns.add_theme_font_size_override("font_size", 16)
	guns.custom_minimum_size.y = 40.0
	for kind in Weapons.ORDER:
		guns.add_item("Nothing" if kind == "" else String(Weapons.spec(kind).get("label", kind)))
		if kind == gym.player.weapon:
			guns.select(guns.item_count - 1)
	guns.item_selected.connect(func(which: int) -> void:
		gym.player.equip_weapon(Weapons.ORDER[which])
		show_tab.call_deferred(GUN))
	_rows.add_child(guns)
	var kind := String(gym.player.weapon)
	var rows := Feel.gun_rows(kind)
	if not rows.is_empty():
		_heading("Only the %s" % String(Weapons.spec(kind).get("label", kind)))
		_kick_path = KickPicture.new()
		_kick_path.kind = kind
		_rows.add_child(_kick_path)
		_rows.add_child(Sheet.words("Where the aim goes in one long burst if you don't pull against it.", 13, Glass.SOFT))
	for row: Array in rows:
		_slider(row[0], row[1], row[2], row[3], row[4], row[5])
	_heading("Every gun")
	for row: Array in Feel.ALL_GUNS:
		_slider(row[0], Feel.id_of(row), row[3], row[4], row[5], row[6])


func _heading(words: String) -> void:
	_rows.add_child(Sheet.words(words, 15, Glass.SOFT))


func _choice(title: String, id: String, options: Array, chosen: String, pick: Callable) -> void:
	_heading(title)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	_rows.add_child(row)
	_picks[id] = {}
	for option: String in options:
		var button := Sheet.button(option, func() -> void:
			pick.call(option)
			_light_picks(id, option))
		button.add_theme_font_size_override("font_size", 15)
		row.add_child(button)
		_picks[id][option] = button
	_light_picks(id, chosen)


func _light_picks(id: String, chosen: String) -> void:
	for option: String in _picks.get(id, {}):
		Sheet.dress(_picks[id][option], option == chosen)


func light_pace(pace: float) -> void:
	_light_picks("pace", "%d%%" % roundi(pace * 100.0))


func _slider(title: String, id: String, least: float, most: float, step: float, unit: String) -> void:
	var block := VBoxContainer.new()
	block.add_theme_constant_override("separation", 0)
	_rows.add_child(block)
	var top := HBoxContainer.new()
	block.add_child(top)
	var name_of_it := Sheet.words(title, 16)
	name_of_it.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(name_of_it)
	var reading := Sheet.words("", 16)
	top.add_child(reading)
	var under := HBoxContainer.new()
	under.add_theme_constant_override("separation", 10)
	block.add_child(under)
	var slider := HSlider.new()
	# Without this a real value outside the ends, or between two steps, would be moved by being shown.
	slider.min_value = minf(least, Feel.real(id))
	slider.max_value = maxf(most, Feel.real(id))
	slider.step = step
	slider.allow_greater = true
	slider.allow_lesser = true
	slider.custom_minimum_size.y = 26.0
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.accessibility_name = title
	slider.set_value_no_signal(Feel.value(id))
	slider.value_changed.connect(func(to: float) -> void:
		if Feel.comparing:
			Feel.compare(false)  # What is moved is felt.
		Feel.tune(id, Feel.real(id) if absf(to - Feel.real(id)) < step * 0.5 else to)
		refresh())
	slider.scrollable = false  # The wheel is for the sheet.
	under.add_child(slider)
	var back := Sheet.button("Reset", func() -> void:
		Feel.reset(id)
		slider.set_value_no_signal(Feel.value(id))
		slider.grab_focus()
		refresh())
	back.add_theme_font_size_override("font_size", 13)
	back.custom_minimum_size = Vector2(64, 26)
	under.add_child(back)
	var hint := String(Feel.HINTS.get(id.get_slice(" ", id.get_slice_count(" ") - 1), ""))
	if hint != "":
		block.add_child(Sheet.words(hint, 13, Glass.SOFT))
	_sliders[id] = [slider, reading, back, unit]


func refresh() -> void:
	for id: String in _sliders:
		var row: Array = _sliders[id]
		var said := "%s %s" % [Feel.short(Feel.value(id)).trim_suffix(".0"), row[3]]
		if Feel.changed(id):
			said = "%s  →  %s" % [Feel.short(Feel.real(id)).trim_suffix(".0"), said]
		row[1].text = said
		row[1].add_theme_color_override("font_color", Glass.GOLD if Feel.changed(id) else Glass.INK)
		row[2].modulate.a = 1.0 if Feel.changed(id) else 0.0
		row[2].disabled = not Feel.changed(id)
	if is_instance_valid(_kick_path):
		_kick_path.queue_redraw()
	var many := Feel.count()
	_count.text = "Nothing changed yet" if many == 0 else "%d changed. Kept for next time" % many
	Sheet.dress(_feels[0], not Feel.comparing)
	Sheet.dress(_feels[1], Feel.comparing)
	_about.text = "Playing the game as everyone has it." if Feel.comparing or many == 0 else ("Playing %s. The real game keeps its own." % ("with your own changes" if Presets.current() == Presets.UNSAVED else Presets.current()))
	if is_instance_valid(_keep):
		_keep.text = "Save over" if Presets.all.has(Presets.tidy(_name.text)) else "Save"


func reset_all() -> void:
	Feel.reset_all()
	show_tab(_tab)


func copy_changes() -> void:
	if Feel.count() == 0:
		say("Nothing changed yet")
		return
	DisplayServer.clipboard_set(Feel.as_text())
	say("Copied. Paste it in the chat to put it in the game")


# --- The replay -----------------------------------------------------------------------

func _build_bar() -> void:
	_bar = PanelContainer.new()
	_bar.add_theme_stylebox_override("panel", Glass.pane(Glass.SHEET, 20, Vector2(20, 14)))
	add_child(_bar)
	_bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_bar.offset_left = 160.0
	_bar.offset_right = -160.0
	_bar.offset_bottom = -28.0
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	_bar.add_child(column)
	_scrub_words = Sheet.words("", 16)
	column.add_child(_scrub_words)
	_scrub = HSlider.new()
	_scrub.custom_minimum_size.y = 26.0
	_scrub.step = 1.0
	_scrub.accessibility_name = "Frame"
	_scrub.value_changed.connect(func(to: float) -> void:
		if not _setting:
			gym.replay.playing = false
			gym.replay.seek(roundi(to)))
	column.add_child(_scrub)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	column.add_child(row)
	_play = Sheet.button("Pause", func() -> void: gym.replay.playing = not gym.replay.playing)
	_play.custom_minimum_size.x = 90.0
	row.add_child(_play)
	row.add_child(Sheet.button("Frame back", func() -> void: gym.replay.step(-1)))
	row.add_child(Sheet.button("Frame on", func() -> void: gym.replay.step(1)))
	_picks_bar = {}
	for each: float in Replay.PACES:
		var button := Sheet.button("%d%%" % roundi(each * 100.0), func() -> void: gym.replay.pace = each)
		row.add_child(button)
		_picks_bar[each] = button
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(gap)
	row.add_child(Sheet.button("Back to playing", gym.stop_replay))
	_bar.hide()


var _picks_bar := {}
var _lit_pace := -1.0


func show_replay(on: bool) -> void:
	_bar.visible = on
	_plate.visible = not on and not open
	_view_box.visible = not on and side != "Off"
	if on:
		_scrub.max_value = gym.replay.frames() - 1
		if Controller.in_hand():
			_play.grab_focus()


func _write_bar() -> void:
	var replay: Replay = gym.replay
	_setting = true
	_scrub.value = replay.shown
	_setting = false
	_play.text = "Pause" if replay.playing else "Play"
	_scrub_words.text = "Frame %d of %d    %.2f s    %.1f m/s    Drag to turn, wheel to come closer" % [replay.shown + 1, replay.frames(), replay.at, replay.speed()]
	if _lit_pace != replay.pace:
		_lit_pace = replay.pace
		for each: float in _picks_bar:
			Sheet.dress(_picks_bar[each], each == replay.pace)


## A controller's button does not repeat by itself. Held, it runs a slider along, faster and faster.
func _hold_slider(delta: float) -> void:
	var slider := get_viewport().gui_get_focus_owner() as HSlider
	var way := Input.get_axis("ui_left", "ui_right")
	if slider == null or way == 0.0 or not Controller.in_hand():
		_held = 0.0
		return
	_held += delta
	if _held > 0.35:
		_run += (slider.max_value - slider.min_value) * minf(_held, 1.5) * 0.35 * delta
		var steps := floorf(_run / slider.step)
		_run -= steps * slider.step
		slider.value += signf(way) * steps * slider.step


## The shoulder buttons go through the tabs.
func _input(event: InputEvent) -> void:
	if not open or not event is InputEventJoypadButton or not event.pressed:
		return
	var way := int(event.button_index == JOY_BUTTON_RIGHT_SHOULDER) - int(event.button_index == JOY_BUTTON_LEFT_SHOULDER)
	if way != 0:
		var titles := _tabs.keys()
		show_tab(titles[posmod(titles.find(_tab) + way, titles.size())])
		_tabs[_tab].grab_focus()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	_note_left = maxf(_note_left - delta / maxf(Engine.time_scale, 0.001), 0.0)
	_note.visible = _note_left > 0.0
	_hint.visible = not open and not gym.replay.open
	if _hint.visible:
		_hint.text = "%s  sliders and places" % Settings.pad_binding_label("pad_context", Settings.values) if Controller.in_hand() else "TAB  sliders and places     B  replay     N  slow motion     G  second camera     X  next preset     H  start"
	if gym.replay.open:
		_write_bar()
		return
	if open:
		_hold_slider(delta / maxf(Engine.time_scale, 0.001))
	else:
		_write_figures()
	if side != "Off":
		_aim_side()

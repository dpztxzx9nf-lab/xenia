extends "res://tools/qa_open_world.gd"
## The crosshair and its settings: what each choice draws, that it opens with movement and fire but
## never says less than the real spread, share codes, damage numbers, and the settings tab with a
## mouse and a controller.
## godot --headless --path godot res://tools/qa_crosshair.tscn -- --no-signin
## On a real display it also takes pictures:
## xvfb-run godot --path godot --fixed-fps 60 res://tools/qa_crosshair.tscn -- --no-signin --shots=<folder>

const Style := preload("res://scripts/hud/crosshair_style.gd")
const Reticle := preload("res://scripts/dynamic_reticle.gd")
const Hud := preload("res://scripts/combat_hud.gd")
const Menu := preload("res://scripts/settings_menu.gd")
const Zombie := preload("res://scripts/zombie.gd")
const SPOT := Vector2(4.0, 80.0)

var cross: Control
var hud: Control
var rig: Node3D
var shots := ""
var next_id := 9800


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shots="):
			shots = arg.trim_prefix("--shots=")
	Settings._settings_path = "user://qa_crosshair_settings.cfg"
	Settings._current = Settings.defaults.duplicate(true)
	Settings.values = Settings.defaults.duplicate(true)
	if shots != "":
		RenderingServer.render_loop_enabled = false  # Needs --fixed-fps. Only the pictures are drawn.
	_check_styles()
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await ticks(30)
	clear_all()
	cross = p._crosshair
	hud = p.find_children("*", "Control", true, false).filter(func(node: Node) -> bool: return node is Hud)[0]
	rig = p.player.camera_rig
	put(town(SPOT.x, SPOT.y))
	await ticks(20)
	p.zone.atmosphere.set_time_of_day(11.0)
	p.zone.atmosphere.climate.force_state(WorldWeather.State.CLEAR, 0.0)
	await _check_bloom()
	await _check_numbers()
	if shots != "":
		await _film()
	await _check_menu()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Settings._settings_path))
	print("%s  qa_crosshair fails=%d" % ["PASS" if fails == 0 else "FAIL", fails])
	get_tree().quit(mini(fails, 1))


func _check_styles() -> void:
	ok("a new player gets the minimal one", Style.preset_of(Style.current()) == "Minimal", Style.current())
	var good := true
	for named: String in Style.PRESETS:
		var style: Dictionary = Style.current()
		style.merge(Style.PRESETS[named], true)
		style["color"] = "#40BF7A"
		var back: Dictionary = Style.from_code(Style.code_of(style))
		good = good and back.keys().size() == style.keys().size() and back.keys().all(func(key: String) -> bool:
			return is_equal_approx(back[key], style[key]) if style[key] is float else back[key] == style[key])
	ok("every ready-made one survives its code", good, Style.code_of(Style.current()))
	ok("a named color stays named", Style.from_code(Style.code_of(Style.current()))["color"] == "White")
	var none := ["", "hello", "XH1", "XH2-CR-FFFFFF-100-4-1.5-0-2-1-90-FU", "XH1-CR-GGGGGG-100-4-1.5-0-2-1-90-FU", "XH1-CR-FFFFFF-100-x-1.5-0-2-1-90-FU", "XH1-CR-FFFFFF-100-4-1.5-0-2-7-90-FU", "XH1-QQ-FFFFFF-100-4-1.5-0-2-1-90-FU", "XH1-CR-+FFFFF-100-4-1.5-0-2-1-90-FU"]
	ok("anything else is no code", none.all(func(text: String) -> bool: return Style.from_code(text).is_empty()))
	var wild := Settings.defaults.duplicate(true)
	wild["reticle_length"] = 9000.0
	wild["reticle_shape"] = "Skull"
	wild["reticle_color"] = "#12345"
	wild = Settings._validated(wild)
	ok("settings bring wild values back in", wild["reticle_length"] == 20.0 and wild["reticle_shape"] == "Cross" and wild["reticle_color"] == "White")
	var still: Dictionary = Style.current()
	ok("the gap never says less than the spread", Style.gap_of(still, 40.0, 0.0) == 40.0 and Style.gap_of(still, 40.0, 9.0) == 49.0)
	still["motion"] = "Still"
	ok("still stays still", Style.gap_of(still, 40.0, 20.0) == Style.gap_of(still, 2.0, 0.0))


func _check_bloom() -> void:
	var who: CharacterBody3D = p.player
	who.equip_weapon("m4")
	await ticks(60)
	var rest: float = Style.gap_of(cross._style, cross.radius_pixels, cross._bloom)
	who.net_speed = 6.0
	for i in 12:
		cross._process(0.016)
	var moving: float = cross._bloom
	who.net_speed = 0.0
	for i in 60:
		cross._process(0.016)
	var settled: float = cross._bloom
	who.shots_fired += 1
	cross._process(0.016)
	who.shots_fired += 1
	for i in 3:
		cross._process(0.016)
	ok("it opens when moving, closes at rest and opens when firing", moving > 5.0 and settled < 1.0 and cross._bloom > settled + 1.0, "rest %.1f moving +%.1f settled +%.1f fired +%.1f" % [rest, moving, settled, cross._bloom])
	for i in 60:
		cross._process(0.016)


func infected(z: float, x := 0.0) -> CharacterBody3D:
	next_id += 1
	p._packs[0].left += 1
	var made: CharacterBody3D = p._make_zombie(next_id, p.zone.to_global(town(SPOT.x + x, SPOT.y + z, 0.1)), false, 0, false, 0)
	made.health = 500.0
	made.full_health = 500.0
	made.chase_speed = 0.01
	return made


func _hit(z: Node, amount: float, zone: int) -> float:
	var dealt: float = p.player._hurt_combat_target(z, amount, zone)
	p.player._mark_hit(zone, dealt)
	return dealt


func _check_numbers() -> void:
	var a := infected(-6.0, -1.0)
	var b := infected(-6.0, 1.5)
	await ticks(12)
	hud._numbers.clear()
	var piled := _hit(a, 0.3, Zombie.Zone.BODY) + _hit(a, 0.3, Zombie.Zone.BODY)
	ok("hits on one body add up", hud._numbers.size() == 1 and hud._numbers[0].text == Weapons.damage_words(piled), hud._numbers)
	var other := _hit(b, 0.2, Zombie.Zone.BODY)
	ok("another body has its own", hud._numbers.size() == 2 and hud._numbers[1].text == Weapons.damage_words(other), hud._numbers.map(func(one: Dictionary) -> String: return one.text))
	hud._numbers.clear()
	# One swing that reaches both, as a blade does.
	p.player._hurt_combat_target(a, 0.4, Zombie.Zone.MELEE)
	p.player._hurt_combat_target(b, 0.3, Zombie.Zone.MELEE)
	p.player._mark_hit(Zombie.Zone.MELEE, 0.7)
	ok("one swing at two bodies shows two numbers", hud._numbers.size() == 2, hud._numbers.map(func(one: Dictionary) -> String: return one.text))
	hud._numbers.clear()
	Settings._current["damage_numbers"] = "Each hit"
	for i in 3:
		_hit(a, 0.3, Zombie.Zone.BODY)
	ok("each hit shows one a hit", hud._numbers.size() == 3)
	hud._numbers.clear()
	Settings._current["damage_numbers"] = "Off"
	_hit(a, 0.3, Zombie.Zone.HEAD)
	ok("off shows none", hud._numbers.is_empty())
	Settings._current["damage_numbers"] = "Add up"
	p.player._mark_hit(Zombie.Zone.BLAST, 1.0, a.global_position)
	ok("a blast without a body still shows its number", hud._numbers.size() == 1 and hud._numbers[0].text == "100")
	p.player._mark_hit(Zombie.Zone.BLAST, 1.0, b.global_position)
	ok("two hits on nobody in particular stay apart", hud._numbers.size() == 2)
	hud._numbers.clear()
	p.player._mark_hit(Zombie.Zone.BODY, 0.5, a.global_position, a)
	p.player._mark_hit(Zombie.Zone.BODY, 0.5, b.global_position, b)
	p.player._mark_hit(Zombie.Zone.BODY, 0.5, a.global_position, a)
	ok("a car keeps one number for each body it runs over", hud._numbers.size() == 2 and hud._numbers[0].text == "100", hud._numbers.map(func(one: Dictionary) -> String: return one.text))
	hud._numbers.clear()
	for z: Node in [a, b]:
		p._zombies.erase(int(z.arena_id))
		z.queue_free()


func _pad(button: JoyButton) -> void:
	var event := InputEventJoypadButton.new()
	event.button_index = button
	event.pressed = true
	menu._input(event)
	await get_tree().process_frame
	await get_tree().process_frame


var menu: Control


func _check_menu() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 50
	add_child(layer)
	menu = Menu.new()
	menu.in_game = true
	layer.add_child(menu)
	menu.open()
	menu._switch_section(Menu.CROSSHAIR)
	await ticks(4)
	ok("the tab has its preview", menu._crosshair_preview.visible and menu._title.text == "Crosshair")
	menu._rail[Menu.CROSSHAIR].grab_focus()
	await _pad(JOY_BUTTON_DPAD_RIGHT)
	var at := get_viewport().gui_get_focus_owner()
	ok("a controller reaches the ready-made ones", at.accessibility_name == "Crosshair: Minimal", at.accessibility_name)
	await _pad(JOY_BUTTON_DPAD_RIGHT)
	at = get_viewport().gui_get_focus_owner()
	ok("and picks the next, keeping its place", at.accessibility_name == "Crosshair: Dot" and menu._draft["reticle_shape"] == "Dot" and Settings.get_value("reticle_shape") == "Dot", at.accessibility_name)
	await _pad(JOY_BUTTON_DPAD_LEFT)
	menu._set_value("reticle_length", 7.0)
	menu._switch_section(Menu.CROSSHAIR)
	menu._rail[Menu.CROSSHAIR].grab_focus()
	await _pad(JOY_BUTTON_DPAD_RIGHT)
	at = get_viewport().gui_get_focus_owner()
	ok("the ready-made ones are still reached with one of your own", at.accessibility_name.begins_with("Crosshair: "), at.accessibility_name)
	var stops: Array = menu._row_stops()
	for i in stops.size():
		await _pad(JOY_BUTTON_DPAD_DOWN)
	ok("the pad goes all the way down", menu._footer.is_ancestor_of(get_viewport().gui_get_focus_owner()), get_viewport().gui_get_focus_owner().accessibility_name)
	menu._take_crosshair(Style.from_code("XH1-CI-65F3FF-120-4-2-3-2-1-90-SU"))
	await ticks(3)
	ok("a pasted code becomes the crosshair", menu._draft["reticle_shape"] == "Circle" and menu._draft["reticle_color"] == "Cyan" and is_equal_approx(menu._draft["reticle_size"], 1.2))
	menu._apply_changes()
	ok("and is saved", Settings.values["reticle_shape"] == "Circle" and cross._style["shape"] == "Circle")
	menu._reset_section()
	await ticks(3)
	ok("reset brings the minimal one back", Style.preset_of(Style.of(menu._draft)) == "Minimal" and menu._draft["reticle_color"] == "White")
	menu._apply_changes()
	if shots != "":
		menu._crosshair_preview._clock = 3.95
		await get_tree().process_frame
		await shot("menu")
		menu._scroll.scroll_vertical = 9999
		menu._crosshair_preview._clock = 6.0 + 3.95
		await shot("menu_end")
	layer.queue_free()


# Pictures

func shot(named: String) -> void:
	RenderingServer.render_loop_enabled = true
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	RenderingServer.render_loop_enabled = false
	get_viewport().get_texture().get_image().save_png(shots.path_join(named + ".png"))
	print("shot ", named)


## Turns until the spot is under the crosshair, wherever the camera sits.
func aim_at(z: Node, head := false) -> void:
	for i in 12:
		var camera := get_viewport().get_camera_3d()
		var off: Vector2 = camera.unproject_position(z.humanoid.head_position() if head else z.humanoid.chest_position()) - get_viewport().get_visible_rect().size * 0.5
		var turn := deg_to_rad(camera.fov) / get_viewport().get_visible_rect().size.y
		rig.yaw = wrapf(rig.yaw - off.x * turn, -PI, PI)
		rig.pitch -= off.y * turn
		rig._apply()
		await ticks(1)


func _film() -> void:
	var who: CharacterBody3D = p.player
	for first: bool in [true, false]:
		var tag := "first" if first else "third"
		rig.set_first_person(first)
		who.equip_weapon("m4")
		var z := infected(-5.0)
		await ticks(50)
		await aim_at(z)
		await shot(tag + "_rest")
		for i in 4:
			await aim_at(z)
			who._shoot(Weapons.spec("m4"))
			await ticks(3)
		await shot(tag + "_fire")
		await ticks(70)
		rig.clear_recoil()
		await aim_at(z, true)
		who._shoot(Weapons.spec("m4"))
		await ticks(4)
		await shot(tag + "_head")
		await ticks(70)
		if first:
			# What stands behind the preview in the settings.
			var layers := p.find_children("*", "CanvasLayer", true, false).filter(func(one: CanvasLayer) -> bool: return one.visible)
			for layer: CanvasLayer in layers:
				layer.hide()
			who.equip_weapon("")
			await ticks(30)
			await aim_at(z)
			await shot("back_day")
			p.zone.atmosphere.set_time_of_day(22.5)
			await ticks(20)
			await shot("back_night")
			for layer: CanvasLayer in layers:
				layer.show()
			p.zone.atmosphere.set_time_of_day(11.0)
		p._zombies.erase(int(z.arena_id))
		z.queue_free()
	rig.set_first_person(false)

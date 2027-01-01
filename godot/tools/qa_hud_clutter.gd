extends "res://tools/qa_core_loop.gd"
## What the open world's HUD keeps to itself until it matters, and what it must not lose sight of.
## godot --headless --path godot res://tools/qa_hud_clutter.tscn -- --no-signin
##
## Everything it saves goes into files of its own, which it removes again.

const Vaults := preload("res://scripts/world_gen/tunnel_vaults/vault_sites.gd")
const TopBanners := preload("res://scripts/hud/top_banners.gd")
const News := preload("res://scripts/world_gen/world_news.gd")
const LootHud := preload("res://scripts/world_gen/loot_hud.gd")
const GearPills := preload("res://scripts/hud/gear_pills.gd")


func _ready() -> void:
	Engine.max_fps = 0
	_clean_up()
	Career.use_qa_account(CAREER)
	WeaponBuild._path = BUILDS
	WeaponBuild._load()
	for id: String in SAVES:
		SAVES[id].path = _file(id)
	SkillTrees.save_override = SKILLS
	await _start()
	await _check_quiet()
	await _check_pills()
	await _check_messages()
	await _check_kit()
	await _check_hands()
	p.queue_free()
	await ticks(3)
	_clean_up()
	print("%s  qa_hud_clutter  DONE fails=%d" % ["PASS" if fails == 0 else "FAIL", fails])
	get_tree().quit(mini(fails, 1))


func _pills() -> Array:
	return get_tree().get_nodes_in_group(GearPills.GROUP).filter(func(pill: Control) -> bool: return pill.is_visible_in_tree())


func _check_quiet() -> void:
	var weekly: Control = p.hud._weekly
	ok("this week's card is up at first", weekly.is_visible_in_tree())
	p.hud._weekly_left = 0.05
	await ticks(20)
	ok("and then makes room", not weekly.visible)
	put(_surface())
	await ticks(30)
	var decoys: Label = p.stealth.decoys.hud_label()
	ok("the decoys are not counted all the time", not decoys.visible, decoys.text)
	p.stealth.decoys.give("rock")
	await ticks(4)
	ok("but they are when one is found", decoys.visible and "ROCK" in decoys.text, decoys.text)
	ok("no plate for the player's own health", not p.squad_hud.visible)
	ok("alone nothing says so", p._net_label.text == "", p._net_label.text)


func _check_pills() -> void:
	for pill: Control in get_tree().get_nodes_in_group(GearPills.GROUP):
		pill.set_meta(GearPills.UNTIL, 0)
	await ticks(4)
	ok("gear that hangs ready says nothing", _pills().is_empty(), _pills())
	_light().on = true
	await ticks(4)
	ok("the light's plate is up when it is switched", _pills().size() == 1, _pills())
	preload("res://scripts/field_gear/field_gear.gd").give(p, "grapple")
	p.player.grapple.wait = 2.0
	await ticks(4)
	var up := _pills()
	ok("two plates stand one over the other", up.size() == 2 and absf(up[0].position.y - up[1].position.y) >= GearPills.STEP and up[0].position.x == up[1].position.x, up.map(func(pill: Control) -> Vector2: return pill.position))
	_light().on = false
	for pill: Control in up:
		pill.set_meta(GearPills.UNTIL, 0)
	await ticks(2)
	_light()._pill.set_meta(GearPills.UNTIL, 0)
	await ticks(4)
	ok("the one that is left moves down", _pills().size() == 1 and _pills()[0].position.y == GearPills.LOWEST, _pills().map(func(pill: Control) -> Vector2: return pill.position))
	p.player.grapple.wait = 0.0
	await ticks(4)
	ok("and goes when the winch is wound", _pills().is_empty(), _pills())


func _news() -> Array:
	TopBanners.settle()
	return TopBanners.shown().filter(func(row: Array) -> bool: return row[0] >= TopBanners.Row.RUN).map(func(row: Array) -> int: return row[0])


func _check_messages() -> void:
	p._run_view.announce("FIRST", "", Color.WHITE)
	await get_tree().create_timer(0.3).timeout
	ok("a message is shown", _news() == [TopBanners.Row.RUN], _news())
	p.extract_beacons.hud.announce("SECOND", "")
	await get_tree().create_timer(0.4).timeout
	ok("a later one takes its place", _news() == [TopBanners.Row.EXTRACT_NEWS], _news())
	p._run_view.announce("THIRD", "", Color.WHITE)
	await get_tree().create_timer(0.3).timeout
	ok("and a new one from the first takes it back", _news() == [TopBanners.Row.RUN], _news())
	await get_tree().create_timer(6.0).timeout
	ok("in the end none is left", _news().is_empty(), _news())
	# A new player's first steps are up, and somebody comes for their base.
	var tips := Label.new()
	tips.text = "SEARCH A SUPPLY CRATE"
	p.hud.add_child(tips)
	TopBanners.join(tips, TopBanners.Row.FIRST)
	p.player_bases.watch.hud.announce("INFECTED ARE COMING", "Your base has been heard")
	await get_tree().create_timer(0.4).timeout
	ok("news of the own base is shown to a new player too", _news() == [TopBanners.Row.BASE_NEWS], _news())
	tips.queue_free()
	# While they come, neither the bonus of the night nor a drop far away stands in between.
	var night := Label.new()
	night.text = "Night bonus"
	p.hud.add_child(night)
	TopBanners.join(night, TopBanners.Row.NIGHT)
	var rows := func() -> Array: return TopBanners.shown().map(func(row: Array) -> int: return row[0])
	p._drop_view.announce("SUPPLY DROP INBOUND", "Near the lodge", Color.WHITE, "")
	await get_tree().create_timer(0.4).timeout
	ok("the night and far drops step aside for the own base", _news() == [TopBanners.Row.BASE_NEWS] and TopBanners.Row.NIGHT not in rows.call(), rows.call())
	await get_tree().create_timer(6.0).timeout
	ok("the night is back when it is quiet", TopBanners.Row.NIGHT in rows.call(), rows.call())
	night.queue_free()
	# A new player hears what came of their own work, past what goes on far away.
	var first := Label.new()
	first.text = "SEARCH A SUPPLY CRATE"
	p.hud.add_child(first)
	TopBanners.join(first, TopBanners.Row.FIRST)
	News.over(&"qa_far", "A plane is down", "Somewhere far away")
	News.over(&"qa_own", "Contract done", "Collect it at any board", "", true)
	var told: Node = p.find_child("WorldNews", true, false)
	for i in 200:
		await get_tree().create_timer(0.1).timeout
		if told._big.text == "Contract done" and told._left > 1.0:
			break
	await get_tree().create_timer(0.3).timeout
	ok("and so is what came of their own work", _news() == [TopBanners.Row.BASE_NEWS], [_news(), told._big.text])
	first.queue_free()
	await get_tree().create_timer(7.0).timeout
	# In a holdout the word on the wave stays, whatever goes on elsewhere.
	var held: CanvasLayer = load("res://scripts/poi_holdouts/holdout_hud.gd").new()
	p.add_child(held)
	held.follow("HOLDOUT", "Fetch the power cell")
	held.announce("WAVE 2", "Bring a power cell from the rack")
	await get_tree().create_timer(0.3).timeout
	var far := Label.new()
	far.text = "A plane is down"
	p.hud.add_child(far)
	TopBanners.join(far, TopBanners.Row.EVENT)
	await get_tree().create_timer(0.4).timeout
	ok("in a holdout the word on the wave stays", _news() == [TopBanners.Row.RUN], _news())
	far.queue_free()
	held.queue_free()
	await get_tree().create_timer(0.3).timeout
	var map: Control = p._full_map._world
	var view := map.get_viewport_rect().size
	map._sheet.position.y = 32.0
	ok("the map's list leaves room for its legend and keys", map._row(map.Places.PLACES.size() - 1).end.y + map.UNDER_LIST <= view.y + 1.0, [map._row(map.Places.PLACES.size() - 1), view])
	put(Vaults.HUB + Vector3.UP * 0.2)
	await ticks(20)
	ok("no supply run line or marker down in the hub", p.vaults.inside() and not p._run_view._panel.visible and not p._run_view._goal.visible)


func _check_kit() -> void:
	var kits: Node = p.dropped_kits
	var at := _surface()
	put(at)
	p.player.equip_weapon("m4")
	await get_tree().create_timer(0.5).timeout
	ok("no marker without a dropped kit", not kits.marked())
	p.player.take_damage(9999.0)
	await ticks(4)
	ok("down, it says so", p.player.dying and p._died_label.visible)
	p._on_dedicated_event({"op": "supply", "health": 100.0, "tick": p._last_tick + 1})
	ok("supplies from the server do not heal the dead", p.player.health <= 0.0, p.player.health)
	p._bleed_left = 0.01
	await ticks(20)
	ok("up again, the words are gone", not p.player.dying and p.player.health > 0.0 and not p._died_label.visible, [p.player.health, p._died_label.text])
	ok("the kit lies where the player fell", not kits.active_own().is_empty())
	put(at + Vector3(60.0, 0.2, 0.0))
	await get_tree().create_timer(0.5).timeout
	await _check_crowding(at)
	ok("its marker is up", kits.marked() and "Your kit" in kits._mark._label.text, kits._mark._label.text)
	kits._notice_left = 0.01
	await get_tree().create_timer(0.5).timeout
	ok("and stays after the notice", kits.marked() and not kits._notice.visible)
	await key(KEY_M)
	await ticks(6)
	var globe: Control = p._full_map._globe
	ok("both big maps have it", globe._kits.size() == 1 and p._full_map._world.kit_rows()[0]["name"] == "YOUR KIT" and "min left" in p._full_map._world.kit_rows()[0]["note"], p._full_map._world.kit_rows())
	ok("the marker is not drawn over the map", not kits.marked())
	await key(KEY_M)
	put(at + Vector3(0.5, 0.2, 0.0))
	await ticks(20)
	await look_for("Recover")
	ok("beside the pack the marker is out of the way", not kits.marked() and "Recover" in kits.offered(), kits.offered())
	await key(KEY_E)
	await get_tree().create_timer(0.5).timeout
	put(at + Vector3(30.0, 0.2, 0.0))
	await get_tree().create_timer(0.4).timeout
	ok("picked up, it is gone", not kits.marked() and kits.active_own().is_empty() and "m4" in p.player.owned_weapons)


## Markers in one direction, notes over a prompt, and words that have to fit in a slot.
func _check_crowding(kit_at: Vector3) -> void:
	face(p.zone.to_global(kit_at) - p.player.global_position)
	var kits: Node = p.dropped_kits
	var other: Control = p._run_view._mate
	var camera := get_viewport().get_camera_3d()
	other.point(camera, p.zone.to_global(kit_at) + Vector3.UP * 1.3, "CRATE  5457 m", Color.WHITE)
	kits._point_mark()
	ok("two markers in one direction keep their words apart", not other.words_rect().intersects(kits._mark.words_rect()), [other.words_rect(), kits._mark.words_rect()])
	var block := Control.new()
	block.size = Vector2(300, 80)
	block.position = kits._mark.position - Vector2(150, 10)
	block.set_meta(other.HUD_BLOCK, block.get_global_rect)
	block.add_to_group(other.HUD_BLOCK)
	p.squad_hud.add_child(block)
	p.squad_hud.visible = true
	kits._point_mark()
	ok("and stay off the squad's plates", not p.squad_hud.visible or not kits._mark.words_rect().intersects(block.get_global_rect()), [kits._mark.words_rect(), block.get_global_rect()])
	# Both at once, the one made first where the other would go.
	other.point(camera, p.zone.to_global(kit_at) + Vector3.UP * 1.1, "CRATE  5457 m", Color.WHITE)
	kits._point_mark()
	ok("even when both have to make way", [other, kits._mark].all(func(mark: Control) -> bool: return not mark.words_rect().intersects(block.get_global_rect())) and not other.words_rect().intersects(kits._mark.words_rect()), [other.words_rect(), kits._mark.words_rect(), block.get_global_rect()])
	block.free()
	var window := get_window().size
	get_window().size = Vector2i(1600, 900)
	await ticks(2)
	# Voices of its own, because the game's say anew in every frame what they want.
	var voice: Node = LootHud.new()
	var second: Node = LootHud.new()
	p.add_child(voice)
	p.add_child(second)
	var layer: CanvasLayer = voice.Prompt.of(voice)
	voice.text = "%s  CLAIM THE SUPPLY DROP" % p._key_name()
	second.text = "AMMO REFILLED"
	layer._process(0.016)
	var line: Dictionary = layer._rows[layer._voices.find(voice)]
	ok("a line that starts with the key shows it as a key", line["cap"].visible and line["key"].text == p._key_name() and line["words"].text == "Claim the supply drop", [line["key"].text, line["words"].text])
	ok("one without stays as it is", not layer._rows[layer._voices.find(second)]["cap"].visible)
	voice.offer("E", "START HOLDOUT GENERATOR")
	second.offer("F", "A second prompt")
	for n in 4:
		voice.toast("Note %d" % n, Color.WHITE)
	layer._process(0.016)
	await get_tree().process_frame
	layer._process(0.016)
	await get_tree().process_frame
	var column: Rect2 = layer._rows[0]["card"].get_parent().get_global_rect()
	var up: Array = layer._notes.get_children().filter(func(card: Control) -> bool: return card.visible)
	ok("notes never lie over a prompt", not up.is_empty() and up.all(func(card: Control) -> bool: return not card.get_global_rect().intersects(column)), [column, up.map(func(card: Control) -> Rect2: return card.get_global_rect())])
	ok("and those without room wait their turn", layer._notes.get_child_count() == 4 and up.size() < 4, up.size())
	await get_tree().create_timer(8.5).timeout
	ok("until all have been read", layer._notes.get_child_count() == 0, layer._notes.get_child_count())
	voice.free()
	second.free()
	get_window().size = window
	p.player.equip_weapon("glock")
	p.player._reloading = true
	var text: String = _hud().bag.ammo_of("glock")
	ok("a slot has room for the rounds while reloading", text.length() <= 9 and "/" in text, text)
	p.player._reloading = false
	var id: String = kits.active_own()["id"]
	var here_now := here()
	var row: Dictionary = kits._rows[id]
	var mine: String = row["uid"]
	row["uid"] = "someone_else"
	row["owner"] = "someone_else"
	put(kit_at + Vector3(0.5, 0.2, 0.0))
	await ticks(20)
	await look_for("ocked")
	ok("somebody else's pack says that it is locked, and for how long", "locked for 10 min" in kits.hud.words, kits.hud.words)
	row["uid"] = mine
	row["owner"] = kits._owner_key()
	put(here_now)
	await get_tree().create_timer(0.5).timeout


func _light() -> Node:
	return p.find_child("TacticalFlashlight", true, false)


## What names a key goes by what was used last, whatever is plugged in.
func _check_hands() -> void:
	var pad := InputEventJoypadButton.new()
	pad.button_index = JOY_BUTTON_LEFT_STICK
	pad.pressed = true
	Input.parse_input_event(pad)
	await ticks(3)
	ok("with a controller in hand, its buttons are named", Controller.in_hand() and p._key_name() == "D-pad up", p._key_name())
	var drift := InputEventJoypadMotion.new()
	drift.axis = JOY_AXIS_LEFT_X
	drift.axis_value = 0.1
	var board := InputEventKey.new()
	board.physical_keycode = KEY_F13
	board.pressed = true
	Input.parse_input_event(board)
	await ticks(3)
	Input.parse_input_event(drift)
	await ticks(3)
	ok("back on the keyboard its keys are, also when a stick drifts", not Controller.in_hand() and p._key_name() == Settings.binding_label("interact", Settings.values), p._key_name())

extends "res://tools/qa_aim_use.gd"
## What the three skill paths do in the live world: padlocks, bundles, patched armor and tracks.
## godot --headless --fixed-fps 60 --path godot res://tools/qa_skill_paths.tscn -- --no-signin [--only=<part>] [--shots=<folder>]
## The parts: padlocks, pack, tracks, panel.

const Padlock := preload("res://scripts/world_gen/no_fake_props/padlock.gd")
const SAVE := "user://qa_skill_paths.json"

var skills: SkillTrees


func _ready() -> void:
	Engine.max_fps = 0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shots="):
			shots = arg.trim_prefix("--shots=")
		elif arg.begins_with("--only="):
			only = arg.trim_prefix("--only=")
	if shots != "":
		RenderingServer.render_loop_enabled = false
	seed(5)
	SkillTrees.save_override = SAVE
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	for pack in p._packs:
		pack["rest"] = 99999.0
	clear_all()
	await ticks(100)
	skills = p.skill_trees
	for part in ["padlocks", "pack", "tracks", "panel"]:
		if only in ["", part]:
			await call("_check_" + part)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func learn(ids: Array) -> void:
	skills.unlocked.assign(ids)
	skills._rebuild_mods()
	skills.changed.emit()


func _lying(id: String) -> int:
	return p.logistics.supplies.supplies.filter(func(one: Node) -> bool: return one.item == id).size()


func _press(seconds: float) -> void:
	_key(true)
	await ticks(ceili(seconds * 60.0))
	_key(false)
	await ticks(3)


func _check_padlocks() -> void:
	var rooms: Node = p.get_node(^"PoiInteriors")
	var all: Array = p.no_fake.containers + rooms.boxes()
	var fit := all.filter(func(box: Node) -> bool: return box.lock_spot().is_finite())
	var shut := fit.filter(func(box: Node) -> bool: return box.locked())
	ok("some of the lockers have a padlock, and nothing else has", shut.size() > 5 and shut.size() < fit.size() / 2 and all.all(func(box: Node) -> bool: return not box.locked() or box in fit), [shut.size(), fit.size(), all.size()])
	ok("the same ones in every game", fit.all(func(box: Node) -> bool: return box.locked() == Padlock.falls_on(p.stock.key_of(box))))
	learn([])
	var tried := 0
	for each: Array in [["locker", p.no_fake, shut.filter(func(box: Node) -> bool: return box in p.no_fake.containers)], ["gear locker", rooms, shut.filter(func(box: Node) -> bool: return box not in p.no_fake.containers)]]:
		var host: Node = each[1]
		for box: Node3D in each[2]:
			if tried > (1 if host == p.no_fake else 3):
				break
			learn([])
			await go(p.zone.to_local(box.global_transform * Vector3(0, 0.3, 1.2)))
			if not box.grounded:
				continue
			await turn_to(box)
			if not "Force the Lock" in host.offered():
				print("     not offered here: ", Facing.said(p), " ", box.get_path())
				continue
			tried += 1
			var with_picks := tried % 2 == 0
			learn(["lock_picks"] if with_picks else [])
			await ticks(3)
			await eyes(true)
			await turn_to(box)
			var lies := _lying("bundle")
			var guns: int = p.loot.loose.size()
			if shots != "":
				await shot("padlock_%d" % tried)
			await _press(0.6)
			ok("%s: letting go too soon leaves it locked" % each[0], box.locked() and not box.looted)
			WorldStimuli.reset()
			await _press(1.3 if with_picks else 3.8)
			var loud := WorldStimuli._sounds.any(func(noise: WorldStimuli.Stimulus) -> bool: return noise.kind == WorldStimuli.Kind.CRASH)
			ok("%s: %s opens it" % [each[0], "a second with the picks" if with_picks else "force"], box.looted and not box.locked() and not box.lock.visible, host.offered())
			ok("%s: it is %s" % [each[0], "quiet" if with_picks else "loud"], loud != with_picks)
			await ticks(40)
			ok("%s: a bundle and a gun fall out" % each[0], _lying("bundle") == lies + 1 and p.loot.loose.size() > guns, [_lying("bundle") - lies, p.loot.loose.size() - guns])
			if shots != "":
				await shot("padlock_%d_open" % tried)
			box.shut()
			ok("%s: whoever fills it again locks it again" % each[0], box.locked() and box.lock.visible)
	ok("locks of both kinds were tried", tried > 2, tried)


func _check_pack() -> void:
	learn([])
	var pack: RefCounted = p.logistics.pack
	pack.slots.clear()
	pack.add("salvage", 7)
	p.player.armor = 0.0
	var had: int = p.trading.scrap
	p.trading.scrap = 0
	var gives := func() -> bool: return p.wrecks.finds_of(p.wrecks.wrecks[0]).any(func(row: Array) -> bool: return row[0] == "salvage" and row[1] in [2, 3, 4])
	ok("salvage is only scrap to somebody who cannot patch", p.logistics.use_item(pack, 0) and p.player.armor == 0.0 and p.trading.scrap == 7 and pack.count("salvage") == 0, [p.player.armor, p.trading.scrap])
	ok("and wrecks leave them none", not gives.call())
	p.trading.scrap = had
	pack.add("salvage", 7)
	learn(["field_repair"])
	ok("with Field Repair they do", gives.call())
	ok("Field Repair makes a quarter of armor of three", p.logistics.use_item(pack, 0) and is_equal_approx(p.player.armor, 25.0) and pack.count("salvage") == 4, [p.player.armor, pack.count("salvage")])
	ok("and needs three", p.logistics.use_item(pack, 0) and not p.logistics.use_item(pack, 0) and pack.count("salvage") == 1 and is_equal_approx(p.player.armor, 50.0))
	pack.slots.clear()
	pack.add("bundle", 2)
	p.player.take_weapon("m4")
	p.player._ammo["m4"]["reserve"] = 10
	var bandages: int = p.survival.satchel.bandages
	ok("a bundle is a magazine and a bandage", p.logistics.use_item(pack, 0) and p.survival.satchel.bandages == bandages + 1 and p.player._ammo["m4"]["reserve"] == 10 + int(Weapons.spec("m4")["mag"]) and pack.count("bundle") == 1)
	learn(["deep_search"])
	ok("Deep Search finds a bundle in one of three", is_equal_approx(SkillTrees.modifier("bundle_bonus"), 0.34))
	var crate: Node3D = p.loot.crates[3]
	var before := _lying("bundle")
	skills._mods["bundle_bonus"] = 1.0
	await go(crate.spot + Basis(Vector3.UP, crate.yaw) * Vector3(0, 0, 1.4))
	p.loot.open(crate)
	await ticks(60)
	ok("and it comes out with the rest of a crate", _lying("bundle") == before + 1, [before, _lying("bundle")])


func _check_tracks() -> void:
	Climate.hold(1.4)  # In snow anybody sees them, so this is a day in summer.
	var life: Node3D = p.get_node(^"Wildlife")
	var tracks: MultiMeshInstance3D = p.get_node(^"AnimalTracks")
	var at := Vector3(-150, 0, 420)
	at.y = p.zone.height_at(at.x, at.z)
	learn([])
	await go(at)
	life._loose = false
	for herd: Array[Node3D] in [life.deer, life.wolves, life.infected, life.bears, life.boars]:
		for one in herd:
			one.queue_free()
		herd.clear()
	life.here = life.to_local(p.player.global_position)
	var here: Vector3 = life.here
	var deer: Node3D = life.add_deer(Vector3(here.x + 45, p.zone.height_at(here.x + 45, here.z), here.z))
	await ticks(40)
	ok("nobody but a tracker sees tracks", not tracks.visible)
	learn(["tracker"])
	await ticks(40)
	ok("a tracker does", tracks.visible and tracks._trails.size() == 1, tracks.multimesh.visible_instance_count)
	var trail: RefCounted = tracks._trails.values()[0]
	ok("they lead to the animal", not trail.steps.is_empty() and Vector2(trail.steps[-1].x - deer.position.x, trail.steps[-1].z - deer.position.z).length() < 1.5)
	var worst := 0.0
	for lies: Transform3D in trail.prints.values():
		var spot := lies.origin
		worst = maxf(worst, absf(spot.y - p.zone.height_at(spot.x, spot.z)))
	ok("every print lies on the ground", worst < 0.05, worst)
	var by_the_water: RefCounted = trail.get_script().new()
	by_the_water.beast = deer
	by_the_water.herd = trail.herd
	tracks._walk(by_the_water)
	deer.position.x += 6.0
	tracks._walk(by_the_water)
	deer.position.x -= 6.0
	ok("one that stood by the water leaves tracks from there on", by_the_water.steps.size() > 3, by_the_water.steps.size())
	var start := Time.get_ticks_usec()
	for i in 50:
		tracks._follow(life)
		tracks._lay(life.here)
	print("     laying them takes %.2f ms, three times a second" % ((Time.get_ticks_usec() - start) / 50000.0))
	var middle: Vector3 = trail.steps[maxi(0, trail.steps.size() - 40)]
	await go(middle)
	await ticks(30)
	ok("somebody who walks onto them is told whose they are", trail.told)
	if shots != "":
		p.player.camera_rig.pitch = -0.45
		var way: Vector3 = trail.steps[-20] - middle
		await eyes(false)
		p.player.camera_rig.yaw = atan2(-way.x, -way.z)
		await ticks(50)
		p.player.camera_rig.pitch = -0.45
		await shot("tracks")
	learn([])
	await ticks(40)
	ok("and they are gone again", not tracks.visible)
	life._loose = true


func _check_panel() -> void:
	learn(["steady_ads", "bench_hand", "field_repair", "salvage_eye", "deep_search", "scavenger", "tracker", "trail_pack", "keen_harvest", "iron_lungs", "quick_reload", "heavy_hitter", "hot_rig", "thick_plate"])
	skills.points = 3
	p.skill_panel.show_skills()
	await ticks(5)
	var panel: PanelContainer = p.skill_panel._drawer
	ok("the skill screen fits", panel.size.y <= 1080.0 and panel.size.x <= 1920.0, panel.size)
	if shots != "":
		await shot("panel")
	p.skill_panel.close()


## As a keyboard sends it. Pressed straight from a physics step, one is missed now and then.
func _key(down: bool) -> void:
	var event := InputEventAction.new()
	event.action = "interact"
	event.pressed = down
	Input.parse_input_event(event)

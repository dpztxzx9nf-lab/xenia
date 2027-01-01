extends Node3D
## Every weapon's reload: its own length, its own sounds, and shells that go in one by one.
## godot --headless --fixed-fps 60 --path godot tools/qa_reloads.tscn

const GunAudio := preload("res://scripts/gun_audio.gd")

var _failed := 0
var _passed := 0


func ok(what: String, good: bool, seen: Variant = "") -> void:
	if good:
		_passed += 1
	else:
		_failed += 1
		print("FAIL  ", what, "  ", seen)


func _ready() -> void:
	_check_plans()
	await _check_play()
	await _check_friend()
	_print_times()
	print("%d passed, %d failed" % [_passed, _failed])
	get_tree().quit(1 if _failed else 0)


func _check_plans() -> void:
	var gun := GunAudio.new()
	var seen := {}
	for kind: String in WeaponHandling.DEFS:
		var empty := WeaponHandling.reload_seconds(kind, true)
		var full := WeaponHandling.reload_seconds(kind, false, 1)
		ok(kind + " takes at least as long from empty", empty >= full, [full, empty])
		for dry: bool in [true, false]:
			for rounds in [1, 2, 3, 0] if WeaponHandling.loads_singly(kind) else [0]:
				var plan := WeaponHandling.plan(kind, dry, rounds)
				var title := "%s dry %s, %d" % [kind, dry, rounds]
				for cue: Array in plan["cues"]:
					ok(title + " has a sound for " + cue[1], gun.part_clip(kind, cue[1]) != null)
					ok(title + " times " + cue[1], float(cue[0]) > 0.0 and float(cue[0]) < 1.0, cue)
				if WeaponHandling.loads_singly(kind):
					ok(title + " puts in what is asked", plan["loads"].size() == (rounds if rounds else int(Weapons.spec(kind)["mag"])), plan["loads"])
				for track: String in ["action", "lift", "handle", "pump", "cover", "gun"]:
					var last := -1.0
					for key: Array in plan[track]:
						ok(title + " runs forward in " + track, float(key[0]) >= last and float(key[0]) <= 1.0, plan[track])
						last = key[0]
				for hand: String in ["left", "right"]:
					var last := -1.0
					for key: Dictionary in plan[hand]:
						ok(title + " moves the " + hand + " hand forward", float(key["t"]) >= last, [last, key])
						last = key["t"]
		for cue: Array in WeaponHandling.cycle_cues(kind):
			ok(kind + " has a sound for " + cue[1], gun.part_clip(kind, cue[1]) != null)
		for cue: String in ["mag_in_poly", "mag_in_steel", "mag_in_pistol", "mag_in_heavy", "shell_in", "round_in"]:
			var clip := gun.part_clip(kind, cue)
			if clip:
				ok(kind + " does not share its " + cue, not seen.has(clip.data), seen.get(clip.data, ""))
				seen[clip.data] = kind
	gun.free()


func _steps(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _check_play() -> void:
	Boot.flat_world = true
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200, 1, 200)
	shape.shape = box
	ground.add_child(shape)
	ground.position.y = -0.5
	add_child(ground)
	var who: CharacterBody3D = load("res://scenes/player.tscn").instantiate()
	who.flat_ground = true
	who.manual_respawn = true
	who.position.y = 0.02
	var rig := Node3D.new()
	rig.set_script(load("res://scripts/orbit_camera.gd"))
	var camera := Camera3D.new()
	camera.name = "Camera3D"
	rig.add_child(camera)
	add_child(who)
	rig.target = who
	who.camera_rig = rig
	add_child(rig)
	camera.make_current()
	await _steps(20)
	for kind: String in WeaponHandling.DEFS:
		who.equip_weapon(kind)
		await _steps(4)
		who._ensure_ammo(kind)
		var most: int = who.mag_capacity(kind)
		for left in ([0, most - 1] if most > 1 else [0]):
			who._ammo[kind] = {"mag": left, "reserve": 200}
			var due: float = who.reload_time()
			who._start_reload()
			ok("%s keeps its length from %d" % [kind, left], is_equal_approx(due, who.reload_time()), [due, who.reload_time()])
			var frames := 0
			var steps: Array = [left]
			while who._reloading and frames < 900:
				await _steps(1)
				frames += 1
				var now := int(who._ammo[kind]["mag"])
				if now != steps[-1]:
					steps.append(now)
			ok("%s from %d is full after %.2f s" % [kind, left, due], int(who._ammo[kind]["mag"]) == most and absf(frames / 60.0 - due) < 0.05, [who._ammo[kind], frames / 60.0])
			ok("%s from %d loses no rounds" % [kind, left], int(who._ammo[kind]["mag"]) + int(who._ammo[kind]["reserve"]) == 200 + left or kind == "flamethrower" and int(who._ammo[kind]["reserve"]) == 199, who._ammo[kind])
			if WeaponHandling.loads_singly(kind):
				ok("%s from %d goes in one by one" % [kind, left], steps == range(left, most + 1), steps)
		if WeaponHandling.loads_singly(kind) and most > 3:
			for empty: bool in [true, false]:
				who._ammo[kind] = {"mag": 0 if empty else 1, "reserve": 200}
				who._start_reload()
				var from: float = who.reload_time()
				while int(who._ammo[kind]["mag"]) < 2:
					await _steps(1)
				await _steps(12)
				who._stop_loading()
				var waited := 0
				while who._reloading:
					who._stop_loading()
					await _steps(1)
					waited += 1
				ok("%s stops for the trigger (empty %s)" % [kind, empty], int(who._ammo[kind]["mag"]) in [2, 3] and waited < 110, [who._ammo[kind], waited, from])
	await _steps(1)


## What another player sees: the same reload, told by its share, whether it began empty and how many go in.
func _check_friend() -> void:
	var friend: Node3D = load("res://scripts/remote_player.gd").new()
	add_child(friend)
	for i in 100:
		var share := (i - 20) / 60.0
		var going := share >= 0.0 and share <= 1.0
		friend.push_state({"p": [3.0, 0.0, 0.0], "q": [0.0, 0.0, 0.0, 1.0], "w": "mac1014", "rl": share if going else -1.0, "rd": 3 * 2 + 1 if going else 0})
		await get_tree().create_timer(0.02, true, false, true).timeout
		if i == 65:
			var gun: Node = friend.humanoid._rifle
			ok("a friend's empty shotgun takes the three shells they load", gun.dry and gun.rounds == 3, [gun.dry, gun.rounds])
			ok("a friend's reload is drawn", friend.humanoid._reload_phase > 0.1, friend.humanoid._reload_phase)
	# They are drawn by the real clock, which these quick frames run ahead of.
	var since := Time.get_ticks_msec()
	while friend.humanoid._reload_phase >= 0.0 and Time.get_ticks_msec() - since < 1500:
		await get_tree().process_frame
	ok("and is over when theirs is", not friend.humanoid._rifle.dry and friend.humanoid._reload_phase < 0.0, friend.humanoid._reload_phase)


func _print_times() -> void:
	print("Seconds, one round or a fresh magazine / from empty:")
	for kind: String in WeaponHandling.DEFS:
		print("  %s %.2f / %.2f" % [kind, WeaponHandling.reload_seconds(kind, false, 1), WeaponHandling.reload_seconds(kind, true)])

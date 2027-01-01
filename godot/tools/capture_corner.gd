extends "res://tools/capture_wounds.gd"
## The bottom right corner in the situations of a fight.
## xvfb-run godot --path godot --resolution 1280x720 res://tools/capture_corner.tscn -- --no-signin --out=<folder>

var hp := 100.0
var corner: Control


func _words(kit: Node) -> void:
	kit.bleeding = false
	kit.wounds.clear()
	corner = p.hud.kit.corner
	var pack: RefCounted = p.logistics.pack
	pack.slots.clear()
	if "--small" in OS.get_cmdline_user_args():
		for id: String in ["medkit", "fuel_can"]:
			pack.add(id, 2)
		p.player.take_weapon("m4", 3)
		await _small()
		return
	for gun: String in ["glock", "combat_knife", "m4"]:
		p.player.take_weapon(gun, 3 if gun == "m4" else 1)
	p.player.armor = 0.0
	_settle()
	await _shot("1-calm", 30)
	pack.add("medkit", 2)
	pack.add("fuel_can", 1)
	p.throwables.add("frag", 3)
	p.hud.kit.choose(0)
	p.player.armor = 60.0
	await _shot("2-weapon", 40)
	p.hud.kit.choose(1)
	for i in 4:
		await _shot("3-switch-%d" % i, 1)
	await _settle()
	await _shot("4-settled", 30)
	p.hud.kit.choose(4)
	await _shot("5-grenade", 40)
	p.hud.kit.choose(3)
	await _shot("6-medkit", 40)
	p.hud.kit.choose(5)
	await _shot("7-fuel", 40)
	p.hud.kit.choose(0)
	_settle()
	await _wait(30)
	p.player._ammo["m4"]["mag"] = 4
	hp = 22.0
	p.player.brawl.stamina = 40.0
	await _shot("8-hurt", 12)
	await _shot("9-hurt-later", 60)


## On a controller, with a large HUD and the chat hint, and then getting into a car.
func _small() -> void:
	Settings.values["hud_scale"] = 1.3
	p.hud.kit.corner._pad = true
	p._apply_hud_settings()
	p.hud.kit._fit()
	p._world_chat.active = true
	p._chat_hint.show()
	p._chat_told = -1e6
	p.set_process(false)
	p.hud.kit.choose(1)
	await _shot("s1-large-controller", 20)
	p.player.take_weapon("ksg", 4)
	await _shot("s0-shotgun", 20)
	p.set_process(true)
	var spent := 0
	for i in 2000:
		var from := Time.get_ticks_usec()
		p.hud.kit.corner.tick(0.0001)
		spent += Time.get_ticks_usec() - from
	print("TICK ", spent / 2000.0, " us")
	var car: Node3D = p.buggies.values()[0]
	p.player.global_position = car.global_position + Vector3(0, 0.5, 3)
	await _wait(10)
	car.enter_seat(p.player, 0)
	await _shot("s2-at-the-wheel", 30)
	print("gone at the wheel: ", not p.hud.kit.corner.is_visible_in_tree() or not p.hud.kit.visible)


func _settle() -> void:
	corner._keys_need = 0.0
	p.throwables.hud._told_left = 0.0


func _wait(frames: int, pause := 0) -> void:
	for i in frames:
		p.player.health = hp
		p.player.look_yaw = 0.0
		p.player.camera_rig.yaw = 0.0
		p.player.camera_rig.pitch = -0.1
		await get_tree().physics_frame
		if pause:
			OS.delay_msec(pause)

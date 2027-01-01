extends "res://tools/capture_wounds.gd"
## Special rounds in the corner, under the crosshair, in the backpack and on the ground.
## xvfb-run godot --path godot --resolution 1280x720 res://tools/capture_ammo.tscn -- --no-signin --out=<folder>

func _words(kit: Node) -> void:
	kit.bleeding = false
	kit.wounds.clear()
	var me: CharacterBody3D = p.player
	var pack: RefCounted = p.logistics.pack
	pack.slots.clear()
	me.take_weapon("mossberg", 1)
	me.take_weapon("m4", 2)
	for row: Array in [["m4", "hp", 54], ["m4", "ap", 24], ["glock", "hp", 30], ["glock", "sub", 24], ["mossberg", "slug", 12]]:
		pack.add(AmmoTypes.item_of(row[0], row[1]), row[2])
	pack.add("medkit", 2)
	p.hud.kit.bag.sync()
	p.hud.kit.choose(0)
	await _wait(60)
	# What else there is, while aiming.
	Input.action_press("weapon_aim")
	await _shot("1-aiming", 30)
	me.pick_round("m4", "hp")
	await _wait(260)
	Input.action_release("weapon_aim")
	await _shot("2-loaded", 40)
	# On the ground.
	var ahead: Vector3 = -me.global_basis.z
	var side := ahead.cross(Vector3.UP)
	var i := 0
	for it: String in ["rounds_9mm_hp", "rounds_556_ap", "rounds_762x39_sub", "rounds_12ga_slug"]:
		p.logistics.supplies.leave(it, 20, me.global_position + ahead * 1.5 + side * (i - 1.5) * 0.45)
		i += 1
	me.camera_rig.pitch = -0.7
	await _shot("3-ground", 40)
	me.camera_rig.pitch = 0.0
	p.hud.kit._open_pack()
	await _wait(20)
	var sheet: Control = p.hud.kit.sheet
	for cell in sheet._cells.size():
		if sheet._item(cell).get("id", "") == "rounds_556_hp":
			sheet.at = cell
	sheet.refresh()
	await _shot("4-backpack", 50)

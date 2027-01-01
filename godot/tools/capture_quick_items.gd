extends "res://tools/capture_wounds.gd"
## The gut poncho in both views and on a friend, a cloud of smoke, the wheel and the backpack.
## xvfb-run godot --path godot --resolution 1280x720 res://tools/capture_quick_items.tscn -- --no-signin --friend --out=<folder>


func _tell() -> void:
	beat += 1
	if beat % 3 != 0:
		return
	var at: Vector3 = p.player.global_position + walks
	Net.message.emit(2, {"t": "state", "p": WorldNet.pack_vec3(at + p._frame), "q": [0, 0.96, 0, 0.28], "s": 0.0, "w": "", "hp": 90.0, "dn": false, "fl": true, "wd": 16})


func _friend(kit: Node) -> void:
	p._names[2] = "Sam"
	kit.bleeding = false
	kit.wounds.clear()
	var pack: RefCounted = p.logistics.pack
	pack.slots.clear()
	for id: String in ["painkillers", "adrenaline", "duct_tape", "poncho"]:
		pack.add(id, 1)
	p.throwables.add("smoke", 2)
	kit.wounds.break_leg()
	p.hud.wheel.open(KEY_X)
	p.hud.wheel.at = p.hud.wheel.items.find("quick")
	await _shot("1-wheel", 10)
	p.hud.wheel.close(false)
	p.hud.kit._open_pack()
	await _shot("2-backpack", 20)
	p.hud.kit._close_pack()
	# Out on the road, in the sun.
	var road: Vector3 = p.player.global_position + Vector3(12, 0.3, -14)
	p.player.global_position = road
	kit.wounds.clear()
	kit.quick.put_on()
	walks = Vector3(0.9, 0, -2.8)
	var rig: Node3D = p.player.camera_rig
	rig.set_first_person(true)
	await _shot("3-first-person", 60)
	rig.set_first_person(false)
	await _wait(40)
	p.player.humanoid.visible = true
	await _shot("4-myself", 10, Vector3(1.0, 1.5, -2.2))
	p.throwables.throw_smoke(Vector3.FORWARD)
	await _wait(170, 14)
	await _shot("5-smoke", 0)
	rig.set_first_person(true)
	await _shot("7-smoke-first-person", 30)
	rig.set_first_person(false)
	await _shot("6-smoke-aside", 0, Vector3(8.0, 2.6, 5.0))

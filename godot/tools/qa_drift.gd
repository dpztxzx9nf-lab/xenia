extends Node
## Desktop local QA: godot --fullscreen res://tools/qa_drift.tscn -- --no-signin
## Optional captures: set XENIA_DRIFT_QA_OUT to an existing output directory.

var _errors := 0
var _out := OS.get_environment("XENIA_DRIFT_QA_OUT")

func _ready() -> void:
	var lobby := preload("res://scenes/lobby.tscn").instantiate()
	add_child(lobby)
	await get_tree().create_timer(.35).timeout
	var idle = lobby._body
	_check(idle._has_skin_mesh, "Lobby loaded the authored Drift mesh")
	var click: Vector2 = lobby._preview_hit.get_global_rect().get_center()
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = click
		event.global_position = click
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		get_viewport().push_input(event, true)
		await get_tree().process_frame
	_check(lobby._customize_box.visible, "Clicking the lobby character opens the gallery")
	_check(lobby._skin_buttons[""].text.contains("EQUIPPED"), "Drift is equipped in the gallery")
	await get_tree().create_timer(.25).timeout
	await _capture("Xenia-Drift-Gallery.png")
	lobby._loadout_button.pressed.emit()
	_check(lobby._loadout.visible, "Loadout still opens from the gallery")
	lobby._loadout.hide()
	var head := _bone(idle, "Head") + Vector3.UP * .056
	var chest := _bone(idle, "spine_03") - Vector3.UP * .045
	var arm := _bone(idle, "upperarm_l").lerp(_bone(idle, "lowerarm_l"), .6)
	var hip := _bone(idle, "thigh_r").lerp(_bone(idle, "calf_r"), .44)
	var cam: Camera3D = lobby._preview_camera
	_check(_hits(idle, head, cam), "Standing head surface registers")
	_check(_hits(idle, chest, cam), "Standing bomber jacket surface registers")
	_check(_hits(idle, arm, cam), "Standing sleeve surface registers")
	_check(_hits(idle, hip, cam), "Standing pants surface registers")
	_check(not _hits(idle, head + Vector3.UP * .35, cam), "Empty space above head misses")
	_check(not _hits(idle, chest + Vector3.RIGHT * .72, cam), "Empty space beside body misses")
	lobby.queue_free()
	await get_tree().process_frame
	Boot.camera_first_person = false
	var stage := Node3D.new()
	add_child(stage)
	var floor_body := StaticBody3D.new()
	var floor_shape := CollisionShape3D.new()
	var floor_box := BoxShape3D.new()
	floor_box.size = Vector3(24, 1, 24)
	floor_shape.shape = floor_box
	floor_body.add_child(floor_shape)
	floor_body.position = Vector3(0, -0.5, 0)
	stage.add_child(floor_body)
	var walker := preload("res://scenes/player.tscn").instantiate()
	stage.add_child(walker)
	walker.position = Vector3(0, 0.05, 0)
	var range_cam := Camera3D.new()
	range_cam.position = Vector3(0, 1.65, 3.4)
	stage.add_child(range_cam)
	range_cam.look_at(Vector3(0, 1.45, 0))
	range_cam.make_current()
	await get_tree().create_timer(.45).timeout
	var actor = walker.humanoid
	_check(actor._has_skin_mesh, "The live player loads Drift")
	var standing := _bone(actor, "Head") + Vector3.UP * .068
	_check(_hits(actor, standing, range_cam), "Armed standing head registers on the player")
	await _capture("Xenia-Drift-Range.png")
	Input.action_press("crouch")
	await get_tree().create_timer(.5).timeout
	var crouching := _bone(actor, "Head") + Vector3.UP * .068
	_check(standing.y - crouching.y > .12, "Crouch visibly lowers the posed mesh")
	_check(_hits(actor, crouching, range_cam), "Shot checks the current crouching head")
	_check(not _hits(actor, standing, range_cam), "The former standing head position now misses")
	await _capture("Xenia-Drift-Crouch.png")
	Input.action_release("crouch")
	var start: Vector3 = walker.global_position
	Input.action_press("move_forward")
	await get_tree().create_timer(.45).timeout
	Input.action_release("move_forward")
	_check(walker.global_position.distance_to(start) > .25, "Movement still works with Drift equipped")
	var remote := Node3D.new()
	remote.set_script(preload("res://scripts/remote_player.gd"))
	add_child(remote)
	remote.apply_look({"skin": "drift", "female": true})
	_check(remote.humanoid._has_skin_mesh, "A received Drift ID constructs the same model")
	remote.apply_look({"skin": "pace", "female": true})
	_check(remote.humanoid._has_skin_mesh and remote.humanoid.find_child("Ponytail", true, false) != null, "A received Pace ID constructs the athlete")
	var people := {}
	var crew: Dictionary = preload("res://scripts/crew_skin.gd").CREW
	for tint: String in crew:
		remote.apply_look({"skin": "drift", "tint": tint})
		for node in remote.humanoid.find_children("*", "MeshInstance3D", true, false):
			if node.is_in_group(&"skin_visible_surface"):
				people[(node as MeshInstance3D).mesh.resource_path] = true
	_check(people.size() == crew.size(), "Each gallery person received online is its own person")
	remote.apply_look({"skin": "unknown_skin", "female": false})
	_check(not remote.humanoid._has_skin_mesh, "Unknown remote skin falls back to the stock render path")
	remote.queue_free()
	print("DRIFT QA failures: ", _errors)
	get_tree().quit(int(_errors > 0))


func _check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	_errors += int(not ok)


func _bone(human: Node3D, name: String) -> Vector3:
	var skel: Skeleton3D = human._dst
	return skel.to_global(skel.get_bone_global_pose(skel.find_bone(name)).origin)


func _hits(human: Node3D, point: Vector3, cam: Camera3D) -> bool:
	var from := cam.global_position
	var to := point + (point - from).normalized() * .55
	return not human.intersect_skin(from, to).is_empty()


func _capture(file: String) -> void:
	await RenderingServer.frame_post_draw
	if not _out.is_empty():
		_check(get_viewport().get_texture().get_image().save_png(_out.path_join(file)) == OK, "Saved " + file)

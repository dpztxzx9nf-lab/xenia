extends RefCounted
## Turning the player to what a check is about, because the use key acts on what the crosshair is on.
## `p` is the open world that is played.

const Aim := preload("res://scripts/aim_use.gd")


## Put the crosshair on a place in the scene, or on the middle of something.
static func at(p: Node3D, what: Variant) -> void:
	var rig: Node3D = p.player.camera_rig
	await _turn(p, Vector2(rig.yaw, rig.pitch) + rig._turn_towards(_middle(what), rig.in_eye_view()))
	# The camera may have had to come closer, so go by where it really is.
	for i in 6:
		var way: Vector3 = (_middle(what) - rig.camera.global_position).normalized()
		var looks: Vector3 = -rig.camera.global_basis.z
		if way.dot(looks) > 0.99999:
			break
		var off := Vector2(wrapf(atan2(-way.x, -way.z) - atan2(-looks.x, -looks.z), -PI, PI), asin(way.y) - asin(looks.y))
		await _turn(p, Vector2(rig.yaw, rig.pitch) + off)
	await _turn(p, Vector2(rig.yaw, rig.pitch))


static func _middle(what: Variant) -> Vector3:
	if what is Vector3:
		return what
	var shape := Aim.outline(what)
	return shape[0] * (shape[1] as AABB).get_center() if not shape.is_empty() else (what as Node3D).global_position


## Look about from where the player stands until the prompt says this, with anything for a %s or %d. False if it never does.
static func about(p: Node3D, words: String) -> bool:
	await _turn(p, Vector2(p.player.camera_rig.yaw, p.player.camera_rig.pitch))
	if _has(said(p), words):
		return true
	var from: float = p.player.camera_rig.yaw
	for pitch: float in [-0.35, -0.7, 0.0, -1.05, 0.35]:
		for k in 24:
			await _turn(p, Vector2(from + TAU * k / 24.0, pitch))
			if _has(said(p), words):
				# The camera may still be finding room, so see whether it stays.
				for i in 4:
					await _turn(p, Vector2(p.player.camera_rig.yaw, pitch))
				if not _has(said(p), words):
					continue
				return true
	return false


static func _has(line: String, words: String) -> bool:
	return Array(words.replace("%d", "%s").split("%s")).all(func(part: String) -> bool: return part == "" or line.contains(part))


static func _turn(p: Node3D, look: Vector2) -> void:
	var rig: Node3D = p.player.camera_rig
	rig.yaw = look.x
	rig.pitch = look.y
	p.player.look_yaw = look.x
	await p.get_tree().process_frame
	p._key_wait = 1.0
	await p.get_tree().process_frame


## Everything that is being asked with the key just now.
static func said(p: Node3D) -> String:
	for each: Object in p._key_users:
		var words: String = each.offered()
		if words != "":
			return words
	if p._prompt.text != "":
		return p._prompt.text
	for hud: Object in [p.aircraft.hud if p.aircraft else null, p.water.offers if p.water else null]:
		if hud and hud.offered() != "":
			return hud.offered()
	# A car says it on its own strip.
	return "Get in" if is_instance_valid(Aim.ride) else ""

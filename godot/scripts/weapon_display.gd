extends RefCounted
## Weapons that lie, hang or stand about the world: always as big as they are in someone's hands.
## The models are not all drawn to one scale, so nothing else should pick a size of its own.

const Rifle := preload("res://scripts/rifle_mockup.gd")
const Human := preload("res://scripts/mockup_human.gd")


## What the model has to be scaled by to be life size.
static func scale_of(kind: String) -> float:
	return Human.WEAPON_SCALE.get(kind, 1.0)


## The weapon at life size, lying along +x with its top up. `saved` puts the player's own parts on it.
## With a list of Gunsmith parts it has those on it, and nothing on it burns or shines.
static func model(kind: String, saved := false, parts: Variant = null) -> Node3D:
	var gun := Node3D.new()
	gun.name = "Weapon"
	gun.set_script(Rifle)
	gun.use_saved_build = saved
	if parts is Array and WeaponBuild.supports(kind):
		gun.use_saved_build = true
		gun.preview_spec = WeaponBuild.build_with(kind, parts)
		gun.preview_spec["finish"] = "standard"
	gun.show_kind(kind)
	if parts is Array:
		for what: String in ["Laser", "Flashlight"]:
			for beam in gun.find_children(what, "Node3D", true, false):
				beam.free()
	gun.scale = Vector3.ONE * scale_of(kind)
	return gun


## Stand it on end, muzzle or tip up, with its right side to +z. Its bore is over the parent's
## middle, and the lowest or the highest of it (`by_top`) is at y = 0.
static func upright(gun: Node3D, by_top := false) -> void:
	var size := gun.scale.x
	gun.basis = Basis(Vector3.BACK, PI * 0.5).scaled(Vector3.ONE * size)
	var room := bounds(gun, Transform3D(gun.basis, Vector3.ZERO))
	var bore: Vector3 = gun.basis * (gun.get_meta("muzzle_local", Vector3.ZERO) as Vector3)
	gun.position = -Vector3(bore.x, room.end.y if by_top else room.position.y, room.get_center().z)


## The box round everything that is drawn under `node`.
static func bounds(node: Node, pose: Transform3D) -> AABB:
	var found := AABB()
	for child in node.get_children():
		if child is not Node3D:
			continue
		var there: Transform3D = pose * (child as Node3D).transform
		var part := bounds(child, there)
		if child is MeshInstance3D and (child as MeshInstance3D).mesh and (child as MeshInstance3D).visible:
			var own: AABB = there * (child as MeshInstance3D).mesh.get_aabb()
			part = part.merge(own) if part.has_surface() else own
		if part.has_surface():
			found = found.merge(part) if found.has_surface() else part
	return found

extends RefCounted
## Milestone trophy plaques for a clan compound. Each plaque is a flat V1 plate on a short rail.

const Kit := preload("res://scripts/world_gen/poi_generator_mesh.gd")

const WOOD := Color("714A2E")
const PLATE := Color("C4B48A")
const GOLD := Color("F2B632")
const SLATE := Color("353C48")
const CREAM := Color("E9E4D6")
const LOCKED := Color("4B5868")


static func rail() -> Node3D:
	var root := Node3D.new()
	root.name = "TrophyRail"
	Kit.box(root, Vector3(0, 1.35, 0.04), Vector3(2.15, 1.15, 0.08), WOOD)
	Kit.box(root, Vector3(0, 1.92, 0.06), Vector3(2.22, 0.08, 0.12), SLATE)
	Kit.solid(root, Vector3(0, 1.35, 0.06), Vector3(2.2, 1.2, 0.16))
	_words(root, "TROPHIES", Vector3(0, 2.12, 0.1))
	return root


static func plaque(id: String, title: String, unlocked: bool) -> Node3D:
	var root := Node3D.new()
	root.name = "Plaque_" + id
	var face := GOLD if unlocked else LOCKED
	Kit.box(root, Vector3.ZERO, Vector3(0.38, 0.46, 0.05), face)
	Kit.box(root, Vector3(0, 0, 0.03), Vector3(0.3, 0.28, 0.02), PLATE if unlocked else SLATE)
	var words := Label3D.new()
	words.name = "Title"
	words.text = title if unlocked else "LOCKED"
	words.font_size = 28
	words.pixel_size = 0.0042
	words.modulate = SLATE if unlocked else CREAM
	words.position = Vector3(0, -0.02, 0.05)
	words.visibility_range_end = 18.0
	root.add_child(words)
	return root


const PIN := "MilestoneTrim"
const PIN_ACROSS := 0.030
const PIN_THICK := 0.005


## Wear an earned badge as a small round pin on the chest, or take it off when trim is "".
## It lies on the drawn clothing and follows the chest bone, so it stays on in every pose.
static func wear_pin(body: Node3D, trim: String, tint: Color, layers := 1) -> void:
	var skeleton: Skeleton3D = body.get("_dst") if body else null
	if skeleton == null:
		return
	var had := skeleton.get_node_or_null(NodePath(PIN))
	if had:
		if String(had.get_meta("trim", "")) == trim:
			return
		skeleton.remove_child(had)
		had.queue_free()
	if trim == "":
		return
	var chest := skeleton.find_bone("spine_03")
	var spot: Variant = _chest_spot(skeleton, chest)
	if spot == null:
		return
	var holder := BoneAttachment3D.new()
	holder.name = PIN
	holder.set_meta("trim", trim)
	holder.bone_name = "spine_03"
	skeleton.add_child(holder)
	var pin := Node3D.new()
	pin.transform = spot
	holder.add_child(pin)
	for part: Array in [[PIN_ACROSS, PIN_THICK, GOLD], [PIN_ACROSS * 0.78, PIN_THICK * 1.3, tint]]:
		var disc := Kit.drum(pin, Vector3.UP * part[1] * 0.3, part[0] * 0.5, part[1], part[2])
		disc.layers = layers
		disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Where the left chest of the clothing is, as a place on the chest bone with Y pointing out.
## Read from the model at rest, where no arm or gun is in front of it.
static func _chest_spot(skeleton: Skeleton3D, chest: int) -> Variant:
	if chest < 0:
		return null
	var best: Variant = null
	var reach := INF
	for child in skeleton.find_children("*", "MeshInstance3D", true, false):
		var part := child as MeshInstance3D
		if part.mesh == null or part.skin == null or not part.visible:
			continue
		var bind := -1
		for i in part.skin.get_bind_count():
			if part.skin.get_bind_name(i) == &"spine_03" or (part.skin.get_bind_name(i).is_empty() and part.skin.get_bind_bone(i) == chest):
				bind = i
		var solid := part.mesh.generate_triangle_mesh() if bind >= 0 else null
		if solid == null:
			continue
		var to_bone := part.skin.get_bind_pose(bind)
		var bone := to_bone.affine_inverse().origin
		var from := bone + Vector3(0.085, 0.045, 0.6)
		var hit := solid.intersect_ray(from, Vector3.FORWARD)
		if hit.is_empty() or from.distance_to(hit["position"]) >= reach:
			continue
		reach = from.distance_to(hit["position"])
		var out: Vector3 = hit["normal"]
		if out.z < 0.0:
			out = -out
		var side := Vector3.UP.cross(out).normalized()
		best = to_bone * Transform3D(Basis(side, out, side.cross(out)), hit["position"])
	return best


static func _words(root: Node3D, text: String, at: Vector3) -> void:
	Kit.words(root, text, at, CREAM)
	var label := root.get_child(-1) as Label3D
	label.outline_size = 8
	label.outline_modulate = Color(0, 0, 0, 0.8)

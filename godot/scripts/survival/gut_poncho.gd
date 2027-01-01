extends MeshInstance3D
## The smeared poncho on somebody's body, for everybody who sees them. tools/bake_gut_poncho.gd cuts
## it. It hangs on the same skeleton as the body, so it goes along with whatever that does.

const SHADER := preload("res://shaders/gut_poncho.gdshader")
const MESHES := "res://mockup_assets/gear/gut_poncho_%s.res"
const WORN := &"gut_poncho"

static var _coat: ShaderMaterial


static func coat() -> ShaderMaterial:
	if _coat == null:
		_coat = ShaderMaterial.new()
		_coat.shader = SHADER
	return _coat


## Put it on, or take it off. `humanoid` is a mockup_human.gd. Costs nothing when nothing changes.
static func wear(humanoid: Node3D, on: bool) -> void:
	if not is_instance_valid(humanoid) or humanoid.has_meta(WORN) == on:
		return
	if not on:
		var old: Variant = humanoid.get_meta(WORN)
		humanoid.remove_meta(WORN)
		if is_instance_valid(old):
			old.queue_free()
		return
	var body: MeshInstance3D = null
	for node: MeshInstance3D in humanoid.find_children("*", "MeshInstance3D", true, false):
		if node.skin and node.name != &"ShadowDouble" and node.is_visible_in_tree() or node.skin and node.is_in_group(&"skin_visible_surface"):
			body = node
			break
	if body == null:
		return
	var made := new()
	made.name = "GutPoncho"
	made.mesh = load(MESHES % ("f" if humanoid.female else "m"))
	made.skin = body.skin
	made.transform = body.transform
	made.material_override = coat()
	made.extra_cull_margin = 0.6
	body.add_sibling(made)
	made.skeleton = body.skeleton
	humanoid.set_meta(WORN, made)

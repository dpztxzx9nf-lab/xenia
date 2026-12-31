extends SubViewport
## Draws every zombie look once, out of sight, while a survival match loads. Their
## textures, shaders and meshes are then ready, so the first of each kind to walk in
## no longer stalls a frame. Nothing here can be seen, heard, hit or counted.
##
## The Compatibility renderer also builds each shader again for whether an unshadowed sun and
## whether a lamp reaches a piece. The first lightning, which borrows the rim light, used to build
## them all in one frame, seconds into the game. Here every mix is drawn while the world opens.

const HUMAN := preload("res://scripts/zombie_human.gd")
const GEAR := preload("res://scripts/zombie_gear.gd")
const LIMBS := preload("res://scripts/zombie_limbs.gd")
const HITS := preload("res://scripts/combat_vfx_pool.gd")
const RUNNERS := [
	HUMAN.Look.OFFICE, HUMAN.Look.JOGGER, HUMAN.Look.RUNNER, HUMAN.Look.WOMAN,
	HUMAN.Look.STUDENT, HUMAN.Look.HUNTER, HUMAN.Look.CAMPER, HUMAN.Look.DRIFTER,
]
const ABREAST := 0.9  # Metres apart, so that every one of them is in the picture.
const BELOW := 400.0

const LAMP_REACH := 1000.0
## Whether the rim light and the lamp are on, for each frame that is drawn.
const MIXES: Array[Vector2i] = [Vector2i(1, 1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(0, 0)]

const SPECK := 0.0002  # Metres. Much less than a pixel.
const TWIN := 0.4  # Metres. How large anything else is shown here.

var raiders := false  # Whether raiders walk this world too.
var rim: DirectionalLight3D  # The world's light without shadows, if it has one.
var lamp_on: Node3D  # Who holds the lamp that reaches everything. It gives no light.
var _lamp: OmniLight3D
var _specks: Node3D
var _frames := 0


func _ready() -> void:
	size = Vector2i(64, 64)
	render_target_update_mode = SubViewport.UPDATE_ALWAYS
	process_priority = 100
	var under := Vector3.UP * (Boot.PLANET_RADIUS - BELOW)
	var eye := Camera3D.new()
	add_child(eye)
	eye.global_position = under + Vector3(0, 1.0, 10.0)
	eye.far = 30.0  # Only the bodies here, not the whole world above them once more.
	eye.current = true
	for look: int in HUMAN.Look.values():
		var body := Node3D.new()
		body.set_script(HUMAN)
		add_child(body)
		body.global_position = under + Vector3((look - (HUMAN.Look.size() - 1) * 0.5) * ABREAST, 0, 0)
		body.setup(look, look, true)
		if look == 0:
			body.lose_head()
		body.lose_limbs(LIMBS.with(0, LIMBS.ARM_L, 2), Vector3.FORWARD, true)
		var piece := body.limbs.severed(LIMBS.ARM_L * LIMBS.EACH + 1) as Node3D
		add_child(piece)
		piece.global_position = body.global_position + Vector3(0, 0.4, 0.6)
	# The same bodies again in their gear.
	var wearers: Dictionary = GEAR.LOOKS.merged(GEAR.CLOTHES)
	for outfit: int in wearers:
		var people: Array = wearers[outfit]
		for i in people.size():
			var body := Node3D.new()
			body.set_script(HUMAN)
			add_child(body)
			body.global_position = under + Vector3((outfit - 2) * 1.5 + i * 0.7, 2.2, 0)
			body.setup(HUMAN.Look[(people[i] as String).to_upper()], outfit, true)
			body.wear(outfit)
	# And whoever may carry a day pack, which is cut to fit each of them.
	for look: int in RUNNERS:
		var body := Node3D.new()
		body.set_script(HUMAN)
		add_child(body)
		body.global_position = under + Vector3((RUNNERS.find(look) - (RUNNERS.size() - 1) * 0.5) * ABREAST, -2.2, 0)
		body.setup(look, look, true)
		GEAR.strap_pack(body._dst, look, true)
	if lamp_on:
		_lamp = OmniLight3D.new()
		_lamp.name = "WarmupLamp"
		_lamp.omni_range = LAMP_REACH
		_lamp.light_energy = 0.0
		lamp_on.add_child(_lamp)
	# And what a hit throws about and leaves behind. Standing still, it stays drawn for every mix.
	var hits: Node3D = HITS.new()
	hits.process_mode = Node.PROCESS_MODE_DISABLED
	hits.stays = true
	add_child(hits)
	hits.marks.lay(under + Vector3(-1.0, 4.0, 0), Vector3.BACK, "metal")
	hits.blood.lay(under + Vector3(1.0, 4.0, 0), Vector3.BACK, Vector3.UP, Vector2.ONE * 0.2, hits.Blood.Form.DROP)
	if raiders:
		preload("res://scripts/raiders/raider_mesh.gd").warm_up(self, under + Vector3(-3.0, -2.2, -3.0))


## Draws one of everything in the world that is put away for now, as the cargo of a supply run is,
## small and out of sight. The first time each kind of paint is drawn its shader is made, and that
## has to be now and not on the frame a run starts.
func add_hidden(world: Node3D) -> void:
	var seen: Dictionary[Array, bool] = {}
	var under := Vector3.UP * (Boot.PLANET_RADIUS - BELOW)
	for piece: MeshInstance3D in world.find_children("*", "MeshInstance3D", true, false):
		if piece.mesh == null or piece.skin != null or piece.is_visible_in_tree() or is_ancestor_of(piece) or piece.get_viewport() != world.get_viewport():
			continue
		var long := piece.get_aabb().get_longest_axis_size()
		if long <= 0.0:
			continue
		var fresh := false
		for i in piece.mesh.get_surface_count():
			var key := _kind(piece.get_active_material(i))
			if not key.is_empty() and not seen.has(key):
				seen[key] = true
				fresh = true
		if not fresh:
			continue
		var twin := MeshInstance3D.new()
		twin.mesh = piece.mesh
		twin.material_override = piece.material_override
		for i in piece.mesh.get_surface_count():
			twin.set_surface_override_material(i, piece.get_surface_override_material(i))
		twin.scale = Vector3.ONE * (TWIN / long)
		add_child(twin)
		var place := seen.size() - 1
		twin.global_position = under + Vector3((place % 16) * 0.5 - 4.0, 4.0 + (place / 16) * 0.5, 0) - twin.scale * piece.get_aabb().get_center()


## What decides which shader a paint needs. Two of the same colours are two kinds only if that differs.
static func _kind(coat: Material) -> Array:
	if coat is ShaderMaterial:
		return [(coat as ShaderMaterial).shader]
	var plain := coat as BaseMaterial3D
	if plain == null:
		return []
	return [plain.shading_mode, plain.transparency, plain.blend_mode, plain.cull_mode, plain.billboard_mode, plain.specular_mode, plain.texture_filter,
		plain.vertex_color_use_as_albedo, plain.vertex_color_is_srgb, plain.emission_enabled, plain.normal_enabled, plain.rim_enabled, plain.clearcoat_enabled,
		plain.no_depth_test, plain.fixed_size, plain.disable_receive_shadows, plain.uv1_triplanar, plain.grow, plain.distance_fade_mode, plain.next_pass != null]


## Every paint here once more, on specks too small to see in front of the player's own eyes. Only that
## view has the shadows of the sun, on things and from them, and the shaders for those are others.
## Without it the first bullet hole, the first bite and the first leg to come off each held the
## picture, in the middle of the first fight.
func _show_specks() -> void:
	var camera := get_parent().get_viewport().get_camera_3d()
	if camera == null:
		return
	_specks = Node3D.new()
	_specks.name = "WarmupSpecks"
	_specks.position = Vector3(0, 0, -1.0)
	camera.add_child(_specks)
	var speck := BoxMesh.new()
	speck.size = Vector3.ONE * SPECK
	# What nobody wears at first: trousers with a leg gone, the red edge of a hit, the light of a find.
	var rim_of_hit := ShaderMaterial.new()
	rim_of_hit.shader = preload("res://scripts/mockup_human.gd").HIT_RIM
	var find := preload("res://scripts/world_gen/rarity_glow.gd").light(2, 1.0)
	var coats: Array[Material] = [LIMBS.rags(false), LIMBS.rags(true), rim_of_hit, find.material_override]
	find.free()
	coats.append_array(preload("res://scripts/fishing/fishing.gd").coats())
	for piece: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		for i in piece.mesh.get_surface_count() if piece.mesh else 0:
			coats.append(piece.get_active_material(i))
	var seen: Dictionary[Array, bool] = {}
	for coat in coats:
		var key := _kind(coat)
		if key.is_empty() or seen.has(key):
			continue
		seen[key] = true
		var twin := MeshInstance3D.new()
		twin.mesh = speck
		twin.material_override = coat
		twin.position = Vector3((seen.size() % 8 - 4) * SPECK, (seen.size() / 8) * SPECK, 0) * 2.0
		_specks.add_child(twin)
	var hits: Node3D = HITS.new()
	hits.process_mode = Node.PROCESS_MODE_DISABLED
	hits.stays = true
	hits.top_level = true
	_specks.add_child(hits)
	hits.global_transform = Transform3D.IDENTITY
	hits.marks.lay(_specks.global_position, Vector3.UP, "metal", SPECK)
	var track := MeshInstance3D.new()  # Only for a tracker, and then in the middle of a hunt.
	track.mesh = PlaneMesh.new()
	track.mesh.size = Vector2.ONE * SPECK
	track.material_override = ShaderMaterial.new()
	track.material_override.shader = preload("res://shaders/track_print.gdshader")
	_specks.add_child(track)
	hits.blood.lay(_specks.global_position, Vector3.UP, Vector3.RIGHT, Vector2.ONE * SPECK, hits.Blood.Form.DROP)


func _process(_delta: float) -> void:
	if _frames == 0:
		_show_specks()
	_frames += 1
	if _frames > MIXES.size():
		queue_free()
		return
	# After the sky has set its lights for this frame, and it sets them again on the next.
	if is_instance_valid(rim):
		rim.visible = MIXES[_frames - 1].x == 1
	if is_instance_valid(_lamp):
		_lamp.visible = MIXES[_frames - 1].y == 1


func _exit_tree() -> void:
	for thing: Variant in [_lamp, _specks]:
		if is_instance_valid(thing):
			(thing as Node).queue_free()

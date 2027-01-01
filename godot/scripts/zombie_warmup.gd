extends SubViewport
## Draws every zombie look once, out of sight, while a survival match loads. Their
## textures, shaders and meshes are then ready, so the first of each kind to walk in
## no longer stalls a frame. Nothing here can be seen, heard, hit or counted.
##
## The Compatibility renderer also builds each shader again for whether a lamp and whether a torch
## reaches a piece. Here every mix is drawn while the world opens.

const HUMAN := preload("res://scripts/zombie_human.gd")
const GEAR := preload("res://scripts/zombie_gear.gd")
const LIMBS := preload("res://scripts/zombie_limbs.gd")
const WATCH := preload("res://scripts/paint_watch.gd")
const LATER := preload("res://scripts/later_paints.gd")
const HITS := preload("res://scripts/combat_vfx_pool.gd")
const RUNNERS := [
	HUMAN.Look.OFFICE, HUMAN.Look.JOGGER, HUMAN.Look.RUNNER, HUMAN.Look.WOMAN,
	HUMAN.Look.STUDENT, HUMAN.Look.HUNTER, HUMAN.Look.CAMPER, HUMAN.Look.DRIFTER,
]
const ABREAST := 0.9  # Metres apart, so that every one of them is in the picture.
const BELOW := 400.0

const LAMP_REACH := 1000.0
## Whether the lamp and the torch are on, for each frame that is drawn.
const MIXES: Array[Vector2i] = [Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(1, 0)]

const TWIN := 0.4  # Metres. How large anything else is shown here.

var raiders := false  # Whether raiders walk this world too.
var watch: WATCH  # Who readies what loads later, and has to know what is ready already.
var lamp_on: Node3D  # Who holds the lamp that reaches everything. It gives no light.
var _lamp: OmniLight3D
var _specks: Node3D
var _paints: Array[Array] = []  # Pairs of a paint and whether it is of a crowd.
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
	if watch:
		watch.process_mode = Node.PROCESS_MODE_DISABLED  # Its lamp would reach the specks here.
	if lamp_on:
		_lamp = OmniLight3D.new()
		_lamp.name = "WarmupLamp"
		_lamp.omni_range = LAMP_REACH
		_lamp.light_energy = 0.0
		_lamp.visible = false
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
			var key := WATCH.kind(piece.get_active_material(i))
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


## Every paint here once more, on specks too small to see in front of the player's own eyes. Only that
## view has the shadows of the sun, on things and from them, and the shaders for those are others.
## Without it the first bullet hole, the first bite and the first leg to come off each held the
## picture, in the middle of the first fight.
##
## A light that goes out still counts for whatever it reached, so every mix gets specks of its own.
func _show_specks(lit: Vector2i) -> void:
	if is_instance_valid(_specks):
		_specks.queue_free()
	var camera := get_parent().get_viewport().get_camera_3d()
	if camera == null:
		return
	_specks = Node3D.new()
	_specks.name = "WarmupSpecks"
	_specks.position = Vector3(0, 0, -WATCH.AHEAD)
	camera.add_child(_specks)
	for i in _paints.size():
		var twin := WATCH.speck(_paints[i][0], _paints[i][1])
		twin.position = Vector3((i % 8 - 4) * WATCH.SPECK, (i / 8) * WATCH.SPECK, 0) * 2.0
		_specks.add_child(twin)
	if lit.y == 1:
		var torch := SpotLight3D.new()  # As the flashlight and the headlights are. It gives no light.
		torch.light_energy = 0.0
		torch.spot_range = 4.0
		torch.spot_angle = 40.0
		torch.position.z = 1.0
		_specks.add_child(torch)
	var hits: Node3D = HITS.new()
	hits.process_mode = Node.PROCESS_MODE_DISABLED
	hits.stays = true
	hits.top_level = true
	_specks.add_child(hits)
	hits.global_transform = Transform3D.IDENTITY
	hits.marks.lay(_specks.global_position, Vector3.UP, "metal", WATCH.SPECK)
	hits.blood.lay(_specks.global_position, Vector3.UP, Vector3.RIGHT, Vector2.ONE * WATCH.SPECK, hits.Blood.Form.DROP)


## One paint of every kind that is worn here or stands in the world by now.
func _gather() -> void:
	# What nobody wears at first: trousers with a leg gone, the red edge of a hit, the light of a find.
	var rim_of_hit := ShaderMaterial.new()
	rim_of_hit.shader = preload("res://scripts/mockup_human.gd").HIT_RIM
	var track := ShaderMaterial.new()  # Only for a tracker, and then in the middle of a hunt.
	track.shader = preload("res://shaders/track_print.gdshader")
	var find := preload("res://scripts/world_gen/rarity_glow.gd").light(2, 1.0)
	var seen: Dictionary[Array, bool] = {}
	for coat: Material in [LIMBS.rags(false), LIMBS.rags(true), rim_of_hit, find.material_override, track, preload("res://scripts/survival/breath.gd").paint(),
			preload("res://scripts/player_bases/player_base_mesh.gd").earth(),
			preload("res://scripts/rifle_mockup.gd").clear_paint()]:
		_add(coat, false, seen)
	find.free()
	const FISHING := preload("res://scripts/fishing/fishing.gd")
	for coat in FISHING.coats():
		_add(coat, false, seen)
	for coat in FISHING.school_coats():
		_add(coat, true, seen)
	if watch and not (OS.is_debug_build() and "--unprepared" in OS.get_cmdline_user_args()):  # For tools/frame_first_sight.gd.
		for row: Array in LATER.PAINTS:
			_add(paint_of(row[1]), row[0], seen)
		for coat in all_words():
			_add(coat, false, seen)
	for piece in find_children("*", "MeshInstance3D", true, false):
		for coat in WATCH.paints(piece):
			_add(coat, false, seen)
	if watch == null:
		return
	var world := get_parent()
	for piece in world.find_children("*", "GeometryInstance3D", true, false):
		if piece.get_viewport() == world.get_viewport():
			for coat in WATCH.paints(piece):
				_add(coat, WATCH.is_crowd(piece), seen)


static func paint_of(what: Variant) -> Material:
	if what is Array:
		return WATCH.like(what)
	var coat := ShaderMaterial.new()
	coat.shader = load(what)
	return coat


## Every way that words are set up in the world. One that was missing here held the picture for more
## than half a second when it was first read, as on the crates of a crash.
static func all_words() -> Array[Array]:
	const FACING := BaseMaterial3D.BILLBOARD_ENABLED
	const FLAT := BaseMaterial3D.BILLBOARD_DISABLED
	return [
		WATCH.words(FACING),  # Names over people and things.
		WATCH.words(FACING, true),  # Friends and pings.
		WATCH.words(FACING, false, false, true, Label3D.ALPHA_CUT_DISABLED, true),  # What raiders call.
		WATCH.words(FLAT),  # Signs of two sides.
		WATCH.words(FLAT, false, false, false),  # Signs on a wall, and those that are lit.
		WATCH.words(FLAT, false, true, false),  # Chalk and print, which are as dark as the room is.
		WATCH.words(FLAT, false, true, false, Label3D.ALPHA_CUT_DISCARD),  # Stencils on a crate.
		WATCH.words(FLAT, false, false, true, Label3D.ALPHA_CUT_DISABLED, false, BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC),  # Numbers in the drains.
	]


func _add(coat: Variant, crowd: bool, seen: Dictionary[Array, bool]) -> void:
	var key := [crowd] + WATCH.kind(coat)
	if key.size() == 1 or seen.has(key):
		return
	seen[key] = true
	_paints.append([coat, crowd])
	if watch:
		watch.note(coat, crowd)


func _process(_delta: float) -> void:
	if _frames == 0:
		_gather()
	_frames += 1
	if _frames > MIXES.size():
		queue_free()
		return
	var lit := MIXES[_frames - 1]
	if is_instance_valid(_lamp):
		_lamp.visible = lit.x == 1
	_show_specks(lit)


func _exit_tree() -> void:
	if is_instance_valid(watch):
		watch.process_mode = Node.PROCESS_MODE_INHERIT
	for thing: Variant in [_lamp, _specks]:
		if is_instance_valid(thing):
			(thing as Node).queue_free()

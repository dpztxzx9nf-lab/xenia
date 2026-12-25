extends Node3D
## Tactical 3D world pings for Live PLAY and local open world.
## G or middle-click raycasts from the camera, drops a beam/ring marker, and
## replaces that player's previous ping. Latency packets still use op "ping".

const RANGE := 250.0
const LIFE := 8.0
const FADE := 1.15
const COOLDOWN_MS := 750
const HOSTILE_NEAR := 6.5
const LOOT_NEAR := 8.0
const SERVER_SLACK := 12.0
const KINDS := ["move", "hostile", "loot"]
const LABELS := {"move": "MOVE HERE", "hostile": "HOSTILE", "loot": "LOOT"}
const TINTS := {
	"move": Color("3FD6C2"),
	"hostile": Color("FF7A66"),
	"loot": Color("FFBA73"),
}
const CREAM := Color("FFF4D6")

var world: Node
var player: Node3D
var name_of: Callable
var frame_of: Callable

var _marks: Dictionary = {}  # id -> marker Node3D
var _next_ok_ms := 0
var _chime: AudioStreamWAV
var _voice: AudioStreamPlayer


func setup(host: Node, body: Node3D) -> void:
	world = host
	player = body
	name = "LivePings"


func _ready() -> void:
	_voice = AudioStreamPlayer.new()
	_voice.name = "PingChime"
	_voice.bus = &"Effects" if AudioServer.get_bus_index("Effects") >= 0 else &"Master"
	_voice.volume_db = -11.0
	add_child(_voice)
	_chime = _make_chime()


func _unhandled_input(event: InputEvent) -> void:
	if not _can_listen():
		return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_G:
		if try_place():
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_MIDDLE:
		if try_place():
			get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	_tick_marks(delta)


func try_place() -> bool:
	if player == null or not is_instance_valid(player):
		return false
	if not _rate_ok():
		return false
	var hit := ray_from_camera()
	if hit.is_empty():
		return false
	var kind := classify(hit["position"], hit.get("collider"))
	var who := _local_id()
	var title := _local_name()
	place_at(hit["position"], kind, who, title, true)
	_next_ok_ms = Time.get_ticks_msec() + COOLDOWN_MS
	_send(hit["position"], kind)
	return true


func ray_from_camera() -> Dictionary:
	var cam := get_viewport().get_camera_3d() if get_viewport() else null
	if cam == null or player == null:
		return {}
	var from := cam.global_position
	var to := from + (-cam.global_basis.z) * RANGE
	return ray_between(from, to)


func ray_between(from: Vector3, to: Vector3) -> Dictionary:
	var space := get_world_3d().direct_space_state if get_world_3d() else null
	if space == null:
		return {}
	var query := PhysicsRayQueryParameters3D.create(from, to, 1 | 2)
	query.collide_with_areas = false
	if player is CollisionObject3D:
		query.exclude = [(player as CollisionObject3D).get_rid()]
	return space.intersect_ray(query)


func classify(at: Vector3, collider: Variant = null) -> String:
	if _is_zombie(collider) or _zombie_near(at):
		return "hostile"
	if _loot_near(at):
		return "loot"
	return "move"


func place_at(at: Vector3, kind: String, who: int, title: String, hear: bool = false) -> Node3D:
	kind = clean_kind(kind)
	_drop(who)
	var mark := _make_mark(kind, title)
	add_child(mark)
	mark.global_position = at
	mark.set_meta("kind", kind)
	mark.set_meta("who", who)
	mark.set_meta("title", title)
	mark.set_meta("life", LIFE)
	mark.set_meta("shared", _to_shared(at))
	_marks[who] = mark
	if hear:
		_play_chime()
	return mark


func accept(data: Dictionary) -> bool:
	var clean := clean_packet(data)
	if clean.is_empty():
		return false
	var who := int(clean["id"])
	if who == _local_id() and _marks.has(who):
		return true
	var at := _from_shared(WorldNet.vec3(clean["p"]))
	place_at(at, String(clean["k"]), who, String(clean["name"]), who != _local_id())
	return true


func ping_count() -> int:
	return _marks.size()


func mark_of(who: int) -> Node3D:
	return _marks.get(who) as Node3D


func cooling_down() -> bool:
	return Time.get_ticks_msec() < _next_ok_ms


func force_ready() -> void:
	_next_ok_ms = 0


func expire_now(who: int) -> void:
	if _marks.has(who):
		(_marks[who] as Node3D).set_meta("life", 0.0)
		_tick_marks(0.0)


static func clean_kind(kind: String) -> String:
	return kind if kind in KINDS else "move"


static func clean_packet(data: Dictionary) -> Dictionary:
	var pos := WorldNet.vec3(data.get("p"))
	if not pos.is_finite() or pos.length() < 1.0:
		return {}
	var title := String(data.get("name", "")).strip_edges().substr(0, 16)
	if title == "":
		title = "Survivor"
	return {
		"id": int(data.get("id", 0)),
		"p": WorldNet.pack_vec3(pos),
		"k": clean_kind(String(data.get("k", "move"))),
		"name": title,
	}


## Dedicated-server gate: rate, range and a clean broadcast payload.
static func server_accept(rec: Dictionary, data: Dictionary, now_ms: int, body_at: Vector3) -> Dictionary:
	if rec.get("downed", false):
		return {}
	if now_ms < int(rec.get("mark_ok", 0)):
		return {}
	var clean := clean_packet(data)
	if clean.is_empty():
		return {}
	var at := WorldNet.vec3(clean["p"])
	if at.distance_to(body_at) > RANGE + SERVER_SLACK:
		return {}
	rec["mark_ok"] = now_ms + COOLDOWN_MS
	rec["mark"] = clean
	clean["id"] = int(rec.get("id", 0))
	clean["name"] = String(rec.get("name", clean["name"])).substr(0, 16)
	clean["op"] = "ow_mark"
	clean["t"] = "ow_mark"
	return clean


func _tick_marks(delta: float) -> void:
	var gone: Array[int] = []
	for who: int in _marks:
		var mark: Node3D = _marks[who]
		if not is_instance_valid(mark):
			gone.append(who)
			continue
		var shared: Vector3 = mark.get_meta("shared", mark.global_position)
		mark.global_position = _from_shared(shared)
		var left := float(mark.get_meta("life", 0.0)) - delta
		mark.set_meta("life", left)
		_paint_mark(mark, left)
		if left <= 0.0:
			mark.queue_free()
			gone.append(who)
	for who in gone:
		_marks.erase(who)


func _paint_mark(mark: Node3D, left: float) -> void:
	var fade := 1.0 if left > FADE else clampf(left / FADE, 0.0, 1.0)
	var kind := String(mark.get_meta("kind", "move"))
	var tint: Color = TINTS.get(kind, TINTS["move"])
	for child in mark.get_children():
		if child is MeshInstance3D:
			var mesh := child as MeshInstance3D
			var paint := mesh.material_override as StandardMaterial3D
			if paint:
				paint.albedo_color = Color(tint, (0.92 if mesh.name == "Ring" else 0.55) * fade)
		elif child is Label3D:
			var pill := child as Label3D
			var gap := 0.0
			if player:
				gap = player.global_position.distance_to(mark.global_position)
			pill.text = _pill_text(String(mark.get_meta("title", "")), kind, gap)
			pill.modulate = Color(CREAM, fade)
			pill.outline_modulate = Color(0.08, 0.09, 0.11, fade)


func _make_mark(kind: String, title: String) -> Node3D:
	var mark := Node3D.new()
	mark.name = "Ping_%s" % title
	var tint: Color = TINTS.get(kind, TINTS["move"])
	var ring := MeshInstance3D.new()
	ring.name = "Ring"
	var torus := TorusMesh.new()
	torus.inner_radius = 0.38
	torus.outer_radius = 0.56
	torus.rings = 18
	torus.ring_segments = 12
	ring.mesh = torus
	ring.material_override = _glow(Color(tint, 0.92))
	ring.position = Vector3(0.0, 0.04, 0.0)
	mark.add_child(ring)
	var beam := MeshInstance3D.new()
	beam.name = "Beam"
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.028
	cyl.bottom_radius = 0.045
	cyl.height = 4.6
	cyl.radial_segments = 10
	beam.mesh = cyl
	beam.material_override = _glow(Color(tint, 0.55))
	beam.position = Vector3(0.0, 2.3, 0.0)
	mark.add_child(beam)
	var pill := Label3D.new()
	pill.name = "Pill"
	pill.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	pill.font_size = 42
	pill.pixel_size = 0.0042
	pill.modulate = CREAM
	pill.outline_size = 10
	pill.outline_modulate = Color(0.08, 0.09, 0.11, 0.92)
	pill.no_depth_test = true
	pill.position = Vector3(0.0, 4.85, 0.0)
	pill.text = _pill_text(title, kind, 0.0)
	mark.add_child(pill)
	return mark


func _pill_text(title: String, kind: String, metres: float) -> String:
	var who := title.strip_edges()
	if who == "":
		who = "YOU"
	return "%s   %s   %dm" % [who.to_upper(), LABELS.get(kind, "MOVE HERE"), int(round(metres))]


func _glow(tint: Color) -> StandardMaterial3D:
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.albedo_color = tint
	paint.emission_enabled = true
	paint.emission = Color(tint.r, tint.g, tint.b)
	paint.emission_energy_multiplier = 1.8
	paint.disable_receive_shadows = true
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	return paint


func _drop(who: int) -> void:
	if not _marks.has(who):
		return
	var old: Node3D = _marks[who]
	_marks.erase(who)
	if is_instance_valid(old):
		old.queue_free()


func _send(at: Vector3, kind: String) -> void:
	if not Net.is_online():
		return
	Net.send({
		"op": "ow_mark",
		"t": "ow_mark",
		"p": WorldNet.pack_vec3(_to_shared(at)),
		"k": kind,
	})


func _to_shared(at: Vector3) -> Vector3:
	if frame_of.is_valid():
		return at + frame_of.call()
	if world and "zone" in world and world.zone and "frame" in world.zone:
		return at + world.zone.frame
	return at


func _from_shared(at: Vector3) -> Vector3:
	if frame_of.is_valid():
		return at - frame_of.call()
	if world and "zone" in world and world.zone and "frame" in world.zone:
		return at - world.zone.frame
	return at


func _local_id() -> int:
	return Net.local_id if Net.is_online() else 0


func _local_name() -> String:
	if name_of.is_valid():
		return String(name_of.call())
	if world and world.has_method("_local_title"):
		return String(world._local_title())
	return "You"


func _rate_ok() -> bool:
	return Time.get_ticks_msec() >= _next_ok_ms


func _can_listen() -> bool:
	if player == null or not is_instance_valid(player):
		return false
	if Boot.map_open or player.get("chat_controls_locked") == true or player.get("match_controls_locked") == true:
		return false
	if player.get("dying") == true or float(player.get("health")) <= 0.0:
		return false
	if player.get("overlay_locked") == true:
		return false
	return true


func _is_zombie(collider: Variant) -> bool:
	if collider == null or not (collider is Node):
		return false
	var node := collider as Node
	while node:
		if node.is_in_group("zombies"):
			return true
		node = node.get_parent()
	return false


func _zombie_near(at: Vector3) -> bool:
	var tree := get_tree()
	if tree == null:
		return false
	for node in tree.get_nodes_in_group("zombies"):
		if node is Node3D and (node as Node3D).global_position.distance_to(at) <= HOSTILE_NEAR:
			if node.get("dead") == true:
				continue
			return true
	return false


func _loot_near(at: Vector3) -> bool:
	if world == null:
		return false
	var drop = world.get("_drop_view")
	if drop and drop.has_method("near_crate") and drop.near_crate(at, LOOT_NEAR):
		return true
	if drop and drop.has_method("crate_world"):
		var crate: Vector3 = drop.crate_world()
		if crate != Vector3.ZERO and crate.distance_to(at) <= LOOT_NEAR:
			return true
	var run = world.get("_run_view")
	if run:
		var state = run.get("state")
		if typeof(state) == TYPE_DICTIONARY and not state.is_empty() and state.has("at"):
			var spot: Vector3 = state["at"]
			if world.get("zone"):
				spot = world.zone.to_global(spot)
			if spot.distance_to(at) <= LOOT_NEAR:
				return true
	return false


func _play_chime() -> void:
	if _voice == null or _chime == null:
		return
	if DisplayServer.get_name() == "headless" or OS.has_feature("dedicated_server"):
		return
	_voice.stream = _chime
	_voice.play()


func _make_chime() -> AudioStreamWAV:
	var mix := 22050
	var samples := PackedFloat32Array()
	samples.resize(int(mix * 0.22))
	for i in samples.size():
		var t := float(i) / float(mix)
		var env := minf(t / 0.006, 1.0) * exp(-t * 14.0)
		samples[i] = (sin(t * 1318.5 * TAU) * 0.42 + sin(t * 1760.0 * TAU) * 0.22) * env
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = mix
	wav.stereo = false
	wav.data = data
	return wav

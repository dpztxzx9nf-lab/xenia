extends Node3D
## Tactical 3D world pings for Live PLAY and local open world.
## Z, G or middle-click raycasts from the camera, drops a contextual marker, and
## replaces that player's previous ping. A second tap inside the double-tap window
## upgrades that ping to Danger. Latency packets still use op "ping".

const UiKit := preload("res://scripts/hud/ui_kit.gd")
const Rarity := preload("res://scripts/world_gen/loot_rarity.gd")

const RANGE := 250.0
const LIFE := 8.0
const DANGER_LIFE := 10.0
const FADE := 1.15
const COOLDOWN_MS := 750
const DOUBLE_MS := 320
const HOSTILE_NEAR := 6.5
const LOOT_NEAR := 8.0
const VEHICLE_NEAR := 9.0
const OBJECTIVE_NEAR := 10.0
const SERVER_SLACK := 12.0
const KINDS := ["move", "hostile", "loot", "vehicle", "objective", "danger"]
const LABELS := {
	"move": "MOVE HERE",
	"hostile": "HOSTILE",
	"loot": "LOOT",
	"vehicle": "VEHICLE",
	"objective": "OBJECTIVE",
	"danger": "DANGER",
}
const TINTS := {
	"move": Color("F4F7FA"),
	"hostile": Color("FF3B3B"),
	"loot": UiKit.AMBER,
	"vehicle": Color("3FD6FF"),
	"objective": Color("5CDB6A"),
	"danger": Color("FF2A2A"),
}
const CREAM := UiKit.INK

var world: Node
var player: Node3D
var name_of: Callable
var frame_of: Callable

var _marks: Dictionary = {}  # id -> marker Node3D
var _next_ok_ms := 0
var _last_tap_ms := 0
var _chime: AudioStreamWAV
var _voice: AudioStreamPlayer
var _overlay: CanvasLayer
var _screen: Control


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
	_build_overlay()


func _unhandled_input(event: InputEvent) -> void:
	if not _can_listen():
		return
	var ping_key := false
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_G:
			ping_key = true
		elif event.physical_keycode == KEY_Z and not _riding() and not _low_stance():
			ping_key = true
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_MIDDLE:
		ping_key = true
	if not ping_key:
		return
	if mark():
		get_viewport().set_input_as_handled()


## As one press of the key: what is looked at, and danger when it comes soon after the last one.
func mark() -> bool:
	return _try_danger() or try_place()


func _process(delta: float) -> void:
	_tick_marks(delta)
	if _screen:
		# Hidden, its layer costs nothing. See idle_layers.gd.
		_screen.visible = not _marks.is_empty()
		if _screen.visible:
			_screen.queue_redraw()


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
	_last_tap_ms = Time.get_ticks_msec()
	_send(hit["position"], kind)
	return true


## Second tap while the last ping is still fresh: mark Danger / Alert.
func try_danger() -> bool:
	return _try_danger()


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
	if _is_loot(collider) or _loot_near(at):
		return "loot"
	if _is_vehicle(collider) or _vehicle_near(at):
		return "vehicle"
	if _is_objective(collider) or _objective_near(at):
		return "objective"
	return "move"


func place_at(at: Vector3, kind: String, who: int, title: String, hear: bool = false) -> Node3D:
	kind = clean_kind(kind)
	_drop(who)
	var tint := _tint_for(kind, at)
	var mark := _make_mark(kind, title, tint)
	add_child(mark)
	mark.global_position = at
	mark.set_meta("kind", kind)
	mark.set_meta("who", who)
	mark.set_meta("title", title)
	mark.set_meta("life", DANGER_LIFE if kind == "danger" else LIFE)
	mark.set_meta("shared", _to_shared(at))
	mark.set_meta("tint", tint)
	_marks[who] = mark
	if hear:
		_play_chime()
	return mark


func accept(data: Dictionary) -> bool:
	var clean := clean_packet(data)
	if clean.is_empty():
		return false
	var who := int(clean["id"])
	var kind := String(clean["k"])
	if who == _local_id() and _marks.has(who) and kind != "danger":
		return true
	var at := _from_shared(WorldNet.vec3(clean["p"]))
	place_at(at, kind, who, String(clean["name"]), who != _local_id())
	return true


func ping_count() -> int:
	return _marks.size()


func mark_of(who: int) -> Node3D:
	return _marks.get(who) as Node3D


func cooling_down() -> bool:
	return Time.get_ticks_msec() < _next_ok_ms


func force_ready() -> void:
	_next_ok_ms = 0
	_last_tap_ms = 0


func expire_now(who: int) -> void:
	if _marks.has(who):
		(_marks[who] as Node3D).set_meta("life", 0.0)
		_tick_marks(0.0)


## World markers for the compass, minimap and globe.
func listed_marks() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for who: int in _marks:
		var mark: Node3D = _marks[who]
		if not is_instance_valid(mark):
			continue
		rows.append({
			"id": who,
			"at": mark.global_position,
			"kind": String(mark.get_meta("kind", "move")),
			"title": String(mark.get_meta("title", "")),
			"life": float(mark.get_meta("life", 0.0)),
			"tint": mark.get_meta("tint", TINTS.get(String(mark.get_meta("kind", "move")), TINTS["move"])),
		})
	return rows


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
	var clean := clean_packet(data)
	if clean.is_empty():
		return {}
	var kind := String(clean["k"])
	var last_ms := int(rec.get("mark_at", 0))
	var upgrading := kind == "danger" and last_ms > 0 and now_ms - last_ms <= DOUBLE_MS
	if now_ms < int(rec.get("mark_ok", 0)) and not upgrading:
		return {}
	var at := WorldNet.vec3(clean["p"])
	if at.distance_to(body_at) > RANGE + SERVER_SLACK:
		return {}
	rec["mark_ok"] = now_ms + COOLDOWN_MS
	rec["mark_at"] = now_ms
	rec["mark"] = clean
	clean["id"] = int(rec.get("id", 0))
	clean["name"] = String(rec.get("name", clean["name"])).substr(0, 16)
	clean["op"] = "ow_mark"
	clean["t"] = "ow_mark"
	return clean


func _try_danger() -> bool:
	var who := _local_id()
	if not _marks.has(who):
		return false
	var now := Time.get_ticks_msec()
	if _last_tap_ms <= 0 or now - _last_tap_ms > DOUBLE_MS:
		return false
	var mark: Node3D = _marks[who]
	if not is_instance_valid(mark):
		return false
	if String(mark.get_meta("kind", "")) == "danger":
		return false
	var at := mark.global_position
	var title := String(mark.get_meta("title", _local_name()))
	place_at(at, "danger", who, title, true)
	_last_tap_ms = now
	_next_ok_ms = now + COOLDOWN_MS
	_send(at, "danger")
	return true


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
	var tint: Color = mark.get_meta("tint", TINTS.get(kind, TINTS["move"]))
	var pulse := 1.0
	if kind == "danger":
		pulse = 0.72 + 0.28 * sin(Time.get_ticks_msec() * 0.012)
	for child in mark.get_children():
		if child is MeshInstance3D:
			var mesh := child as MeshInstance3D
			var paint := mesh.material_override as StandardMaterial3D
			if paint:
				var alpha := 0.92 if mesh.name in ["Ring", "Glyph"] else 0.55
				paint.albedo_color = Color(tint, alpha * fade * pulse)
				paint.emission = Color(tint.r, tint.g, tint.b)
		elif child is Label3D:
			var pill := child as Label3D
			var gap := 0.0
			if player:
				gap = player.global_position.distance_to(mark.global_position)
			pill.text = _pill_text(String(mark.get_meta("title", "")), kind, gap)
			pill.modulate = Color(CREAM, fade)
			pill.outline_modulate = Color(0.08, 0.09, 0.11, fade)


func _make_mark(kind: String, title: String, tint: Color) -> Node3D:
	var mark := Node3D.new()
	mark.name = "Ping_%s" % title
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
	var glyph := MeshInstance3D.new()
	glyph.name = "Glyph"
	glyph.mesh = _glyph_mesh(kind)
	glyph.material_override = _glow(Color(tint, 0.95))
	glyph.position = Vector3(0.0, 3.55, 0.0)
	if kind == "hostile" or kind == "danger":
		glyph.rotation_degrees = Vector3(0.0, 45.0, 0.0)
	mark.add_child(glyph)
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


func _glyph_mesh(kind: String) -> Mesh:
	if kind == "move":
		var prism := PrismMesh.new()
		prism.size = Vector3(0.42, 0.18, 0.55)
		return prism
	if kind == "loot" or kind == "objective":
		var box := BoxMesh.new()
		box.size = Vector3(0.34, 0.34, 0.34)
		return box
	if kind == "vehicle":
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.16
		cyl.bottom_radius = 0.22
		cyl.height = 0.28
		return cyl
	var diamond := BoxMesh.new()
	diamond.size = Vector3(0.32, 0.32, 0.32)
	return diamond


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


func _riding() -> bool:
	return world != null and world.has_method("_riding") and world._riding()


func _low_stance() -> bool:
	return player != null and (player.get("net_crouching") == true or player.get("net_prone") == true)


func _is_zombie(collider: Variant) -> bool:
	return _in_group(collider, "zombies")


func _is_loot(collider: Variant) -> bool:
	return _in_group(collider, "loot") or _named_like(collider, ["crate", "loot", "stash", "wreck", "container", "locker", "toolbox", "dumpster"])


func _is_vehicle(collider: Variant) -> bool:
	return _in_group(collider, "vehicles") or _in_group(collider, "aircraft")


func _is_objective(collider: Variant) -> bool:
	return _in_group(collider, "extract") or _named_like(collider, ["extract", "beacon", "objective"])


func _in_group(collider: Variant, group: String) -> bool:
	if collider == null or not (collider is Node):
		return false
	var node := collider as Node
	while node:
		if node.is_in_group(group):
			return true
		node = node.get_parent()
	return false


func _named_like(collider: Variant, bits: Array) -> bool:
	if collider == null or not (collider is Node):
		return false
	var node := collider as Node
	while node:
		var title := String(node.name).to_lower()
		for bit in bits:
			if String(bit) in title:
				return true
		node = node.get_parent()
	return false


func _zombie_near(at: Vector3) -> bool:
	return _group_near("zombies", at, HOSTILE_NEAR, true)


func _vehicle_near(at: Vector3) -> bool:
	return _group_near("vehicles", at, VEHICLE_NEAR, false) or _group_near("aircraft", at, VEHICLE_NEAR, false)


func _group_near(group: String, at: Vector3, reach: float, skip_dead: bool) -> bool:
	var tree := get_tree()
	if tree == null:
		return false
	for node in tree.get_nodes_in_group(group):
		if node is Node3D and (node as Node3D).global_position.distance_to(at) <= reach:
			if skip_dead and node.get("dead") == true:
				continue
			return true
	return false


func _loot_near(at: Vector3) -> bool:
	if world == null:
		return _group_near("loot", at, LOOT_NEAR, false)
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
	var loot = world.get("loot")
	if loot and loot.get("crates") is Array:
		for crate in loot.crates:
			if crate is Node3D and (crate as Node3D).global_position.distance_to(at) <= LOOT_NEAR:
				return true
	if _group_near("loot", at, LOOT_NEAR, false):
		return true
	return false


func _objective_near(at: Vector3) -> bool:
	if _group_near("extract", at, OBJECTIVE_NEAR, false):
		return true
	if world == null:
		return false
	var lifts = world.get("extract_beacons")
	if lifts and lifts.has_method("near_beacon"):
		var local := at
		if world.get("zone"):
			local = world.zone.to_local(at)
		if int(lifts.near_beacon(local, OBJECTIVE_NEAR)) >= 0:
			return true
	if world.get("public_events") and world.public_events.has_method("map_spot"):
		var spot: Vector2 = world.public_events.map_spot()
		if spot.is_finite() and world.get("zone"):
			var here: Vector3 = world.zone.to_local(at)
			if Vector2(here.x, here.z).distance_to(spot) <= OBJECTIVE_NEAR:
				return true
	return false


func _build_overlay() -> void:
	_overlay = CanvasLayer.new()
	_overlay.name = "PingOverlay"
	_overlay.layer = 6
	add_child(_overlay)
	_screen = Control.new()
	_screen.name = "PingScreen"
	_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	_screen.draw.connect(_draw_screen)
	_overlay.add_child(_screen)


func _draw_screen() -> void:
	if _screen == null or player == null:
		return
	var cam := get_viewport().get_camera_3d() if get_viewport() else null
	if cam == null:
		return
	var font := _screen.get_theme_default_font()
	var view := _screen.get_viewport_rect().size
	for row in listed_marks():
		var at: Vector3 = row["at"] + Vector3(0.0, 1.6, 0.0)
		if cam.is_position_behind(at):
			continue
		var screen := cam.unproject_position(at)
		if screen.x < -40.0 or screen.y < -40.0 or screen.x > view.x + 40.0 or screen.y > view.y + 40.0:
			continue
		var kind := String(row["kind"])
		var tint: Color = row.get("tint", TINTS.get(kind, TINTS["move"]))
		_draw_glyph(_screen, screen, kind, tint)
		var gap := player.global_position.distance_to(row["at"])
		var text := "%s  %dm" % [LABELS.get(kind, "MOVE HERE"), int(round(gap))]
		var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
		_screen.draw_string(font, screen + Vector2(-wide * 0.5, 22.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(CREAM, 0.94))


func _draw_glyph(into: Control, at: Vector2, kind: String, tint: Color) -> void:
	into.draw_circle(at, 11.0, Color(UiKit.PLATE, 0.72))
	if kind == "hostile" or kind == "danger":
		var diamond := PackedVector2Array([at + Vector2(0, -8), at + Vector2(8, 0), at + Vector2(0, 8), at + Vector2(-8, 0)])
		into.draw_colored_polygon(diamond, tint)
	elif kind == "move":
		var chevron := PackedVector2Array([at + Vector2(0, -8), at + Vector2(7, 6), at + Vector2(0, 2), at + Vector2(-7, 6)])
		into.draw_colored_polygon(chevron, tint)
	elif kind == "vehicle":
		into.draw_rect(Rect2(at + Vector2(-8, -4), Vector2(16, 8)), tint)
		into.draw_circle(at + Vector2(-5, 5), 2.2, Color(UiKit.PLATE, 0.9))
		into.draw_circle(at + Vector2(5, 5), 2.2, Color(UiKit.PLATE, 0.9))
	else:
		into.draw_rect(Rect2(at + Vector2(-6, -6), Vector2(12, 12)), tint)


func _tint_for(kind: String, at: Vector3) -> Color:
	if kind != "loot":
		return TINTS.get(kind, TINTS["move"])
	var tree := get_tree()
	if tree == null:
		return TINTS["loot"]
	var best := TINTS["loot"]
	var nearest := LOOT_NEAR
	for node in tree.get_nodes_in_group("loot"):
		if not (node is Node3D):
			continue
		var gap := (node as Node3D).global_position.distance_to(at)
		if gap > nearest:
			continue
		var tier: Variant = node.get("rarity")
		if tier == null and node.has_meta("rarity"):
			tier = node.get_meta("rarity")
		if tier == null:
			continue
		nearest = gap
		best = node.tint() if node.has_method("tint") else Rarity.color_of(int(tier))
	return best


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

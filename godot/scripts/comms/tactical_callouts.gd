class_name TacticalCallouts
extends Node3D
## Quick-tap world pings and a hold-to-open tactical callout wheel.
##
## [/] tap drops a contextual ping at the crosshair: Enemy if a zombie or raider
## is under the aim, Loot if a container or wreck is, otherwise a waypoint.
## Hold [/] opens the six-slice wheel. [V] stays kick and camera, middle-click
## stays the existing live ping, and [`] stays the stealth decoy throw.
##
## Each callout leaves a 3D marker with a distance readout for ten seconds, plays
## a short radio click, and tells nearby online teammates. Solo and offline play
## keep the local marker and skip the send.

const Wheel := preload("res://scripts/comms/callout_wheel.gd")
const Sounds := preload("res://scripts/comms/callout_sounds.gd")

const CALL_KEY := KEY_SLASH
const HOLD := 0.28
const RANGE := 250.0
const LIFE := 10.0
const FADE := 1.2
const COOLDOWN_MS := 650
const HOSTILE_NEAR := 6.5
const LOOT_NEAR := 8.0
const SERVER_SLACK := 12.0
const KINDS: Array[String] = ["enemy", "loot", "regroup", "ammo", "quiet", "move", "danger"]
const LABELS := {
	"enemy": "ENEMY SPOTTED",
	"loot": "LOOT HERE",
	"regroup": "REGROUP",
	"ammo": "NEED AMMO",
	"quiet": "HOLD FIRE",
	"move": "MOVING HERE",
	"danger": "DANGER",
}
const TINTS := {
	"enemy": Color("FF3B3B"),
	"loot": Color("F7B317"),
	"regroup": Color("5CDB6A"),
	"ammo": Color("3FD6FF"),
	"quiet": Color("C9B8FF"),
	"move": Color("F4F7FA"),
	"danger": Color("FF2A2A"),
}
const CREAM := Color("FFF4D6")

var world: Node
var player: Node3D
var name_of: Callable
var frame_of: Callable
var listen_net := true

var wheel: Wheel
var last_kind := ""
var last_at := Vector3.ZERO

var _marks: Dictionary = {}  # id -> marker Node3D
var _next_ok_ms := 0
var _held := false
var _hold := 0.0
var _hold_fired := false
var _voice: AudioStreamPlayer
var _click: AudioStreamWAV
var _tone: AudioStreamWAV
var _overlay: CanvasLayer


func setup(host: Node, body: Node3D) -> void:
	world = host
	player = body
	name = "TacticalCallouts"


func _ready() -> void:
	_voice = AudioStreamPlayer.new()
	_voice.name = "CalloutVoice"
	_voice.bus = &"Effects" if AudioServer.get_bus_index("Effects") >= 0 else &"Master"
	_voice.volume_db = -9.0
	add_child(_voice)
	_click = Sounds.click()
	_tone = Sounds.tone()
	_overlay = CanvasLayer.new()
	_overlay.name = "CalloutOverlay"
	_overlay.layer = 8
	add_child(_overlay)
	wheel = Wheel.new()
	_overlay.add_child(wheel)


func _unhandled_input(event: InputEvent) -> void:
	if not _can_listen():
		_cancel_hold()
		return
	if event is InputEventKey and not event.echo and event.physical_keycode == CALL_KEY:
		if _bound_elsewhere(event):
			return
		if event.pressed:
			_held = true
			_hold = 0.0
			_hold_fired = false
		else:
			if _held and _hold_fired:
				_confirm_wheel()
			elif _held:
				quick_tap()
			_cancel_hold()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if _held:
		_hold += delta
		if not _hold_fired and _hold >= HOLD:
			_hold_fired = true
			if wheel:
				wheel.show_wheel()
	if wheel and wheel.open:
		wheel.tick()
	_tick_marks(delta)


func quick_tap() -> bool:
	if player == null or not is_instance_valid(player):
		return false
	if not _rate_ok():
		return false
	var hit := ray_from_camera()
	if hit.is_empty():
		return false
	var kind := classify(hit["position"], hit.get("collider"))
	return issue(kind, hit["position"])


func issue(kind: String, at: Vector3) -> bool:
	kind = clean_kind(kind)
	if kind == "" or not at.is_finite():
		return false
	if not _rate_ok():
		return false
	var who := _local_id()
	place_at(at, kind, who, _local_name(), true)
	_next_ok_ms = Time.get_ticks_msec() + COOLDOWN_MS
	last_kind = kind
	last_at = at
	_send(at, kind)
	return true


func pick_slice(kind: String) -> bool:
	var hit := ray_from_camera()
	var at := hit.get("position", player.global_position if player else Vector3.ZERO) as Vector3
	if hit.is_empty() and player:
		at = player.global_position + (-player.global_basis.z) * 8.0
	force_ready()
	return issue(kind, at)


func ray_from_camera() -> Dictionary:
	var cam := get_viewport().get_camera_3d() if get_viewport() else null
	if cam == null:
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
	if _is_hostile(collider) or _hostile_near(at):
		return "danger"
	if _is_loot(collider) or _loot_near(at):
		return "loot"
	return "move"


func place_at(at: Vector3, kind: String, who: int, title: String, hear: bool = false) -> Node3D:
	kind = clean_kind(kind)
	_drop(who)
	var tint: Color = TINTS.get(kind, TINTS["move"])
	var mark := _make_mark(kind, title, tint)
	add_child(mark)
	mark.global_position = at
	mark.set_meta("kind", kind)
	mark.set_meta("who", who)
	mark.set_meta("title", title)
	mark.set_meta("life", LIFE)
	mark.set_meta("shared", _to_shared(at))
	mark.set_meta("tint", tint)
	_marks[who] = mark
	if hear:
		_play(kind)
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


func wheel_open() -> bool:
	return wheel != null and wheel.open


static func clean_kind(kind: String) -> String:
	return kind if kind in KINDS else ""


static func clean_packet(data: Dictionary) -> Dictionary:
	var pos := WorldNet.vec3(data.get("p"))
	if not pos.is_finite() or pos.length() < 1.0:
		return {}
	var kind := clean_kind(String(data.get("k", "")))
	if kind == "":
		return {}
	var title := String(data.get("name", "")).strip_edges().substr(0, 16)
	if title == "":
		title = "Survivor"
	return {
		"id": int(data.get("id", 0)),
		"p": WorldNet.pack_vec3(pos),
		"k": kind,
		"name": title,
	}


static func pack_packet(at: Vector3, kind: String, who: int = 0, title: String = "You") -> Dictionary:
	return {
		"op": "ow_callout",
		"t": "ow_callout",
		"p": WorldNet.pack_vec3(at),
		"k": clean_kind(kind),
		"id": who,
		"name": title.substr(0, 16),
	}


## Dedicated-server gate: rate, range and a clean broadcast payload.
static func server_accept(rec: Dictionary, data: Dictionary, now_ms: int, body_at: Vector3) -> Dictionary:
	if rec.get("downed", false):
		return {}
	var clean := clean_packet(data)
	if clean.is_empty():
		return {}
	if now_ms < int(rec.get("callout_ok", 0)):
		return {}
	var at := WorldNet.vec3(clean["p"])
	if at.distance_to(body_at) > RANGE + SERVER_SLACK:
		return {}
	rec["callout_ok"] = now_ms + COOLDOWN_MS
	rec["callout"] = clean
	clean["id"] = int(rec.get("id", 0))
	clean["name"] = String(rec.get("name", clean["name"])).substr(0, 16)
	clean["op"] = "ow_callout"
	clean["t"] = "ow_callout"
	return clean


func _confirm_wheel() -> void:
	if wheel == null:
		return
	var kind := wheel.chosen()
	wheel.hide_wheel()
	if kind == "":
		return
	force_ready()
	pick_slice(kind)


func _cancel_hold() -> void:
	_held = false
	_hold = 0.0
	_hold_fired = false
	if wheel and wheel.open:
		wheel.hide_wheel()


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
	for child in mark.get_children():
		if child is MeshInstance3D:
			var mesh := child as MeshInstance3D
			var paint := mesh.material_override as StandardMaterial3D
			if paint:
				var alpha := 0.92 if mesh.name in ["Ring", "Glyph"] else 0.5
				paint.albedo_color = Color(tint, alpha * fade)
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
	mark.name = "Callout_%s" % title
	var ring := MeshInstance3D.new()
	ring.name = "Ring"
	var torus := TorusMesh.new()
	torus.inner_radius = 0.34
	torus.outer_radius = 0.5
	torus.rings = 16
	torus.ring_segments = 10
	ring.mesh = torus
	ring.material_override = _glow(Color(tint, 0.92))
	ring.position = Vector3(0.0, 0.04, 0.0)
	mark.add_child(ring)
	var beam := MeshInstance3D.new()
	beam.name = "Beam"
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.026
	cyl.bottom_radius = 0.04
	cyl.height = 4.2
	cyl.radial_segments = 10
	beam.mesh = cyl
	beam.material_override = _glow(Color(tint, 0.5))
	beam.position = Vector3(0.0, 2.1, 0.0)
	mark.add_child(beam)
	var glyph := MeshInstance3D.new()
	glyph.name = "Glyph"
	glyph.mesh = _glyph_mesh(kind)
	glyph.material_override = _glow(Color(tint, 0.95))
	glyph.position = Vector3(0.0, 3.35, 0.0)
	if kind in ["enemy", "danger", "quiet"]:
		glyph.rotation_degrees = Vector3(0.0, 45.0, 0.0)
	mark.add_child(glyph)
	var pill := Label3D.new()
	pill.name = "Pill"
	pill.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	pill.font_size = 40
	pill.pixel_size = 0.0042
	pill.modulate = CREAM
	pill.outline_size = 10
	pill.outline_modulate = Color(0.08, 0.09, 0.11, 0.92)
	pill.no_depth_test = true
	pill.position = Vector3(0.0, 4.55, 0.0)
	pill.text = _pill_text(title, kind, 0.0)
	mark.add_child(pill)
	return mark


func _glyph_mesh(kind: String) -> Mesh:
	if kind == "move" or kind == "regroup":
		var prism := PrismMesh.new()
		prism.size = Vector3(0.4, 0.16, 0.52)
		return prism
	if kind == "loot" or kind == "ammo":
		var box := BoxMesh.new()
		box.size = Vector3(0.32, 0.32, 0.32)
		return box
	var diamond := BoxMesh.new()
	diamond.size = Vector3(0.3, 0.3, 0.3)
	return diamond


func _pill_text(title: String, kind: String, metres: float) -> String:
	var who := title.strip_edges()
	if who == "":
		who = "YOU"
	return "%s   %s   %dm" % [who.to_upper(), LABELS.get(kind, "MOVING HERE"), int(round(metres))]


func _glow(tint: Color) -> StandardMaterial3D:
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.albedo_color = tint
	paint.emission_enabled = true
	paint.emission = Color(tint.r, tint.g, tint.b)
	paint.emission_energy_multiplier = 1.7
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
	if not listen_net or not Net.is_online():
		return
	Net.send({
		"op": "ow_callout",
		"t": "ow_callout",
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


func _bound_elsewhere(event: InputEvent) -> bool:
	if event is InputEventKey and (event.ctrl_pressed or event.alt_pressed or event.meta_pressed):
		return true
	for action in InputMap.get_actions():
		if not String(action).begins_with("ui_") and event.is_action(action):
			return true
	return false


func _is_hostile(collider: Variant) -> bool:
	return _in_group(collider, "zombies") or _named_like(collider, ["zombie", "raider", "infected"])


func _is_loot(collider: Variant) -> bool:
	return _in_group(collider, "loot") or _named_like(collider, ["crate", "loot", "stash", "wreck", "container", "locker", "toolbox", "dumpster"])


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


func _hostile_near(at: Vector3) -> bool:
	return _group_near("zombies", at, HOSTILE_NEAR)


func _loot_near(at: Vector3) -> bool:
	if _group_near("loot", at, LOOT_NEAR):
		return true
	if world == null:
		return false
	var loot = world.get("loot")
	if loot and loot.get("crates") is Array:
		for crate in loot.crates:
			if crate is Node3D and (crate as Node3D).global_position.distance_to(at) <= LOOT_NEAR:
				return true
	return false


func _group_near(group: String, at: Vector3, reach: float) -> bool:
	var tree := get_tree()
	if tree == null:
		return false
	for node in tree.get_nodes_in_group(group):
		if node is Node3D and (node as Node3D).global_position.distance_to(at) <= reach:
			if node.get("dead") == true:
				continue
			return true
	return false


func _play(kind: String) -> void:
	if _voice == null:
		return
	if DisplayServer.get_name() == "headless" or OS.has_feature("dedicated_server"):
		return
	_voice.stream = _tone if kind in ["enemy", "danger", "quiet"] else _click
	_voice.play()

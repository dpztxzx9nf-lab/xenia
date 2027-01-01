extends Node
## Frame rate on the highway without a horde, with one far off, and with a full one close by.
## It needs a real graphics card and a window. Give it saves of its own.
##
##   godot --path godot --resolution 1920x1080 res://tools/qa_hordes_fps.tscn -- --no-signin

const Hordes := preload("res://scripts/world_gen/hordes/hordes.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const LOOK := 6.0  # Seconds for each.

var p: Node3D
var slot := -1


func _ready() -> void:
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await ticks(60)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	print("graphics: ", RenderingServer.get_video_adapter_name(), " at ", get_viewport().get_visible_rect().size)
	for index in p._packs.size():
		p._send_to_sleep(index)
		if not p._packs[index].get("horde", false):
			p._packs[index]["rest"] = 1e9
	for each: int in p.hordes.bands.keys():
		p.hordes.end(each)
	var roads := Places.field().roads
	var road := roads.line(&"bay_highway")
	var from: int = road["first"] + 180
	p.player.global_position = p._open_ground(roads.point(from) + Vector3(14, 0, 0))
	p.player.velocity = Vector3.ZERO
	p.zone.terrain.flush()
	p.zone.pois.flush()
	await ticks(300)
	_face(roads.point(from + 10))
	await _measure("no horde")
	slot = p.hordes.start(roads.point(from + 30), Hordes.MOST, {"road": roads.lines.find(road), "i": from + 30, "dir": -1})
	_face(p.hordes.row(slot)["at"])
	await ticks(60)
	await _measure("%d of them 240 m off" % Hordes.MOST)
	p.hordes.end(slot)
	slot = p.hordes.start(roads.point(from + 13), Hordes.MOST, {"road": roads.lines.find(road), "i": from + 13, "dir": -1})
	for i in 1800:
		await ticks(1)
		if p.hordes._members(p.hordes.first + slot).size() >= Hordes.BODIES and _gap() < 45.0:
			break
	_face(p.hordes.row(slot)["at"])
	await _measure("%d of them, the first ones real, %d m off" % [Hordes.MOST, _gap()])
	for i in 60 * 12:
		await ticks(1)
		if _gap() < 18.0:
			break
	_face(p.hordes.row(slot)["at"])
	await _measure("the same %d m off" % _gap())
	p.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	print("HORDES-FPS done")
	get_tree().quit()


func _gap() -> float:
	return p.player.global_position.distance_to(p.zone.to_global(p.hordes.row(slot)["at"]))


func _face(spot: Vector3) -> void:
	var way: Vector3 = p.zone.to_global(spot) - p.player.global_position
	p.player.camera_rig.yaw = atan2(-way.x, -way.z)
	p.player.look_yaw = p.player.camera_rig.yaw


func ticks(count: int) -> void:
	for i in count:
		p.player.health = 100.0
		p.player.set_meta(&"exposure", 0.0)
		await get_tree().physics_frame


func _measure(what: String) -> void:
	await ticks(60)
	var times: Array[float] = []
	var last := Time.get_ticks_usec()
	var ends := last + int(LOOK * 1e6)
	while last < ends:
		await get_tree().process_frame
		p.player.health = 100.0
		p.player.set_meta(&"exposure", 0.0)
		var now := Time.get_ticks_usec()
		times.append((now - last) / 1000.0)
		last = now
	times.sort()
	var sum: float = times.reduce(func(all: float, each: float) -> float: return all + each, 0.0)
	# The horde's middle says little: by then its first ones may stand right before the player.
	var gaps: Array = p._zombies.values().map(func(each: Node3D) -> float: return each.global_position.distance_to(p.player.global_position))
	print("%s: %d fps, slowest hundredth %.1f ms, longest %.1f ms, %d zombies up, the nearest %.0f m off" % [what, times.size() * 1000.0 / sum, times[times.size() * 99 / 100], times[-1], p._zombies.size(), gaps.min() if gaps else 0.0])

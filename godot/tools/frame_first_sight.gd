extends Node
## How long the picture is held when a paint is drawn for the first time in play. Each of those that are
## listed for loading comes before the eyes here, one after the other, then a crash and a deer. With
## `--unprepared` nothing of the list is drawn while loading, which is how it was before. For a real
## graphics card, each time with a user folder that is empty, or the engine has the shaders on disk:
##   godot --path . res://tools/frame_first_sight.tscn -- --no-signin [--unprepared]

const Watch := preload("res://scripts/paint_watch.gd")
const Warmup := preload("res://scripts/zombie_warmup.gd")
const Later := preload("res://scripts/later_paints.gd")
const Crash := preload("res://scripts/world_gen/supply_drops/crash_wreck.gd")
const FRAMES := 8  # Frames that a thing is given.

var p: Node3D
var _all := 0.0
var _worst := 0.0


func _ready() -> void:
	var began := Time.get_ticks_msec()
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await _wait(12)
	print("FIRST open after %.1f s on %s" % [(Time.get_ticks_msec() - began) / 1000.0, RenderingServer.get_video_adapter_name()])
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	await _wait(900)
	await _see("nothing", func() -> void: pass)
	for row: Array in Later.PAINTS:
		await _speck(Warmup.paint_of(row[1]), row[0], str(row))
	for words in Warmup.all_words():
		await _speck(words, false, str(words))
	var eye: Vector3 = p.zone.to_local(p.player.global_position)
	var ahead: Vector3 = (p.zone.global_basis.inverse() * -p.player.camera_rig.camera.global_basis.z).slide(Vector3.UP).normalized()
	await _see("a crash", func() -> void:
		var wreck := Crash.new()
		wreck.position = eye + ahead * 25.0
		p.zone.add_child(wreck)
		wreck.build(func(_spot: Vector3) -> float: return 0.0, Vector3.ZERO))
	await _see("a deer", func() -> void: p.get_node("Wildlife").add_deer(eye + ahead * 12.0))
	print("FIRST all together %.0f ms, the longest frame %.0f ms" % [_all, _worst])
	get_tree().quit()


func _speck(coat: Variant, crowd: bool, named: String) -> void:
	await _see(named, func() -> void:
		var bit := Watch.speck(coat, crowd)
		bit.position.z = -Watch.AHEAD
		get_viewport().get_camera_3d().add_child(bit))


func _see(what: String, show: Callable) -> void:
	await _wait(10)
	show.call()
	var longest := 0.0
	for i in FRAMES:
		var before := Time.get_ticks_usec()
		await get_tree().process_frame
		longest = maxf(longest, (Time.get_ticks_usec() - before) / 1000.0)
	_all += longest
	_worst = maxf(_worst, longest)
	print("FIRST %6.1f ms  %s" % [longest, what])


func _wait(frames: int) -> void:
	for i in frames:
		await get_tree().process_frame

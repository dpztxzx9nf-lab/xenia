extends "res://tools/qa_open_world.gd"
## Checks that whatever first turns up in the middle of play wears paints that were drawn while the
## world opened. A paint that was not holds the picture for a tenth to half a second on Windows.
## Needs no display: godot --headless --path . --fixed-fps 60 res://tools/qa_first_sight.tscn -- --no-signin

const Watch := preload("res://scripts/paint_watch.gd")
const Warmup := preload("res://scripts/zombie_warmup.gd")
const Crash := preload("res://scripts/world_gen/supply_drops/crash_wreck.gd")
const Raider := preload("res://scripts/raiders/raider_npc.gd")
const Tag := preload("res://scripts/hud/world_tag.gd")

var _watch: Watch


func _ready() -> void:
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await frames(30)
	for node in p.find_children("*", "Node", true, false):
		if node is Watch:
			_watch = node
	ok("somebody watches for new paints", _watch != null)
	var wreck := Crash.new()
	p.zone.add_child(wreck)
	wreck.build(func(_spot: Vector3) -> float: return 0.0, Vector3.ZERO)
	known("a crash", wreck)
	var life: Node = p.get_node("Wildlife")
	var at: Vector3 = p.zone.to_local(p.player.global_position) + Vector3(6, 0, 0)
	known("a deer", life.add_deer(at))
	known("a buck", life.add_deer(at, true))
	known("a wolf", life.add_wolf(at))
	known("a bear", life.add_bear(at))
	known("an infected dog", life.add_infected(at, true))
	var stand := Node3D.new()
	p.zone.add_child(stand)
	Tag.over(stand, "Name", Vector3.ZERO)
	known("a name", stand)
	# Each way to set words up that is noted for loading comes back the same from a speck of it.
	for words in Warmup._all_words():
		var letter := Watch.speck(words, false)
		ok("words are drawn as they are noted", Watch.paints(letter) == [words], words)
		letter.free()
	print("DONE fails=", fails)
	get_tree().quit(1 if fails else 0)


func frames(many: int) -> void:
	for i in many:
		await get_tree().process_frame


func known(what: String, thing: Node) -> void:
	var fresh := []
	for piece in thing.find_children("*", "GeometryInstance3D", true, false):
		for coat: Variant in Watch.paints(piece):
			var key := [piece is MultiMeshInstance3D] + Watch.kind(coat)
			if key.size() > 1 and not _watch._known.has(key):
				fresh.append("%s %s" % [piece.name, coat.shader.resource_path if coat is ShaderMaterial else str(key)])
	ok("every paint of %s was drawn while loading" % what, fresh.is_empty(), fresh)

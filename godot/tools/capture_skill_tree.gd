extends Node
## Pictures of the skill tree's screen over the live world.
## godot --fixed-fps 60 --path godot res://tools/capture_skill_tree.tscn -- --no-signin --shots=<folder>

const SAVE := "user://capture_skill_tree.json"

var shots := "user://"


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shots="):
			shots = arg.trim_prefix("--shots=")
	RenderingServer.render_loop_enabled = false  # Only what is kept gets drawn. Needs --fixed-fps.
	SkillTrees.save_override = SAVE
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	var p: Node = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await _wait(6.0)
	var skills: SkillTrees = p.skill_trees
	await _shot(p, "new", "")
	_some(skills)
	await _shot(p, "some", "")
	await _shot(p, "capstone", "silent_kill")
	await _shot(p, "path", "@gunsmith")
	p.skill_panel._told.clear()
	p.skill_panel._on_learned("night_owl")
	await _wait(1.0)
	await _save("toast")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	get_tree().quit()


func _some(skills: SkillTrees) -> void:
	var far := {"shooting": 760.0, "bench": 180.0, "mechanic": 340.0, "searching": 300.0, "hunting": 60.0, "stealth": 560.0, "running": 430.0, "brawling": 245.0, "survival": 130.0}
	var sides := {"shooting": "iron_grip", "mechanic": "nest_optics", "stealth": "night_owl", "running": "long_legs"}
	skills.teach("sure_feet")
	skills.teach("one_breath")
	for id: String in far:
		skills.practice[id] = far[id]
		skills._grow(id)
		if sides.has(id):
			skills.pick(sides[id])
	skills.practice["running"] = 430.0
	skills._grow("running")


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _shot(p: Node, title: String, on: String) -> void:
	p.skill_panel.show_skills()
	if on != "":
		p.skill_panel._spots[on].grab_focus()
	await _wait(1.5)
	await _save(title)
	p.skill_panel.close()


func _save(title: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i in 4:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(shots.path_join(title + ".png"))
	RenderingServer.render_loop_enabled = false

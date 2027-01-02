extends Node
## Stills of the clan roster, the pause menu, and the live world with a clan.
## godot --path godot --resolution 1600x900 res://tools/capture_clans.tscn -- --no-signin --out=<folder>

const Save := preload("res://scripts/clans/clan_save.gd")
const ClanPass := preload("res://scripts/coop/clan_pass.gd")

var p: Node3D
var out := "user://"


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(out)
	RenderingServer.render_loop_enabled = false
	Career.use_qa_account("capture_clans")
	Save.path = "user://capture_clans.json"
	ClanPass.path = "user://capture_clans_pass.json"
	Save.wipe()
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await _wait(18)
	if is_instance_valid(p.first_steps):
		p.first_steps.queue_free()
	p.trading.hardware = 36
	p.trading.scrap = 80
	p.clans.create("WOLF", "Night Watch")
	await _wait(6)
	p.clans.say("Meet at the core")
	await _shot("clan_world")
	if p.get("hud") and p.hud.get("pause"):
		p.hud.pause.open()
		await _wait(4)
		await _shot("clan_pause")
		p.hud.pause.resume()
		await _wait(2)
	p.clans.open_roster()
	await _wait(4)
	await _shot("clan_roster")
	p.clans.ui.close()
	p.queue_free()
	await _wait(2)
	Save.wipe()
	get_tree().quit()


func _shot(name: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i in 6:
		await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var path := out.path_join("%s.png" % name)
	image.save_png(path)
	print("SHOT ", path)
	RenderingServer.render_loop_enabled = false


func _wait(frames: int) -> void:
	for i in frames:
		await get_tree().physics_frame

extends Node
## The same places in every season.
## xvfb-run godot --path godot --resolution 1280x720 res://tools/capture_seasons.tscn -- --no-signin --out=<folder>
##   [--blizzard]  in the storm of the season
##   [--after]  a few minutes after that storm
##   [--breath]  from in front of the player as they breathe out
##   [--only=town,pine] [--years=0.4,1.4,2.4,3.4] [--hour=11] [--chill=0.7]

const Places := preload("res://scripts/world_gen/live_places.gd")
## Beside which place, from where and towards what, in metres from its middle.
const SHOTS := {
	"town": [&"main_street", Vector2(-16, 24), Vector2(-14, -40)],
	"street": [&"main_street", Vector2(0, 60), Vector2(0, -40)],
	"suburb": [&"maple_heights", Vector2(60, 60), Vector2(60, -40)],
	"farm": [&"millbrook", Vector2(60, -10), Vector2(120, -80)],
	"wood": [&"camp", Vector2(-230, 160), Vector2(-330, -40)],
	"lodge": [&"timber_lodge", Vector2(50, 70), Vector2(0, 0)],
	"desert": [&"airfield", Vector2(60, 60), Vector2(0, -80)],
	"harbor": [&"kelp_bay_port", Vector2(-60, -60), Vector2(0, 60)],
	"cove": [&"gull_cove", Vector2(2, -100), Vector2(0, 60)],
}

var p: Node3D
var out := "user://"
var only := PackedStringArray()
var years := PackedStringArray(["0.4", "1.4", "2.4", "3.4"])
var hour := 11.0
var chill := 0.0
var storm := false
var breath := false
var blizzard := false
var after := false
var _yaw := 0.0


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		var part := arg.split("=")
		match part[0]:
			"--out": out = part[1]
			"--only": only = part[1].split(",")
			"--years": years = part[1].split(",")
			"--hour": hour = float(part[1])
			"--chill": chill = float(part[1])
			"--storm": storm = true
			"--breath": breath = true
			"--blizzard": blizzard = true
			"--after": after = true
	RenderingServer.render_loop_enabled = false
	Career.use_qa_account("capture_seasons")
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await _wait(12)
	for i in p._packs.size():
		p._send_to_sleep(i)
		p._packs[i]["rest"] = 1e9
	if is_instance_valid(p.first_steps):
		p.first_steps.queue_free()
	for shot: String in SHOTS:
		if not only.is_empty() and shot not in only:
			continue
		var pad: Dictionary = p.zone.field.poi(SHOTS[shot][0])
		var from: Vector2 = Vector2(pad["x"], pad["z"]) + SHOTS[shot][1]
		var way: Vector2 = SHOTS[shot][2] - SHOTS[shot][1]
		_yaw = atan2(-way.x, -way.y)
		p.player.global_position = p.zone.to_global(Vector3(from.x, Places.height_at(from.x, from.y) + 0.3, from.y))
		p.player.velocity = Vector3.ZERO
		p.zone.terrain.flush()
		p.zone.pois.flush()
		await _wait(60, 20)
		for year in years:
			Climate.hold(float(year))
			p.zone.atmosphere.time_of_day = hour
			p.zone.atmosphere.climate.force_state(WorldWeather.State.THUNDERSTORM if blizzard else WorldWeather.State.LIGHT_RAIN if storm else WorldWeather.State.CLEAR, 0.0)
			if blizzard or after:
				p.zone.atmosphere._spell_seconds = (6.9 if blizzard else 7.4) * WorldWeather.SLOT
			p.zone.atmosphere.snap()
			p.survival.body.chill = chill
			await _wait(90 if storm or blizzard else 20)
			if breath:
				await _breathe_out()
			RenderingServer.render_loop_enabled = true
			for i in 4:
				await RenderingServer.frame_post_draw
			var name := "%s-%s%s" % [shot, year, "-blizzard" if blizzard else "-after" if after else "-storm" if storm else ""]
			get_viewport().get_texture().get_image().save_jpg(out.path_join("%s.jpg" % name), 0.9)
			RenderingServer.render_loop_enabled = false
			get_tree().paused = false
			print("WROTE ", name, "  ", Climate.words(p.survival.air_here()), "  ", p.zone.ground_kind(p.player.global_position))
	get_tree().quit()


func _breathe_out() -> void:
	var rig: Node3D = p.player.camera_rig
	var puffs: CPUParticles3D = p.survival.get_node(^"Breath")
	RenderingServer.render_loop_enabled = true  # Particles only reach the picture in frames that are drawn.
	puffs._wait = 0.0
	await _wait(22)
	get_tree().paused = true
	var eye: Camera3D = rig.camera
	var body: Node3D = p.player.humanoid
	var mouth: Vector3 = body.head_position()
	eye.top_level = true
	eye.fov = 40.0
	eye.look_at_from_position(mouth - body.global_basis.z * 1.5 + body.global_basis.x * 1.1, mouth, Vector3.UP)
	eye.reset_physics_interpolation()
	print("BREATH cold ", puffs._cold, " emitting ", puffs.emitting, " at ", puffs.global_position - mouth)


func _wait(frames: int, pause := 0) -> void:
	for i in frames:
		p.player.health = 100.0
		p.player.look_yaw = _yaw
		p.player.camera_rig.yaw = _yaw
		p.player.camera_rig.pitch = -0.12
		await get_tree().physics_frame
		if pause:
			OS.delay_msec(pause)

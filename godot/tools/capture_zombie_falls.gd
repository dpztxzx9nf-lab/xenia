extends Node3D
## Film strips of zombies that are hit, catch themselves, go down and get up again:
## xvfb-run godot --path godot --fixed-fps 60 res://tools/capture_zombie_falls.tscn -- --out=DIR [--only=shotgun,leg,...]

const Zombie := preload("res://scripts/zombie.gd")
const WIDE := 300
const TALL := 300

var out := "/tmp/shots"
var only := PackedStringArray()
var eye := Camera3D.new()
var seat: Node3D  # Whose eyes it is seen with, if anybody's.
var _next := 40


func _ready() -> void:
	for word in OS.get_cmdline_user_args():
		if word.begins_with("--out="):
			out = word.trim_prefix("--out=")
		if word.begins_with("--only="):
			only = word.trim_prefix("--only=").split(",")
	get_window().size = Vector2i(WIDE, TALL)
	get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var ground := StaticBody3D.new()
	var hull := CollisionShape3D.new()
	hull.shape = WorldBoundaryShape3D.new()
	ground.add_child(hull)
	var sheet := MeshInstance3D.new()
	sheet.mesh = PlaneMesh.new()
	(sheet.mesh as PlaneMesh).size = Vector2(60, 60)
	sheet.material_override = Boot.matte(Color("7E7A70"))
	ground.add_child(sheet)
	add_child(ground)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.9, 0.7, 0)
	sun.shadow_enabled = true
	add_child(sun)
	var air := WorldEnvironment.new()
	air.environment = Environment.new()
	air.environment.background_mode = Environment.BG_COLOR
	air.environment.background_color = Color("9AA5AD")
	air.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	air.environment.ambient_light_color = Color("C9D2D8")
	air.environment.ambient_light_energy = 0.8
	add_child(air)
	eye.fov = 40
	add_child(eye)
	eye.current = true
	await _run()
	get_tree().quit()


func zombie(at: Vector3, kind := 0, nature := 0) -> CharacterBody3D:
	_next += 1
	var one := CharacterBody3D.new()
	one.set_script(Zombie)
	one.arena_id = _next
	one.kind = kind
	one.born_as = nature
	one.position = at
	one.rotation.y = PI  # Looks along +Z, to where the shots come from.
	add_child(one)
	one.health = 30.0
	one.full_health = 30.0
	return one


func hit(one: CharacterBody3D, gun: String, amount: float, bone: String, zone: int) -> void:
	var at: Vector3 = one.humanoid._dst.global_transform * one.humanoid._dst.get_bone_global_pose(one.humanoid._dst.find_bone(bone)).origin
	one.hit_by = gun
	one.hit_from = Vector3(0, 0, 9)
	one.hit_at = one.humanoid.intersect_skin(at + Vector3(0, 0, 6), at + Vector3(0, 0, -1)).get("position", at)
	one.take_hit(amount, zone)


## A row of pictures, one in every so many frames.
func strip(title: String, of: CharacterBody3D, count: int, every: int, each := Callable()) -> void:
	var sheet := Image.create(WIDE * 8, TALL * ceili(count / 8.0), false, Image.FORMAT_RGB8)
	for i in count:
		for n in every:
			if each.is_valid():
				each.call(i * every + n)
			await get_tree().physics_frame
			await get_tree().process_frame
		var mid: Vector3 = of.humanoid.hips_position() if is_instance_valid(of) else Vector3.ZERO
		eye.look_at_from_position(Vector3(mid.x + 3.6, 1.5, mid.z + 1.6), Vector3(mid.x, 0.75, mid.z))
		if seat:
			eye.look_at_from_position(seat.position + Vector3(0, 1.62, 0), of.position + Vector3(0, 1.25 if not of.crawling else 0.2, 0))
		eye.fov = 75.0 if seat else 40.0
		RenderingServer.render_loop_enabled = true
		await RenderingServer.frame_post_draw
		var shot := get_viewport().get_texture().get_image()
		shot.convert(Image.FORMAT_RGB8)
		sheet.blit_rect(shot, Rect2i(0, 0, WIDE, TALL), Vector2i(i % 8 * WIDE, i / 8 * TALL))
		RenderingServer.render_loop_enabled = false
	sheet.save_jpg("%s/%s.jpg" % [out, title], 0.9)
	print("SHOT ", title, "  steps ", of.balance.steps, " felled ", of.humanoid.felled)


func _wants(title: String) -> bool:
	return only.is_empty() or title in only


func _fresh(kind := 0, nature := 0) -> CharacterBody3D:
	for child in get_children():
		if child is Zombie:
			child.queue_free()
	var one := zombie(Vector3.ZERO, kind, nature)
	for i in 40:
		await get_tree().physics_frame
		await get_tree().process_frame
	return one


func _run() -> void:
	seed(5)
	if _wants("rifle"):
		var one := await _fresh()
		await strip("rifle", one, 16, 4, func(i: int) -> void:
			if i in [0, 8]:
				hit(one, "ak", 1.05, "spine_03", 0))
	if _wants("shotgun"):
		var one := await _fresh()
		await strip("shotgun", one, 32, 6, func(i: int) -> void:
			if i == 0:
				hit(one, "mossberg", 4.2, "spine_03", 0))
	if _wants("leg"):
		var one := await _fresh(1, 1)
		one.home_range = 100.0
		one.velocity = Vector3(0, 0, 4.9)
		var prey := Node3D.new()
		add_child(prey)
		prey.position = Vector3(0, 0, 40)
		one.player = prey
		one.arena_speed = 4.9
		for i in 50:
			await get_tree().physics_frame
			await get_tree().process_frame
		await strip("leg", one, 32, 5, func(i: int) -> void:
			if i == 2:
				hit(one, "ak", 1.05, "calf_l", 2))
	if _wants("row"):
		var one := await _fresh()
		for k in 3:
			zombie(Vector3(0.25 * (k % 2), 0, -0.75 * (k + 1)))
		await strip("row", one, 24, 5, func(i: int) -> void:
			if i == 20:
				one.health = 1.0
				hit(one, "mossberg", 4.2, "spine_03", 0))
	for eyes: bool in [false, true]:
		for low: bool in [false, true]:
			var title := ("grabs_ankle" if low else "grab") + ("_seen" if eyes else "")
			if not _wants(title):
				continue
			var was := Zombie.GRABS
			Zombie.GRABS = 100.0
			var one := await _fresh(0, 2)
			var prey := Node3D.new()
			var body := MeshInstance3D.new()
			body.mesh = CapsuleMesh.new()
			(body.mesh as CapsuleMesh).radius = 0.2
			(body.mesh as CapsuleMesh).height = 1.75
			body.position.y = 0.875
			body.visible = not eyes
			prey.add_child(body)
			add_child(prey)
			prey.position = Vector3(0, 0, 1.4)
			if low:
				one.set_crawling()
				for i in 80:
					await get_tree().physics_frame
					await get_tree().process_frame
			one.player = prey
			one.arena_speed = 2.0
			if eyes:
				seat = prey
				RenderingServer.global_shader_parameter_set(&"near_fade", 0.35)
			await strip(title, one, 24, 8, func(i: int) -> void:
				if i > 100:
					prey.position.z += 1.6 / 60.0)
			seat = null
			RenderingServer.global_shader_parameter_set(&"near_fade", 1.0)
			Zombie.GRABS = was
			prey.queue_free()
	if _wants("pile"):
		# Six come through a gap one after the other, and are shot on the same spot.
		var prey := Node3D.new()
		add_child(prey)
		prey.position = Vector3(0, 0, 40)
		var mark := await _fresh()
		mark.process_mode = Node.PROCESS_MODE_DISABLED
		mark.visible = false
		mark.remove_from_group("zombies")
		mark.position = Vector3(0, 0, 0.3)
		var all: Array = []
		for k in 7:
			var one := zombie(Vector3(0.12 * (k % 3 - 1), 0, -1.5 - 1.3 * k))
			one.player = prey
			one.arena_speed = 1.9
			all.append(one)
		await strip("pile", mark, 40, 12, func(_i: int) -> void:
			for k in 5:
				if not all[k].dead and all[k].position.z > 0.0:
					all[k].health = 0.5
					hit(all[k], "ak", 2.1, "Head", 1))

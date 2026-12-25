extends Node3D
## Material classification, caliber penetration, ricochet on reinforced steel, and pooled
## impact bursts under rapid fire.
## godot --headless --path godot res://tools/qa_bullet_penetration.tscn -- --no-signin

const Solver := preload("res://scripts/ballistics/penetration_solver.gd")
const Materials := preload("res://scripts/ballistics/material_classifier.gd")
const Fx := preload("res://scripts/ballistics/impact_fx.gd")
const Audio := preload("res://scripts/ballistics/impact_audio.gd")
const Manager := preload("res://scripts/ballistics/ballistics_manager.gd")

var fails := 0
var ballistics: Manager
var camera: Camera3D


func ok(what: String, good: bool, note: Variant = "") -> void:
	fails += 0 if good else 1
	print("%s  %s  %s" % ["PASS" if good else "FAIL", what, note])


func ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame
		await get_tree().process_frame


func _ready() -> void:
	Engine.max_fps = 0
	_camera()
	ballistics = Manager.install(self, self)
	await ticks(4)
	_check_materials()
	await _check_rifle_wallbang()
	await _check_pistol_limits()
	await _check_steel()
	await _check_fx_pool()
	_check_audio()
	print("%s  qa_bullet_penetration fails=%d" % ["PASS" if fails == 0 else "FAIL", fails])
	get_tree().quit(mini(fails, 1))


func _camera() -> void:
	camera = Camera3D.new()
	camera.current = true
	camera.position = Vector3(0, 1.6, 4)
	add_child(camera)


func _check_materials() -> void:
	var wanted: Array[String] = ["GLASS", "WOOD", "DRYWALL", "SHEET_METAL", "CONCRETE", "REINFORCED_STEEL", "DIRT", "FLESH"]
	for name in wanted:
		var body := StaticBody3D.new()
		body.set_meta(&"surface_material", name)
		add_child(body)
		var got := Materials.name_of(Materials.read(body, Vector3.FORWARD))
		ok("MaterialClassifier resolves %s" % name, got == name, got)
		body.queue_free()
	var pane := StaticBody3D.new()
	pane.add_to_group(&"glass_panes")
	pane.set_meta(&"surface", "metal")
	add_child(pane)
	ok("glass pane group beats old metal tag", Materials.read(pane) == Materials.Surface.GLASS)
	pane.queue_free()
	var named := StaticBody3D.new()
	named.name = "OakPlankFence"
	add_child(named)
	ok("a wood name infers WOOD", Materials.read(named, Vector3.RIGHT) == Materials.Surface.WOOD)
	named.queue_free()
	var steel := StaticBody3D.new()
	steel.name = "ReinforcedVaultDoor"
	add_child(steel)
	ok("reinforced in the name is REINFORCED_STEEL", Materials.read(steel, Vector3.RIGHT) == Materials.Surface.REINFORCED_STEEL)
	steel.queue_free()
	ok("eight surface names stay distinct", Materials.NAMES.size() == 8)


func _check_rifle_wallbang() -> void:
	await _wallbang("glass rifle", "GLASS", 0.06, Solver.Caliber.ASSAULT_RIFLE, true)
	await _wallbang("thin wood rifle", "WOOD", 0.08, Solver.Caliber.ASSAULT_RIFLE, true)
	await _wallbang("sheet metal rifle", "SHEET_METAL", 0.04, Solver.Caliber.ASSAULT_RIFLE, true)
	await _wallbang("glass sniper", "GLASS", 0.06, Solver.Caliber.SNIPER_HIGH_CAL, true)
	await _wallbang("thin wood sniper", "WOOD", 0.08, Solver.Caliber.SNIPER_HIGH_CAL, true)
	await _wallbang("sheet metal sniper", "SHEET_METAL", 0.04, Solver.Caliber.SNIPER_HIGH_CAL, true)


func _check_pistol_limits() -> void:
	await _wallbang("glass pistol", "GLASS", 0.06, Solver.Caliber.PISTOL_SMG, true)
	await _wallbang("thin wood pistol", "WOOD", 0.08, Solver.Caliber.PISTOL_SMG, true)
	await _wallbang("thick sheet pistol", "SHEET_METAL", 0.12, Solver.Caliber.PISTOL_SMG, false)
	await _wallbang("concrete pistol", "CONCRETE", 0.40, Solver.Caliber.PISTOL_SMG, false)
	await _wallbang("thick sheet smg", "SHEET_METAL", 0.12, Solver.Caliber.PISTOL_SMG, false)


func _check_steel() -> void:
	for caliber in [Solver.Caliber.PISTOL_SMG, Solver.Caliber.SHOTGUN_PELLET, Solver.Caliber.ASSAULT_RIFLE, Solver.Caliber.SNIPER_HIGH_CAL]:
		var shot: Dictionary = await _shoot_cover("REINFORCED_STEEL", 0.20, caliber)
		ok("%s stops on reinforced steel" % Solver.CALIBER_NAMES[caliber], not bool(shot["trace"]["penetrated"]) and bool(shot["trace"]["ricochet"]), shot["trace"])
		ok("%s does not reach the target through steel" % Solver.CALIBER_NAMES[caliber], shot["hit_target"] == false)


func _check_fx_pool() -> void:
	var fx: Fx = ballistics.fx
	ok("spark glow sits above the AgX floor", fx.spark_glow() > 1.2, fx.spark_glow())
	var before := fx.spawned
	for i in 80:
		fx.burst(self, Vector3(0, 1.2, 0), Vector3.BACK, i % 8, Vector3.FORWARD, i % 8 == Materials.Surface.REINFORCED_STEEL)
	await ticks(2)
	ok("pooled impact FX spawned", fx.spawned > before, fx.spawned)
	ok("live bursts stay within the cap", fx.live() <= fx.cap(), "%d / %d" % [fx.live(), fx.cap()])
	ok("the pool itself never grows past the cap", fx.get_child_count() <= fx.cap(), fx.get_child_count())


func _check_audio() -> void:
	var audio: Audio = ballistics.audio
	ok("glass uses the crack cue", audio.cue_for(Materials.Surface.GLASS) == "glass")
	ok("wood uses the thud cue", audio.cue_for(Materials.Surface.WOOD) == "wood")
	ok("steel ricochet uses the ricochet cue", audio.cue_for(Materials.Surface.REINFORCED_STEEL, true) == "ricochet")
	var first := audio.play(Materials.Surface.CONCRETE, Vector3(0, 1, 0), false)
	var second := audio.play(Materials.Surface.CONCRETE, Vector3(0, 1, 0), false)
	ok("impact audio rate-limits a second hit in the same gap", first and not second)


func _wallbang(label: String, material: String, thickness: float, caliber: int, should_pass: bool) -> void:
	var shot: Dictionary = await _shoot_cover(material, thickness, caliber)
	var trace: Dictionary = shot["trace"]
	if should_pass:
		var before := float(trace["damage_before"])
		var after := float(trace["damage"])
		ok("%s penetrates" % label, bool(trace["penetrated"]), trace["surfaces"])
		ok("%s hits the target behind cover" % label, bool(shot["hit_target"]))
		ok("%s keeps reduced damage" % label, after > 0.0 and after < before, "%s -> %s" % [before, after])
	else:
		ok("%s stops on cover" % label, not bool(trace["penetrated"]) and not bool(shot["hit_target"]), trace)


func _shoot_cover(material: String, thickness: float, caliber: int) -> Dictionary:
	var cover := _slab(Vector3(0, 1.2, 0), Vector3(1.6, 1.6, thickness), material, thickness)
	var target := _slab(Vector3(0, 1.2, -1.4), Vector3(0.9, 1.4, 0.18), "FLESH", 0.18)
	target.name = "Target"
	await ticks(3)
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var from := Vector3(0, 1.2, 2.2)
	var dir := Vector3(0, 0, -1)
	var damage := 1.0
	var trace: Dictionary = Solver.fire(space, from, dir, 8.0, caliber, damage)
	var hit_target := false
	for hit in trace["hits"]:
		if hit.get("collider") == target:
			hit_target = true
	cover.queue_free()
	target.queue_free()
	await ticks(2)
	return {"trace": trace, "hit_target": hit_target}


func _slab(at: Vector3, size: Vector3, material: String, thickness: float) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.set_meta(&"surface_material", material)
	body.set_meta(&"surface_thickness", thickness)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	body.position = at
	add_child(body)
	return body

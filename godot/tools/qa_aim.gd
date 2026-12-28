extends Node3D
## Aims every gun with every sight it takes, with the real player and the real key, and watches the
## view and the gun as they are drawn. Fails when the zoom wavers, jumps or stutters, when the gun
## jumps, or when either is still moving once the sights are up.
##   HOME=$(mktemp -d) godot --headless --fixed-fps 144 --path godot res://tools/qa_aim.tscn -- --no-signin --weapon-build-qa
## Add --only=lmg_tan,m4 for some guns and --fov=60,80 for other fields of view.

const VIEWS: Array[String] = ["first", "shoulder", "to_eye"]
## [seconds, what the aim key does]. A calm aim, then quick taps that turn back half way.
const HOLD := [[0.0, true], [1.0, false], [1.9, true], [1.98, false], [2.06, true], [2.14, false], [3.0, true], [3.8, false]]
const LENGTH := 4.6
## The same out of a sprint, while strafing, crouching, firing and reloading. [seconds, key, down]
const BUSY := [[0.0, "move_forward", true], [0.0, "sprint", true], [0.8, "weapon_aim", true], [0.8, "sprint", false], [1.3, "move_right", true], [1.5, "crouch", true],
	[1.7, "attack", true], [2.1, "attack", false], [2.3, "crouch", false], [2.6, "weapon_aim", false], [2.6, "sprint", true], [2.9, "weapon_aim", true], [3.3, ":reload", true],
	[3.7, "weapon_aim", false], [3.7, "sprint", false], [3.8, "move_right", false], [3.8, "move_forward", false]]
const WAVER_MOST := 0.3  # Degrees that the zoom may go against the way it is heading, in a whole aim.
const STEP_MOST := 0.09  # Share of the view that one frame at 144 a second may add or take.
const GUN_STEP_MOST := 0.055  # Metres that the gun moves in one such frame.
const STALLS_MOST := 4  # Frames without any change in the middle of the four zooms.
const REST_ZOOM := 0.02  # Degrees, and metres, once aimed.
const REST_GUN := 0.0012

var player: CharacterBody3D
var rig: Node3D
var _failed := 0
var _checked := 0

signal posed


func _process(_delta: float) -> void:
	posed.emit()


func _ready() -> void:
	process_priority = 1000
	var only: PackedStringArray = []
	var fovs: PackedStringArray = ["80"]
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			only = arg.trim_prefix("--only=").split(",")
		elif arg.begins_with("--fov="):
			fovs = arg.trim_prefix("--fov=").split(",")
	Boot.flat_world = true
	var floor_body := StaticBody3D.new()
	var hit := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200, 1, 200)
	hit.shape = box
	floor_body.add_child(hit)
	floor_body.position.y = -0.5
	add_child(floor_body)
	player = load("res://scenes/player.tscn").instantiate()
	player.flat_ground = true
	player.manual_respawn = true
	player.position = Vector3(0, 0.02, 0)
	rig = Node3D.new()
	rig.set_script(load("res://scripts/orbit_camera.gd"))
	var camera := Camera3D.new()
	camera.name = "Camera3D"
	rig.add_child(camera)
	add_child(player)
	rig.target = player
	player.camera_rig = rig
	add_child(rig)
	camera.make_current()
	await _frames(20)
	for fov in fovs:
		Settings._current["fov_first"] = float(fov)
		Settings._current["fov_third"] = float(fov)
		for kind: String in WeaponSights.DEFS:
			if not only.is_empty() and kind not in only:
				continue
			var optics: Array = WeaponBuild.Sockets.of(kind)["optics"] if WeaponBuild.supports(kind) else [""]
			for optic: String in optics:
				_fit(kind, optic)
				for view in VIEWS:
					# Over the shoulder the sight makes no difference.
					if view == "shoulder" and optic != optics[0]:
						continue
					await _aim(kind, optic, view, fov)
					if optic == optics[0]:
						await _busy(kind, view, fov)
	print("QA aim: %d checked, %s" % [_checked, "%d FAILED" % _failed if _failed else "PASS"])
	get_tree().quit(mini(_failed, 1))


func _frames(count: int) -> void:
	for i in count:
		await posed


func _fit(kind: String, optic: String) -> void:
	if optic == "":
		return
	var build := WeaponBuild.defaults(kind)
	build["optic"] = optic
	WeaponBuild._saved[kind] = build
	WeaponBuild._sights.clear()
	WeaponBuild.revision += 1


func _aim(kind: String, optic: String, view: String, fov: String) -> void:
	Settings._current["aim_down_sights"] = view == "to_eye"
	rig.set_first_person(view == "first")
	player.owned_weapons.clear()
	player.equip_weapon("")
	player.equip_weapon(kind)
	await _frames(50)
	var steps := HOLD.duplicate()
	var t := 0.0
	var waver := 0.0
	var leap := 0.0
	var leap_at := 0.0
	var gun_leap := 0.0
	var gun_at := 0.0
	var stalls := 0
	var rest_zoom := Vector2(INF, -INF)
	var rest_gun := 0.0
	var way := 0.0
	var before: float = rig.camera.fov
	var inside := false
	var eyes: bool = rig.in_eye_view()
	var gun_before := Vector3.INF
	while t < LENGTH:
		if not steps.is_empty() and float(steps[0][0]) <= t:
			var down: bool = steps.pop_front()[1]
			if down:
				Input.action_press("weapon_aim")
			else:
				Input.action_release("weapon_aim")
			way = -1.0 if down else 1.0
		await posed
		t += get_process_delta_time()
		var zoom: float = rig.camera.fov
		var gun: Node3D = rig._view_preview
		var now_inside: bool = is_instance_valid(gun) and gun.in_scope()
		var now_eyes: bool = rig.in_eye_view()
		# The picture changes all at once when a scope fills the view, and that is meant to be so.
		var cut := now_inside != inside or now_eyes != eyes
		var change := zoom - before
		var since := t - _last_press(t)
		if not cut and since > 0.05:
			waver += maxf(0.0, -change * way)
		if not cut:
			if absf(change) / before > leap:
				leap = absf(change) / before
				leap_at = t
			if since > 0.04 and since < 0.08 and view != "to_eye" and not now_inside and is_zero_approx(change):
				stalls += 1
		if now_eyes and eyes and is_instance_valid(gun):
			var at: Vector3 = gun._model.position
			if gun_before != Vector3.INF:
				var moved := at.distance_to(gun_before)
				if moved > gun_leap:
					gun_leap = moved
					gun_at = t
				if t > 0.75 and t < 0.99:
					rest_gun = maxf(rest_gun, moved)
			gun_before = at
		else:
			gun_before = Vector3.INF
		if t > 0.75 and t < 0.99:
			rest_zoom = Vector2(minf(rest_zoom.x, zoom), maxf(rest_zoom.y, zoom))
		before = zoom
		inside = now_inside
		eyes = now_eyes
	var wrong: PackedStringArray = []
	if waver > WAVER_MOST:
		wrong.append("the zoom wavers by %.1f degrees" % waver)
	if leap > STEP_MOST:
		wrong.append("the zoom jumps %.0f%% at %.2f s" % [leap * 100.0, leap_at])
	if gun_leap > GUN_STEP_MOST:
		wrong.append("the gun jumps %.0f mm at %.2f s" % [gun_leap * 1000.0, gun_at])
	if stalls > STALLS_MOST:
		wrong.append("the zoom stands still for %d frames on its way" % stalls)
	if rest_zoom.y - rest_zoom.x > REST_ZOOM:
		wrong.append("the zoom is never still, %.1f to %.1f degrees" % [rest_zoom.x, rest_zoom.y])
	if rest_gun > REST_GUN:
		wrong.append("the gun is never still, %.1f mm a frame" % (rest_gun * 1000.0))
	_checked += 1
	if not wrong.is_empty():
		_failed += 1
	print("%s  %s %s %s %s: %s" % ["FAIL" if wrong else "ok  ", kind, optic, view, fov, ", ".join(wrong) if wrong else "%.1f degrees" % rest_zoom.x])


func _busy(kind: String, view: String, fov: String) -> void:
	Settings._current["aim_down_sights"] = view == "to_eye"
	rig.set_first_person(view == "first")
	player.global_position = Vector3(0, 0.02, 0)
	player.owned_weapons.clear()
	player.equip_weapon("")
	player.equip_weapon(kind)
	player._ammo.clear()
	player._ensure_ammo(kind)
	await _frames(50)
	var steps := BUSY.duplicate()
	var t := 0.0
	var leap := 0.0
	var leap_at := 0.0
	var before: float = rig.camera.fov
	var inside := false
	var eyes: bool = rig.in_eye_view()
	while t < LENGTH:
		while not steps.is_empty() and float(steps[0][0]) <= t:
			var step: Array = steps.pop_front()
			if step[1] == ":reload":
				player._ammo[kind]["mag"] = 0
				player._start_reload()
			elif step[2]:
				Input.action_press(step[1])
			else:
				Input.action_release(step[1])
		await posed
		t += get_process_delta_time()
		var zoom: float = rig.camera.fov
		var now_inside: bool = is_instance_valid(rig._view_preview) and rig._view_preview.in_scope()
		var now_eyes: bool = rig.in_eye_view()
		if now_inside == inside and now_eyes == eyes and absf(zoom - before) / before > leap:
			leap = absf(zoom - before) / before
			leap_at = t
		before = zoom
		inside = now_inside
		eyes = now_eyes
	_checked += 1
	if leap > STEP_MOST:
		_failed += 1
	print("%s  %s %s %s on the move: the zoom moves %.1f%% a frame at most, at %.2f s" % ["FAIL" if leap > STEP_MOST else "ok  ", kind, view, fov, leap * 100.0, leap_at])


func _last_press(t: float) -> float:
	var at := 0.0
	for step: Array in HOLD:
		if float(step[0]) <= t:
			at = float(step[0])
	return at

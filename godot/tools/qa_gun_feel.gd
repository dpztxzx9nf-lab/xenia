extends Node
## The new gun feel in the motion gym: the true rate of fire, clicks that count, a kick that is the
## same each time and can be pulled against, and that the live game keeps the old one.
##   HOME=$(mktemp -d) godot --headless --fixed-fps 60 --path godot res://tools/qa_gun_feel.tscn -- --no-signin

const NewFeel := preload("res://scripts/new_feel.gd")
const GunFeel := preload("res://scripts/gun_feel.gd")

var gym: Node3D
var player: CharacterBody3D
var rig: Node3D
var fails := 0


func ok(what: String, passed: bool, got: Variant = "") -> void:
	print(("ok    %s" if passed else "FAIL  %s") % what, "  ", got)
	fails += int(not passed)


func ticks(many: int) -> void:
	for i in many:
		await get_tree().physics_frame


func _ready() -> void:
	gym = load("res://scenes/motion_gym.tscn").instantiate()
	add_child(gym)
	await ticks(30)
	player = gym.player
	rig = player.camera_rig
	GunFeel.CHANCE = 0.0
	for fresh: bool in [false, true]:
		gym.compare(not fresh)
		await _rate(fresh)
		await _clicks(fresh)
		await _pull(fresh)
	await _same_path()
	await _weight()
	for kind in Weapons.ORDER:
		if Weapons.spec(kind).has("recoil"):
			await _equip(kind)
			player._apply_kick(Weapons.spec(kind))
			await ticks(3)
			ok("%s kicks up" % kind, rig._recoil_pitch > 0.0 and is_finite(rig._recoil_yaw), rig._recoil_pitch)
	print("QA gun feel: ", "PASS" if fails == 0 else "%d FAILED" % fails)
	get_tree().quit(int(fails > 0))


func _equip(kind: String) -> void:
	player.equip_weapon(kind)
	await ticks(45)
	player._ammo[kind] = {"mag": 100, "reserve": 100}
	rig.clear_recoil()
	rig.pitch = 0.0
	rig.yaw = 0.0
	player._burst = 0.0


## Holds the trigger, with a pull each tick, and gives the aim after each shot as [side, up].
func _burst(kind: String, shots: int, pull := false) -> Array:
	await _equip(kind)
	var path := []
	var from: int = player.shots_fired
	Input.action_press("attack")
	while player.shots_fired < from + shots:
		var had: int = player.shots_fired
		await get_tree().physics_frame
		if pull:
			# Only what is above the target, and only as fast as a hand can.
			rig._turn_look(0.0, -clampf(rig.pitch + rig._recoil_pitch, 0.0, 0.02))
		if player.shots_fired != had:
			path.append(Vector2(rig.yaw + rig._recoil_yaw, rig.pitch + rig._recoil_pitch))
	Input.action_release("attack")
	return path


func _rate(fresh: bool) -> void:
	for kind: String in ["ak", "m4", "rattler"]:
		await _equip(kind)
		var from: int = player.shots_fired
		Input.action_press("attack")
		await ticks(180)
		Input.action_release("attack")
		var said: float = Weapons.spec(kind)["rpm"]
		var got: float = (player.shots_fired - from) * 20.0
		ok("%s %s: %d shots a minute of %d" % ["new" if fresh else "live", kind, got, said], absf(got - said) <= 25.0 if fresh else got <= said + 20.0)


func _clicks(fresh: bool) -> void:
	await _equip("glock")
	var from: int = player.shots_fired
	for i in 2:
		Input.action_press("attack")
		await ticks(2)
		Input.action_release("attack")
		await ticks(3)
	await ticks(20)
	ok("a click just before the gun is ready %s" % ("fires as soon as it is" if fresh else "is lost in the live game"), player.shots_fired - from == (2 if fresh else 1), player.shots_fired - from)
	if fresh:
		await _equip("mossberg")
		from = player.shots_fired
		for i in 2:
			Input.action_press("attack")
			await ticks(2)
			Input.action_release("attack")
			await ticks(3)
		await ticks(90)
		ok("one long before it is ready does not", player.shots_fired - from == 1, player.shots_fired - from)


func _pull(fresh: bool) -> void:
	await _burst("m4", 20, true)
	await ticks(90)
	var low := rad_to_deg(rig.pitch + rig._recoil_pitch)
	if fresh:
		ok("the aim stays where it was held after a burst", absf(low) < 0.35, "%.2f degrees" % low)
	else:
		ok("the live game drops below it", low < -0.8, "%.2f degrees" % low)
	await _burst("m4", 20)
	await ticks(120)
	ok("left alone it comes back to where it started", absf(rig.pitch + rig._recoil_pitch) < 0.003, rig._recoil_pitch)


func _same_path() -> void:
	for kind: String in ["m4", "ak", "uzi", "lmg_tan"]:
		var one := await _burst(kind, 20)
		var two := await _burst(kind, 20)
		var apart := 0.0
		var wide := Vector2(INF, -INF)
		var high := 0.0
		for i in one.size():
			apart = maxf(apart, (one[i] as Vector2).distance_to(two[i]))
			wide = Vector2(minf(wide.x, one[i].x), maxf(wide.y, one[i].x))
			high = maxf(high, one[i].y)
		ok("%s goes the same way each time" % kind, apart < 0.004, apart)
		ok("%s climbs and wanders by a fair amount" % kind, high > 0.02 and high < 0.105 and wide.y - wide.x > 0.004 and wide.y - wide.x < high, "%.1f up, %.1f across, degrees" % [rad_to_deg(high), rad_to_deg(wide.y - wide.x)])
	# The picture in the Gun tab, for one that fires fast and one that comes to rest between shots.
	for kind: String in ["m4", "deagle"]:
		await _equip(kind)
		var gun := Weapons.spec(kind)
		var drawn := GunFeel.trace(kind, 6, gun["recoil"], gun["recover"], WeaponHandling.feel(kind), Weapons.cycle_time(kind))
		var real := 0.0
		for i in 6:
			player._apply_kick(gun)
			var most := 0.0
			for tick in roundi(Weapons.cycle_time(kind) * 60.0):
				await get_tree().physics_frame
				most = maxf(most, rig._recoil_pitch)
			real = most
		ok("the picture of the %s is where it goes" % kind, absf(drawn[5].y - real) < 0.012, [drawn[5].y, real])
	GunFeel.CHANCE = 0.25
	var one := await _burst("ak", 20)
	var two := await _burst("ak", 20)
	ok("with a little chance no two are quite the same", (one[-1] as Vector2).distance_to(two[-1]) > 0.0001)
	GunFeel.CHANCE = 0.0


func _weight() -> void:
	rig.set_first_person(true)
	var far := {}
	for kind: String in ["glock", "m4", "lmg_tan"]:
		await _equip(kind)
		await ticks(60)  # The view was just turned back.
		var most := 0.0
		var past := 0.0
		for i in 60:
			if i < 12:
				rig._turn_look(0.03, 0.0)
			await get_tree().process_frame
			most = maxf(most, -rig._view_preview._lag.x)
			past = maxf(past, rig._view_preview._lag.x)
		far[kind] = most
		ok("%s trails and comes to rest" % kind, most > 0.005 and past < most * 0.1 and rig._view_preview._lag.length() < most * 0.2, [most, past])
	ok("a heavy gun is left further behind", far["glock"] < far["m4"] and far["m4"] < far["lmg_tan"], far)
	rig.set_first_person(false)

extends Node3D
## The machine gun on a pickup or a buggy. The second seat works it, standing, while somebody else
## drives. It hangs on the body of the vehicle, so it leans and bounces along. The one on the wall of a
## base is the same gun, see player_bases/wall_gun.gd.
##
## On a pickup it turns on a post in the bed, and the gunner walks round it. On a buggy it runs
## round a ring in the roof with the gunner in the middle. A gun points along -Z; 0 is over the hood.
##
## Whoever works it owns its rounds, as with every other gun (see `belts` in player.gd). Where it
## points travels in that player's own state as "mg", so vehicles need no new messages.

const Shapes := preload("res://scripts/vehicles/vehicle_mesh.gd")
const PAINT := preload("res://scripts/vehicles/vehicle_paint.gdshader")
const Hands := preload("res://scripts/vehicles/vehicle_hands.gd")
const STEEL := Color("4B4F57")
const DARK := Color("2B2D33")
const OLIVE := Color("5E6640")
const BRASS := Color("C79A45")
const GRIP_AT := Vector3(0.082, 0.0, 0.375)  # The right handle, from the pin the gun turns on.
const LOCKER := Vector3(-0.17, -0.05, 0.03)  # The box the belt comes from.
const SIGHT := 0.165  # How far the eye is above the pin.
const SEEN := 90.0
## What is heard while the belt is changed, as shares of it.
const CUES := [[0.08, "cover_open"], [0.24, "mag_out_poly"], [0.68, "mag_in_poly"], [0.78, "belt"], [0.86, "cover_close"], [0.93, "charge_back_heavy"], [0.97, "charge_forward_heavy"]]
const TURN := 14.0  # How quickly it is shown to come round, for others.

## centre: where the gunner turns about, and how high the pin sits. ahead, behind: from there to the
## pin and to the gunner's feet. floor: what they stand on. low: how far down it points over the hood
## and to the sides, in radians. like: the gun whose sound, flash and bullets it has.
const GUNS := {
	"pickup_truck": {
		"title": "Truck Gun", "centre": Vector3(0, 2.42, 1.56), "ahead": 0.10, "behind": 0.54, "floor": 0.93,
		"low": [-0.10, -0.50], "high": 0.75, "like": "cal50", "sound": "truck_gun",
		"rpm": 450.0, "damage": 2.0, "range": 120.0, "aim": 0.70, "spread": 0.012, "belt": 100, "spare": 200, "reload": 5.6, "kick": 0.011,
	},
	"dune_buggy": {
		"title": "Roof Gun", "centre": Vector3(0.25, 2.31, 0.26), "ahead": 0.42, "behind": 0.20, "floor": 0.86,
		"low": [-0.20, -0.48], "high": 0.75, "like": "lmg_tan", "sound": "lmg_tan",
		"rpm": 700.0, "damage": 1.10, "range": 90.0, "aim": 0.72, "spread": 0.016, "belt": 100, "spare": 200, "reload": 4.8, "kick": 0.008,
	},
	"wall_gun": {
		"title": "Wall Gun", "centre": Vector3(0, 1.40, 0), "ahead": 0.22, "behind": 0.42, "floor": 0.0,
		"low": [-0.62, -0.62], "high": 0.60, "like": "cal50", "sound": "truck_gun",
		"rpm": 450.0, "damage": 2.0, "range": 120.0, "aim": 0.70, "spread": 0.012, "belt": 100, "spare": 200, "reload": 5.6, "kick": 0.011,
	},
}

var kind := ""
var gun: Dictionary = {}
var yaw := 0.0
var pitch := 0.0
var user: Node3D  # Whoever works it, in this game.
var holder: Node3D  # What it stands on, if that is not a vehicle: wall_gun.gd.
var local := false
var reloading := 0.0  # Seconds left.
var swing := Node3D.new()
var cradle := Node3D.new()
var _box: MeshInstance3D
var _hands: Node3D
var _wait := 0.0
var _back := 0.0
var _dry := false
var _cued := 0
var _want := Vector2.ZERO
static var _shared: Dictionary = {}


static func fits(kind_of: String) -> bool:
	return GUNS.has(kind_of)


func _init(of: String) -> void:
	kind = of
	gun = GUNS[of]
	name = "Gun"
	add_child(swing)
	swing.add_child(cradle)


func _ready() -> void:
	var centre: Vector3 = gun["centre"]
	swing.position = centre
	cradle.position = Vector3(0, 0, -float(gun["ahead"]))
	_piece(self, "stand", _draw_stand)
	_piece(swing, "yoke", _draw_yoke)
	_piece(cradle, "gun", _draw_gun)
	_box = _piece(cradle, "box", _draw_box)
	cradle.set_meta("muzzle_local", Vector3(0, 0.02, -_long() - 0.03))
	rest()


func _piece(on: Node3D, part: String, draw: Callable) -> MeshInstance3D:
	var key := kind + "/" + part
	var kept: WeakRef = _shared.get(key)
	var mesh: Mesh = kept.get_ref() if kept else null
	if mesh == null:
		var kit := Shapes.new()
		draw.call(kit)
		mesh = kit.mesh()
		_shared[key] = weakref(mesh)
	var piece := MeshInstance3D.new()
	piece.mesh = mesh
	var paint := ShaderMaterial.new()
	paint.shader = PAINT
	piece.material_override = paint
	piece.visibility_range_end = SEEN
	on.add_child(piece)
	return piece


# Shapes

func _heavy() -> bool:
	return kind != "dune_buggy"


func _long() -> float:
	return 1.02 if _heavy() else 0.84


func _draw_stand(kit: Shapes) -> void:
	var centre: Vector3 = gun["centre"]
	if kind == "wall_gun":
		# A post on the planks, clamped to the edge of the wall.
		kit.box(Vector3(0, 0.015, 0), Vector3(0.30, 0.03, 0.18), DARK, Basis.IDENTITY, 0.008)
		kit.tube(Vector3(0, 0.02, 0), Vector3(0, centre.y - 0.20, 0), 0.042, STEEL, 14)
		kit.box(Vector3(0, 1.075, -0.22), Vector3(0.34, 0.05, 0.50), STEEL, Basis.IDENTITY, 0.010)
		for side: float in [-1.0, 1.0]:
			kit.tube(Vector3(side * 0.13, 1.09, -0.40), Vector3(side * 0.03, centre.y - 0.24, -0.02), 0.016, DARK, 8)
			kit.tube(Vector3(side * 0.13, 1.095, -0.12), Vector3(side * 0.13, 1.115, -0.12), 0.018, DARK, 6)
		return
	if _heavy():
		# A post on a plate, bolted through the bed, with three legs to hold it still.
		var foot := Vector3(centre.x, 0.93, centre.z)
		kit.box(foot, Vector3(0.46, 0.03, 0.46), DARK, Basis.IDENTITY, 0.008)
		kit.tube(foot, Vector3(centre.x, centre.y - 0.20, centre.z), 0.045, STEEL, 14)
		kit.tube(foot + Vector3(0, 0.62, 0), foot + Vector3(0, 0.70, 0), 0.058, DARK, 14)
		for i in 3:
			var way := Vector3(sin(TAU * i / 3.0), 0, cos(TAU * i / 3.0))
			kit.tube(foot + way * 0.20 + Vector3.UP * 0.02, foot + Vector3(0, 0.52, 0) + way * 0.04, 0.018, STEEL, 8)
		for x: float in [-0.19, 0.19]:
			for z: float in [-0.19, 0.19]:
				kit.tube(foot + Vector3(x, 0.01, z), foot + Vector3(x, 0.032, z), 0.016, STEEL, 6)
		return
	# A ring on two rails, over the hole in the roof.
	var at := Vector3(centre.x, 1.985, centre.z)
	var round: Array[Vector3] = []
	for i in 20:
		round.append(at + Vector3(sin(TAU * i / 20.0), 0, cos(TAU * i / 20.0)) * _ring())
	kit.pipe(round, 0.022, STEEL, true, 8)
	for x: float in [centre.x - _ring(), minf(centre.x + _ring(), 0.55)]:
		kit.tube(Vector3(x, 1.935, -0.26), Vector3(x, 1.935, 0.72), 0.024, DARK, 10)
	for i in 4:
		var way := Vector3(sin(TAU * i / 4.0), 0, cos(TAU * i / 4.0)) * _ring()
		kit.box(at + way + Vector3(0, -0.03, 0), Vector3(0.06, 0.05, 0.06), DARK, Basis.IDENTITY, 0.008)


func _ring() -> float:
	return 0.36


func _draw_yoke(kit: Shapes) -> void:
	var ahead := -float(gun["ahead"])
	if _heavy():
		kit.tube(Vector3(0, -0.22, 0), Vector3(0, -0.13, 0), 0.052, DARK, 14)
		kit.box(Vector3(0, -0.125, ahead * 0.5), Vector3(0.15, 0.03, 0.20), STEEL, Basis.IDENTITY, 0.008)
	else:
		# The carriage: rollers on the ring, and an arm up to the gun.
		kit.box(Vector3(0, -0.315, -_ring()), Vector3(0.20, 0.07, 0.10), DARK, Basis.IDENTITY, 0.012)
		kit.tube(Vector3(0, -0.30, -_ring()), Vector3(0, -0.13, ahead), 0.028, STEEL, 12)
		kit.box(Vector3(0, -0.125, ahead), Vector3(0.15, 0.03, 0.10), STEEL, Basis.IDENTITY, 0.008)
	for side: float in [-1.0, 1.0]:
		kit.box(Vector3(side * 0.068, -0.055, ahead), Vector3(0.014, 0.15, 0.075), STEEL, Basis.IDENTITY, 0.004)
		kit.tube(Vector3(side * 0.060, 0, ahead), Vector3(side * 0.088, 0, ahead), 0.020, DARK, 10)


func _draw_gun(kit: Shapes) -> void:
	var fat := 1.0 if _heavy() else 0.84
	var along := Transform3D.IDENTITY
	# The receiver, its lid and the plate the handles are on.
	kit.box(Vector3(0, 0.005, 0.03), Vector3(0.090, 0.125, 0.52) * Vector3(fat, fat, 1.0), DARK, Basis.IDENTITY, 0.010)
	kit.box(Vector3(0, 0.075 * fat, 0.06), Vector3(0.080 * fat, 0.030, 0.36), STEEL, Basis.IDENTITY, 0.008)
	kit.box(Vector3(0, 0.0, 0.298), Vector3(0.10, 0.135, 0.022), STEEL, Basis.IDENTITY, 0.006)
	kit.box(Vector3(0.056 * fat, -0.015, 0.10), Vector3(0.018, 0.022, 0.20), STEEL, Basis.IDENTITY, 0.004)
	kit.tube(Vector3(0.058 * fat, -0.015, 0.02), Vector3(0.105, -0.015, 0.02), 0.011, STEEL, 8)
	# Two handles and the thumb trigger between them.
	for side: float in [-1.0, 1.0]:
		var x := side * GRIP_AT.x
		kit.pipe([Vector3(side * 0.030, 0.055, 0.300), Vector3(x, 0.062, GRIP_AT.z), Vector3(x, -0.062, GRIP_AT.z), Vector3(side * 0.030, -0.055, 0.300)], 0.010, STEEL, false, 8)
		kit.tube(Vector3(x, -0.050, GRIP_AT.z), Vector3(x, 0.050, GRIP_AT.z), 0.0185, DARK, 12)
	kit.box(Vector3(0, 0.012, 0.325), Vector3(0.050, 0.030, 0.028), STEEL, Basis.IDENTITY, 0.006)
	# The barrel in its sleeve. The holes are dark ovals, three sides of them.
	var thick := 0.033 * fat
	kit.shell(along, [[-0.62 * _long(), thick, thick, 0.02], [-0.22, thick * 1.08, thick * 1.08, 0.02]], STEEL, 2.0, 16)
	for i in 6:
		var z := lerpf(-0.27, -0.58 * _long(), i / 5.0)
		for turn: float in [-PI * 0.5, 0.0, PI * 0.5]:
			var out := Vector3(sin(turn), cos(turn), 0)
			kit.disc(Vector3(0, 0.02, z) + out * (thick * 1.075), out, 0.0115, Color("17181B"), 10)
	kit.tube(Vector3(0, 0.02, -0.60 * _long()), Vector3(0, 0.02, -_long()), 0.017 * fat, DARK, 12)
	kit.shell(along, [[-_long() - 0.03, 0.022 * fat, 0.022 * fat, 0.02], [-_long(), 0.029 * fat, 0.029 * fat, 0.02], [-_long() + 0.075, 0.029 * fat, 0.029 * fat, 0.02], [-_long() + 0.09, 0.018 * fat, 0.018 * fat, 0.02]], STEEL, 2.0, 16)
	# Sights.
	kit.box(Vector3(0, 0.075, -0.58 * _long()), Vector3(0.008, 0.060, 0.010), DARK, Basis.IDENTITY, 0.0)
	for side: float in [-1.0, 1.0]:
		kit.box(Vector3(side * 0.018, 0.112, 0.17), Vector3(0.007, 0.045, 0.010), DARK, Basis.IDENTITY, 0.0)
	kit.box(Vector3(0, 0.093, 0.17), Vector3(0.043, 0.008, 0.010), DARK, Basis.IDENTITY, 0.0)
	# The tray the box of rounds sits on.
	kit.box(LOCKER + Vector3(0.02, -0.085, 0), Vector3(0.17, 0.010, 0.19), STEEL, Basis.IDENTITY, 0.0)


func _draw_box(kit: Shapes) -> void:
	kit.box(LOCKER, Vector3(0.13, 0.155, 0.26 if _heavy() else 0.20), OLIVE, Basis.IDENTITY, 0.010)
	kit.box(LOCKER + Vector3(0, 0.075, 0), Vector3(0.138, 0.020, 0.27 if _heavy() else 0.21), OLIVE.darkened(0.2), Basis.IDENTITY, 0.006)
	# The belt, over the edge and into the gun.
	for i in 6:
		var t := i / 5.0
		var spot := Vector3(lerpf(-0.135, -0.045, t), 0.040 + 0.035 * sin(t * PI) + 0.01 * t, 0.03)
		kit.tube(spot + Vector3(0, 0, -0.040), spot + Vector3(0, 0, 0.030), 0.0080, BRASS, 8)
		kit.tube(spot + Vector3(0, 0, -0.062), spot + Vector3(0, 0, -0.040), 0.0050, Color("9A6A3A"), 6)


# Where the gunner is

## The feet and the way they face, on the body of the vehicle.
func stand() -> Transform3D:
	var turn := Basis(Vector3.UP, yaw)
	var centre: Vector3 = gun["centre"]
	return Transform3D(turn, Vector3(centre.x, float(gun["floor"]), centre.z) + turn * Vector3(0, 0, float(gun["behind"])))


## The eye behind the sights, on the body of the vehicle.
func eye() -> Transform3D:
	var turn := Basis(Vector3.UP, yaw)
	var tilt := Basis(Vector3.RIGHT, pitch)
	return Transform3D(turn * tilt, (gun["centre"] as Vector3) + turn * (Vector3(0, 0, -float(gun["ahead"])) + tilt * Vector3(0, SIGHT, 0.60)))


## As far as it goes down that way.
func lowest(at: float) -> float:
	var low: Array = gun["low"]
	return lerpf(float(low[0]), float(low[1]), smoothstep(0.65, 1.15, absf(wrapf(at, -PI, PI))))


func point(at: float, up: float) -> void:
	yaw = wrapf(at, -PI, PI)
	pitch = clampf(up, lowest(yaw), float(gun["high"]))
	_show()


## Turns towards where another player says they point it.
func follow(at: float, up: float, delta: float) -> void:
	var share := 1.0 - exp(-delta * TURN)
	point(lerp_angle(yaw, at, share), lerpf(pitch, up, share))


func rest() -> void:
	point(0.0, -0.06)


func _show() -> void:
	swing.rotation.y = yaw
	cradle.rotation.x = pitch
	cradle.position.z = -float(gun["ahead"]) + _back


# What hands and the vehicle's first-person hands ask of a steering wheel

func rim_point(angle: float) -> Transform3D:
	var side := 1.0 if cos(angle) > 0.0 else -1.0
	var at := Vector3(side * GRIP_AT.x, 0.0, GRIP_AT.z)
	if side < 0.0:
		at = at.lerp(LOCKER + Vector3(-0.03, 0.09, 0.10), hand_away())
	return Transform3D(Basis(Vector3.BACK, 0.0 if side > 0.0 else PI), at)


func rim_centre() -> Vector3:
	return Vector3(0, 0, GRIP_AT.z)


func hold_also(_piece_of: MeshInstance3D) -> void:
	pass


## The limbs a gunner holds on with, in world space: three bones, the wrist and the elbow.
func limbs() -> Array:
	var made: Array = []
	for hand: Array in [["r", 0.0, 1.0], ["l", PI, -1.0]]:
		var side: float = hand[2]
		var wrist := rim_point(hand[1]).origin + Vector3(side * 0.03, -0.015, 0.07)
		made.append(["upperarm_" + hand[0], "lowerarm_" + hand[0], "hand_" + hand[0], cradle.global_transform * wrist, cradle.global_transform * (wrist + Vector3(side * 0.30, -0.24, 0.16))])
	return made


## Changing the belt: 0 with both hands on the handles, 1 with the left at the box.
func hand_away() -> float:
	if reloading <= 0.0:
		return 0.0
	var t := 1.0 - reloading / float(gun["reload"])
	return smoothstep(0.0, 0.10, t) * (1.0 - smoothstep(0.90, 1.0, t))


# Working it

func take(who: Node3D, here: bool) -> void:
	user = who
	local = here
	reloading = 0.0
	_wait = 0.25
	_dry = false
	if not here:
		_bare_hands(who, "")
	if here:
		who.gun_post = self
		if _hands == null:
			_hands = Hands.new()
			_hands.model = self
			cradle.add_child(_hands)
		_hands.visible = false


func let_go() -> void:
	if is_instance_valid(user) and local:
		user.gun_post = null
	elif is_instance_valid(user):
		_bare_hands(user, String(user.get("_weapon")))
	if _hands:
		_hands.queue_free()  # The next one may wear something else.
		_hands = null
	user = null
	local = false
	reloading = 0.0


## Another player's own gun is out of their hands meanwhile.
func _bare_hands(who: Node3D, weapon: String) -> void:
	var body: Variant = who.get("humanoid")
	if is_instance_valid(body) and body.has_method("set_weapon"):
		body.set_weapon(weapon)
		if weapon == "" and body.has_method("put_away"):
			body.put_away()


func show_hands(on: bool) -> void:
	if _hands:
		_hands.visible = on
		if on:
			_hands.follow()


## Where it points and how far a change of belt has come, for the player's own state.
func told() -> Array:
	return [snappedf(yaw, 0.01), snappedf(pitch, 0.01), snappedf(1.0 - reloading / float(gun["reload"]), 0.01) if reloading > 0.0 else 0.0]


## The same as it arrived, or nothing when it is not believable.
static func heard(said: Variant) -> Array:
	if said is not Array or said.size() != 3 or not said.all(func(each: Variant) -> bool: return (each is float or each is int) and is_finite(each) and absf(each) <= 4.0):
		return []
	return said


## The rounds that this player has for it: in the gun and in reach.
func bag() -> Dictionary:
	var all: Dictionary = user.belts
	if not all.has(kind):
		all[kind] = {"mag": int(gun["belt"]), "reserve": int(gun["spare"])}
	return all[kind]


## The player's own step while they work it, in place of their own guns.
func work(delta: float, free: bool) -> void:
	# What is left of a step counts for the next round, or the gun only fires on whole steps.
	_wait = maxf(-delta, _wait - delta)
	var rounds := bag()
	if reloading > 0.0:
		reloading -= delta
		while _cued < CUES.size() and 1.0 - reloading / float(gun["reload"]) > float(CUES[_cued][0]):
			user.mounted_click(CUES[_cued][1])
			_cued += 1
		if reloading <= 0.0:
			reloading = 0.0
			var take_in := mini(int(gun["belt"]) - int(rounds["mag"]), int(rounds["reserve"]))
			rounds["mag"] = int(rounds["mag"]) + take_in
			rounds["reserve"] = int(rounds["reserve"]) - take_in
		return
	if not free:
		return
	if Input.is_action_just_pressed("reload") and int(rounds["mag"]) < int(gun["belt"]) and int(rounds["reserve"]) > 0:
		_load()
	elif Input.is_action_pressed("attack"):
		if int(rounds["mag"]) <= 0:
			if int(rounds["reserve"]) > 0:
				_load()
			elif not _dry:
				_dry = true
				user.mounted_click("dry")
		else:
			while _wait <= 0.0 and int(rounds["mag"]) > 0:
				_wait += 60.0 / float(gun["rpm"])
				rounds["mag"] = int(rounds["mag"]) - 1
				_back = 0.035
				user.fire_mounted(gun)
	else:
		_dry = false


func _load() -> void:
	reloading = float(gun["reload"])
	_cued = 0


## Somebody else's round went off.
func kick() -> void:
	_back = 0.035


func anchor() -> Dictionary:
	return {"model": cradle, "position": cradle.global_transform * (cradle.get_meta("muzzle_local") as Vector3),
		"direction": -cradle.global_basis.z, "token": gun["like"], "view": "mount", "shown": is_visible_in_tree()}


## Where the empty cases fall from.
func port() -> Transform3D:
	return cradle.global_transform * Transform3D(Basis.IDENTITY, Vector3(0.05, -0.06, 0.02))


func _process(delta: float) -> void:
	if _back > 0.0:
		_back = move_toward(_back, 0.0, delta * 0.55)
		_show()
	var t := 1.0 - reloading / float(gun["reload"]) if reloading > 0.0 else 0.0
	# The empty box comes off and goes down, and a full one comes up.
	var off := smoothstep(0.12, 0.30, t) * (1.0 - smoothstep(0.55, 0.75, t))
	_box.position = Vector3(-0.10, -0.45, 0.10) * off
	_box.visible = off < 0.98

extends Node3D

# The weapon models. X runs along the barrel, Y is up, and the origin sits in the pistol grip.
# Each weapon is one mesh with a baked mask, and they all share one material shader.
# Magazines that move during a reload are separate meshes in the same space.

const Attachments := preload("res://scripts/weapon_attachments.gd")
const FOLDER := "res://mockup_assets/weapons/"
const SHADER := preload("res://shaders/weapon.gdshader")
const GLASS := preload("res://shaders/sight_glass.gdshader")
const GRAIN := preload("res://mockup_assets/weapons/detail_grain.webp")
const STIPPLE := preload("res://mockup_assets/weapons/detail_stipple.webp")
const WOOD := preload("res://mockup_assets/weapons/detail_wood.webp")

const LONG_GRIP := Vector3(0.0, 0.02, -0.02)
const PISTOL_GRIP := Vector3(0.0, -0.02, -0.02)
# Pistols have no fore-end: the left hand wraps over the right hand on the same grip.
const PISTOL_SUPPORT := Vector3(0.012, -0.018, 0.024)

# Where the muzzle, the left hand, and the right hand belong on each weapon.
const POINTS := {
	"ak": [Vector3(0.577, 0.066, 0.0), Vector3(0.294, 0.041, 0.04), Vector3(0.0, -0.03, -0.025)],
	"m4": [Vector3(0.669, 0.172, 0.0), Vector3(0.38, 0.12, 0.03), LONG_GRIP],
	"scar": [Vector3(0.678, 0.188, 0.0), Vector3(0.323, 0.145, 0.03), LONG_GRIP],
	"tavor": [Vector3(0.481, 0.110, 0.0), Vector3(0.232, 0.055, 0.03), LONG_GRIP],
	"rattler": [Vector3(0.457, 0.127, 0.0), Vector3(0.295, 0.090, 0.03), LONG_GRIP],
	"uzi": [Vector3(0.448, 0.144, 0.0), Vector3(0.210, 0.095, 0.03), LONG_GRIP],
	"rpg": [Vector3(0.526, 0.097, 0.0), Vector3(-0.128, 0.018, 0.03), Vector3(0.0, -0.01, -0.02)],
	"glock": [Vector3(0.353, 0.183, 0.0), PISTOL_SUPPORT, PISTOL_GRIP],
	"mpx": [Vector3(0.431, 0.180, 0.0), Vector3(0.22, 0.10, 0.03), LONG_GRIP],
	"m18": [Vector3(0.299, 0.179, 0.0), PISTOL_SUPPORT, PISTOL_GRIP],
	"deagle": [Vector3(0.429, 0.212, 0.0), PISTOL_SUPPORT, PISTOL_GRIP],
	"deagle_silver": [Vector3(0.429, 0.212, 0.0), PISTOL_SUPPORT, PISTOL_GRIP],
	# The HTI's hands are posed by the sniper hold, so it carries only a muzzle.
	"hti": [Vector3(0.284, 0.050, 0.0)],
	"m99": [Vector3(0.993, 0.130, 0.0), Vector3(0.289, 0.074, 0.03), LONG_GRIP],
	"xm500": [Vector3(0.851, 0.125, 0.0), Vector3(0.223, 0.093, 0.03), LONG_GRIP],
	"svch": [Vector3(0.795, 0.099, 0.0), Vector3(0.219, 0.076, 0.03), LONG_GRIP],
	"ballista": [Vector3(0.874, 0.111, 0.0), Vector3(0.391, 0.106, 0.03), LONG_GRIP],
	"bolt": [Vector3(0.767, 0.053, 0.0), Vector3(0.280, -0.012, 0.03), LONG_GRIP],
	"lmg_tan": [Vector3(0.848, 0.143, 0.0), Vector3(0.200, 0.016, 0.03), LONG_GRIP],
	"lmg_black": [Vector3(0.816, 0.108, 0.0), Vector3(0.230, -0.020, 0.03), LONG_GRIP],
	"mossberg": [Vector3(0.740, 0.053, 0.0), Vector3(0.330, -0.010, 0.03), LONG_GRIP],
	"gauge12": [Vector3(0.813, 0.101, 0.0), Vector3(0.560, 0.020, 0.03), LONG_GRIP],
	"mac1014": [Vector3(0.820, 0.128, 0.0), Vector3(0.405, 0.090, 0.03), LONG_GRIP],
	"sawed_off": [Vector3(0.678, 0.065, 0.0), Vector3(0.467, 0.030, 0.03), LONG_GRIP],
	"chainsaw": [Vector3(0.770, 0.005, 0.0), Vector3(0.255, 0.193, 0.03), LONG_GRIP],
	"cal50": [Vector3(0.945, 0.101, 0.0), Vector3(0.355, 0.052, 0.03), LONG_GRIP],
	"bolt_tan": [Vector3(1.120, 0.112, 0.0), Vector3(0.400, 0.090, 0.03), LONG_GRIP],
	"cal50_tan": [Vector3(0.938, 0.101, 0.0), Vector3(0.360, 0.050, 0.03), LONG_GRIP],
}

# Magazine base, and the direction the magazine slides into the grip.
const PISTOL_MAGS := {
	"glock": [Vector3(-0.038, -0.083, 0.0), Vector3(0.281, 0.960, 0.0)],
	"m18": [Vector3(-0.066, -0.151, 0.0), Vector3(0.236, 0.972, 0.0)],
	"deagle": [Vector3(0.0, -0.087, 0.0), Vector3(0.122, 0.993, 0.0)],
	"deagle_silver": [Vector3(0.0, -0.087, 0.0), Vector3(0.122, 0.993, 0.0)],
}

# Meshes that move, besides the body. Each file is <kind>_<part>.res.
const PARTS := {
	"m4": ["mag", "action", "handle"], "ak": ["mag", "action"], "scar": ["mag", "action"],
	"tavor": ["mag", "action", "handle"], "rattler": ["mag", "action", "handle"], "uzi": ["mag", "action", "handle"],
	"mpx": ["mag", "action", "handle"], "rpg": ["round"], "glock": ["mag", "action"], "m18": ["mag", "action"],
	"deagle": ["mag", "action"], "hti": ["mag", "action"], "m99": ["round", "action"], "xm500": ["mag", "action"],
	"svch": ["mag", "action"], "ballista": ["mag", "action"], "bolt": ["round", "action"], "cal50": ["mag", "action"],
	"deagle_silver": ["mag", "action"], "bolt_tan": ["mag", "action"], "cal50_tan": ["mag", "action"],
	"lmg_tan": ["mag", "cover", "handle"], "lmg_black": ["mag", "action"], "mossberg": ["round", "pump", "action"],
	"gauge12": ["round", "pump", "action"], "mac1014": ["round", "action"], "sawed_off": ["round", "pump", "action"],
	"chainsaw": ["chain"],
}
const ROCKET_HOLD := Vector3(0.300, 0.060, -0.030)

const HTI_MAG_SEAT := Vector3(-0.666, -0.046, 0.0)

static var _materials := {}

## The body rig holds weapons in a mirrored frame. This flips the model back so
## the ejection port and bolt stay on the weapon's right side.
var mirrored := false
## Local player, first-person view, loadout, and Gunsmith show the saved build.
var use_saved_build := false
## Gunsmith draws the working draft and the rail slot markers.
var preview_build := false
var preview_spec: Dictionary = {}
var preview_active := ""

var _kind := ""
var _mag: MeshInstance3D
var _round: MeshInstance3D
var _parts := {}
var _since_shot := -1.0
var _phase := -1.0
var _chain := 0.0
## The last shot emptied it, so a bolt or slide that locks open stays back.
var dry := false
## An RPG tube shows its rocket only while it is loaded.
var loaded := true


func show_kind(kind: String) -> void:
	_kind = kind
	_mag = null
	_round = null
	_parts.clear()
	_since_shot = -1.0
	_phase = -1.0
	dry = false
	loaded = true
	for child in get_children():
		child.free()
	visible = POINTS.has(kind)
	if not visible:
		return
	var model := Node3D.new()
	model.name = "Model"
	if mirrored:
		model.scale.z = -1.0
	add_child(model)
	_add_part(model, "Body", kind)
	for part: String in PARTS.get(kind, []):
		_parts[part] = _add_part(model, part.capitalize(), kind + "_" + part)
	_fit_sight(model, kind)
	_mag = _parts.get("mag")
	_round = _parts.get("round")
	if _round and kind != "rpg":
		_round.hide()
	var points: Array = POINTS[kind]
	for i in 3:
		var key: String = ["muzzle_local", "support_local", "grip_hand_local"][i]
		if i < points.size():
			set_meta(key, points[i])
		elif has_meta(key):
			remove_meta(key)
	if PISTOL_MAGS.has(kind):
		set_meta("pistol_mag_socket", PISTOL_MAGS[kind][0])
	_apply_build()


func _add_part(model: Node3D, title: String, file: String) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.name = title
	part.mesh = load(FOLDER + file + ".res") as Mesh
	part.material_override = material_for(_kind)
	if part.mesh == null:
		push_error("Weapon model failed to load: " + file)
	model.add_child(part)
	return part


func _apply_build() -> void:
	if not use_saved_build or not WeaponBuild.supports(_kind):
		return
	var spec: Dictionary = preview_spec if preview_build and not preview_spec.is_empty() else WeaponBuild.current()
	Attachments.apply(self, _kind, spec, preview_build, preview_active)
	var built: MeshInstance3D = Attachments.magazine_node(self)
	if built:
		_mag = built
		_parts["mag"] = built


## A sight on the rail, and the window of a red dot.
func _fit_sight(model: Node3D, kind: String) -> void:
	var gun: Dictionary = WeaponSights.DEFS.get(kind, {})
	if use_saved_build:
		var spec: Dictionary = preview_spec if preview_build and not preview_spec.is_empty() else WeaponBuild.current()
		gun = WeaponBuild.sight_def(kind, gun, spec)
	var seat := Vector2.ZERO
	if gun.has("optic"):
		seat = gun["optic"][1]
		var optic := MeshInstance3D.new()
		optic.name = "Optic"
		optic.mesh = load(FOLDER + String(gun["optic"][0]) + ".res") as Mesh
		optic.material_override = material_for(gun["optic"][0])
		optic.position = Vector3(seat.x, seat.y, 0.0)
		model.add_child(optic)
	if not gun.has("glass"):
		return
	var glass: Array = gun["glass"]
	var middle: Vector2 = seat + glass[0]
	var pane := MeshInstance3D.new()
	pane.name = "Glass"
	var sheet := QuadMesh.new()
	sheet.size = Vector2(glass[1], glass[2])
	pane.mesh = sheet
	pane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var clear := ShaderMaterial.new()
	clear.shader = GLASS
	clear.set_shader_parameter("size", sheet.size)
	clear.set_shader_parameter("corner", glass[3])
	var mark: Array = gun["mark"]
	clear.set_shader_parameter("mark", ["dot", "holo", "triangle"].find(mark[0]))
	clear.set_shader_parameter("mark_size", mark[1])
	clear.set_shader_parameter("tint", mark[2])
	pane.material_override = clear
	# The pane's own forward runs along the line of the sights.
	pane.transform = Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(middle.x, middle.y, 0.0))
	model.add_child(pane)


static func material_for(kind: String) -> ShaderMaterial:
	if not _materials.has(kind):
		var material := ShaderMaterial.new()
		material.shader = SHADER
		material.set_shader_parameter("mask", load(FOLDER + kind + "_mask.webp"))
		material.set_shader_parameter("grain", GRAIN)
		material.set_shader_parameter("stipple", STIPPLE)
		material.set_shader_parameter("wood", WOOD)
		_materials[kind] = material
	return _materials[kind]


## The gun has just gone off.
func fire() -> void:
	_since_shot = 0.0
	loaded = false


## Move every loose part. The reload phase is below zero when not reloading.
func animate(delta: float, phase: float, running: bool = false) -> void:
	if _kind == "":
		return
	if _since_shot >= 0.0:
		_since_shot += delta
	_phase = phase
	if phase >= 0.5:
		loaded = true
	pose_reload(phase)
	var gun: Dictionary = WeaponHandling.DEFS[_kind]
	var moving := WeaponHandling.cycle(_kind, _since_shot)
	var action := float(moving["action"])
	var lift := float(moving["lift"])
	var pump := float(moving["pump"])
	if dry and WeaponHandling.locks_open(_kind) and (phase >= 0.0 or _since_shot < 0.0 or _since_shot > 0.03):
		action = 1.0
	var handle := 0.0
	var cover := 0.0
	if phase >= 0.0:
		var steps := WeaponHandling.plan(_kind, dry)
		action = WeaponHandling.sample(steps["action"], phase, action)
		lift = WeaponHandling.sample(steps["lift"], phase)
		pump = WeaponHandling.sample(steps["pump"], phase)
		handle = WeaponHandling.sample(steps["handle"], phase)
		cover = WeaponHandling.sample(steps["cover"], phase)
	elif gun.get("open_bolt", false):
		# It fires from an open bolt, so the bolt waits at the back.
		action = 1.0 - action
	if _parts.has("action"):
		(_parts["action"] as Node3D).transform = _action_pose(gun, action, lift)
	if _parts.has("handle"):
		(_parts["handle"] as Node3D).position = Vector3(-float(gun.get("pull", 0.07)) * handle, 0.0, 0.0)
	if _parts.has("pump"):
		(_parts["pump"] as Node3D).position = Vector3(-float(gun["slide"]) * pump, 0.0, 0.0)
	if _parts.has("cover"):
		var hinge: Vector3 = gun["cover"]
		var turn := Basis(Vector3.BACK, -1.15 * cover)
		(_parts["cover"] as Node3D).transform = Transform3D(turn, hinge - turn * hinge)
	if _parts.has("chain"):
		# The links repeat, so sliding by less than one link reads as a running chain.
		_chain = fposmod(_chain + delta * 0.33, 0.0098) if running else 0.0
		(_parts["chain"] as Node3D).position = Vector3(_chain - 0.0049 if running else 0.0, sin(_chain * 3000.0) * 0.0006 if running else 0.0, 0.0)


func _action_pose(gun: Dictionary, back: float, lift: float) -> Transform3D:
	var axis: Vector2 = gun.get("axis", Vector2.ZERO)
	var pivot := Vector3(0.0, axis.x, axis.y)
	var turn := Basis(Vector3.RIGHT, WeaponHandling.LIFT * lift)
	return Transform3D(turn, pivot - turn * pivot + Vector3(-float(gun["travel"]) * back, 0.0, 0.0))


## Recoil right now: push back, muzzle rise, roll.
func recoil() -> Vector3:
	return WeaponHandling.recoil(_kind, _since_shot)


## Where each hand is going: [from, to, how far]. A place is a point on the gun,
## or "rest", "grip" or "belt", which only the body knows.
func left_hand() -> Array:
	if _phase < 0.0:
		return ["rest", "rest", 0.0]
	return _hand(WeaponHandling.plan(_kind, dry)["left"], "rest")


func right_hand() -> Array:
	if _phase >= 0.0:
		return _hand(WeaponHandling.plan(_kind, dry)["right"], "grip")
	var reach := float(WeaponHandling.cycle(_kind, _since_shot)["right"])
	return ["grip", _place("bolt") if reach > 0.0 else "grip", reach]


## How far the fore-end has moved, for the hand holding it.
func pump_offset() -> Vector3:
	return (_parts["pump"] as Node3D).position if _parts.has("pump") else Vector3.ZERO


## Top of a pistol's slide, wherever it is now.
func slide_point() -> Vector3:
	return (_parts["action"] as Node3D).transform * (WeaponHandling.DEFS[_kind]["rack"] as Vector3)


func _hand(track: Array, home: String) -> Array:
	var move := WeaponHandling.hand(track, _phase, home)
	return [_place(move[0]), _place(move[1]), move[2]]


func _place(spot: Variant) -> Variant:
	if not spot is String or spot in ["rest", "grip", "belt"]:
		return spot
	var gun: Dictionary = WeaponHandling.DEFS[_kind]
	match String(spot):
		"mag":
			return _mag.transform * (gun["hold"] as Vector3)
		"handle":
			return (_parts["handle"] as Node3D).transform * (gun["handle"] as Vector3)
		"bolt":
			return (_parts["action"] as Node3D).transform * (gun["bolt"] as Vector3)
		"latch":
			return (_parts["cover"] as Node3D).transform * (gun["latch"] as Vector3)
		"round":
			return _round.position + (ROCKET_HOLD if _kind == "rpg" else Vector3(-0.030, -0.012, -0.004))
	return "rest"


## Move whatever leaves the weapon during a reload. A phase below zero seats it.
func pose_reload(phase: float) -> void:
	if _kind == "hti":
		pose_hti_magazine(phase)
	elif PISTOL_MAGS.has(_kind):
		pose_pistol_magazine(phase)
	elif _mag:
		_pose_magazine(phase)
	elif _round:
		_pose_round(phase)


func _pose_magazine(phase: float) -> void:
	_mag.visible = true
	_mag.transform = Transform3D.IDENTITY
	if phase < 0.0:
		return
	var gun: Dictionary = WeaponHandling.DEFS[_kind]
	var steps := WeaponHandling.plan(_kind, dry)
	var gap := WeaponHandling.sample(steps["gap"], phase)
	_mag.visible = phase < float(steps["hidden"][0]) or phase > float(steps["hidden"][1])
	var out: Vector3 = gun["out"]
	var rock := float(gun.get("rock", 0.0))
	var pivot: Vector3 = gun.get("pivot", gun["hold"])
	var returning := phase > float(steps["hidden"][0])
	# A rocking magazine tips about its front lip before it drops. A straight one
	# slides along the well, and only swings aside once it is clear.
	var tip := rock * smoothstep(0.0, 0.42, gap)
	var drop := smoothstep(0.30, 1.0, gap) if rock > 0.0 else gap
	var clear := smoothstep(0.45, 1.0, gap)
	if rock == 0.0:
		tip = (-0.16 if returning else 0.10) * clear
	# It travels to and from the belt with the hand.
	var stow := WeaponHandling.sample(steps["stow"], phase)
	var offset := out * drop + Vector3(0.0, 0.0, -0.045) * clear + Vector3(-0.16, -0.16, -0.05) * stow
	var turn := Basis(Vector3.BACK, tip)
	_mag.transform = Transform3D(turn, pivot + offset - turn * pivot)


func _pose_round(phase: float) -> void:
	if _kind == "rpg":
		_round.visible = loaded if phase < 0.0 else phase > 0.33
		_round.position = Vector3.ZERO
		if phase >= 0.0:
			var mouth := Vector3(0.330, 0.0, 0.0)
			var up := smoothstep(0.34, 0.54, phase)
			_round.position = Vector3(0.12, -0.42, -0.20).lerp(mouth, up) - mouth * smoothstep(0.55, 0.73, phase)
		return
	_round.visible = false
	if phase < 0.0:
		return
	var gun: Dictionary = WeaponHandling.DEFS[_kind]
	if _kind == "m99":
		var breech: Vector3 = gun["breech"]
		var side := breech + Vector3(0.03, 0.05, -0.12)
		_round.visible = phase > 0.43 and phase < 0.76
		_round.position = side.lerp(breech, smoothstep(0.48, 0.60, phase)) + Vector3(0.060, 0.0, 0.0) * smoothstep(0.60, 0.67, phase)
		return
	var loads: Array = WeaponHandling.plan(_kind, dry)["loads"]
	var turn := (phase - float(loads[0])) / float(loads[1])
	var u := clampf(turn - floorf(turn), 0.0, 1.0)
	var inside := turn >= 0.0 and turn < float(loads[2])
	var target: Vector3
	var low: Vector3
	if gun.has("port"):
		target = gun["port"]
		low = target + Vector3(-0.050, -0.110, -0.035)
	else:
		target = gun["breech"]
		low = target + Vector3(-0.020, 0.070, -0.060)
	if not inside:
		_round.position = low
		return
	_round.visible = u > 0.10 and u < 0.80
	var push := Vector3(0.045, 0.0, 0.0) if gun.has("port") else Vector3(0.0, -0.022, 0.0)
	_round.position = low.lerp(target, smoothstep(0.10, 0.56, u) * (1.0 - smoothstep(0.82, 1.0, u))) + push * smoothstep(0.56, 0.76, u) * (1.0 - smoothstep(0.82, 1.0, u))


func _pistol_mag_insert_amount(phase: float) -> float:
	return smoothstep(0.63, Weapons.GLOCK_MAG_SEATED if _kind == "glock" else 0.81, phase)


func pistol_mag_offset(phase: float) -> Vector3:
	if not PISTOL_MAGS.has(_kind):
		return Vector3.ZERO
	var slide: Vector3 = PISTOL_MAGS[_kind][1]
	if phase < 0.44:
		return slide * (-0.25 * smoothstep(0.12, 0.34, phase))
	var gap := 1.0 - _pistol_mag_insert_amount(phase)
	var approach := smoothstep(0.50, 0.63, phase)
	# The new magazine is briefly visible below the grip, then moves up into its
	# seat. It is in line with the grip before its top reaches the opening.
	var aside := smoothstep(0.62, 1.0, gap)
	var lateral := 0.12 if _kind == "glock" else 0.067
	return slide * (-(0.34 - 0.05 * approach) * gap) + Vector3(-0.05 * (1.0 - approach), 0.0, lateral) * aside


func pose_pistol_magazine(phase: float) -> void:
	if not is_instance_valid(_mag):
		return
	_mag.visible = phase < 0.38 or phase > 0.56
	if phase < 0.0 or phase > 0.99:
		_mag.transform = Transform3D.IDENTITY
		return
	var tilt := 0.0 if phase < 0.44 else -0.24 * smoothstep(0.62, 1.0, 1.0 - _pistol_mag_insert_amount(phase))
	_place_magazine(get_meta("pistol_mag_socket"), pistol_mag_offset(phase), tilt)


# Magazine meshes sit in weapon space, so turn them about their seat.
func _place_magazine(seat: Vector3, offset: Vector3, tilt: float) -> void:
	if mirrored:
		offset.z = -offset.z
	var turn := Basis(Vector3.BACK, tilt)
	_mag.transform = Transform3D(turn, seat + offset - turn * seat)


func _hti_mag_pose(phase: float) -> Vector3:
	if phase < 0.44:
		return HTI_MAG_SEAT + Vector3.DOWN * (0.19 * smoothstep(0.12, 0.33, phase))
	var gap := 1.0 - smoothstep(0.64, 0.81, phase)
	return HTI_MAG_SEAT + Vector3(0.025, -0.22, 0.04) * gap


func hti_mag_hand(phase: float) -> Vector3:
	return _hti_mag_pose(phase) + Vector3(-0.015, -0.054, 0.087)


func pose_hti_magazine(phase: float) -> void:
	if not is_instance_valid(_mag):
		return
	_mag.visible = phase < 0.37 or phase > 0.56
	var tilt := -0.14 * (1.0 - smoothstep(0.64, 0.81, phase)) if phase > 0.56 else 0.0
	_place_magazine(HTI_MAG_SEAT, _hti_mag_pose(phase) - HTI_MAG_SEAT, tilt)

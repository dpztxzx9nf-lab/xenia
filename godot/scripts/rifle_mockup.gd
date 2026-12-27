extends Node3D

# The weapon models. X runs along the barrel, Y is up, and the origin sits in the pistol grip.
# Each weapon is one mesh with a baked mask, and they all share one material shader.
# Magazines that move during a reload are separate meshes in the same space.

const Attachments := preload("res://scripts/weapon_attachments.gd")
const Finish := preload("res://scripts/weapon_finish.gd")
const Forge := preload("res://scripts/weapon_forge.gd")
const Guns := preload("res://scripts/forge_guns.gd")
const Mods := preload("res://scripts/weapon_mods/weapon_mod_meshes.gd")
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
	"rattler": [Vector3(0.457, 0.127, 0.0), Vector3(0.295, 0.090, 0.03), LONG_GRIP],
	"uzi": [Vector3(0.448, 0.144, 0.0), Vector3(0.210, 0.095, 0.03), LONG_GRIP],
	"rpg": [Vector3(0.526, 0.097, 0.0), Vector3(-0.128, 0.018, 0.03), Vector3(0.0, -0.01, -0.02)],
	"glock": [Vector3(0.353, 0.183, 0.0), PISTOL_SUPPORT, PISTOL_GRIP],
	"mpx": [Vector3(0.431, 0.180, 0.0), Vector3(0.22, 0.10, 0.03), LONG_GRIP],
	"deagle": [Vector3(0.429, 0.212, 0.0), PISTOL_SUPPORT, PISTOL_GRIP],
	"svch": [Vector3(0.795, 0.099, 0.0), Vector3(0.219, 0.076, 0.03), LONG_GRIP],
	"bolt": [Vector3(0.767, 0.053, 0.0), Vector3(0.280, -0.012, 0.03), LONG_GRIP],
	"lmg_tan": [Vector3(0.848, 0.143, 0.0), Vector3(0.200, 0.016, 0.03), LONG_GRIP],
	"mossberg": [Vector3(0.740, 0.053, 0.0), Vector3(0.330, -0.010, 0.03), LONG_GRIP],
	"mac1014": [Vector3(0.820, 0.128, 0.0), Vector3(0.405, 0.090, 0.03), LONG_GRIP],
	"sawed_off": [Vector3(0.678, 0.065, 0.0), Vector3(0.467, 0.030, 0.03), LONG_GRIP],
	"chainsaw": [Vector3(0.770, 0.005, 0.0), Vector3(0.255, 0.193, 0.03), LONG_GRIP],
	"cal50": [Vector3(0.945, 0.101, 0.0), Vector3(0.355, 0.052, 0.03), LONG_GRIP],
	"revolver": [Vector3(0.222, Guns.BORE, 0.0), PISTOL_SUPPORT, PISTOL_GRIP],
	"crossbow": [Vector3(0.480, Guns.GROOVE, 0.0), Vector3(0.250, 0.040, 0.03), LONG_GRIP],
	# Hand weapons only have a tip.
	"combat_knife": [Vector3(0.238, 0.0, 0.0)], "camp_hatchet": [Vector3(0.250, 0.0, 0.0)],
	"crowbar": [Vector3(0.400, 0.0, 0.0)], "baseball_bat": [Vector3(0.680, 0.0, 0.0)],
	"iron_club": [Vector3(0.790, 0.0, 0.0)], "machete": [Vector3(0.520, 0.0, 0.0)],
	"fire_axe": [Vector3(0.480, 0.0, 0.0)],
}

# Magazine base, and the direction the magazine slides into the grip.
const PISTOL_MAGS := {
	"glock": [Vector3(-0.038, -0.083, 0.0), Vector3(0.281, 0.960, 0.0)],
	"deagle": [Vector3(0.0, -0.087, 0.0), Vector3(0.122, 0.993, 0.0)],
}

# Meshes that move, besides the body. Each file is <kind>_<part>.res.
const PARTS := {
	"m4": ["mag", "action", "handle"], "ak": ["mag", "action"], "scar": ["mag", "action"],
	"rattler": ["mag", "action", "handle"], "uzi": ["mag", "action", "handle"],
	"mpx": ["mag", "action", "handle"], "rpg": ["round"], "glock": ["mag", "action"],
	"deagle": ["mag", "action"],
	"svch": ["mag", "action"], "bolt": ["round", "action"], "cal50": ["mag", "action"],
	"lmg_tan": ["mag", "cover", "handle"], "mossberg": ["round", "pump", "action"],
	"mac1014": ["round", "action"], "sawed_off": ["round", "pump", "action"],
	"chainsaw": ["chain"],
	"revolver": ["cylinder", "crane", "cases", "loader", "hammer", "trigger"],
	"crossbow": ["limb_r", "limb_l", "cord_r", "cord_l", "round"],
}
# Raised parts sculpted over the models by tools/sculpt_weapons.gd, in <kind>_sculpt_<group>.res.
# A group named after a moving piece rides on it. The rest stand on the body.
const SCULPT := {
	"m4": ["body", "muzzle", "stock", "mag", "handle"], "ak": ["body", "muzzle", "stock", "mag"],
	"scar": ["body", "muzzle", "stock", "mag"], "rattler": ["body", "muzzle", "stock", "mag"],
	"mpx": ["body", "muzzle", "stock", "mag", "handle"], "uzi": ["body", "muzzle", "stock", "mag", "handle"],
	"mossberg": ["body", "muzzle", "pump"], "mac1014": ["body", "muzzle"], "sawed_off": ["body", "pump"],
	"svch": ["body", "muzzle", "mag"], "bolt": ["body", "muzzle", "mag"], "cal50": ["body", "muzzle", "mag"],
	"lmg_tan": ["body", "muzzle", "mag"], "glock": ["body", "action", "muzzle", "mag"], "deagle": ["body", "action", "mag"],
}
# The Gunsmith choice that leaves each of these groups in place.
const SCULPT_STOCK := {"muzzle": ["muzzle", "flash_hider"], "stock": ["stock", "standard"], "mag": ["magazine", "standard"]}
# Past this many metres the raised parts are smaller than a pixel or two, so they are not drawn.
const SCULPT_RANGE := 28.0
const ROCKET_HOLD := Vector3(0.300, 0.060, -0.030)
# How far the revolver's cylinder rolls out, how far back its hammer goes, and how far its
# trigger is pulled, in radians.
const ROLL_OUT := -1.90
const COCKED := 0.55
const PULL := -0.24
# How far the drawn string bends each limb, and where the string crosses the rail at rest.
const LIMB_BEND := 0.30
const CORD_REST := 0.355

static var _materials := {}

## The body rig holds weapons in a mirrored frame. This flips the model back so
## the ejection port and bolt stay on the weapon's right side.
var mirrored := false
## Local player, first-person view, loadout, and Gunsmith show the saved build.
var use_saved_build := false
## Gunsmith shows a build that is not saved yet, and marks the free sockets of one category.
var preview_spec: Dictionary = {}
var preview_active := ""

var _kind := ""
var _mag: MeshInstance3D
var _round: MeshInstance3D
var _parts := {}
var _since_shot := -1.0
var _roll_side := 1.0
var _phase := -1.0
var _chain := 0.0
## The last shot emptied it, so a bolt or slide that locks open stays back.
var dry := false
## An RPG tube shows its rocket only while it is loaded.
var loaded := true
var _rounds: MeshInstance3D
var _magnifier: Node3D


func show_kind(kind: String) -> void:
	_kind = kind
	_mag = null
	_round = null
	_parts.clear()
	_since_shot = -1.0
	_phase = -1.0
	dry = false
	loaded = true
	_rounds = null
	_magnifier = null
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
	var build := {}
	if use_saved_build and WeaponBuild.supports(kind):
		build = preview_spec if not preview_spec.is_empty() else WeaponBuild.worn(kind)
	_add_part(model, "Body", kind, build)
	for part: String in PARTS.get(kind, []):
		_parts[part] = _add_part(model, part.capitalize(), kind + "_" + part, build)
	_fit_sculpt(model, kind, build)
	_fit_sight(model, kind, build)
	_mag = _parts.get("mag")
	_round = _parts.get("round")
	if _round and kind not in ["rpg", "crossbow"]:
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
	for key: String in ["grip_hold", "grip_rest"]:
		if has_meta(key):
			remove_meta(key)
	if kind in ["revolver", "crossbow"]:
		# Their moving parts are modelled about their own pins, so they need placing at once.
		animate(0.0, -1.0)
	if build.is_empty():
		if use_saved_build:
			Mods.fit_melee(model, kind)
		_dress_skin(model, kind, build)
		return
	Attachments.fit(self, model, kind, build, _parts)
	if build.has("mods"):
		Mods.fit_gun(self, model, kind, build, _parts)
	if preview_active != "":
		Attachments.mark(model, kind, build, preview_active)
	if _mag:
		_rounds = _mag.get_node_or_null("Rounds")
	_magnifier = model.get_node_or_null("Attachments/MagnifierMount/Magnifier")
	_dress_skin(model, kind, build)


## Shader skin only. The mesh, cuts, and attachment layout stay as they were.
func _dress_skin(model: Node3D, kind: String, build: Dictionary) -> void:
	var finish := "standard"
	if not build.is_empty():
		finish = String(build.get("finish", "standard"))
	elif not preview_spec.is_empty():
		finish = String(preview_spec.get("finish", "standard"))
	elif use_saved_build:
		finish = WeaponBuild.finish_of(kind)
	Finish.dress_skin(self, finish)


func _add_part(model: Node3D, title: String, file: String, build: Dictionary) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.name = title
	if not build.is_empty():
		part.mesh = Attachments.body_mesh(file, _kind, build)
	else:
		part.mesh = Forge.mesh(file) if Forge.has(file) else load(FOLDER + file + ".res") as Mesh
	part.material_override = material_for(_kind)
	if part.mesh == null:
		push_error("Weapon model failed to load: " + file)
	model.add_child(part)
	return part


## The sculpted parts, in the weapon's finish. Any that a Gunsmith part replaces stay off.
func _fit_sculpt(model: Node3D, kind: String, build: Dictionary) -> void:
	for group: String in SCULPT.get(kind, []):
		if not build.is_empty() and SCULPT_STOCK.has(group):
			var need: Array = SCULPT_STOCK[group]
			if String(build[need[0]]) != need[1]:
				continue
		var piece := MeshInstance3D.new()
		piece.name = "Sculpt" + group.capitalize()
		var file := "%s_sculpt_%s" % [kind, group]
		piece.mesh = Attachments.body_mesh(file, kind, build) if not build.is_empty() else load(FOLDER + file + ".res") as Mesh
		piece.material_override = Attachments.material()
		piece.visibility_range_end = SCULPT_RANGE
		(_parts[group] if _parts.has(group) else model).add_child(piece)


## A sight on the rail, and the window of a red dot.
func _fit_sight(model: Node3D, kind: String, build: Dictionary) -> void:
	var gun: Dictionary = WeaponSights.DEFS.get(kind, {})
	if not build.is_empty():
		gun = WeaponBuild.sight_def(kind, gun, build)
	var on: Node3D = _parts[gun["on"]] if gun.has("on") else model
	var fit := float(gun.get("fit", 1.0))
	var seat := Vector2.ZERO
	if gun.has("optic"):
		seat = gun["optic"][1]
		var optic := MeshInstance3D.new()
		optic.name = "Optic"
		optic.mesh = load(FOLDER + String(gun["optic"][0]) + ".res") as Mesh
		optic.material_override = material_for(gun["optic"][0])
		optic.position = Vector3(seat.x, seat.y, 0.0)
		optic.scale = Vector3.ONE * fit
		on.add_child(optic)
	if not gun.has("glass"):
		return
	var glass: Array = gun["glass"]
	var middle: Vector2 = seat + glass[0] * fit
	var pane := MeshInstance3D.new()
	pane.name = "Glass"
	var sheet := QuadMesh.new()
	sheet.size = Vector2(glass[1], glass[2]) * fit
	pane.mesh = sheet
	pane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var clear := ShaderMaterial.new()
	clear.shader = GLASS
	clear.set_shader_parameter("size", sheet.size)
	clear.set_shader_parameter("corner", glass[3] * fit)
	var mark: Array = gun["mark"]
	clear.set_shader_parameter("mark", ["dot", "holo", "triangle"].find(mark[0]))
	clear.set_shader_parameter("mark_size", mark[1])
	clear.set_shader_parameter("tint", mark[2])
	pane.material_override = clear
	# The pane's own forward runs along the line of the sights.
	pane.transform = Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(middle.x, middle.y, 0.0))
	on.add_child(pane)


## Swing the magnifier in behind the sight as the weapon comes up, and out of the way after.
func magnify(raised: float) -> void:
	if _magnifier:
		_magnifier.rotation.x = 1.75 * (1.0 - smoothstep(0.15, 0.85, raised))


## Show how full a window magazine is.
func show_rounds(share: float) -> void:
	if _rounds:
		Attachments.show_rounds(_rounds, share)


static func material_for(kind: String) -> ShaderMaterial:
	if Forge.has(kind):
		return Attachments.material()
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
	_roll_side = -_roll_side
	loaded = false


## Move every loose part. The reload phase is below zero when not reloading.
func animate(delta: float, phase: float, running: bool = false) -> void:
	if not WeaponHandling.DEFS.has(_kind):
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
	if _kind == "revolver":
		_pose_revolver(phase)
	elif _kind == "crossbow":
		_pose_string(phase)
	if _parts.has("chain"):
		# The links repeat, so sliding by less than one link reads as a running chain.
		_chain = fposmod(_chain + delta * 0.33, 0.0098) if running else 0.0
		(_parts["chain"] as Node3D).position = Vector3(_chain - 0.0049 if running else 0.0, sin(_chain * 3000.0) * 0.0006 if running else 0.0, 0.0)


func _action_pose(gun: Dictionary, back: float, lift: float) -> Transform3D:
	var axis: Vector2 = gun.get("axis", Vector2.ZERO)
	var pivot := Vector3(0.0, axis.x, axis.y)
	var turn := Basis(Vector3.RIGHT, WeaponHandling.LIFT * lift)
	return Transform3D(turn, pivot - turn * pivot + Vector3(-float(gun["travel"]) * back, 0.0, 0.0))


## The hammer falls with the shot. Thumbing it back turns the next chamber into line.
func _pose_revolver(phase: float) -> void:
	var u := clampf(_since_shot / Weapons.cycle_time(_kind), 0.0, 1.0) if _since_shot >= 0.0 else 1.0
	var next := 0.0 if dry else smoothstep(0.42, 0.82, u)
	var hammer := next
	var out := 0.0
	var eject := 0.0
	var load_from := 0.0
	var fresh := true
	if phase >= 0.0:
		var steps := WeaponHandling.plan(_kind, dry)
		out = WeaponHandling.sample(steps["swing"], phase)
		eject = WeaponHandling.sample(steps["eject"], phase)
		load_from = WeaponHandling.sample(steps["load"], phase)
		fresh = phase < float(steps["hidden"][0]) or phase > float(steps["hidden"][1])
		hammer = maxf(hammer * (1.0 - smoothstep(0.0, 0.07, phase)), WeaponHandling.sample(steps["cock"], phase))
		next = 0.0
	var crane := _turned(Vector3(0.0, Guns.CRANE.x, Guns.CRANE.y), Basis(Vector3.RIGHT, ROLL_OUT * out))
	_put("crane", crane)
	_put("cylinder", crane * _turned(Vector3(0.0, Guns.DRUM, 0.0), Basis(Vector3.RIGHT, TAU / 6.0 * next)))
	_put("cases", crane * Transform3D(Basis.IDENTITY, Vector3(-0.034 * eject, 0.0, 0.0)))
	(_parts["cases"] as Node3D).visible = fresh
	(_parts["loader"] as Node3D).visible = phase > 0.49 and not fresh
	var stow := 1.0 - smoothstep(0.48, 0.58, phase)
	_put("loader", Transform3D(Basis.IDENTITY, Vector3(-0.080, -0.022, -0.012) * load_from + Vector3(-0.10, -0.18, -0.05) * stow) * crane)
	_put("hammer", _turned(Vector3(Guns.HAMMER_PIN.x, Guns.HAMMER_PIN.y, 0.0), Basis(Vector3.BACK, COCKED * hammer)))
	var pull := 1.0 - smoothstep(0.16, 0.42, u) if _since_shot >= 0.0 else 0.0
	_put("trigger", _turned(Vector3(Guns.TRIGGER_PIN.x, Guns.TRIGGER_PIN.y, 0.0), Basis(Vector3.BACK, PULL * pull)))


## Bend the limbs and run the string from their tips to wherever its middle is.
func _pose_string(phase: float) -> void:
	var drawn := _drawn(phase)
	var nock := Vector3(lerpf(CORD_REST, Guns.NOCK, drawn), Guns.GROOVE, 0.0)
	for side: float in [1.0, -1.0]:
		var bend := Basis(Vector3.UP, -LIMB_BEND * drawn * side)
		var pin := Vector3(Guns.LIMB_ROOT.x, Guns.LIMB_ROOT.y, Guns.LIMB_ROOT.z * side)
		var title := "r" if side > 0.0 else "l"
		_put("limb_" + title, Transform3D(bend, pin))
		var tip := pin + bend * Vector3(Guns.LIMB_TIP.x - 0.012, Guns.LIMB_TIP.y, Guns.LIMB_TIP.z * side)
		var along := nock - tip
		var up := along.cross(Vector3.UP).cross(along).normalized()
		_put("cord_" + title, Transform3D(Basis(along, up, along.normalized().cross(up)), tip))


## How far back the string is: held by the latch while loaded, and humming for a moment
## after it is let go.
func _drawn(phase: float) -> float:
	if phase >= 0.0:
		return WeaponHandling.sample(WeaponHandling.plan(_kind, dry)["draw"], phase)
	if _since_shot < 0.0 or loaded:
		return 1.0 if loaded else 0.0
	return 1.0 - _since_shot / 0.022 if _since_shot < 0.022 else -0.07 * exp(-(_since_shot - 0.022) * 16.0) * sin(_since_shot * 150.0)


func _put(part: String, at: Transform3D) -> void:
	(_parts[part] as Node3D).transform = at


func _turned(pivot: Vector3, turn: Basis) -> Transform3D:
	return Transform3D(turn, pivot - turn * pivot)


## Recoil right now: push back, muzzle rise, roll. It rolls the other way each shot.
func recoil() -> Vector3:
	return WeaponHandling.recoil(_kind, _since_shot) * Vector3(1.0, 1.0, _roll_side)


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
			if _kind == "crossbow":
				return _round.position + Vector3(Guns.NOCK + 0.190, Guns.GROOVE - 0.004, -0.012)
			return _round.position + (ROCKET_HOLD if _kind == "rpg" else Vector3(-0.030, -0.012, -0.004))
		"cylinder":
			return (_parts["crane"] as Node3D).transform * Vector3(0.043, Guns.DRUM - 0.010, -0.020)
		"loader":
			return (_parts["loader"] as Node3D).transform * Vector3(0.002, Guns.DRUM, 0.0)
		"cord":
			return Vector3(lerpf(CORD_REST, Guns.NOCK, _drawn(_phase)), Guns.GROOVE + 0.006, -0.035)
	return "rest"


## Move whatever leaves the weapon during a reload. A phase below zero seats it.
func pose_reload(phase: float) -> void:
	if PISTOL_MAGS.has(_kind):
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
	if _kind == "crossbow":
		# Laid in ahead of the latch, then slid back until the string sits in its nock.
		var steps := WeaponHandling.plan(_kind, dry)
		_round.visible = loaded if phase < 0.0 else phase > float(steps["hidden"][1])
		_round.position = Vector3.ZERO
		if phase >= 0.0:
			var left := WeaponHandling.sample(steps["load"], phase)
			_round.position = Vector3(0.100 * smoothstep(0.0, 0.6, left), 0.050 * smoothstep(0.55, 1.0, left), 0.0) \
				+ Vector3(-0.16, -0.42, -0.15) * (1.0 - smoothstep(0.555, 0.69, phase))
		return
	_round.visible = false
	if phase < 0.0:
		return
	var gun: Dictionary = WeaponHandling.DEFS[_kind]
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


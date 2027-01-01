extends Node3D

# The weapon models. X runs along the barrel, Y is up, and the origin sits in the pistol grip.
# Each weapon is one mesh with a baked mask, and they all share one material shader.
# Magazines that move during a reload are separate meshes in the same space.

const Attachments := preload("res://scripts/weapon_attachments.gd")
const Finish := preload("res://scripts/weapon_finish.gd")
const Forge := preload("res://scripts/weapon_forge.gd")
const Guns := preload("res://scripts/forge_guns.gd")
const Mods := preload("res://scripts/weapon_mods/weapon_mod_meshes.gd")
const Registry := preload("res://scripts/weapon_mods/blueprint_registry.gd")
const FOLDER := "res://mockup_assets/weapons/"
const SHADER := preload("res://shaders/weapon.gdshader")
const GLASS := preload("res://shaders/sight_glass.gdshader")
const CLEAR := preload("res://shaders/shield_pane.gdshader")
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
	"mp5": [Vector3(0.396, 0.1613, 0.0), Vector3(0.25, 0.14, 0.03), LONG_GRIP],
	"aug": [Vector3(0.396, 0.1457, 0.0), Vector3(0.27, 0.11, 0.03), LONG_GRIP],
	"tavor": [Vector3(0.481, 0.113, 0.0), Vector3(0.235, 0.060, 0.03), LONG_GRIP],
	"mp7": [Vector3(0.260, 0.0764, 0.0), Vector3(0.140, 0.020, 0.03), LONG_GRIP],
	"spas12": [Vector3(0.808, 0.128, 0.0), Vector3(0.400, 0.056, 0.03), LONG_GRIP],
	"m18": [Vector3(0.296, 0.179, 0.0), PISTOL_SUPPORT, PISTOL_GRIP],
	"ruger22": [Vector3(0.601, 0.052, 0.0), Vector3(0.300, 0.000, 0.03), LONG_GRIP],
	"mini14": [Vector3(0.636, 0.052, 0.0), Vector3(0.300, 0.000, 0.03), LONG_GRIP],
	"lever3030": [Vector3(0.658, 0.056, 0.0), Vector3(0.285, 0.010, 0.03), LONG_GRIP],
	"m1911": [Vector3(0.296, 0.178, 0.0), PISTOL_SUPPORT, PISTOL_GRIP],
	"honeybadger": [Vector3(0.5205, 0.172, 0.0), Vector3(0.290, 0.120, 0.03), LONG_GRIP],
	"galil": [Vector3(0.558, 0.0655, 0.0), Vector3(0.300, 0.030, 0.03), LONG_GRIP],
	"mp9": [Vector3(0.2255, 0.076, 0.0), Vector3(0.133, -0.030, 0.03), LONG_GRIP],
	"staccato": [Vector3(0.291, 0.178, 0.0), PISTOL_SUPPORT, PISTOL_GRIP],
	"mcx_spear": [Vector3(0.6455, 0.172, 0.0), Vector3(0.340, 0.120, 0.03), LONG_GRIP],
	"vss": [Vector3(0.613, 0.068, 0.0), Vector3(0.240, 0.030, 0.03), LONG_GRIP],
	"ksg": [Vector3(0.368, 0.118, 0.0), Vector3(0.235, 0.054, 0.03), LONG_GRIP],
	"m79": [Vector3(0.455, 0.0516, 0.0), Vector3(0.31, 0.0, 0.03), LONG_GRIP],
	"mgl": [Vector3(0.500, 0.152, 0.0), Vector3(0.405, 0.085, 0.03), LONG_GRIP],
	"deagle": [Vector3(0.429, 0.212, 0.0), PISTOL_SUPPORT, PISTOL_GRIP],
	"svch": [Vector3(0.795, 0.099, 0.0), Vector3(0.219, 0.076, 0.03), LONG_GRIP],
	"bolt": [Vector3(0.767, 0.053, 0.0), Vector3(0.280, -0.012, 0.03), LONG_GRIP],
	"lmg_tan": [Vector3(0.848, 0.143, 0.0), Vector3(0.200, 0.016, 0.03), LONG_GRIP],
	"mossberg": [Vector3(0.740, 0.053, 0.0), Vector3(0.330, -0.010, 0.03), LONG_GRIP],
	"mac1014": [Vector3(0.820, 0.128, 0.0), Vector3(0.405, 0.090, 0.03), LONG_GRIP],
	"sawed_off": [Vector3(0.678, 0.065, 0.0), Vector3(0.467, 0.030, 0.03), LONG_GRIP],
	"pipe_shotgun": [Vector3(0.455, 0.0516, 0.0), Vector3(0.31, 0.0, 0.03), LONG_GRIP],
	"chainsaw": [Vector3(0.770, 0.005, 0.0), Vector3(0.255, 0.193, 0.03), LONG_GRIP],
	"cal50": [Vector3(0.945, 0.101, 0.0), Vector3(0.355, 0.052, 0.03), LONG_GRIP],
	"revolver": [Vector3(0.192, Guns.BORE, 0.0), PISTOL_SUPPORT, PISTOL_GRIP],
	"bow": [Vector3(0.560, 0.060, 0.0), Vector3(0.445, -0.020, 0.0), Vector3(0.297, 0.060, 0.0)],
	"crossbow": [Vector3(0.480, Guns.GROOVE, 0.0), Vector3(0.250, 0.040, 0.03), LONG_GRIP],
	"flamethrower": [Vector3(0.580, 0.090, 0.0), Vector3(0.330, 0.060, 0.03), LONG_GRIP],
	# Hand weapons only have a tip.
	"combat_knife": [Vector3(0.238, 0.0, 0.0)], "camp_hatchet": [Vector3(0.250, 0.0, 0.0)],
	"crowbar": [Vector3(0.400, 0.0, 0.0)], "baseball_bat": [Vector3(0.680, 0.0, 0.0)], "nail_bat": [Vector3(0.680, 0.0, 0.0)],
	"iron_club": [Vector3(0.790, 0.0, 0.0)], "machete": [Vector3(0.520, 0.0, 0.0)],
	"fire_axe": [Vector3(0.480, 0.0, 0.0)], "sledgehammer": [Vector3(0.500, 0.0, 0.0)],
	"katana": [Vector3(0.830, 0.050, 0.0)], "spear": [Vector3(0.980, 0.0, 0.0)],
	"shovel": [Vector3(0.530, 0.0, 0.0)], "riot_shield": [Vector3(0.0, -0.080, 0.0)],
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
	"chainsaw": ["chain"], "mp5": ["mag", "action", "handle"], "aug": ["mag", "action", "handle"],
	"tavor": ["mag", "action", "handle"], "mp7": ["mag", "action", "handle"], "m18": ["mag", "action"],
	"spas12": ["round", "action"],
	"ruger22": ["mag", "action"], "mini14": ["mag", "action"], "m1911": ["mag", "action"],
	"lever3030": ["round", "action", "lever", "hammer"],
	"honeybadger": ["mag", "action", "handle"], "galil": ["mag", "action", "handle"],
	"mp9": ["mag", "action", "handle"], "staccato": ["mag", "action"],
	"mcx_spear": ["mag", "action", "handle"], "vss": ["mag", "action"], "ksg": ["round", "pump", "action"],
	"m79": ["barrel", "round"], "pipe_shotgun": ["barrel", "round"], "mgl": ["front", "cylinder", "round"],
	"revolver": ["cylinder", "crane", "cases", "loader", "hammer", "trigger"],
	"bow": ["limb_u", "limb_d", "cam_u", "cam_d", "cord_u", "cord_d", "cable", "round"],
	"crossbow": ["limb_r", "limb_l", "cord_r", "cord_l", "round"], "riot_shield": ["pane"],
	"flamethrower": ["mag"],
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
const SCULPT_STOCK := {"muzzle": ["muzzle", "flash_hider"], "stock": ["stock", "standard"], "mag": ["magazine", "standard", "quick", "coupled"]}
# Past this many metres the raised parts are smaller than a pixel or two, so they are not drawn.
const SCULPT_RANGE := 28.0
# How far the revolver's cylinder rolls out, how far back its hammer goes, and how far its
# trigger is pulled, in radians.
const ROLL_OUT := -1.90
const COCKED := 0.55
const PULL := -0.24
# How far the drawn string bends each limb, and where the string crosses the rail at rest.
const LIMB_BEND := 0.30
const CORD_REST := 0.355

# The bow: where its string is at rest and at full draw, how high the arrow lies, and its middle.
const STRING_REST := 0.297
const STRING_BACK := -0.160
const ARROW_LINE := 0.060
const BOW_MIDDLE := 0.030
const DRAWN := 0.95  # The share of the phase below zero that is a full draw.
# How far the .30-30's lever is thrown down and forward, and how far its hammer falls.
const THROW := 0.95
const FALL := -0.50

# The barrel of the M79, and that of the pipe shotgun, tips about its hinge. The six-shot launcher's front half swings out to the left
# about the bar on top, and its cylinder turns about its own middle: how far, and where.
const TIP := -0.62
const HINGE := Vector3(0.2036, 0.0106, 0.0)
const SWING_OUT := 1.25
const BAR := Vector3(0.0, 0.2055, 0.0)
const DRUM := Vector3(0.0, 0.105, 0.0)
const CHAMBER := 0.047  # From the middle of the cylinder to the middle of a chamber.
const LOADING := -PI / 3.0  # The chamber that is uppermost, and loaded, while it hangs open.

static var _materials := {}

## The body rig holds weapons in a mirrored frame. This flips the model back so
## the ejection port and bolt stay on the weapon's right side.
var mirrored := false
## Local player, first-person view, loadout, and Gunsmith show the saved build.
var use_saved_build := false
## Gunsmith shows a build that is not saved yet, and marks the free sockets of one category.
var preview_spec: Dictionary = {}
var preview_active := ""
## What another player's game says is on their gun, and which gun that is. See heard() in weapon_build.gd.
var told: Dictionary = {}
var told_of := ""
var told_laser := false

## How worn it looks, from 0 as it left the factory to 1. See gun_wear.gd.
var worn := 0.0:
	set(value):
		if not is_equal_approx(worn, value):
			worn = value
			_show_wear()

var _kind := ""
var _mag: MeshInstance3D
var _spent: Node3D  # The old magazine, while it falls.
var _round: MeshInstance3D
var _string := Vector3(STRING_REST, ARROW_LINE, 0.0)
var _let_go := 0.0  # How far the bow was drawn for the last arrow.
var _parts := {}
var _since_shot := -1.0
var _roll_side := 1.0
var _phase := -1.0
var _chain := 0.0
## The last shot emptied it, so a bolt or slide that locks open stays back.
var dry := false
## How many rounds the reload puts in, for a gun loaded one at a time.
var rounds := 0
## An RPG tube shows its rocket only while it is loaded.
var loaded := true
var _rounds: MeshInstance3D
## What sits in the chambers of the six-shot launcher, seen only while it hangs open.
var _chambers: Array[MeshInstance3D] = []
var _steps := 0.0
var _magnifier: Node3D


func show_kind(kind: String) -> void:
	_kind = kind
	_mag = null
	_spent = null
	_round = null
	_parts.clear()
	_since_shot = -1.0
	_phase = -1.0
	dry = false
	loaded = true
	_rounds = null
	_magnifier = null
	_chambers.clear()
	_steps = 0.0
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
	var theirs := told if told_of == kind else {}
	if not theirs.is_empty():
		build = theirs if WeaponBuild.supports(kind) else {}
	elif use_saved_build and WeaponBuild.supports(kind):
		build = preview_spec if not preview_spec.is_empty() else WeaponBuild.worn(kind)
	_add_part(model, "Body", kind, build)
	for part: String in PARTS.get(kind, []):
		_parts[part] = _add_part(model, part.capitalize(), kind + "_" + part, build)
	_fit_sculpt(model, kind, build)
	_fit_sight(model, kind, build)
	_mag = _parts.get("mag")
	_round = _parts.get("round")
	if _round and kind not in ["rpg", "crossbow", "bow"]:
		_round.hide()
	var points: Array = POINTS[kind]
	for i in 3:
		var key: String = ["muzzle_local", "support_local", "grip_hand_local"][i]
		if i < points.size():
			set_meta(key, points[i])
		elif has_meta(key):
			remove_meta(key)
	for key: String in ["grip_hold", "grip_rest"]:
		if has_meta(key):
			remove_meta(key)
	if kind == "mgl":
		set_meta("grip_hold", points[1] * Vector3(1.0, 1.0, 0.0))
		_fill_chambers()
	if kind in ["revolver", "crossbow", "bow"]:
		# Their moving parts are modelled about their own pins, so they need placing at once.
		animate(0.0, -1.0)
	if build.is_empty():
		if use_saved_build or not theirs.is_empty():
			Mods.fit_melee(model, kind, theirs.get("mods", []) if not use_saved_build else Registry.on(kind))
		_dress_skin(model, kind, build)
		_copy_magazine(model)
		return
	Attachments.fit(self, model, kind, build, _parts)
	follow_told_laser()
	if build.has("mods"):
		Mods.fit_gun(self, model, kind, build, _parts)
	if preview_active != "":
		Attachments.mark(model, kind, build, preview_active)
	if _mag:
		_rounds = _mag.get_node_or_null("Rounds")
	_magnifier = model.get_node_or_null("Attachments/MagnifierMount/Magnifier")
	_dress_skin(model, kind, build)
	_copy_magazine(model)


func has_laser() -> bool:
	return has_node(^"Model/Attachments/LaserModule/Laser")


## On somebody else's gun the laser goes by their switch. Their light is drawn by friend_lamp.gd.
func follow_told_laser() -> void:
	if told_of == "" or told_of != _kind:
		return
	for device: Node3D in find_children("Laser", "Node3D", true, false) + find_children("Flashlight", "SpotLight3D", true, false):
		device.visible = told_laser and device is not SpotLight3D


## A second magazine, so the empty one can fall while the hand brings the next.
func _copy_magazine(model: Node3D) -> void:
	if _mag == null:
		return
	_spent = _mag.duplicate()
	_spent.name = "SpentMag"
	_spent.hide()
	model.add_child(_spent)
	if _spent.has_node("Rounds"):
		Attachments.show_rounds(_spent.get_node("Rounds"), 0.0)


## Shader skin only. The mesh, cuts, and attachment layout stay as they were.
func _dress_skin(model: Node3D, kind: String, build: Dictionary) -> void:
	var finish := "standard"
	if not build.is_empty():
		finish = String(build.get("finish", "standard"))
	elif not preview_spec.is_empty():
		finish = String(preview_spec.get("finish", "standard"))
	elif told_of == kind and not told.is_empty():
		finish = String(told.get("finish", "standard"))
	elif use_saved_build:
		finish = WeaponBuild.finish_of(kind)
	Finish.dress_skin(self, finish)
	if worn > 0.0:
		_show_wear()


func _show_wear() -> void:
	for piece: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		piece.set_instance_shader_parameter(&"worn", worn)


func _add_part(model: Node3D, title: String, file: String, build: Dictionary) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.name = title
	if not build.is_empty():
		part.mesh = Attachments.body_mesh(file, _kind, build)
	else:
		part.mesh = Forge.mesh(file) if Forge.has(file) else load(FOLDER + file + ".res") as Mesh
	part.material_override = clear_paint() if file == "riot_shield_pane" else material_for(_kind)
	if part.mesh == null:
		push_error("Weapon model failed to load: " + file)
	model.add_child(part)
	return part


## The sculpted parts, in the weapon's finish. Any that a Gunsmith part replaces stay off.
func _fit_sculpt(model: Node3D, kind: String, build: Dictionary) -> void:
	for group: String in SCULPT.get(kind, []):
		if not build.is_empty() and SCULPT_STOCK.has(group):
			var need: Array = SCULPT_STOCK[group]
			if String(build[need[0]]) not in need.slice(1):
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
		var file := String(gun["optic"][0])
		optic.mesh = Attachments.sight_mesh(file) if file.begins_with("made_") else load(FOLDER + file + ".res") as Mesh
		optic.material_override = Attachments.material() if file.begins_with("made_") else material_for(file)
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


## What the clear sheet of the riot shield is made of.
static func clear_paint() -> ShaderMaterial:
	if not _materials.has("clear"):
		var paint := ShaderMaterial.new()
		paint.shader = CLEAR
		_materials["clear"] = paint
	return _materials["clear"]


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


## The reload it is in, or would do now.
func plan() -> Dictionary:
	return WeaponHandling.plan(_kind, dry, rounds)


func reload_seconds() -> float:
	return WeaponHandling.reload_seconds(_kind, dry, rounds)


## The gun has just gone off.
func fire() -> void:
	_steps += 1.0
	_since_shot = 0.0
	_roll_side = -_roll_side
	loaded = false


## Move every loose part. The reload phase is below zero when not reloading.
func animate(delta: float, phase: float, running: bool = false) -> void:
	if not WeaponHandling.DEFS.has(_kind):
		return
	if _since_shot >= 0.0:
		_since_shot += delta
	if phase < 0.0 and _phase >= 0.0 and _kind == "mgl":
		_steps += rounds  # It stays where the reload left it.
	_phase = phase
	if phase >= 0.5:
		loaded = true
	if phase < 0.0:
		_seat_load()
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
		var steps := plan()
		action = WeaponHandling.sample(steps["action"], phase, action)
		lift = WeaponHandling.sample(steps["lift"], phase)
		pump = WeaponHandling.sample(steps["pump"], phase)
		handle = WeaponHandling.sample(steps["handle"], phase)
		cover = WeaponHandling.sample(steps["cover"], phase)
	elif gun.get("open_bolt", false):
		# It fires from an open bolt, so the bolt waits at the back until it runs dry.
		action = 0.0 if dry else 1.0 - action
	if _parts.has("action"):
		(_parts["action"] as Node3D).transform = _action_pose(gun, action, lift)
	if _parts.has("handle"):
		(_parts["handle"] as Node3D).position = Vector3(-float(gun.get("pull", 0.07)) * handle, 0.0, 0.0)
	if _parts.has("pump"):
		(_parts["pump"] as Node3D).position = Vector3(-float(gun["slide"]) * pump, 0.0, 0.0)
	if _parts.has("lever"):
		_put("lever", _turned(gun["lever"], Basis(Vector3.BACK, THROW * pump)))
		# Down from the shot until the bolt, on its way back, rides over it.
		var down := _since_shot >= 0.0 and _since_shot < WeaponHandling.eject_delay(_kind) and phase < 0.0
		_put("hammer", _turned(gun["hammer"], Basis(Vector3.BACK, FALL if down else 0.0)))
	if _parts.has("cover"):
		var hinge: Vector3 = gun["cover"]
		var turn := Basis(Vector3.BACK, -1.15 * cover)
		(_parts["cover"] as Node3D).transform = Transform3D(turn, hinge - turn * hinge)
	if _kind == "revolver":
		_pose_revolver(phase)
	elif _kind == "crossbow":
		_pose_string(phase)
	elif _kind == "bow":
		_pose_bow(phase)
	elif _kind in ["m79", "pipe_shotgun"]:
		_put("barrel", _turned(HINGE, Basis(Vector3.BACK, TIP * (WeaponHandling.sample(plan()["swing"], phase) if phase >= 0.0 else 0.0))))
	elif _kind == "mgl":
		_pose_drum(phase)
	if _parts.has("chain"):
		# The links repeat, so sliding by less than one link reads as a running chain.
		_chain = fposmod(_chain + delta * 0.33, 0.0098) if running else 0.0
		(_parts["chain"] as Node3D).position = Vector3(_chain - 0.0049 if running else 0.0, sin(_chain * 3000.0) * 0.0006 if running else 0.0, 0.0)


func _action_pose(gun: Dictionary, back: float, lift: float) -> Transform3D:
	var axis: Vector2 = gun.get("axis", Vector2.ZERO)
	var pivot := Vector3(0.0, axis.x, axis.y)
	var turn := Basis(Vector3.RIGHT, WeaponHandling.LIFT * lift)
	return Transform3D(turn, pivot - turn * pivot + Vector3(-float(gun["travel"]) * back, 0.0, 0.0))


## Six grenades that turn with the cylinder, in the order that they are put in.
func _fill_chambers() -> void:
	for i in 6:
		var shown := MeshInstance3D.new()
		shown.mesh = _round.mesh
		shown.material_override = _round.material_override
		var turn := Basis(Vector3.RIGHT, LOADING - i * PI / 3.0)
		shown.transform = _turned(DRUM, turn)
		shown.hide()
		(_parts["cylinder"] as Node3D).add_child(shown)
		_chambers.append(shown)


## A shot turns it on by one chamber. Open, every grenade that goes in does.
func _pose_drum(phase: float) -> void:
	var out := 0.0
	var turned := _steps
	if phase >= 0.0:
		var steps := plan()
		out = WeaponHandling.sample(steps["swing"], phase)
		turned = WeaponHandling.sample(steps["spin"], phase)
		var loads: Array = steps["loads"]
		for i in 6:
			_chambers[i].visible = out > 0.0 and (i >= loads.size() or phase >= float(loads[i]))
	else:
		for shown in _chambers:
			shown.hide()
		if _since_shot >= 0.0:
			turned -= 1.0 - smoothstep(0.03, 0.24, _since_shot)
	var front := _turned(BAR, Basis(Vector3.RIGHT, SWING_OUT * out))
	_put("front", front)
	_put("cylinder", front * _turned(DRUM, Basis(Vector3.RIGHT, PI / 3.0 * turned)))


## The hammer falls with the shot. Thumbing it back turns the next chamber into line.
func _pose_revolver(phase: float) -> void:
	var u := clampf(_since_shot / Weapons.cycle_time(_kind), 0.0, 1.0) if _since_shot >= 0.0 else 1.0
	var next := 0.0 if dry else smoothstep(0.42, 0.82, u)
	var hammer := next
	var out := 0.0
	var eject := 0.0
	var filled := true
	if phase >= 0.0:
		var steps := plan()
		out = WeaponHandling.sample(steps["swing"], phase)
		eject = WeaponHandling.sample(steps["eject"], phase)
		var bare: Array = steps["spent_cases"]
		filled = phase < float(bare[0]) or phase > float(bare[1])
		hammer = maxf(hammer * (1.0 - smoothstep(0.0, 0.07, phase)), WeaponHandling.sample(steps["cock"], phase))
		next = 0.0
	var crane := _turned(Vector3(0.0, Guns.CRANE.x, Guns.CRANE.y), Basis(Vector3.RIGHT, ROLL_OUT * out))
	_put("crane", crane)
	_put("cylinder", crane * _turned(Vector3(0.0, Guns.DRUM, 0.0), Basis(Vector3.RIGHT, TAU / 6.0 * next)))
	_put("cases", crane * Transform3D(Basis.IDENTITY, Vector3(-0.034 * eject, 0.0, 0.0)))
	(_parts["cases"] as Node3D).visible = filled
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
		return WeaponHandling.sample(plan()["draw"], phase)
	if _since_shot < 0.0 or loaded:
		return 1.0 if loaded else 0.0
	return 1.0 - _since_shot / 0.022 if _since_shot < 0.022 else -0.07 * exp(-(_since_shot - 0.022) * 16.0) * sin(_since_shot * 150.0)


## The bow's string, limbs and cams. Between reloads the phase says how far it is drawn: -1 is at
## rest, and just below 0 is all the way.
func _pose_bow(phase: float) -> void:
	var drawn := 0.0
	if phase < 0.0:
		drawn = clampf((phase + 1.0) / DRAWN, 0.0, 1.0)
		if drawn > 0.0:
			_let_go = drawn
		elif _since_shot >= 0.0:
			drawn = _let_go * (1.0 - _since_shot / 0.020) if _since_shot < 0.020 else -0.05 * exp(-(_since_shot - 0.020) * 18.0) * sin(_since_shot * 170.0)
	_string = Vector3(lerpf(STRING_REST, STRING_BACK, drawn), ARROW_LINE, 0.0)
	var axles: Array[Vector3] = []
	for side: float in [1.0, -1.0]:
		var title := "u" if side > 0.0 else "d"
		var flex := _turned(Vector3(0.496, BOW_MIDDLE + 0.256 * side, 0.0), Basis(Vector3.BACK, 0.15 * drawn * side))
		var axle := Vector3(0.335, BOW_MIDDLE + 0.436 * side, 0.0)
		_put("limb_" + title, flex)
		var at := flex * axle
		axles.append(at)
		_put("cam_" + title, Transform3D(Basis(Vector3.BACK, -2.5 * drawn * side), at) * Transform3D(Basis.IDENTITY, -axle))
		_stretch("cord_" + title, at + Vector3(-0.038, 0.0, 0.0), _string)
	_stretch("cable", axles[0] + Vector3(0.012, 0.0, 0.007), axles[1] + Vector3(0.012, 0.0, 0.007))
	if phase < 0.0:
		_round.position = Vector3(_string.x - STRING_REST, 0.0, 0.0)


func _stretch(part: String, from: Vector3, to: Vector3) -> void:
	var along := to - from
	var out := along.cross(Vector3.BACK).normalized()
	_put(part, Transform3D(Basis(along, out, along.normalized().cross(out)), from))


func _put(part: String, at: Transform3D) -> void:
	(_parts[part] as Node3D).transform = at


func _turned(pivot: Vector3, turn: Basis) -> Transform3D:
	return Transform3D(turn, pivot - turn * pivot)


## Recoil right now: push back, muzzle rise, roll. It rolls the other way each shot.
func recoil() -> Vector3:
	return WeaponHandling.recoil(_kind, _since_shot) * Vector3(1.0, 1.0, _roll_side)


## How far the firing hand has gone to the bolt after a shot, from 0 to 1.
func bolt_reach() -> float:
	return float(WeaponHandling.cycle(_kind, _since_shot)["right"]) if _phase < 0.0 else 0.0


## Metres to one unit of the model. The body's mirrored frame makes its own scale read back wrong.
func _size() -> float:
	return global_basis.x.length()


## How far each moving part is from where it was modelled, in metres.
func part_places() -> Dictionary:
	var places := {}
	var size := _size()
	for part: String in ["action", "handle", "pump", "cover", "crane", "barrel", "front", "lever"]:
		if _parts.has(part):
			var at := (_parts[part] as Node3D).transform
			at.origin *= size
			places[part] = at
	if _parts.has("cord_r"):
		places["cord"] = Transform3D(Basis.IDENTITY, Vector3((1.0 - _drawn(_phase)) * (CORD_REST - Guns.NOCK), 0.0, 0.0) * size)
	return places


## Where the lever is, for the hand that has its fingers through it.
func lever_swing() -> Transform3D:
	if _kind == "bow":  # These fingers are on the string.
		return Transform3D(Basis.IDENTITY, Vector3((_string.x - STRING_REST) * _size(), 0.0, 0.0))
	if not _parts.has("lever"):
		return Transform3D.IDENTITY
	var at := (_parts["lever"] as Node3D).transform
	at.origin *= _size()
	return at


## How far the fore-end has moved, for the hand holding it.
func pump_offset() -> Vector3:
	return (_parts["pump"] as Node3D).position if _parts.has("pump") else Vector3.ZERO


## Put what is being loaded where the reload has it: in a hand, part way in, or on its way down.
func hold_load(now: ReloadMotion.Moment) -> void:
	var steps := plan()
	var size := _size()
	var piece: Node3D = _parts.get("loader", _mag if _mag else _round)
	if piece:
		piece.visible = now.load_shown
		var on := Transform3D.IDENTITY
		if _parts.has(steps["load_on"]):
			on = (_parts[steps["load_on"]] as Node3D).transform
		var seat: Vector3 = (steps["seat"] as Vector3) / size
		var held := Transform3D(now.load.basis, now.load.origin / size)
		piece.transform = on * Transform3D(Basis.IDENTITY, seat) * held * Transform3D(Basis.IDENTITY, (steps["origin"] as Vector3) / -size)
	if _spent:
		_spent.visible = now.spent_shown
		_spent.transform = Transform3D(now.spent.basis, now.spent.origin / size)


## Everything that is loaded is in its place, or not there while the weapon has none.
func _seat_load() -> void:
	if _spent:
		_spent.hide()
	if _parts.has("loader"):
		(_parts["loader"] as Node3D).hide()
	if _mag:
		_mag.show()
		_mag.transform = Transform3D.IDENTITY
	elif _round:
		_round.visible = loaded and _kind in ["rpg", "crossbow", "bow"]
		_round.transform = Transform3D.IDENTITY

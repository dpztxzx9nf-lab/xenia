extends Node3D

# Preview rifles. The AK uses the Quaternius mesh, whose side view matches the reference.
# The M4, SCAR, Tavor, Rattler, Uzi, RPG, Glock, MPX, M18, the five snipers, the bolt action, both LMGs, the Mossberg, the 12 gauge, the Mac 1014, the sawed-off, the chainsaw, the Desert Eagle, and the .50 cal sniper are traced reference silhouettes, extruded to thickness.
# Flat matte colors only. Not an approved weapon look.

const AK_PATH := "res://mockup_assets/rifles/ak47.obj"
const M4_PATH := "res://mockup_assets/rifles/m4_traced.res"
const SCAR_PATH := "res://mockup_assets/rifles/scar_traced.res"
const TAVOR_PATH := "res://mockup_assets/rifles/tavor_traced.res"
const RATTLER_PATH := "res://mockup_assets/rifles/rattler_traced.res"
const UZI_PATH := "res://mockup_assets/rifles/uzi_traced.res"
const RPG_PATH := "res://mockup_assets/rifles/rpg_traced.res"
const GLOCK_PATH := "res://mockup_assets/rifles/glock_traced.res"
const MPX_PATH := "res://mockup_assets/rifles/mpx_traced.res"
const M18_PATH := "res://mockup_assets/rifles/m18_traced.res"
const HTI_PATH := "res://mockup_assets/rifles/hti_traced.res"
const M99_PATH := "res://mockup_assets/rifles/m99_traced.res"
const XM500_PATH := "res://mockup_assets/rifles/xm500_traced.res"
const SVCH_PATH := "res://mockup_assets/rifles/svch_traced.res"
const BALLISTA_PATH := "res://mockup_assets/rifles/ballista_traced.res"
const BOLT_PATH := "res://mockup_assets/rifles/bolt_traced.res"
const LMG_TAN_PATH := "res://mockup_assets/rifles/lmg_tan_traced.res"
const LMG_BLACK_PATH := "res://mockup_assets/rifles/lmg_black_traced.res"
const MOSSBERG_PATH := "res://mockup_assets/rifles/mossberg_traced.res"
const GAUGE12_PATH := "res://mockup_assets/rifles/gauge12_traced.res"
const MAC1014_PATH := "res://mockup_assets/rifles/mac1014_traced.res"
const SAWED_OFF_PATH := "res://mockup_assets/rifles/sawed_off_traced.res"
const CHAINSAW_PATH := "res://mockup_assets/rifles/chainsaw_traced.res"
const DEAGLE_PATH := "res://mockup_assets/rifles/deagle_traced.res"
const CAL50_PATH := "res://mockup_assets/rifles/cal50_traced.res"

const AK_WOOD := Color("C46A2B")
const AK_METAL := Color("3A4038")
const AK_DARK := Color("2A2E28")
const M4_BODY := Color("2A2E28")
const SCAR_TAN := Color("D7A24E")
const SCAR_DARK := Color("2C302C")
const TAVOR_BODY := Color("242622")
const RATTLER_BODY := Color("242622")
const UZI_BODY := Color("242622")
const RPG_DARK := Color("242622")
const RPG_WOOD := Color("8A5A3A")
const RPG_OLIVE := Color("6B7048")
const GLOCK_BODY := Color("242622")
const MPX_BODY := Color("242622")
const M18_TAN := Color("C2A36A")
const M18_DARK := Color("2A2C28")
const SNIPER_TAN := Color("C4A46A")
const SNIPER_DARK := Color("2A2C28")
const BALLISTA_TAN := Color("C4A05E")
const BOLT_WOOD := Color("8A4E32")
const BOLT_DARK := Color("2A2C28")
const LMG_TAN := Color("C4A46A")
const LMG_DARK := Color("2A2C28")
const LMG_POUCH := Color("6E7354")
const MOSSBERG_BODY := Color("242622")
const MOSSBERG_BEAD := Color("C43A32")
const GAUGE12_BODY := Color("242622")
const MAC1014_SILVER := Color("C4C6C2")
const MAC1014_DARK := Color("242622")
const SAWED_WOOD := Color("8A4E32")
const SAWED_DARK := Color("242622")
const SAWED_ORANGE := Color("E07020")
const CHAINSAW_WHITE := Color("E4E6E2")
const CHAINSAW_DARK := Color("242622")
const CHAINSAW_ORANGE := Color("E07A28")
const CHAINSAW_BAR := Color("9A9C98")
const DEAGLE_BODY := Color("242622")
const CAL50_BODY := Color("242622")


var _pistol_mag: MeshInstance3D
var _glock_preview := false

func show_kind(kind: String) -> void:
	_pistol_mag = null
	_glock_preview = kind == "glock"
	_hti_mag = null
	_m99_reload_prop = null
	_hti_shells.clear()
	for child in get_children():
		child.free()
	visible = kind == "ak" or kind == "m4" or kind == "scar" or kind == "tavor" or kind == "rattler" or kind == "uzi" or kind == "rpg" or kind == "glock" or kind == "mpx" or kind == "m18" or kind == "hti" or kind == "m99" or kind == "xm500" or kind == "svch" or kind == "ballista" or kind == "bolt" or kind == "lmg_tan" or kind == "lmg_black" or kind == "mossberg" or kind == "gauge12" or kind == "mac1014" or kind == "sawed_off" or kind == "chainsaw" or kind == "deagle" or kind == "cal50"
	if not visible:
		return
	if kind == "ak":
		_show_ak()
	elif kind == "scar":
		_show_scar()
	elif kind == "tavor":
		_show_tavor()
	elif kind == "rattler":
		_show_rattler()
	elif kind == "uzi":
		_show_uzi()
	elif kind == "rpg":
		_show_rpg()
	elif kind == "glock":
		_show_glock()
		_add_pistol_magazine(Vector3(-0.038, -0.083, 0), Vector3(0.085, 0.15, 0.026), GLOCK_BODY)
	elif kind == "mpx":
		_show_mpx()
	elif kind == "m18":
		_show_m18()
		_add_pistol_magazine(Vector3(-0.058, -0.151, 0), Vector3(0.081, 0.15, 0.026), M18_DARK)
	elif kind == "hti":
		_show_hti()
	elif kind == "m99":
		_show_dark_sniper(M99_PATH, "M99", Vector3(0.993, 0.130, 0.0), Vector3(0.289, 0.074, 0.03))
		_add_m99_reload_prop()
	elif kind == "xm500":
		_show_dark_sniper(XM500_PATH, "XM500", Vector3(0.851, 0.125, 0.0), Vector3(0.223, 0.093, 0.03))
	elif kind == "svch":
		_show_dark_sniper(SVCH_PATH, "SVCH", Vector3(0.795, 0.103, 0.0), Vector3(0.219, 0.076, 0.03))
	elif kind == "ballista":
		_show_ballista()
	elif kind == "bolt":
		_show_bolt()
	elif kind == "lmg_tan":
		_show_lmg_tan()
	elif kind == "lmg_black":
		_show_lmg_black()
	elif kind == "mossberg":
		_show_mossberg()
	elif kind == "gauge12":
		_show_gauge12()
	elif kind == "mac1014":
		_show_mac1014()
	elif kind == "sawed_off":
		_show_sawed_off()
	elif kind == "chainsaw":
		_show_chainsaw()
	elif kind == "deagle":
		_show_deagle()
		_add_pistol_magazine(Vector3(-0.058, -0.087, 0), Vector3(0.097, 0.18, 0.032), DEAGLE_BODY)
	elif kind == "cal50":
		_show_cal50()
	else:
		_show_m4()


# A small, separately animated visual piece: the baked pistol mesh stays unchanged.
func _add_pistol_magazine(socket: Vector3, size: Vector3, color: Color) -> void:
	set_meta("pistol_mag_socket", socket)
	var mesh := BoxMesh.new()
	mesh.size = size
	_pistol_mag = MeshInstance3D.new()
	_pistol_mag.name = "ReloadMagazine"
	_pistol_mag.mesh = mesh
	_pistol_mag.position.y = size.y * 0.48
	var shell := Boot.matte(color.lightened(0.32))
	shell.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_pistol_mag.material_override = shell
	var plate := MeshInstance3D.new()
	var plate_mesh := BoxMesh.new()
	plate_mesh.size = Vector3(size.x * 1.10, 0.013, size.z * 1.16)
	plate.mesh = plate_mesh
	plate.position.y = -size.y * 0.48
	plate.material_override = Boot.matte(color.darkened(0.12))
	_pistol_mag.add_child(plate)
	add_child(_pistol_mag)
	_pistol_mag.hide()


func _pistol_mag_insert_amount(phase: float) -> float:
	return smoothstep(0.63, Weapons.GLOCK_MAG_SEATED if _glock_preview else 0.81, phase)


func pistol_mag_offset(phase: float) -> Vector3:
	if phase < 0.44:
		var travel := smoothstep(0.12, 0.34, phase)
		if _glock_preview:
			# Let the camera see daylight between the prop and grip.
			return Vector3(-0.035, -0.25, 0.045) * travel
		return Vector3.DOWN * (0.23 * travel)
	var insert := _pistol_mag_insert_amount(phase)
	var approach := smoothstep(0.50, 0.63, phase)
	var gap := 1.0 - insert
	# The new magazine is briefly visible below the grip, then moves up
	# into its seat. The sideways offset is gone before it meets the grip.
	var lateral := 0.12 if _glock_preview else 0.067
	return Vector3(-0.05 * (1.0 - approach) * gap, -(0.34 - 0.05 * approach) * gap, lateral * gap)


func pose_pistol_magazine(phase: float) -> void:
	if not is_instance_valid(_pistol_mag):
		return
	var seated := Weapons.GLOCK_MAG_SEATED if _glock_preview else 0.81
	_pistol_mag.visible = (phase > 0.12 and phase < 0.38) or (phase > 0.56 and phase < seated)
	if _pistol_mag.visible:
		var socket: Vector3 = get_meta("pistol_mag_socket")
		var mesh := _pistol_mag.mesh as BoxMesh
		var cant := 0.0 if phase < 0.44 else (1.0 - _pistol_mag_insert_amount(phase)) * -0.24
		_pistol_mag.rotation.z = cant
		_pistol_mag.position = socket + pistol_mag_offset(phase) + Basis(Vector3.BACK, cant) * Vector3.UP * (mesh.size.y * 0.48)


func _show_ak() -> void:
	var mesh := load(AK_PATH) as Mesh
	if mesh == null:
		push_error("AK preview failed to load")
		return
	var inst := MeshInstance3D.new()
	inst.mesh = mesh
	_paint_ak(inst)
	var box := mesh.get_aabb()
	var fit := 0.92 / maxf(box.size.x, 0.001)
	inst.scale = Vector3(fit, fit, fit)
	# Pack mesh runs along X, stock on the low-X end. Put the pistol grip in the right hand.
	var grip := Vector3(0.42, 0.18, 0.0)
	inst.position = Vector3(-grip.x * fit, -grip.y * fit, 0.0)
	add_child(inst)
	set_meta("muzzle_local", Vector3((box.position.x + box.size.x - grip.x) * fit, (0.55 - grip.y) * fit, 0.0))
	set_meta("support_local", Vector3((2.15 - grip.x) * fit, (0.42 - grip.y) * fit, 0.04))
	set_meta("grip_hand_local", Vector3(0.0, -0.03, -0.025))


func _show_m4() -> void:
	var mesh := load(M4_PATH) as Mesh
	if mesh == null:
		push_error("M4 preview failed to load")
		return
	var inst := MeshInstance3D.new()
	inst.mesh = mesh
	var mat := Boot.matte(M4_BODY)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	inst.material_override = mat
	add_child(inst)
	var box := mesh.get_aabb()
	set_meta("muzzle_local", Vector3(box.position.x + box.size.x, 0.16, 0.0))
	set_meta("support_local", Vector3(0.38, 0.12, 0.03))
	set_meta("grip_hand_local", Vector3(0.0, 0.02, -0.02))


func _show_scar() -> void:
	var mesh := load(SCAR_PATH) as Mesh
	if mesh == null:
		push_error("SCAR preview failed to load")
		return
	var inst := MeshInstance3D.new()
	inst.mesh = mesh
	var tan := Boot.matte(SCAR_TAN)
	tan.cull_mode = BaseMaterial3D.CULL_DISABLED
	tan.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var dark := Boot.matte(SCAR_DARK)
	dark.cull_mode = BaseMaterial3D.CULL_DISABLED
	dark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	inst.set_surface_override_material(0, tan)
	inst.set_surface_override_material(1, dark)
	add_child(inst)
	set_meta("muzzle_local", Vector3(0.678, 0.188, 0.0))
	set_meta("support_local", Vector3(0.323, 0.145, 0.03))
	set_meta("grip_hand_local", Vector3(0.0, 0.02, -0.02))


func _show_tavor() -> void:
	var mesh := load(TAVOR_PATH) as Mesh
	if mesh == null:
		push_error("Tavor preview failed to load")
		return
	var inst := MeshInstance3D.new()
	inst.mesh = mesh
	var mat := Boot.matte(TAVOR_BODY)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	inst.material_override = mat
	add_child(inst)
	set_meta("muzzle_local", Vector3(0.481, 0.110, 0.0))
	set_meta("support_local", Vector3(0.232, 0.055, 0.03))
	set_meta("grip_hand_local", Vector3(0.0, 0.02, -0.02))


func _show_rattler() -> void:
	var mesh := load(RATTLER_PATH) as Mesh
	if mesh == null:
		push_error("Rattler preview failed to load")
		return
	var inst := MeshInstance3D.new()
	inst.mesh = mesh
	var mat := Boot.matte(RATTLER_BODY)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	inst.material_override = mat
	add_child(inst)
	set_meta("muzzle_local", Vector3(0.457, 0.127, 0.0))
	set_meta("support_local", Vector3(0.295, 0.090, 0.03))
	set_meta("grip_hand_local", Vector3(0.0, 0.02, -0.02))


func _show_uzi() -> void:
	var mesh := load(UZI_PATH) as Mesh
	if mesh == null:
		push_error("Uzi preview failed to load")
		return
	var inst := MeshInstance3D.new()
	inst.mesh = mesh
	var mat := Boot.matte(UZI_BODY)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	inst.material_override = mat
	add_child(inst)
	set_meta("muzzle_local", Vector3(0.448, 0.144, 0.0))
	set_meta("support_local", Vector3(0.210, 0.095, 0.03))
	set_meta("grip_hand_local", Vector3(0.0, 0.02, -0.02))


func _show_rpg() -> void:
	var mesh := load(RPG_PATH) as Mesh
	if mesh == null:
		push_error("RPG preview failed to load")
		return
	var inst := MeshInstance3D.new()
	inst.mesh = mesh
	var dark := Boot.matte(RPG_DARK)
	dark.cull_mode = BaseMaterial3D.CULL_DISABLED
	dark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var wood := Boot.matte(RPG_WOOD)
	wood.cull_mode = BaseMaterial3D.CULL_DISABLED
	wood.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var olive := Boot.matte(RPG_OLIVE)
	olive.cull_mode = BaseMaterial3D.CULL_DISABLED
	olive.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	inst.set_surface_override_material(0, dark)
	inst.set_surface_override_material(1, wood)
	inst.set_surface_override_material(2, olive)
	add_child(inst)
	set_meta("muzzle_local", Vector3(0.526, 0.097, 0.0))
	set_meta("support_local", Vector3(-0.128, 0.018, 0.03))
	set_meta("grip_hand_local", Vector3(0.0, -0.01, -0.02))


func _show_glock() -> void:
	var mesh := load(GLOCK_PATH) as Mesh
	if mesh == null:
		push_error("Glock preview failed to load")
		return
	var inst := MeshInstance3D.new()
	inst.mesh = mesh
	var mat := Boot.matte(GLOCK_BODY)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	inst.material_override = mat
	add_child(inst)
	set_meta("muzzle_local", Vector3(0.353, 0.168, 0.0))
	# Left hand wraps over the right hand on the same grip. There is no foregrip.
	set_meta("support_local", Vector3(0.012, -0.018, 0.024))
	set_meta("grip_hand_local", Vector3(0.0, -0.02, -0.02))


func _show_mpx() -> void:
	var mesh := load(MPX_PATH) as Mesh
	if mesh == null:
		push_error("MPX preview failed to load")
		return
	var inst := MeshInstance3D.new()
	inst.mesh = mesh
	var mat := Boot.matte(MPX_BODY)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	inst.material_override = mat
	add_child(inst)
	set_meta("muzzle_local", Vector3(0.431, 0.180, 0.0))
	set_meta("support_local", Vector3(0.22, 0.10, 0.03))
	set_meta("grip_hand_local", Vector3(0.0, 0.02, -0.02))


func _show_m18() -> void:
	var mesh := load(M18_PATH) as Mesh
	if mesh == null:
		push_error("M18 preview failed to load")
		return
	var inst := MeshInstance3D.new()
	inst.mesh = mesh
	var tan := Boot.matte(M18_TAN)
	tan.cull_mode = BaseMaterial3D.CULL_DISABLED
	tan.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var dark := Boot.matte(M18_DARK)
	dark.cull_mode = BaseMaterial3D.CULL_DISABLED
	dark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	inst.set_surface_override_material(0, tan)
	inst.set_surface_override_material(1, dark)
	add_child(inst)
	set_meta("muzzle_local", Vector3(0.299, 0.160, 0.0))
	# Left hand wraps over the right hand on the same grip. There is no foregrip.
	set_meta("support_local", Vector3(0.012, -0.018, 0.024))
	set_meta("grip_hand_local", Vector3(0.0, -0.02, -0.02))


func _show_hti() -> void:
	var mesh := load(HTI_PATH) as Mesh
	if mesh == null:
		push_error("HTI preview failed to load")
		return
	var inst := MeshInstance3D.new()
	inst.mesh = mesh
	inst.set_surface_override_material(0, _hti_shell(SNIPER_TAN))
	inst.set_surface_override_material(1, _hti_shell(SNIPER_DARK))
	add_child(inst)
	set_meta("muzzle_local", Vector3(0.284, 0.050, 0.0))
	_add_hti_magazine()


const HTI_MAG_MASK := preload("res://shaders/hti_mag_mask.gdshader")
const HTI_MAG_SEAT := Vector3(-0.666, -0.046, 0.0)
var _hti_mag: MeshInstance3D
var _hti_shells: Array[ShaderMaterial] = []


func _hti_shell(color: Color) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = HTI_MAG_MASK
	material.set_shader_parameter("tint", color)
	_hti_shells.append(material)
	return material


func _add_hti_magazine() -> void:
	_hti_mag = MeshInstance3D.new()
	_hti_mag.name = "HTIReloadMagazine"
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.122, 0.060, 0.040)
	_hti_mag.mesh = mesh
	var paint := Boot.matte(SNIPER_DARK.lightened(0.25))
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_hti_mag.material_override = paint
	add_child(_hti_mag)
	_hti_mag.hide()


func _hti_mag_pose(phase: float) -> Vector3:
	if phase < 0.44:
		return HTI_MAG_SEAT + Vector3.DOWN * (0.19 * smoothstep(0.12, 0.33, phase))
	var gap := 1.0 - smoothstep(0.64, 0.81, phase)
	return HTI_MAG_SEAT + Vector3(0.025, -0.22, 0.04) * gap


func hti_mag_hand(phase: float) -> Vector3:
	return _hti_mag_pose(phase) + Vector3(-0.015, -0.054, 0.087)


func pose_hti_magazine(phase: float) -> void:
	if not is_instance_valid(_hti_mag):
		return
	var out_of_grip := phase > 0.12 and phase < 0.81
	for shell in _hti_shells:
		shell.set_shader_parameter("mag_removed", out_of_grip)
	_hti_mag.visible = out_of_grip and (phase < 0.37 or phase > 0.56)
	if _hti_mag.visible:
		_hti_mag.position = _hti_mag_pose(phase) - Vector3.UP * 0.028
		_hti_mag.rotation.z = -0.14 * (1.0 - smoothstep(0.64, 0.81, phase)) if phase > 0.56 else 0.0



func _show_ballista() -> void:
	var mesh := load(BALLISTA_PATH) as Mesh
	if mesh == null:
		push_error("Ballista preview failed to load")
		return
	var inst := MeshInstance3D.new()
	inst.mesh = mesh
	var tan := Boot.matte(BALLISTA_TAN)
	tan.cull_mode = BaseMaterial3D.CULL_DISABLED
	tan.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var dark := Boot.matte(SNIPER_DARK)
	dark.cull_mode = BaseMaterial3D.CULL_DISABLED
	dark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	inst.set_surface_override_material(0, tan)
	inst.set_surface_override_material(1, dark)
	add_child(inst)
	set_meta("muzzle_local", Vector3(0.874, 0.109, 0.0))
	set_meta("support_local", Vector3(0.391, 0.106, 0.03))
	set_meta("grip_hand_local", Vector3(0.0, 0.02, -0.02))


func _show_bolt() -> void:
	var mesh := load(BOLT_PATH) as Mesh
	if mesh == null:
		push_error("Bolt action preview failed to load")
		return
	var inst := MeshInstance3D.new()
	inst.mesh = mesh
	var wood := Boot.matte(BOLT_WOOD)
	wood.cull_mode = BaseMaterial3D.CULL_DISABLED
	wood.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var dark := Boot.matte(BOLT_DARK)
	dark.cull_mode = BaseMaterial3D.CULL_DISABLED
	dark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	inst.set_surface_override_material(0, wood)
	inst.set_surface_override_material(1, dark)
	add_child(inst)
	set_meta("muzzle_local", Vector3(0.767, 0.049, 0.0))
	# Left hand sits under the wooden fore-end, ahead of the receiver.
	set_meta("support_local", Vector3(0.280, -0.012, 0.03))
	set_meta("grip_hand_local", Vector3(0.0, 0.02, -0.02))


func _show_lmg_tan() -> void:
	var mesh := load(LMG_TAN_PATH) as Mesh
	if mesh == null:
		push_error("Tan LMG preview failed to load")
		return
	var inst := MeshInstance3D.new()
	inst.mesh = mesh
	var tan := Boot.matte(LMG_TAN)
	tan.cull_mode = BaseMaterial3D.CULL_DISABLED
	tan.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var dark := Boot.matte(LMG_DARK)
	dark.cull_mode = BaseMaterial3D.CULL_DISABLED
	dark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	inst.set_surface_override_material(0, tan)
	inst.set_surface_override_material(1, dark)
	add_child(inst)
	set_meta("muzzle_local", Vector3(0.848, 0.137, 0.0))
	# Left hand sits under the skeleton handguard, ahead of the magazine.
	set_meta("support_local", Vector3(0.200, 0.016, 0.03))
	set_meta("grip_hand_local", Vector3(0.0, 0.02, -0.02))


func _show_lmg_black() -> void:
	var mesh := load(LMG_BLACK_PATH) as Mesh
	if mesh == null:
		push_error("Black LMG preview failed to load")
		return
	var inst := MeshInstance3D.new()
	inst.mesh = mesh
	var pouch := Boot.matte(LMG_POUCH)
	pouch.cull_mode = BaseMaterial3D.CULL_DISABLED
	pouch.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var dark := Boot.matte(LMG_DARK)
	dark.cull_mode = BaseMaterial3D.CULL_DISABLED
	dark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	inst.set_surface_override_material(0, pouch)
	inst.set_surface_override_material(1, dark)
	add_child(inst)
	set_meta("muzzle_local", Vector3(0.842, 0.027, 0.0))
	# Left hand holds the vertical front grip.
	set_meta("support_local", Vector3(0.230, -0.020, 0.03))
	set_meta("grip_hand_local", Vector3(0.0, 0.02, -0.02))


func _show_mossberg() -> void:
	var mesh := load(MOSSBERG_PATH) as Mesh
	if mesh == null:
		push_error("Mossberg preview failed to load")
		return
	var inst := MeshInstance3D.new()
	inst.mesh = mesh
	var mat := Boot.matte(MOSSBERG_BODY)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	inst.material_override = mat
	add_child(inst)
	var bead := MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radius = 0.012
	ball.height = 0.024
	ball.radial_segments = 8
	ball.rings = 4
	bead.mesh = ball
	var red := Boot.matte(MOSSBERG_BEAD)
	red.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bead.material_override = red
	bead.position = Vector3(0.722, 0.068, 0.0)
	add_child(bead)
	set_meta("muzzle_local", Vector3(0.740, 0.049, 0.0))
	# Left hand holds the pump fore-end.
	set_meta("support_local", Vector3(0.330, -0.010, 0.03))
	set_meta("grip_hand_local", Vector3(0.0, 0.02, -0.02))


func _show_gauge12() -> void:
	var mesh := load(GAUGE12_PATH) as Mesh
	if mesh == null:
		push_error("12 gauge preview failed to load")
		return
	var inst := MeshInstance3D.new()
	inst.mesh = mesh
	var mat := Boot.matte(GAUGE12_BODY)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	inst.material_override = mat
	add_child(inst)
	set_meta("muzzle_local", Vector3(0.813, 0.100, 0.0))
	# Left hand holds the ribbed pump fore-end.
	set_meta("support_local", Vector3(0.560, 0.020, 0.03))
	set_meta("grip_hand_local", Vector3(0.0, 0.02, -0.02))


func _show_mac1014() -> void:
	var mesh := load(MAC1014_PATH) as Mesh
	if mesh == null:
		push_error("Mac 1014 preview failed to load")
		return
	var inst := MeshInstance3D.new()
	inst.mesh = mesh
	var silver := Boot.matte(MAC1014_SILVER)
	silver.cull_mode = BaseMaterial3D.CULL_DISABLED
	silver.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var dark := Boot.matte(MAC1014_DARK)
	dark.cull_mode = BaseMaterial3D.CULL_DISABLED
	dark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	inst.set_surface_override_material(0, silver)
	inst.set_surface_override_material(1, dark)
	add_child(inst)
	set_meta("muzzle_local", Vector3(0.820, 0.128, 0.0))
	# Left hand holds the ribbed pump fore-end.
	set_meta("support_local", Vector3(0.405, 0.090, 0.03))
	set_meta("grip_hand_local", Vector3(0.0, 0.02, -0.02))


func _show_sawed_off() -> void:
	var mesh := load(SAWED_OFF_PATH) as Mesh
	if mesh == null:
		push_error("Sawed-off preview failed to load")
		return
	var inst := MeshInstance3D.new()
	inst.mesh = mesh
	var wood := Boot.matte(SAWED_WOOD)
	wood.cull_mode = BaseMaterial3D.CULL_DISABLED
	wood.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var dark := Boot.matte(SAWED_DARK)
	dark.cull_mode = BaseMaterial3D.CULL_DISABLED
	dark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var orange := Boot.matte(SAWED_ORANGE)
	orange.cull_mode = BaseMaterial3D.CULL_DISABLED
	orange.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	inst.set_surface_override_material(0, wood)
	inst.set_surface_override_material(1, dark)
	inst.set_surface_override_material(2, orange)
	add_child(inst)
	set_meta("muzzle_local", Vector3(0.678, 0.059, 0.0))
	# Left hand holds the wood pump fore-end.
	set_meta("support_local", Vector3(0.467, 0.030, 0.03))
	set_meta("grip_hand_local", Vector3(0.0, 0.02, -0.02))


func _show_chainsaw() -> void:
	var mesh := load(CHAINSAW_PATH) as Mesh
	if mesh == null:
		push_error("Chainsaw preview failed to load")
		return
	var inst := MeshInstance3D.new()
	inst.mesh = mesh
	var white := Boot.matte(CHAINSAW_WHITE)
	white.cull_mode = BaseMaterial3D.CULL_DISABLED
	white.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var dark := Boot.matte(CHAINSAW_DARK)
	dark.cull_mode = BaseMaterial3D.CULL_DISABLED
	dark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var orange := Boot.matte(CHAINSAW_ORANGE)
	orange.cull_mode = BaseMaterial3D.CULL_DISABLED
	orange.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var bar := Boot.matte(CHAINSAW_BAR)
	bar.cull_mode = BaseMaterial3D.CULL_DISABLED
	bar.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	inst.set_surface_override_material(0, white)
	inst.set_surface_override_material(1, dark)
	inst.set_surface_override_material(2, orange)
	inst.set_surface_override_material(3, bar)
	add_child(inst)
	set_meta("muzzle_local", Vector3(0.770, 0.005, 0.0))
	# Left hand holds the top front handle.
	set_meta("support_local", Vector3(0.255, 0.193, 0.03))
	set_meta("grip_hand_local", Vector3(0.0, 0.02, -0.02))


func _show_deagle() -> void:
	var mesh := load(DEAGLE_PATH) as Mesh
	if mesh == null:
		push_error("Desert Eagle preview failed to load")
		return
	var inst := MeshInstance3D.new()
	inst.mesh = mesh
	var mat := Boot.matte(DEAGLE_BODY)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	inst.material_override = mat
	add_child(inst)
	set_meta("muzzle_local", Vector3(0.429, 0.209, 0.0))
	# Left hand wraps over the right hand on the same grip. There is no foregrip.
	set_meta("support_local", Vector3(0.012, -0.018, 0.024))
	set_meta("grip_hand_local", Vector3(0.0, -0.02, -0.02))


func _show_cal50() -> void:
	var mesh := load(CAL50_PATH) as Mesh
	if mesh == null:
		push_error(".50 cal preview failed to load")
		return
	var inst := MeshInstance3D.new()
	inst.mesh = mesh
	var mat := Boot.matte(CAL50_BODY)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	inst.material_override = mat
	add_child(inst)
	set_meta("muzzle_local", Vector3(0.945, 0.102, 0.0))
	# Left hand holds the handguard ahead of the grip.
	set_meta("support_local", Vector3(0.355, 0.052, 0.03))
	set_meta("grip_hand_local", Vector3(0.0, 0.02, -0.02))


func _show_dark_sniper(path: String, label: String, muzzle: Vector3, support: Vector3) -> void:
	var mesh := load(path) as Mesh
	if mesh == null:
		push_error(label + " preview failed to load")
		return
	var inst := MeshInstance3D.new()
	inst.mesh = mesh
	var mat := Boot.matte(SNIPER_DARK)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	inst.material_override = mat
	add_child(inst)
	set_meta("muzzle_local", muzzle)
	set_meta("support_local", support)
	set_meta("grip_hand_local", Vector3(0.0, 0.02, -0.02))


func _paint_ak(inst: MeshInstance3D) -> void:
	var mesh := inst.mesh
	for i in mesh.get_surface_count():
		var src := mesh.surface_get_material(i)
		var label := String(src.resource_name) if src else ""
		var color := AK_DARK
		if label == "Wood" or label == "DarkWood":
			color = AK_WOOD
		elif label == "Metal":
			color = AK_METAL
		var mat := Boot.matte(color)
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		inst.set_surface_override_material(i, mat)


# A cosmetic loading prop for the single-shot M99 preview; no gameplay state.
var _m99_reload_prop: MeshInstance3D

func _add_m99_reload_prop() -> void:
	_m99_reload_prop = MeshInstance3D.new()
	_m99_reload_prop.name = "M99ReloadProp"
	var prop := CapsuleMesh.new()
	prop.height = 0.067
	prop.radius = 0.011
	_m99_reload_prop.mesh = prop
	_m99_reload_prop.rotation.z = -PI * 0.5
	_m99_reload_prop.material_override = Boot.matte(Color(0.88, 0.62, 0.26))
	add_child(_m99_reload_prop)
	_m99_reload_prop.hide()


func _m99_reload_prop_position(phase: float) -> Vector3:
	var settle := smoothstep(0.49, 0.68, phase)
	return Vector3(0.136, lerpf(0.14, 0.095, settle), lerpf(0.19, 0.026, settle))


func m99_reload_hand(phase: float) -> Vector3:
	return _m99_reload_prop_position(phase) + Vector3(-0.056, -0.031, 0.038)


func pose_m99_reload(phase: float) -> void:
	if not is_instance_valid(_m99_reload_prop):
		return
	_m99_reload_prop.visible = phase > 0.42 and phase < 0.68
	if _m99_reload_prop.visible:
		_m99_reload_prop.position = _m99_reload_prop_position(phase)

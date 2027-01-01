extends Node3D

## What the weapon on the Gunsmith's bench can do: fire, throw its case, and shine its laser
## or light out into the studio. Nothing here touches ammunition, damage or the saved build.

const Flash := preload("res://scripts/muzzle_flash.gd")
const GunAudio := preload("res://scripts/gun_audio.gd")
const Casing := preload("res://scripts/gunsmith_casing.gd")
const Attachments := preload("res://scripts/weapon_attachments.gd")
const CONE := preload("res://shaders/light_cone.gdshader")
const BEAM := preload("res://shaders/studio_beam.gdshader")

const MAX_CASES := 24
## How far the laser beam and the flashlight cone reach out into the open studio.
const BEAM_REACH := 1.20
const CONE_REACH := 0.95
const LASER_INK := Color("39FF6A")
const RED_INK := Attachments.RED_BEAM
const LAMP_INK := Color("FFF4D2")
## The lens of each module, in the module's own space.
const LASER_LENS := Vector3(0.0375, -0.0165, -0.0085)
const LAMP_LENS := Vector3(0.0530, -0.0205, 0.0)
const LAMP_SPREAD := 0.24
## A crossbow has to be drawn again before it can show another shot.
const REDRAW := 1.1
## The widest flash a suppressor lets out. The flash draws its star above 0.05.
const QUIET_FLASH := 0.048

## Whether the laser or light may shine. It is only seen while one is fitted.
var device_on := true

var _rifle: Node3D
var _kind := ""
var _build := {}
var _module: Node3D
var _module_kind := ""
var _wait := 0.0
var _case_wait := -1.0
var _redraw := -1.0
var _cases: Array[Node3D] = []

var _flash: Node3D
var _audio: Node
var _beam: MeshInstance3D
var _halo: MeshInstance3D
var _cone: MeshInstance3D
var _lamp: SpotLight3D


func _ready() -> void:
	_flash = Flash.new()
	_flash.glow_scale = 0.5
	add_child(_flash)
	_audio = GunAudio.new()
	add_child(_audio)
	_build_laser()
	_build_lamp()


## Take the weapon that has just been built.
func attach(rifle: Node3D, kind: String, build: Dictionary) -> void:
	if kind != _kind:
		_audio.ready_weapon(kind)
		_wait = 0.0
	_rifle = rifle
	_kind = kind
	_build = build
	_case_wait = -1.0
	_redraw = -1.0
	_module = null
	_module_kind = device(build)
	var root := rifle.get_node("Model/Attachments") as Node3D
	if _module_kind != "":
		_module = root.get_node("LaserModule" if _module_kind == "laser" else "LightModule")
	# The bench draws its own beam, sized for a close look. The game's reaches across a map.
	for own: String in ["LaserModule/Laser", "Flashlight"]:
		var shine := root.get_node_or_null(own) as Node3D
		if shine:
			shine.visible = false
	_show_device()


## The laser or light in this build, or nothing.
static func device(build: Dictionary) -> String:
	var side := String(build.get("side", "none"))
	return "laser" if Attachments.LASERS.has(side) else ("light" if Attachments.LAMPS.has(side) else "")


func has_device() -> bool:
	return _module_kind != ""


## Whether the laser or light is shining.
func shining() -> bool:
	return device_on and has_device()


func set_device(on: bool) -> void:
	device_on = on
	_show_device()


func ready_to_fire() -> bool:
	return _wait <= 0.0 and _redraw < 0.0


func automatic() -> bool:
	return String(Weapons.spec(_kind).get("mode", "")) == "auto"


func fire() -> bool:
	if _rifle == null or not ready_to_fire():
		return false
	var gun := Weapons.spec(_kind)
	_wait = Weapons.cycle_time(_kind)
	_rifle.fire()
	var quiet := WeaponBuild.suppressed(_kind, _build)
	_audio.play_shot(_kind, quiet)
	if float(gun.get("flash", 0.0)) > 0.0:
		var size := WeaponHandling.flash_size(_kind) * WeaponBuild.flash_scale(_kind, _build)
		if quiet:
			size = minf(size, QUIET_FLASH)
		_flash.burst(_muzzle(), _rifle.global_basis.x, size)
	if bool(gun.get("casing", false)) and WeaponHandling.PORTS.has(_kind):
		_case_wait = WeaponHandling.eject_delay(_kind)
	if String(gun.get("mode", "")) == "crossbow":
		_redraw = 0.0
	return true


## Move everything one frame on. The weapon's own parts are posed here.
func tick(delta: float) -> void:
	_wait = maxf(0.0, _wait - delta)
	var phase := -1.0
	if _redraw >= 0.0:
		_redraw += delta
		# The string hums for a moment before it is drawn back.
		phase = clampf((_redraw - 0.35) / REDRAW, -1.0, 1.0)
		if phase >= 1.0:
			_redraw = -1.0
			phase = -1.0
	_rifle.animate(delta, phase)
	if phase >= 0.0:
		# Nobody holds it here, but the next bolt still goes where a hand would bring it.
		var hands: Array[ReloadMotion.Grip] = [ReloadMotion.grip(_kind, "support"), ReloadMotion.grip(_kind, "grip")]
		_rifle.hold_load(ReloadMotion.at(_rifle.plan(), phase, hands[0], hands[1], _rifle.part_places()))
	var kick: Vector3 = _rifle.recoil()
	_rifle.transform = Transform3D(Basis(Vector3.BACK, kick.y) * Basis(Vector3.RIGHT, kick.z), Vector3(-kick.x, 0.0, 0.0))
	if _case_wait >= 0.0:
		_case_wait -= delta
		if _case_wait <= 0.0:
			_case_wait = -1.0
			_throw_case()


## Run last, once the module is where it will be drawn this frame.
func aim_device() -> void:
	if not shining() or _module == null:
		return
	var lens := _module.global_transform * (LASER_LENS if _module_kind == "laser" else LAMP_LENS)
	var along := _rifle.global_basis.x.normalized()
	# With nothing in front of the weapon, the beam and cone run a fixed studio length.
	var far := BEAM_REACH if _module_kind == "laser" else CONE_REACH
	var lie := Transform3D(_along(along), lens + along * far * 0.5)
	if _module_kind == "laser":
		_beam.global_transform = lie.scaled_local(Vector3(1.0, far, 1.0))
		_halo.global_transform = _beam.global_transform
		return
	var wide := far * tan(LAMP_SPREAD)
	_cone.global_transform = lie.scaled_local(Vector3(wide, far, wide))
	# Held level with the muzzle, so it does not light the weapon's own barrel.
	var start := lens + along * minf(maxf(0.0, _muzzle().x + 0.01 - lens.x), far - 0.02)
	_lamp.global_position = start
	_lamp.global_basis = Basis.looking_at(along, Vector3.UP)
	_lamp.spot_angle = clampf(rad_to_deg(atan(wide / maxf(0.02, far - start.distance_to(lens)))), 12.0, 60.0)


func clear() -> void:
	for shell in _cases:
		if is_instance_valid(shell):
			shell.queue_free()
	_cases.clear()


func _muzzle() -> Vector3:
	return _rifle.global_transform * (_rifle.get_meta("muzzle_local") as Vector3)


func _throw_case() -> void:
	_cases = _cases.filter(func(shell: Variant) -> bool: return is_instance_valid(shell))
	if _cases.size() >= MAX_CASES:
		_cases.pop_front().queue_free()
	var port: Array = WeaponHandling.PORTS[_kind]
	var shell := Casing.new()
	add_child(shell)
	shell.shape(float(port[1]), float(port[2]), bool(port[3]))
	shell.global_position = _rifle.global_transform * (port[0] as Vector3)
	# A case lies along the barrel (its own length is Y) and leaves to the right.
	shell.basis = Basis(Vector3.BACK, Vector3.RIGHT, Vector3.UP)
	shell.vel = Vector3(randf_range(-0.55, -0.10), randf_range(1.1, 1.7), randf_range(0.7, 1.2))
	_cases.append(shell)


# --- Laser and light --------------------------------------------------------

func _show_device() -> void:
	var laser := shining() and _module_kind == "laser"
	var light := shining() and _module_kind == "light"
	for piece: Node3D in [_beam, _halo]:
		piece.visible = laser
	if laser:
		var ink := RED_INK if String(_build["side"]) == "red_laser" else LASER_INK
		(_beam.material_override as ShaderMaterial).set_shader_parameter("tint", Color(ink.lightened(0.30), 1.0))
		(_halo.material_override as ShaderMaterial).set_shader_parameter("tint", Color(ink, 0.34))
	_cone.visible = light
	_lamp.visible = light


## A basis whose Y runs along a direction, which is how the engine's cylinders lie.
func _along(way: Vector3) -> Basis:
	var side := way.cross(Vector3.UP).normalized()
	return Basis(side, way, side.cross(way))


func _build_laser() -> void:
	_beam = _part(self, _rod(0.0009, 0.0009), _beam_glow(LASER_INK.lightened(0.30), 1.0))
	_halo = _part(self, _rod(0.0032, 0.0032), _beam_glow(LASER_INK, 0.34))


func _build_lamp() -> void:
	var haze := ShaderMaterial.new()
	haze.shader = CONE
	haze.set_shader_parameter("tint", LAMP_INK)
	var shape := _rod(1.0, 0.012)
	shape.radial_segments = 48
	shape.cap_top = false
	shape.cap_bottom = false
	_cone = _part(self, shape, haze)
	_lamp = SpotLight3D.new()
	_lamp.light_color = LAMP_INK
	_lamp.light_energy = 1.5
	_lamp.spot_range = 3.0
	_lamp.spot_attenuation = 0.6
	_lamp.shadow_enabled = false
	add_child(_lamp)


func _part(on: Node3D, mesh: Mesh, look: Material, at := Vector3.ZERO) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	piece.mesh = mesh
	piece.material_override = look
	piece.position = at
	if on == self:
		piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	on.add_child(piece)
	return piece


func _rod(top: float, bottom: float) -> CylinderMesh:
	var rod := CylinderMesh.new()
	rod.top_radius = top
	rod.bottom_radius = bottom
	rod.height = 1.0
	rod.radial_segments = 12
	rod.rings = 1
	return rod


## The laser's glow, fading out toward its far end so it dissolves into the studio.
func _beam_glow(ink: Color, share: float) -> ShaderMaterial:
	var look := ShaderMaterial.new()
	look.shader = BEAM
	look.set_shader_parameter("tint", Color(ink, share))
	return look

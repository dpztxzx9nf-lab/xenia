extends Node3D
## The lamps of the tunnel vaults: warm strip lights over the hub and down the gates, and an amber
## warning lamp on either post of every gate. Any of them can be shot out, and is put back after
## a while. Wall switches work the bunks, the chamber, the exits and the amber lamps. Every
## overhead zone starts ON, so the hub is a lit sanctuary until somebody flips a switch.
##
## All the glass is two MultiMeshes. The walls work out the light of each lamp by themselves, see
## vault_concrete.gdshader, and only a few real lights stand in for them on whoever is down here.
## Each player's own game keeps its own lamps, as everywhere else.

signal burst(at: Vector3)

const Sites := preload("res://scripts/world_gen/tunnel_vaults/vault_sites.gd")
const Kit := preload("res://scripts/map_kit.gd")
const Pool := preload("res://scripts/combat_vfx_pool.gd")

const WARM := Color("FFCB82")
const AMBER := Color("FF8A1E")
const SOOT := Color("2B2A28")
const OPAL := Color("6F716E")
const MEND_SECONDS := 300.0
const HEARD := 22.0
const FADE := 0.35
const HALL := 24  # How many of the strips are the hub's.

var emergency := true
var lamps: Array[Lamp] = []  # The strips, then the amber ones.
## Overhead zones, all ON until a wall switch says otherwise.
var zones := {&"bunks": true, &"chamber": true, &"exits": true}

var _coats: Array[ShaderMaterial] = []  # What the walls are painted with.
var _glass: MultiMeshInstance3D
var _domes: MultiMeshInstance3D
var _dome_coat: ShaderMaterial
var _stencils: Dictionary[Label3D, Color] = {}
var _hall: Array[OmniLight3D] = []
var _bores: Array[OmniLight3D] = []
var _rack: OmniLight3D
var _zone_level := {&"bunks": 1.0, &"chamber": 1.0, &"exits": 1.0}
var _level := 1.0  # Average of the hub's overhead zones, for bounce fill.
var _amber := 1.0
var _fade: Tween


## One lamp for the weapons to find.
class Lamp extends StaticBody3D:
	signal broke(lamp: Lamp)

	var number := 0
	var amber := false
	var broken := false
	var left := 0.0
	var size := Vector3.ONE

	func setup(k: int, is_amber: bool, at: Transform3D) -> void:
		name = "VaultLamp"
		number = k
		amber = is_amber
		transform = at
		size = Vector3(0.24, 0.24, 0.2) if amber else Vector3(0.42, 0.24, 2.0)
		collision_layer = 1
		collision_mask = 0
		set_meta(&"surface", "metal")
		add_to_group(&"breakable")
		var block := BoxShape3D.new()
		block.size = size
		var shape := CollisionShape3D.new()
		shape.shape = block
		add_child(shape)

	func aim_center() -> Vector3:
		return global_position

	## A shot, a blow or a blast. See player.gd's _strike_breakable().
	func strike(_at: Vector3, _way: Vector3, amount: float, _blow: StringName) -> void:
		if broken or not is_finite(amount) or amount <= 0.0:
			return
		broken = true
		left = MEND_SECONDS
		remove_from_group(&"breakable")
		broke.emit(self)

	func hurt(amount: float, way := Vector3.ZERO, at := Vector3.INF) -> void:
		strike(at if at.is_finite() else aim_center(), way, amount, &"melee")

	func mend() -> void:
		broken = false
		left = 0.0
		add_to_group(&"breakable")


func setup(coats: Array[ShaderMaterial]) -> void:
	name = "Lights"
	_coats = coats
	for at in Sites.strips():
		_add(at, false)
	_glass = _panes(_strip_glass(), Sites.strips(), 1.7, 0.0)
	for at in Sites.beacons():
		_add(at, true)
	_domes = _panes(_dome(), Sites.beacons(), 1.7, 1.0)
	_dome_coat = _domes.material_override
	# For whoever stands down here.
	for z: float in [-24.0, -12.0, 0.0, 12.0, 24.0]:
		_hall.append(_shine(Vector3(0, 4.0, z), 13.0))
	for i in Sites.STATIONS.size():
		_bores.append(_shine(Sites.gate_of(i) * Vector3(0, 3.0, 8.2), 8.5))
	# The lit sign over the rack, for the weapons under it.
	_rack = _shine(Sites.stood(Sites.RACK, Sites.RACK_YAW) * Vector3(0, 1.9, 1.1), 3.2)
	_rack.light_energy = 1.7
	_rack.light_color = WARM
	_refresh()


func _add(at: Transform3D, amber: bool) -> void:
	var lamp := Lamp.new()
	lamp.setup(lamps.size(), amber, at)
	lamp.broke.connect(_on_broke)
	add_child(lamp)
	lamps.append(lamp)


func _panes(mesh: Mesh, places: Array[Transform3D], power: float, swells: float) -> MultiMeshInstance3D:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_colors = true
	many.mesh = mesh
	many.instance_count = places.size()
	for k in places.size():
		many.set_instance_transform(k, places[k])
	var coat := ShaderMaterial.new()
	coat.shader = load("res://scripts/world_gen/tunnel_vaults/vault_lens.gdshader")
	coat.set_shader_parameter(&"power", power)
	coat.set_shader_parameter(&"swells", swells)
	var shown := MultiMeshInstance3D.new()
	shown.multimesh = many
	shown.material_override = coat
	shown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(shown)
	return shown


static func _bake(draw: Callable) -> Mesh:
	var kit := Kit.new()
	kit.ground_shade = false
	draw.call(kit)
	var holder := Node3D.new()
	var mesh: Mesh = kit.commit(holder, null)["main"].mesh
	holder.free()
	return mesh


static func _strip_glass() -> Mesh:
	return _bake(func(kit: Kit) -> void: kit.box(Vector3(0, -0.035, 0), Vector3(0.2, 0.07, 1.72), Color.WHITE, Basis.IDENTITY, 0.0))


static func _dome() -> Mesh:
	return _bake(func(kit: Kit) -> void:
		kit.tube(Vector3(0, 0, -0.04), Vector3(0, 0, 0.06), 0.085, Color.WHITE, 14, -1.0, false)
		kit.tube(Vector3(0, 0, 0.06), Vector3(0, 0, 0.1), 0.085, Color.WHITE, 14, 0.05))


func _shine(at: Vector3, reach: float) -> OmniLight3D:
	var light := OmniLight3D.new()
	light.position = at
	light.omni_range = reach
	light.shadow_enabled = false
	add_child(light)
	return light


## For players who asked for fewer flashes.
func hold_steady(calm: bool) -> void:
	for coat: ShaderMaterial in _coats + [_dome_coat]:
		coat.set_shader_parameter(&"calm", float(calm))


## Words painted on the concrete have no light of their own: they go dark with the hub.
func stencil(label: Label3D) -> void:
	_stencils[label] = label.modulate
	_fade_paint()


func _fade_paint() -> void:
	for label in _stencils:
		var tint := _stencils[label]
		var share := lerpf(0.16, 0.72, _level)
		label.modulate = Color(tint.r * share, tint.g * share, tint.b * share, 0.85)


# The levers

## How brightly the hub is lit overall, 0 to 1.
func brightness() -> float:
	return _level


func is_on(circuit: StringName) -> bool:
	if circuit == &"beacons":
		return emergency
	return bool(zones.get(circuit, false))


func flip(circuit: StringName) -> void:
	if circuit == &"beacons":
		emergency = not emergency
	elif zones.has(circuit):
		zones[circuit] = not bool(zones[circuit])
	else:
		return
	if _fade:
		_fade.kill()
	_fade = create_tween()
	_fade.tween_method(_go, _now(), _want(), FADE)


func _now() -> Vector4:
	return Vector4(float(_zone_level[&"bunks"]), float(_zone_level[&"chamber"]), float(_zone_level[&"exits"]), _amber)


func _want() -> Vector4:
	return Vector4(float(zones[&"bunks"]), float(zones[&"chamber"]), float(zones[&"exits"]), float(emergency))


func _go(now: Vector4) -> void:
	_zone_level[&"bunks"] = now.x
	_zone_level[&"chamber"] = now.y
	_zone_level[&"exits"] = now.z
	_amber = now.w
	_level = (now.x + now.y + now.z) / 3.0
	_refresh()


## Which overhead circuit a strip belongs to. Gate bores share the exits.
func zone_of(k: int) -> StringName:
	if k >= HALL:
		return &"exits"
	var z := lamps[k].position.z
	if z >= Sites.ZONE_SPLIT:
		return &"bunks"
	if z <= -Sites.ZONE_SPLIT:
		return &"exits"
	return &"chamber"


## How brightly a lamp burns, from 0 to 1.
func glow(k: int) -> float:
	var lamp := lamps[k]
	if lamp.broken:
		return 0.0
	if lamp.amber:
		return _amber
	return float(_zone_level[zone_of(k)])


func _refresh() -> void:
	var strips := PackedFloat32Array()
	var beacons := PackedFloat32Array()
	for k in lamps.size():
		var lamp := lamps[k]
		var level := glow(k)
		(beacons if lamp.amber else strips).append(level)
		var tint := AMBER if lamp.amber else WARM
		var dull := SOOT if lamp.broken else (AMBER.darkened(0.72) if lamp.amber else OPAL.darkened(0.45))
		(_domes if lamp.amber else _glass).multimesh.set_instance_color(k - (Sites.strips().size() if lamp.amber else 0), dull.lerp(tint, level))
	for coat in _coats:
		coat.set_shader_parameter(&"strips", strips)
		coat.set_shader_parameter(&"beacons", beacons)
		coat.set_shader_parameter(&"mains", _level)
	_fade_paint()
	for n in _hall.size():
		# The strips that hang over this one's part of the hub, and the amber that is left without.
		var share := 0.0
		var count := 0
		for k in HALL:
			if absf(lamps[k].position.z - _hall[n].position.z) <= 6.0:
				share += strips[k]
				count += 1
		share /= maxf(count, 1.0)
		_hall[n].light_energy = lerpf(0.28 + 0.9 * _amber, 2.75, share)
		_hall[n].light_color = Color("FFA048").lerp(WARM, share)
		_hall[n].visible = _hall[n].light_energy > 0.01
	for i in _bores.size():
		var share := 0.0
		for k in range(HALL, strips.size()):
			if lamps[k].position.distance_to(_bores[i].position) < 7.0:
				share += strips[k] / 3.0
		_bores[i].light_energy = 2.15 * share
		_bores[i].light_color = WARM
		_bores[i].visible = share > 0.01
	if _rack:
		_rack.light_energy = 1.7 * float(_zone_level[&"chamber"])
		_rack.visible = _rack.light_energy > 0.01


# Broken glass

func _process(delta: float) -> void:
	var mended := false
	for lamp in lamps:
		if lamp.broken:
			lamp.left -= delta
			if lamp.left <= 0.0:
				lamp.mend()
				mended = true
	if mended:
		_refresh()


func _on_broke(lamp: Lamp) -> void:
	var live := lamp.amber and emergency or not lamp.amber and is_on(zone_of(lamp.number))
	_refresh()
	WorldStimuli.crash(lamp.aim_center(), HEARD, lamp)
	burst.emit(lamp.position)
	var pool := Pool.of(self)
	if pool == null:
		return
	var from := lamp.aim_center()
	for i in 18:
		var off := lamp.global_basis * (Vector3(randf_range(-0.5, 0.5), 0, randf_range(-0.5, 0.5)) * lamp.size)
		pool.piece(Pool.Kind.CHIP, from + off, Vector3.DOWN * 0.6 + _any() * 1.6, AMBER if lamp.amber else Color("DFE9EA"), randf_range(0.015, 0.04), randf_range(0.6, 1.0), 10.0, 0.4, 1.8)
	for i in 22 if live else 0:
		pool.piece(Pool.Kind.SPARK, from, Vector3.DOWN * 0.3 + _any() * randf_range(1.5, 4.6), Color("FFD98A") if i % 3 else Color("BFE4FF"), randf_range(0.012, 0.024), randf_range(0.35, 0.8), 8.0, 1.0, 2.0)


static func _any() -> Vector3:
	return Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)).limit_length(1.0)

extends Node3D
## One town substation. It keeps what is physically there: the main breaker's lever, three
## transformer coils that wear down, the arcs, the hum and the beacon. What going dark does to
## the lamps, and who pays for a repair, is substation_grid_manager.gd's.

## The coils have taken more than the transformers can bear.
signal overloaded(station: Node3D)
signal coil_hit(station: Node3D, coil: StaticBody3D, at: Vector3)

const Aim := preload("res://scripts/aim_use.gd")
const Meshes := preload("res://scripts/fire_grid/substation_mesh.gd")
const Audio := preload("res://scripts/fire_grid/fire_grid_audio.gd")
const Pool := preload("res://scripts/combat_vfx_pool.gd")
const HUD_PREFS := preload("res://scripts/hud_preferences.gd")

const COIL_HP := 100.0
const HP_PER_DAMAGE := 8.0  # Weapons count damage in zombie health, about 1 for a rifle round.
const HP_PER_BITE := 0.5  # Zombies and fires count it in player health.
const TRIPS_AT := 0.5  # The share of all the coils' health that is too little.
const HUM_RADIUS := 13.0
const HUM_EVERY := 1.0
const THROW_TIME := 0.22

## A transformer's winding. Being "breakable" is what makes shots, blows, blasts and rockets meet it.
class Coil:
	extends StaticBody3D

	signal hit(coil: Coil, at: Vector3)

	var number := 0
	var health := COIL_HP
	## Its width, for whoever asks how broad a breakable thing is.
	var size := Meshes.COIL_SIZE
	var dead: bool:
		get:
			return health <= 0.0
	var shown := MeshInstance3D.new()

	func setup(which: int) -> void:
		number = which
		name = "TransformerCoil%d" % which
		set_meta(&"surface", "metal")
		add_to_group(&"breakable")
		add_to_group(&"fire_targets")
		var holder := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = size
		holder.shape = box
		add_child(holder)
		shown.mesh = Meshes.coil(false)
		shown.material_override = Meshes.paint()
		shown.visibility_range_end = 260.0
		add_child(shown)

	func aim_center() -> Vector3:
		return global_position

	func strike(at: Vector3, _way: Vector3, amount: float, _blow: StringName) -> void:
		wear(amount * HP_PER_DAMAGE, at)

	func hurt(amount: float, _way := Vector3.ZERO, at := Vector3.INF) -> void:
		wear(amount * HP_PER_BITE, at)

	func apply_fire_damage(amount: float) -> void:
		wear(amount * HP_PER_BITE)

	func wear(amount: float, at := Vector3.INF) -> void:
		if dead or not is_finite(amount) or amount <= 0.0:
			return
		set_health(health - amount)
		hit.emit(self, at if at.is_finite() else global_position)

	func set_health(left: float) -> void:
		health = clampf(left, 0.0, COIL_HP)
		shown.mesh = Meshes.coil(dead)


var id := &""
var title := ""
var online := true
## Why it is off: "breaker", "coils", "lightning", "blackout", or "" while it is on.
var cause := ""
var breaker_up := true
var coils: Array[Coil] = []
var bodies: Array[StaticBody3D] = []
var lever := Node3D.new()
var beacon := MeshInstance3D.new()
var arcs: Array[MeshInstance3D] = []
## For the smoke and the sparks. Without one there are none far off either.
var watcher: Node3D

var _beacon_paint: StandardMaterial3D
var _lamp := OmniLight3D.new()
var _hum: AudioStreamPlayer3D
var _hum_wait := 0.0
var _puff_wait := 0.0
var _arc_wait := 0.0
var _clock := 0.0
var _swing := 1.0  # 1 when the lever has arrived.
var _from := Meshes.LEVER_UP


func setup(which: StringName, words: String) -> void:
	id = which
	title = words
	name = String(which).to_pascal_case() + "Substation"


func _ready() -> void:
	bodies = Meshes.raise_yard(self, title)
	for i in Meshes.BANKS.size():
		var coil := Coil.new()
		coil.setup(i)
		coil.position = Vector3(Meshes.BANKS[i], 0.12, Meshes.BANK_Z) + Meshes.COIL_AT
		coil.hit.connect(_on_coil_hit)
		add_child(coil)
		coils.append(coil)
		bodies.append(coil)
		var arc := MeshInstance3D.new()
		arc.name = "Arc%d" % i
		arc.mesh = Meshes.arc(i % Meshes.ARC_SHAPES)
		arc.material_override = Meshes.arc_paint()
		arc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		arc.visibility_range_end = 260.0
		arc.position = Vector3(Meshes.BANKS[i], 3.24, Meshes.BANK_Z + 0.15)
		add_child(arc)
		arcs.append(arc)
	lever.name = "MainBreakerLever"
	lever.transform = Meshes.box_frame(Meshes.LEVER_AT) * Transform3D(Basis.IDENTITY, Meshes.PIVOT)
	add_child(lever)
	var handle := MeshInstance3D.new()
	handle.name = "Handle"
	handle.mesh = Meshes.lever()
	handle.material_override = Meshes.paint()
	handle.rotation.x = Meshes.LEVER_UP
	lever.add_child(handle)
	_beacon_paint = Meshes.glow(Meshes.ONLINE, Meshes.BEACON_GLOW)
	beacon.name = "StatusBeacon"
	beacon.mesh = Meshes.beacon()
	beacon.material_override = _beacon_paint
	beacon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	beacon.position = Meshes.CABINET_AT + Meshes.LAMP_AT
	add_child(beacon)
	_lamp.light_color = Meshes.ONLINE
	_lamp.omni_range = 7.0
	_lamp.light_energy = 1.4
	_lamp.shadow_enabled = false
	_lamp.distance_fade_enabled = true
	_lamp.distance_fade_begin = 45.0
	_lamp.distance_fade_length = 15.0
	_lamp.position = beacon.position + Vector3.UP * 0.2
	add_child(_lamp)
	_hum = Audio.loop_voice("hum", -13.0, 46.0, 7.0)
	if _hum:
		_hum.position = Vector3(0, 1.6, Meshes.BANK_Z)
		_hum.autoplay = online
		add_child(_hum)


func _exit_tree() -> void:
	WorldStimuli.silence(self)


func force_update() -> void:
	force_update_transform()
	for body in bodies:
		body.force_update_transform()


# Asking

## The share of the coils' health that is left.
func coil_share() -> float:
	var sum := 0.0
	for coil in coils:
		sum += coil.health
	return sum / (COIL_HP * maxi(coils.size(), 1))


## Whether the coils could carry the load now. One dead winding is enough to stop it.
func can_carry() -> bool:
	return coil_share() > TRIPS_AT and not coils.any(func(coil: Coil) -> bool: return coil.dead)


func is_damaged() -> bool:
	return coil_share() < 0.995


## Where someone stands to throw the breaker, and to work at the cabinet, in the scene.
func lever_spot() -> Vector3:
	return global_transform * (Meshes.box_frame(Meshes.LEVER_AT) * Vector3(0, 0.12, 0.95))


func cabinet_spot() -> Vector3:
	return global_transform * (Meshes.box_frame(Meshes.CABINET_AT) * Vector3(0, 0.12, 0.95))


## Its breaker and its control cabinet, as ["lever" or "cabinet", this].
func weigh(look: Aim) -> void:
	look.area(["lever", self], global_transform * Meshes.box_frame(Meshes.LEVER_AT), AABB(Vector3(-0.55, 0.0, -0.35), Vector3(1.1, 1.95, 0.85)), Aim.REACH, self)
	look.area(["cabinet", self], global_transform * Meshes.box_frame(Meshes.CABINET_AT), AABB(Vector3(-0.73, 0.0, -0.35), Vector3(1.46, 1.95, 0.8)), Aim.REACH, self)


## Over the transformers: where a trip flashes and booms.
func heart() -> Vector3:
	return global_transform * Vector3(0, 2.6, Meshes.BANK_Z)


func beacon_color() -> Color:
	return _beacon_paint.emission


func beacon_energy() -> float:
	return _beacon_paint.emission_energy_multiplier


func arcing() -> bool:
	return online and arcs.any(func(arc: MeshInstance3D) -> bool: return arc.visible)


# Changing

## The power as it now is. The lever goes with it.
func set_power(on: bool, why := "") -> void:
	online = on
	cause = "" if on else why
	throw_lever(on)
	_arc_wait = 0.0
	if on:
		if _hum:
			_hum.play()
		_hum_wait = 0.0
	else:
		if _hum:
			_hum.stop()
		WorldStimuli.silence(self)
		_flash(26)
	_show(0.0)


func throw_lever(up: bool) -> void:
	if up == breaker_up:
		return
	_from = _handle().rotation.x
	breaker_up = up
	_swing = 0.0


func mend_coils() -> void:
	for coil in coils:
		coil.set_health(COIL_HP)


## Sparks from a lever that will not hold.
func refuse() -> void:
	_from = Meshes.LEVER_DOWN - 0.9
	_swing = 0.0
	_sparks(lever.global_position, 14)


func _handle() -> Node3D:
	return lever.get_child(0)


func _on_coil_hit(coil: Coil, at: Vector3) -> void:
	_sparks(at, 18)
	coil_hit.emit(self, coil, at)
	if online and not can_carry():
		overloaded.emit(self)


func _process(delta: float) -> void:
	_clock += delta
	if _swing < 1.0:
		_swing = minf(_swing + delta / THROW_TIME, 1.0)
		_handle().rotation.x = lerpf(_from, Meshes.LEVER_UP if breaker_up else Meshes.LEVER_DOWN, ease(_swing, 2.2))
	if online:
		_hum_wait -= delta
		if _hum_wait <= 0.0:
			_hum_wait = HUM_EVERY
			WorldStimuli.sound(WorldStimuli.Kind.HUM, heart(), HUM_RADIUS, self)
	_show(delta)
	if is_damaged():
		_puff_wait -= delta
		if _puff_wait <= 0.0:
			_puff_wait = 0.16
			_smoulder()


func _show(delta: float) -> void:
	var calm := HUD_PREFS.reduced_flashes()
	_arc_wait -= delta
	if _arc_wait <= 0.0 or not online:
		_arc_wait = 1.0 if calm else randf_range(0.05, 0.13)
		for i in arcs.size():
			arcs[i].visible = online and not coils[i].dead and (calm or i == 0 or randf() < 0.7)
			if not calm:
				arcs[i].mesh = Meshes.arc(randi() % Meshes.ARC_SHAPES)
				arcs[i].scale.z = -1.0 if randf() < 0.5 else 1.0
	var tint := Meshes.ONLINE
	var energy := Meshes.BEACON_GLOW
	if not online:
		# Red and amber by turns, each one swelling and falling away.
		var beat := _clock * (0.4 if calm else 1.1)
		tint = Meshes.OFFLINE if int(beat) % 2 == 0 else Meshes.WARNING
		energy = lerpf(1.3, 3.2, sin(fposmod(beat, 1.0) * PI))
	_beacon_paint.emission = tint
	_beacon_paint.emission_energy_multiplier = energy
	_lamp.light_color = tint
	_lamp.light_energy = energy * 0.55


# Sparks and smoke

func _seen(within: float) -> Node3D:
	if watcher == null or watcher.global_position.distance_to(global_position) > within:
		return null
	return Pool.of(self)


func _sparks(at: Vector3, count: int) -> void:
	var pool := _seen(150.0)
	if pool == null:
		return
	for i in count:
		var way := Vector3(randf_range(-1, 1), randf_range(-0.2, 1.2), randf_range(-0.3, 1))
		pool.piece(Pool.Kind.SPARK, at, way * randf_range(2.0, 6.5), Color("BFF4FF") if i % 3 else Color("FFD27A"), 0.016, randf_range(0.3, 0.8), 9.5, 0.8, 1.6)


func _flash(count: int) -> void:
	for x in Meshes.BANKS:
		_sparks(global_transform * Vector3(x, 3.1, Meshes.BANK_Z), count)
	var pool := _seen(220.0)
	if pool and not HUD_PREFS.reduced_flashes():
		pool.piece(Pool.Kind.STAR, heart() + Vector3.UP * 0.6, Vector3.ZERO, Color("DDF8FF"), 2.2, 0.16, 0.0, 1.0)


## A worn coil smokes, and spits while there is still current in it.
func _smoulder() -> void:
	var pool := _seen(130.0)
	if pool == null:
		return
	for coil in coils:
		var worn := 1.0 - coil.health / COIL_HP
		if worn < 0.2:
			continue
		if randf() < worn:
			pool.smoke(coil.global_position + Vector3.UP * 0.6, Vector3(randf_range(-0.3, 0.3), randf_range(1.1, 1.9), randf_range(-0.3, 0.3)), Color("2B2A2E"), lerpf(0.18, 0.42, worn), 1.6, 0.42)
		if online and randf() < 0.35 * worn:
			_sparks(coil.global_position + Vector3(randf_range(-0.5, 0.5), randf_range(-0.4, 0.5), 0.3), 6)

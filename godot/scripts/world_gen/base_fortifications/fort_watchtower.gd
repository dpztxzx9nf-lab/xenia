extends Node3D
## A climbable watchtower with a firing deck and a switchable floodlight. The lamp really
## lights the ground and reports to WorldStimuli.

const Look := preload("res://scripts/world_gen/base_fortifications/fort_mesh.gd")
const Kit := preload("res://scripts/world_gen/poi_generator_mesh.gd")
const Slots := preload("res://scripts/world_gen/base_fortifications/fort_slots.gd")
const Ladder := preload("res://scripts/world_gen/climbable_ladder.gd")

const GLOW_REACH := 70.0
const SWITCH := Vector3(1.6, 0.0, 0.7)  # By the box on the front leg, clear of the ladder's foot.
const REACH := 1.2

var lit := false
var ladder: Ladder

var _lens: MeshInstance3D
var _beam: SpotLight3D
var _lamp: OmniLight3D


func setup() -> void:
	name = "FortWatchtower"
	Look.tower(self, Slots.TOWER_TALL)
	Kit.solid(self, Vector3(0, Slots.TOWER_TALL, 0), Vector3(2.7, 0.16, 2.7))
	Kit.box(self, Vector3(1.29, 1.2, 1.15), Vector3(0.12, 0.34, 0.22), Look.STEEL_DARK)
	Kit.box(self, Vector3(1.38, 1.24, 1.15), Vector3(0.10, 0.05, 0.05), Color("E2B02A"))
	var head := Node3D.new()
	head.name = "Flood"
	head.position = Vector3(0, Slots.TOWER_TALL + 0.2, -1.15)
	add_child(head)
	_lens = Look.flood_head(head)
	_beam = SpotLight3D.new()
	_beam.name = "Beam"
	_beam.light_color = Look.WARM
	_beam.spot_range = 22.0
	_beam.spot_angle = 48.0
	_beam.position = Vector3(0, 1.15, -0.28)
	_beam.rotation.x = deg_to_rad(-42.0)
	_beam.shadow_enabled = false
	head.add_child(_beam)
	_lamp = OmniLight3D.new()
	_lamp.name = "Fill"
	_lamp.light_color = Look.WARM
	_lamp.omni_range = 8.0
	_lamp.position = Vector3(0, Slots.TOWER_TALL + 1.2, 0)
	_lamp.shadow_enabled = false
	add_child(_lamp)
	set_lit(false)


func plant_ladder(host: Node3D, foot: Transform3D) -> void:
	ladder = Ladder.new()
	ladder.name = "FortWatchLadder"
	ladder.setup(foot, Slots.TOWER_TALL, Vector3(0, Slots.TOWER_TALL, -1.15))
	host.add_child(ladder)


func set_lit(on: bool) -> void:
	lit = on
	_lens.material_override = Look.glow_paint(Look.WARM, on)
	_beam.visible = on
	_beam.light_energy = 6.4 if on else 0.0
	_lamp.visible = on
	_lamp.light_energy = 1.6 if on else 0.0
	if not on:
		WorldStimuli.silence(self)
		WorldStimuli.end_beam(get_instance_id())


func toggle() -> void:
	set_lit(not lit)


func report() -> void:
	if not lit:
		return
	WorldStimuli.sound(WorldStimuli.Kind.GLOW, global_position + Vector3.UP * (Slots.TOWER_TALL + 1.2), GLOW_REACH, self)
	var from := _beam.global_position
	var ahead := -_beam.global_transform.basis.z
	WorldStimuli.beam(get_instance_id(), from, ahead, _beam.spot_range, deg_to_rad(_beam.spot_angle))


func glow() -> float:
	if _lens.material_override is StandardMaterial3D:
		return (_lens.material_override as StandardMaterial3D).emission_energy_multiplier if lit else 0.0
	return 0.0


func gap_to(at: Vector3) -> float:
	var here := to_local(at)
	if absf(here.y) > 2.0:
		return INF
	return Vector2(here.x - SWITCH.x, here.z - SWITCH.z).length()


func deck_at() -> Vector3:
	return global_transform * Vector3(0, Slots.TOWER_TALL + 0.2, 0)

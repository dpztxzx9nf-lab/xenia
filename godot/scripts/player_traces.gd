extends RefCounted
## What somebody who plays elsewhere gives away: their steps, their engine and their lamp. A
## player's own game reports its own, see player.gd. Whoever runs the zombies calls this for the
## others, a few times a second, or nobody would ever hear them coming.

const Lamp := preload("res://scripts/tactical_flashlight.gd")
const CarParts := preload("res://scripts/vehicle_gear/car_parts.gd")
const Creep := preload("res://scripts/zombie_variants.gd")

const FRESH_MSEC := 1500  # A pose older than this says nothing about now.
const STANDS := 0.6  # Slower than this makes no steps.
const EYE := 1.5
const ROLLS := 1.2
const TOP_SPEED := 26.0
const ENGINE_ON := 3


static func leave(body: Node3D, pace: float, sprinting: bool, view: Vector3, afoot := true) -> void:
	if afoot and pace > STANDS:
		var reach := WorldStimuli.WALK_RADIUS
		if body.get("net_prone") == true or body.get_meta("prone", false) == true:
			reach = WorldStimuli.PRONE_RADIUS
		elif Creep.creeping(body):
			reach = WorldStimuli.CREEP_RADIUS
		elif sprinting:
			reach = WorldStimuli.RUN_RADIUS
		WorldStimuli.sound(WorldStimuli.Kind.FOOTSTEP, body.global_position, reach * WorldStimuli.step_scale(), body)
	if body.get_meta("lamp", false) == true and view.length() > 0.5:
		var from := body.global_position + Vector3.UP * EYE
		var skip: Array[RID] = []
		if body is CollisionObject3D:
			skip.append((body as CollisionObject3D).get_rid())
		WorldStimuli.beam(body.get_instance_id(), from, view, Lamp.REACH, deg_to_rad(Lamp.CONE), skip)
		WorldStimuli.sound(WorldStimuli.Kind.GLOW, from, lerpf(Lamp.GLOW_DAY, Lamp.GLOW_NIGHT, WorldStimuli.gloom_at(from)), body)


## `state` is that of the vehicle they drive, as it was sent.
static func drive(body: Node3D, state: Dictionary) -> void:
	var going: Vector3 = state["l"] if state["l"] is Vector3 else Vector3(state["l"][0], state["l"][1], state["l"][2])
	if int(state["e"]) == ENGINE_ON and (going.length() > ROLLS or float(state["th"]) > 0.12):
		WorldStimuli.engine(body.global_position, maxf(float(state["th"]), going.length() / TOP_SPEED), body, CarParts.scale(int(state.get("m", 0)), "noise"))

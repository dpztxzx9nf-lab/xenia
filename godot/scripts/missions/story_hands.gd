extends RefCounted
## What a player does with their hands for longer than a press: turn the loop of the radio man until
## the voice is at its loudest, and work the shutter of the signal lamp. stories.gd owns one.

const Plan := preload("res://scripts/missions/story_plan.gd")
const Held := preload("res://scripts/coop/held_infected.gd")
const Box := preload("res://scripts/audio/sound_box.gd")

const NEAR_ENOUGH := deg_to_rad(5.0)  # Of the voice, for a line that can be drawn.
const HEARD := deg_to_rad(75.0)  # From here on there is nothing but noise.
const LEAVES := 2.6  # Metres from the loop.
const LONG := 0.38  # Seconds that a long flash is held at least.
const SETTLES := 0.35

var stories: Node3D
var turning := -1  # The leg of the loop that is being turned.
var lamp := -1  # The leg of the lamp whose shutter is held open.

var _held := 0.0
var _since := 0.0


func begin(leg: int) -> void:
	_since = 0.0
	if Plan.step_of(leg)["do"] == Plan.Do.BEARING:
		turning = leg
		WorldSfx.play_made(Box.take("latch"), stories.props[leg].global_position, -10.0, 14.0, 4.0)
	else:
		lamp = leg
		_held = 0.0
		_shutter(true)


func stop() -> void:
	if turning >= 0:
		turning = -1
		stories.voice.off_air()
		stories.prompt.offer("", "")
	if lamp >= 0:
		_shutter(false)
		lamp = -1


func tick(delta: float) -> void:
	_since += delta
	var leg := maxi(turning, lamp)
	if leg < 0:
		return
	var player: CharacterBody3D = stories.player
	var here := stories.zone.to_local(player.global_position) as Vector3
	if not stories.props.has(leg) or Held.flat(here, Plan.at_of(leg).origin) > LEAVES or player.dying or player.in_match or player.overlay_locked or Boot.map_open:
		stop()
		return
	if turning >= 0:
		stories.props[leg].turn_loop(look_yaw())
		stories.voice.tune(Plan.step_of(leg)["hears"], clear_at(off(leg)))
		return
	_held += delta
	if not Input.is_action_pressed("interact"):
		_shutter(false)
		lamp = -1
		stories._ask_wait = 0.12
		stories._report(leg, 1 if _held >= LONG else 0)


## The key while the loop is in the player's hands. True if it did something.
func offer(key: String, pressed: bool) -> void:
	var leg := turning
	var clear := clear_at(off(leg))
	var ready := off(leg) <= NEAR_ENOUGH
	stories.prompt.offer(key, "Draw the line" if ready else "Turn until the voice is loudest", stories.TINT, "Bearing %03d°" % degrees())
	stories.prompt.progress(clear)
	if not pressed or _since < SETTLES:
		return
	if not ready:
		stories.prompt.toast("Not there yet. It gets louder one way or the other", stories.WARN)
		return
	stop()
	WorldSfx.play_made(Box.take("click"), stories.props[leg].global_position, -6.0, 14.0, 4.0)
	stories._report(leg, 0)


## The way the player looks, over the ground of the zone.
func look_yaw() -> float:
	var ahead: Vector3 = -stories.player.get_viewport().get_camera_3d().global_basis.z
	return atan2(-ahead.x, -ahead.z)


func degrees() -> int:
	return posmod(roundi(-rad_to_deg(look_yaw())), 360)


## How far the loop is off the voice.
func off(leg: int) -> float:
	return absf(angle_difference(look_yaw(), yaw_to(leg)))


static func yaw_to(leg: int) -> float:
	var way := Plan.frame_of(Plan.step_of(leg)["toward"]).origin - Plan.at_of(leg).origin
	return atan2(-way.x, -way.z)


## How clear the voice is, from 0 to 1. It climbs steeply at the end, so that the last few degrees can be heard.
static func clear_at(gap: float) -> float:
	return pow(clampf(1.0 - gap / HEARD, 0.0, 1.0), 2.4)


func _shutter(open: bool) -> void:
	if stories.props.has(lamp):
		stories.props[lamp].flash(open)
		WorldSfx.play_made(Box.take("latch"), stories.props[lamp].global_position, -6.0, 30.0, 6.0)

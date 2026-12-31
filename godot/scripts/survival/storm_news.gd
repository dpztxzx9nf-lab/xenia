extends Node
## Warns of a blizzard while there is still time to find a roof, and says when it has blown over.
## Whether a storm will be one follows from how cold it is where the player is.

const News := preload("res://scripts/world_gen/world_news.gd")
const AHEAD := 240.0
const LATE := 30.0  # Too close for a warning. By then it can be seen.
const LOOK_EVERY := 2.0

var zone: Node3D
var player: Node3D

var _wait := 10.0
var _warned := false
var _inside := false


func setup(ground: Node3D, who: Node3D) -> void:
	zone = ground
	player = who


func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0 or zone == null or player == null or zone.get("atmosphere") == null:
		return
	_wait = LOOK_EVERY
	var sky: WorldAtmosphere = zone.atmosphere
	var now := sky.climate.blizzard_intensity
	if _inside:
		if now < 0.25:
			_inside = false
			_warned = false
			News.over(&"blizzard", "The blizzard is over", "You can see where you are going again")
		return
	if now > 0.5:
		_inside = true
		News.over(&"blizzard", "Blizzard", "Get under a roof and stay by a fire")
		return
	var left := WorldWeather.storm_in(sky._spell_seconds)
	if left <= 0.0 or left > AHEAD:
		_warned = false
	elif not _warned and left > LATE and not sky.climate.forced and will_snow(sky, left):
		_warned = true
		News.over(&"blizzard", "Blizzard coming", "%d minutes away. Find a roof and wood for a fire" % maxi(1, roundi(left / 60.0)) if left >= 90.0 else "A minute away. Find a roof and a fire")


## Whether the storm that is so many seconds away will find it freezing where the player is.
func will_snow(sky: WorldAtmosphere, ahead: float) -> bool:
	var spot := zone.to_local(player.global_position)
	var land := Climate.place(spot.x, spot.z)
	if land.is_empty():
		return false
	var hour := fposmod(sky.time_of_day + (ahead + 60.0) / sky.day_length_seconds * 24.0, 24.0)
	return Climate.frost_from(Climate.reckon(land["land"], land["tall"], hour, Climate.shares(), 1.0, 1.0)) > 0.6

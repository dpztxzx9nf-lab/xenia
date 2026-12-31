extends RefCounted
## Hands the season to the shaders of the land: see surfaces/season.gdshaderinc. The ground works out
## its own snow at every place. Trees, roofs and roads only know how much lies where the player is,
## which nobody can tell from the far side of a valley.

const LOOK_EVERY := 0.5
const EASE := 5.0

var _snow := -1.0
var _wait := 0.0


## `shade` is 1 deep under the ground, where none of it falls.
func tick(delta: float, x: float, z: float, shade: float) -> void:
	_wait -= delta
	if _wait > 0.0 and delta > 0.0:
		return
	var since := LOOK_EVERY - _wait
	_wait = LOOK_EVERY
	var target := Climate.snow_at(x, z)
	_snow = target if _snow < 0.0 or delta <= 0.0 else lerpf(_snow, target, 1.0 - exp(-since / EASE))
	var now := Climate.shares()
	RenderingServer.global_shader_parameter_set(&"season_here", Vector4(_snow if shade < 0.5 else 0.0, now.z, now.w, now.y))
	RenderingServer.global_shader_parameter_set(&"season_land", Climate.land_means(now) - Vector4.ONE * Climate.fresh_snow())


static func clear() -> void:
	RenderingServer.global_shader_parameter_set(&"season_here", Vector4.ZERO)
	RenderingServer.global_shader_parameter_set(&"season_land", Vector4.ONE * 20.0)

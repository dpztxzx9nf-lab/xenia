extends RefCounted
## What the air does to a body: how cold or how hot somebody is, and what that costs them. Where
## they stand has a temperature it *feels* like, from the air, the wind, wet clothes, a roof, a fire
## and what they wear, and the body drifts towards what that would make of it. So a chilly day only
## ever makes somebody a little cold, and hard frost goes on until there is a fire.
##
## It makes slower, clumsier and easier to hurt, and thirstier in the heat. It never kills by itself.
## Every number that sets the pace is here. survival_kit.gd says what is around and applies it.

const COLD_FROM := 5.0  # What it feels like when the cold begins to tell, in degrees Celsius,
const COLD_FULL := -30.0  # and when nobody could be colder.
const HOT_FROM := 29.0
const HOT_FULL := 45.0

const WIND_BITES := 0.6  # Degrees for each metre a second, in air under WIND_UNDER.
const WIND_UNDER := 12.0
const SOAKED := 12.0  # Degrees off for wet clothes, welcome in the heat.
const IN_WATER := 8.0
const RUNNING := 4.0
const FIRE := 28.0
const ROOF_KEEPS := 16.0  # A house drifts towards this, summer and winter.
const ROOF_SHARE := 0.55
const LINING := 6.0  # For each piece of fur, and only against the cold. So is all that follows.
const HOT_DRINK := 9.0
const HOT_MEAL := 5.0
const DOGS := 8.0
const COMFORT := 14.0  # What keeps the cold out stops helping here, so nobody sweats from it.

## Seconds for most of a change to arrive.
const COOLS := 130.0
const COOLS_WET := 45.0
const WARMS := 40.0
const WARMS_IN := 18.0
const WARMS_FIRE := 7.0
const HEATS := 100.0
const REFRESHES := 25.0
const SOAKS := 70.0  # A downpour, to wet through.
const DRIES := 110.0
const DRIES_IN := 50.0
const DRIES_FIRE := 12.0

const FELT_FROM := 0.12  # Under this it shows nowhere and costs nothing.
const COLD_PACE := 0.78  # All of these are for the very coldest and the very hottest.
const COLD_JUMP := 0.88
const COLD_HANDS := 1.4
const COLD_SWAY := 0.55
const COLD_BREATH := 0.55
const COLD_FRAIL := 0.45  # So much more is lost with every wound.
const COLD_HUNGER := 1.6
const HOT_RUN := 0.90
const HOT_BREATH := 0.65
const HOT_THIRST := 3.5  # Water goes this many times as fast.

const COLD_WORDS: Array[String] = ["Chilly", "Cold", "Freezing"]
const HOT_WORDS: Array[String] = ["Warm", "Hot", "Overheating"]
const STEPS: Array[float] = [0.18, 0.36, 0.66]


## Where somebody is. Whatever is not filled in does nothing.
class Around:
	var air := 14.0
	var wind := 0.0
	var rain := 0.0
	var water := 0.0  # 1 when swimming.
	var roof := false
	var room := NAN  # The temperature of a place that has its own: heated, underground, or a cab.
	var fire := 0.0
	var running := false
	var lining := 0
	var dogs := 0.0
	var hot_drink := false
	var hot_meal := false


var chill := 0.0
var heat := 0.0
var soak := 0.0


static func feels(around: Around, wet: float) -> float:
	var made := around.air
	if not is_nan(around.room):
		made = around.room
	elif around.roof:
		made = lerpf(made, ROOF_KEEPS, ROOF_SHARE)
	else:
		made -= around.wind * WIND_BITES * clampf((WIND_UNDER - made) / WIND_UNDER, 0.0, 1.0)
	made -= wet * SOAKED + around.water * IN_WATER
	made += FIRE * around.fire + (RUNNING if around.running else 0.0)
	var kept := around.lining * LINING + around.dogs * DOGS
	kept += (HOT_DRINK if around.hot_drink else 0.0) + (HOT_MEAL if around.hot_meal else 0.0)
	return made + minf(kept, maxf(COMFORT - made, 0.0))


static func chill_in(felt: float) -> float:
	return clampf(inverse_lerp(COLD_FROM, COLD_FULL, felt), 0.0, 1.0)


static func heat_in(felt: float) -> float:
	return clampf(inverse_lerp(HOT_FROM, HOT_FULL, felt), 0.0, 1.0)


## `most` holds the cold back for somebody who has only just begun.
func tick(delta: float, around: Around, most := 1.0) -> void:
	var inside := around.roof or not is_nan(around.room)
	if around.water > 0.0:
		soak = move_toward(soak, 1.0, delta * 0.6)
	elif around.rain > 0.05 and not inside:
		soak = move_toward(soak, 1.0, delta * around.rain / SOAKS)
	else:
		soak = _drift(soak, 0.0, delta, DRIES_FIRE if around.fire > 0.3 else DRIES_IN if inside or around.air > HOT_FROM else DRIES)
	var felt := feels(around, soak)
	var cold := minf(chill_in(felt), most)
	if cold > chill:
		chill = _drift(chill, cold, delta, lerpf(COOLS, COOLS_WET, maxf(soak, around.water)))
	else:
		chill = _drift(chill, cold, delta, WARMS_FIRE if around.fire > 0.3 else WARMS_IN if inside else WARMS)
	var hot := heat_in(felt)
	heat = _drift(heat, hot, delta, HEATS if hot > heat else REFRESHES)


static func _drift(from: float, to: float, delta: float, seconds: float) -> float:
	var made := lerpf(from, to, 1.0 - exp(-delta / seconds))
	return to if absf(made - to) < 0.002 else made


# What it costs

func cold_felt() -> float:
	return smoothstep(FELT_FROM, 1.0, chill)


func heat_felt() -> float:
	return smoothstep(FELT_FROM, 1.0, heat)


func pace(sprinting: bool) -> float:
	return lerpf(1.0, COLD_PACE, cold_felt()) * (lerpf(1.0, HOT_RUN, heat_felt()) if sprinting else 1.0)


func jump() -> float:
	return lerpf(1.0, COLD_JUMP, cold_felt())


func hands() -> float:
	return lerpf(1.0, COLD_HANDS, cold_felt())


func sway() -> float:
	return 1.0 + COLD_SWAY * cold_felt()


func breath() -> float:
	return lerpf(1.0, COLD_BREATH, cold_felt()) * lerpf(1.0, HOT_BREATH, heat_felt())


func frail() -> float:
	return COLD_FRAIL * cold_felt()


func hunger() -> float:
	return lerpf(1.0, COLD_HUNGER, chill)


func thirst() -> float:
	return lerpf(1.0, HOT_THIRST, heat)


## "" while it is nothing to speak of.
func words() -> String:
	var strong := maxf(chill, heat)
	if strong < STEPS[0]:
		return "Soaked" if soak > 0.6 else ""
	var step := 2 if strong >= STEPS[2] else 1 if strong >= STEPS[1] else 0
	return (COLD_WORDS if chill >= heat else HOT_WORDS)[step]

class_name WorldGrade
extends RefCounted
## The one picture grade every gameplay world shares: AgX tone mapping and a little glow.
##
## AgX alone turns the flat, saturated colours pale. The low white point and the added
## saturation bring them back, while anything brighter than white still rolls off softly.
## Glow also keeps the picture in high range up to the tone mapper. Without it, colour
## adjustments cut everything off at 1 and whites turn grey, so the two are switched together.

const EXPOSURE := 1.22
const WHITE := 2.0
const CONTRAST := 1.25
const SATURATION := 1.2
## The open world's bright sky and grass need more. By moonlight the blues are rich enough,
## while a little extra contrast keeps distant silhouettes readable against the sky.
const DAY_SATURATION := 1.26
## With the sun near the horizon, before the daylight colours of the land come in.
const LOW_SUN_SATURATION := 1.35
const NIGHT_SATURATION := 1.16
const NIGHT_EXPOSURE := 1.14
const NIGHT_CONTRAST := 1.32

## Only what is brighter than a sunlit white wall glows.
const GLOW_FROM := 1.15
const GLOW_INTENSITY := 0.6
const GLOW_STRENGTH := 0.95

## How far lamps, lenses and flames are lifted over white, in the picker's (sRGB) scale.
const HOT := 1.6


static func apply(air: Environment, exposure := EXPOSURE, saturation := SATURATION) -> void:
	air.tonemap_mode = Environment.TONE_MAPPER_AGX
	air.tonemap_exposure = exposure
	air.tonemap_white = WHITE
	air.tonemap_agx_white = WHITE
	air.tonemap_agx_contrast = CONTRAST
	air.adjustment_enabled = true
	air.adjustment_saturation = saturation
	air.glow_enabled = true
	air.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	air.glow_hdr_threshold = GLOW_FROM
	air.glow_intensity = GLOW_INTENSITY
	air.glow_strength = GLOW_STRENGTH
	air.glow_bloom = 0.0


## The same colour, bright enough to glow.
static func hot(color: Color, by := HOT) -> Color:
	return Color(color.r * by, color.g * by, color.b * by, color.a)

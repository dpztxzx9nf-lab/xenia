extends RefCounted
## The look of what is on the screen while someone plays, and of the backpack: Inter, white words
## with a soft shadow, and dark glass where a plate is needed at all. Amber is for a goal or a key
## to press, red for danger, and nothing else is coloured without a reason.
##
## Menus take their plates and colours from ui_kit.gd. Both share the font.

const UiKit := preload("res://scripts/hud/ui_kit.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const Rarity := preload("res://scripts/world_gen/loot_rarity.gd")
const Beam := preload("res://scripts/world_gen/loot_beam.gd")

const INK := Color.WHITE
const SOFT := Color(1, 1, 1, 0.72)
const FAINT := Color(1, 1, 1, 0.26)
const GOLD := Color("FFC46B")
const RED := Color("FF6A58")
const BLUE := Color("9AD7F0")
const GREEN := Color("9BE096")
const DARK := Color("17121C")  # On a light key or the chosen part of a wheel.
const SHADE := Color(0, 0, 0, 0.5)
const PANE := Color(0.11, 0.102, 0.133, 0.62)
const SHEET := Color(0.11, 0.102, 0.133, 0.74)
const CELL := Color(1, 1, 1, 0.07)
const CELL_EMPTY := Color(1, 1, 1, 0.035)
const CELL_ON := Color(1, 1, 1, 0.2)
const ICONS := "res://assets/icons/hud/"
const PICTURES := "res://assets/icons/items/"

static var _fonts: Dictionary[int, Font] = {}
static var _boxes: Dictionary[int, StyleBoxFlat] = {}
static var _pictures: Dictionary[String, Texture2D] = {}
static var _disc: Texture2D
static var _white: ShaderMaterial
static var _frost: Shader


static func font(weight := 600) -> Font:
	return UiKit.font(weight)


## Rounded, in one colour. The same few are used again for every shape that is drawn.
static func pane(tint := PANE, corner := 22, pad := Vector2(18, 10)) -> StyleBoxFlat:
	return UiKit.box(tint, Color.TRANSPARENT, 0, corner, pad)


static func fill(on: CanvasItem, area: Rect2, tint: Color, corner := -1.0) -> void:
	var round_by := roundi(minf(area.size.x, area.size.y) * 0.5 if corner < 0.0 else corner)
	var box: StyleBoxFlat = _boxes.get(round_by)
	if box == null:
		box = StyleBoxFlat.new()
		box.set_corner_radius_all(round_by)
		box.anti_aliasing_size = 0.7
		_boxes[round_by] = box
	box.bg_color = tint
	on.draw_style_box(box, area)


static func icon(id: String) -> Texture2D:
	return _load(ICONS + id + ".svg")


## The picture of a weapon or an item, or null when it has none.
static func picture(id: String) -> Texture2D:
	return _load(PICTURES + (AmmoTypes.look_of(id) if AmmoTypes.is_item(id) else id) + ".png")


static func _load(path: String) -> Texture2D:
	if not _pictures.has(path):
		_pictures[path] = load(path) if ResourceLoader.exists(path) else null
	return _pictures[path]


## Where a picture of any shape goes inside `room`, as large as it fits.
static func fitted(shown: Texture2D, room: Rect2, align := 0.5) -> Rect2:
	var size := shown.get_size()
	size *= minf(room.size.x / size.x, room.size.y / size.y)
	return Rect2(room.position + (room.size - size) * Vector2(align, 0.5), size)


static func wide(text: String, size: int, weight := 600) -> float:
	return font(weight).get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x


## Words that can be read over anything. `side` is 0 to start at the spot, 1 to end there, 0.5 to
## be centred on it.
static func write(on: CanvasItem, spot: Vector2, text: String, size: int, tint := INK, side := 0.0, weight := 600, shade := true) -> float:
	var face := font(weight)
	var across := face.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	spot = (spot - Vector2(across * side, 0)).round()
	if shade:
		var strong: bool = Settings.get_value("high_contrast")
		on.draw_string_outline(face, spot + Vector2(0, 1), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 8 if strong else 4, Color(0, 0, 0, (0.85 if strong else 0.42) * tint.a))
		on.draw_string(face, spot + Vector2(0, 1.5), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(0, 0, 0, 0.5 * tint.a))
	on.draw_string(face, spot, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, tint)
	return across


## The colour of a rarity across a rounded plate: clear at one side and full at the other, the way
## `toward` points.
static func shine(on: CanvasItem, area: Rect2, tint: Color, corner: float, toward := Vector2.DOWN, least := 0.12) -> void:
	var rim := PackedVector2Array()
	var inner := area.grow(-corner)
	for i in 4:
		var middle: Vector2 = inner.position + inner.size * [Vector2.ONE, Vector2.DOWN, Vector2.ZERO, Vector2.RIGHT][i]
		for k in 7:
			rim.append(middle + Vector2.from_angle(PI * 0.5 * (i + k / 6.0)) * corner)
	var colours := PackedColorArray()
	for spot in rim:
		var along := ((spot - area.get_center()) / area.size).dot(toward) + 0.5
		colours.append(Color(tint, tint.a * lerpf(least, 1.0, along)))
	on.draw_polygon(rim, colours)
	rim.append(rim[0])
	colours.append(colours[0])
	on.draw_polyline_colors(rim, colours, 1.0, true)


## A soft light with no edge, behind the picture of a weapon.
static func halo(on: CanvasItem, area: Rect2, tint: Color) -> void:
	if _disc == null:
		_disc = Beam.soft_disc()
	on.draw_texture_rect(_disc, area, false, tint)


## A key to press, and how wide it came out. `spot` is the middle of its left side.
static func key(on: CanvasItem, spot: Vector2, text: String, size := 15, fade := 1.0) -> float:
	var across := key_wide(text, size)
	var tall := size + 7.0
	fill(on, Rect2(spot.x, spot.y - tall * 0.5, across, tall), Color(1, 1, 1, 0.94 * fade), 6.0)
	write(on, Vector2(spot.x + across * 0.5, spot.y + size * 0.36), text, size, Color(DARK, fade), 0.5, 700, false)
	return across


static func key_wide(text: String, size := 15) -> float:
	return maxf(size + 7.0, wide(text, size, 700) + 11.0)


## A bar in parts with round ends.
static func bar(on: CanvasItem, area: Rect2, share: float, tint: Color, parts := 1, fade := 1.0) -> void:
	var gap := 3.5
	var part := (area.size.x - gap * (parts - 1)) / parts
	for i in parts:
		var spot := Rect2(area.position.x + i * (part + gap), area.position.y, part, area.size.y)
		fill(on, spot.grow(1.5), Color(0, 0, 0, 0.42 * fade))
		fill(on, spot, Color(1, 1, 1, 0.26 * fade))
		var filled := clampf(share * parts - i, 0.0, 1.0)
		if filled > 0.0:
			spot.size.x = maxf(part * filled, area.size.y)
			fill(on, spot, Color(tint, tint.a * fade))


## Words in a tree of controls, in the same white with the same soft shadow.
static func soften(label: Label) -> void:
	label.add_theme_color_override("font_shadow_color", SHADE)
	label.add_theme_constant_override("shadow_offset_x", 0)
	label.add_theme_constant_override("shadow_offset_y", 1)
	label.add_theme_constant_override("shadow_outline_size", 3)


## Draws every picture of a control as a plain shape in the colour it is drawn with.
static func silhouette() -> ShaderMaterial:
	if _white == null:
		var code := Shader.new()
		code.code = "shader_type canvas_item;\nvarying vec4 tint;\nvoid vertex() { tint = COLOR; }\nvoid fragment() { COLOR = vec4(tint.rgb, texture(TEXTURE, UV).a * tint.a); }"
		_white = ShaderMaterial.new()
		_white.shader = code
	return _white


## Frosted glass with round corners, for a plate that is up while the play waits. It reads the
## screen back, so nothing that stays on the screen during play uses it.
static func frost(tint := SHEET, corner := 30.0) -> ShaderMaterial:
	if _frost == null:
		_frost = Shader.new()
		_frost.code = """shader_type canvas_item;
uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform vec4 tint : source_color;
uniform vec2 size = vec2(100.0);
uniform float corner = 30.0;
uniform float blur = 4.6;
void fragment() {
	vec2 step_by = SCREEN_PIXEL_SIZE * exp2(blur) * 0.75;
	vec3 seen = textureLod(screen, SCREEN_UV, blur).rgb * 2.0;
	for (int i = 0; i < 8; i++) {
		float turn = float(i) * 0.785398;
		seen += textureLod(screen, SCREEN_UV + vec2(cos(turn), sin(turn)) * step_by, blur).rgb;
	}
	seen *= 0.1;
	seen = mix(vec3(dot(seen, vec3(0.299, 0.587, 0.114))), seen, 1.5);
	vec2 away = abs(UV * size - size * 0.5) - size * 0.5 + corner;
	float edge = length(max(away, 0.0)) + min(max(away.x, away.y), 0.0) - corner;
	COLOR = vec4(mix(seen, tint.rgb, tint.a), clamp(0.5 - edge, 0.0, 1.0) * COLOR.a);
}"""
	var made := ShaderMaterial.new()
	made.shader = _frost
	made.set_shader_parameter("tint", tint)
	made.set_shader_parameter("corner", corner)
	return made


# Words

const SHORT: Array[String] = ["C4", "ACOG", "POI", "XP", "NPC", "ATM", "LMG", "RPG", "SCAR", "UZI", "MPX", "SVCH", "MAC", "AK", "CAL", "BMX", "ATV", "OK", "AM", "PM", "TV", "ID", "VIP", "LB", "RB", "LT", "RT"]
static var _calmed: Dictionary[String, String] = {}


## Words that were written in capitals, as anyone would write them: the first letter of a line and
## the names of places stay large. What has small letters of its own is left alone, word by word.
static func calm(said: String) -> String:
	if said == said.to_lower():
		return said
	if _calmed.has(said):
		return _calmed[said]
	var words := said.split(" ")
	var first := true
	for i in words.size():
		var word := words[i]
		if word == "" or word == "·":
			first = first or word == "·"
			continue
		var bare := word.trim_prefix("[").trim_suffix("]").trim_suffix(".").trim_suffix(",").trim_suffix(":")
		if bare.length() > 1 and bare == bare.to_upper() and bare != bare.to_lower() and bare not in SHORT and not _has_digit(bare) and not word.begins_with("["):
			word = word.to_lower()
			words[i] = word.substr(0, 1).to_upper() + word.substr(1) if first else word
		elif bare == "A" and not first:
			words[i] = word.to_lower()
		first = word.ends_with(".") or word.ends_with(":")
	var done := " ".join(words)
	for place: Dictionary in Places.PLACES.values():
		done = done.replacen(String(place["name"]), String(place["name"]))
	for place: String in ["Main Town", "Vault Hub", "Rocky Mountain Pass", "Red Mesa", "Coastal Harbor", "Kelp Bay", "Timber Ridge", "Base Core", "Black Market Station", "Desert Eagle", "Mossberg", "Glock", "Rattler"]:
		done = done.replacen(place, place)
	if _calmed.size() > 300:
		_calmed.clear()  # Lines that count something are new every second.
	_calmed[said] = done
	return done


static func _has_digit(word: String) -> bool:
	for i in word.length():
		if word.unicode_at(i) >= 48 and word.unicode_at(i) <= 57:
			return true
	return false


## A line with its keys drawn as keys: "Hold on   [M] map". Returns how wide it is. Without `on`
## it is only measured.
static func line(on: CanvasItem, spot: Vector2, said: String, size: int, tint: Color, weight := 600, shade := false) -> float:
	var x := spot.x
	var rest := said
	while rest != "":
		var from := rest.find("[")
		var to := rest.find("]", from) if from >= 0 else -1
		var is_key := from >= 0 and to > from + 1 and to - from < 14
		var words := rest.substr(0, from) if is_key else rest
		if words.strip_edges() != "":
			if x > spot.x and not words.begins_with("  "):
				words = " " + words.strip_edges(true, false)
			if on:
				write(on, Vector2(x, spot.y), words, size, tint, 0.0, weight, shade)
			x += wide(words, size, weight)
		elif words != "" and x > spot.x:
			x += 12.0
		if not is_key:
			break
		var cap := rest.substr(from + 1, to - from - 1)
		if on:
			key(on, Vector2(x, spot.y - size * 0.36), cap, size - 2, tint.a)
		x += key_wide(cap, size - 2) + 2.0
		rest = rest.substr(to + 1)
	return x - spot.x


# What a weapon is like next to another

## What one pull of the trigger or one swing does, with what its rarity adds.
static func punch(kind: String, rarity := 0) -> float:
	var spec: Dictionary = Weapons.spec(kind)
	return float(spec.get("damage", 0.0)) * float(spec.get("pellets", 1)) * Rarity.damage_scale(rarity)


## "Rattler" for the RATTLER of the weapon list. What is short enough to be a name in capitals stays.
static func title(kind: String) -> String:
	var said := String(Weapons.spec(kind).get("label", kind))
	var words := said.split(" ")
	for i in words.size():
		if words[i].length() > 4 and not _has_digit(words[i]) or words[i] in ["BAT", "AXE", "BOLT", "CAMP", "FIRE", "IRON", "CLUB", "NAIL", "PIPE"]:
			words[i] = words[i].substr(0, 1) + words[i].substr(1).to_lower()
	return " ".join(words)


## One line on how a weapon does against the one in hand: [1 better, 0 neither, -1 worse, words].
static func verdict(kind: String, rarity: int, held: String, held_rarity: int) -> Array:
	if held == "" or Weapons.is_melee(held) != Weapons.is_melee(kind):
		return [0, ""]
	var name_of := title(held)
	if kind == held:
		return [signi(rarity - held_rarity), "Better than the one you have" if rarity > held_rarity else ("Same as the one you have" if rarity == held_rarity else "Worse than the one you have")]
	var hit := punch(kind, rarity) / maxf(punch(held, held_rarity), 0.001)
	var whole := hit * Weapons.cycle_time(held) / Weapons.cycle_time(kind)
	if whole > 1.07 and hit > 0.93:
		return [1, "Stronger than your " + name_of]
	if whole < 0.93 and hit < 1.07:
		return [-1, "Weaker than your " + name_of]
	if hit > 1.07:
		return [0, "Hits harder than your %s, but slower" % name_of]
	if hit < 0.93:
		return [0, "Faster than your %s, but softer" % name_of]
	return [0, "About as strong as your " + name_of]


## The same in two lines, what is better and what is worse: rows of [better, words].
static func compared(kind: String, rarity: int, held: String, held_rarity: int) -> Array[Array]:
	var rows: Array[Array] = []
	if held == "" or held == kind or Weapons.is_melee(held) != Weapons.is_melee(kind):
		var one := verdict(kind, rarity, held, held_rarity)
		if one[0] != 0:
			rows.append([one[0] > 0, one[1]])
		return rows
	var good := PackedStringArray()
	var bad := PackedStringArray()
	var gun: Dictionary = Weapons.spec(kind)
	var other: Dictionary = Weapons.spec(held)
	for part: Array in [
		[punch(kind, rarity) / maxf(punch(held, held_rarity), 0.001), "hits harder", "hits softer"],
		[Weapons.cycle_time(held) / Weapons.cycle_time(kind), "swings faster" if Weapons.is_melee(kind) else "fires faster", "swings slower" if Weapons.is_melee(kind) else "fires slower"],
		[float(Rarity.mag_size(int(gun["mag"]), rarity)) / maxf(Rarity.mag_size(int(other["mag"]), held_rarity), 1.0) if not Weapons.is_melee(kind) else 1.0, "bigger magazine", "smaller magazine"],
	]:
		if part[0] > 1.07:
			good.append(part[1])
		elif part[0] < 0.93:
			bad.append(part[2])
	for list: PackedStringArray in [good, bad]:
		if not list.is_empty():
			var words := ", ".join(list)
			rows.append([list == good, words.substr(0, 1).to_upper() + words.substr(1)])
	return rows

extends RefCounted
## How the crosshair looks, in one place: the player's choices, the ready-made ones, the code that
## shares one, and the drawing itself. The game and the settings preview draw with the same lines.
##
## A style is a Dictionary with the keys of KEYS. Lengths are in pixels of the 1600 by 900 HUD.

const COLORS := {
	"White": Color.WHITE, "Cyan": Color("65F3FF"), "Green": Color("9CFA63"), "Amber": Color("FFD060"),
	"Red": Color("FF5348"), "Magenta": Color("FF84DA"),
}
const SHAPES := ["Cross", "T", "Circle", "Dot"]
const MOTIONS := ["Full", "Subtle", "Still"]
## Style key -> the setting that keeps it.
const KEYS := {
	"shape": "reticle_shape", "color": "reticle_color", "size": "reticle_size", "length": "reticle_length",
	"thickness": "reticle_thickness", "gap": "reticle_gap", "dot": "reticle_dot", "outline": "reticle_outline",
	"opacity": "reticle_opacity", "motion": "reticle_motion",
}
## They leave the color and the size as the player has them.
const PRESETS := {
	"Minimal": {"shape": "Cross", "length": 4.0, "thickness": 1.5, "gap": 0.0, "dot": 2.0, "outline": true, "opacity": 0.9, "motion": "Full"},
	"Dot": {"shape": "Dot", "length": 4.0, "thickness": 1.5, "gap": 0.0, "dot": 3.0, "outline": true, "opacity": 1.0, "motion": "Full"},
	"Classic": {"shape": "Cross", "length": 8.0, "thickness": 2.0, "gap": 0.0, "dot": 2.0, "outline": true, "opacity": 1.0, "motion": "Full"},
	"Open": {"shape": "Cross", "length": 6.0, "thickness": 2.0, "gap": 3.0, "dot": 0.0, "outline": true, "opacity": 1.0, "motion": "Full"},
	"T": {"shape": "T", "length": 6.0, "thickness": 2.0, "gap": 0.0, "dot": 2.0, "outline": true, "opacity": 1.0, "motion": "Full"},
	"Circle": {"shape": "Circle", "length": 4.0, "thickness": 1.5, "gap": 3.0, "dot": 2.0, "outline": true, "opacity": 0.9, "motion": "Full"},
}
const MARK := "XH1"
const MOTION_SHARE := {"Full": 1.0, "Subtle": 0.4, "Still": 0.0}
const STILL_GAP := 4.0  # What "Still" opens to, whatever the gun does.
const LEAST_GAP := 3.0
const EDGE := Color(0.02, 0.03, 0.05, 0.6)


static func current() -> Dictionary:
	var style := {}
	for key: String in KEYS:
		style[key] = Settings.get_value(KEYS[key])
	return style


static func of(values: Dictionary) -> Dictionary:
	var style := {}
	for key: String in KEYS:
		style[key] = values[KEYS[key]]
	return style


## One of COLORS by name, or "#RRGGBB".
static func is_color(value: Variant) -> bool:
	return value is String and (COLORS.has(value) or value.length() == 7 and value.begins_with("#") and value.substr(1).is_valid_hex_number() and not "-" in value and not "+" in value)


static func color_of(value: String) -> Color:
	return COLORS.get(value, Color(value) if is_color(value) else Color.WHITE)


## The ready-made style this one is, or "".
static func preset_of(style: Dictionary) -> String:
	for named: String in PRESETS:
		var plan: Dictionary = PRESETS[named]
		if plan.keys().all(func(key: String) -> bool: return is_equal_approx(style[key], plan[key]) if plan[key] is float else style[key] == plan[key]):
			return named
	return ""


## Short enough to paste in a chat: XH1-CR-FFFFFF-100-4-1.5-0-2-1-90-FU
static func code_of(style: Dictionary) -> String:
	return "-".join(PackedStringArray([MARK, String(style["shape"]).left(2).to_upper(), color_of(style["color"]).to_html(false).to_upper(),
			str(roundi(float(style["size"]) * 100.0)), _short(style["length"]), _short(style["thickness"]), _short(style["gap"]), _short(style["dot"]),
			str(int(style["outline"])), str(roundi(float(style["opacity"]) * 100.0)), String(style["motion"]).left(2).to_upper()]))


static func _short(value: Variant) -> String:
	return String.num(float(value), 1).trim_suffix(".0")


## The style a code stands for, or nothing if it is not one. Numbers out of range are brought back in by Settings.
static func from_code(text: String) -> Dictionary:
	var parts := text.strip_edges().to_upper().split("-")
	if text.length() > 80 or parts.size() != 11 or parts[0] != MARK:
		return {}
	var shape := {"CR": "Cross", "T": "T", "CI": "Circle", "DO": "Dot"}.get(parts[1], "") as String
	var motion := {"FU": "Full", "SU": "Subtle", "ST": "Still"}.get(parts[10], "") as String
	if shape == "" or motion == "" or not is_color("#" + parts[2]) or parts[8] not in ["0", "1"]:
		return {}
	for i: int in [3, 4, 5, 6, 7, 9]:
		if not parts[i].is_valid_float():
			return {}
	var color := "#" + parts[2]
	for named: String in COLORS:
		if (COLORS[named] as Color).to_html(false).to_upper() == parts[2]:
			color = named
	return {"shape": shape, "color": color, "size": parts[3].to_float() / 100.0, "length": parts[4].to_float(), "thickness": parts[5].to_float(),
			"gap": parts[6].to_float(), "dot": parts[7].to_float(), "outline": parts[8] == "1", "opacity": parts[9].to_float() / 100.0, "motion": motion}


## Pixels from the middle to the lines. `spread` is where rounds can land and is never understated,
## unless the player asked for a crosshair that stays still. `bloom` is what moving and firing add.
static func gap_of(style: Dictionary, spread: float, bloom: float) -> float:
	var share: float = MOTION_SHARE[style["motion"]]
	return (STILL_GAP if share == 0.0 else maxf(spread, LEAST_GAP) + bloom * share) + float(style["gap"])


## Draws it around `center`. `gap` is as gap_of() gives it. `lines` off leaves the dot alone, for
## bare hands and blades.
static func paint(on: CanvasItem, center: Vector2, style: Dictionary, gap: float, alpha := 1.0, lines := true) -> void:
	var seen: float = alpha * float(style["opacity"])
	if seen <= 0.004:
		return
	var ink := Color(color_of(style["color"]), seen)
	var edge := Color(EDGE, EDGE.a * seen)
	var size: float = style["size"]
	# Whole pixels of the real screen, so that a thin line is never a grey smear.
	var dense := maxf(0.1, on.get_viewport().get_screen_transform().get_scale().x * on.get_global_transform().get_scale().x)
	var wide := maxf(1.0, roundf(float(style["thickness"]) * size * dense))
	var long := maxf(1.0, roundf(float(style["length"]) * size * dense))
	var open := roundf(gap * dense)
	var middle := (center * dense).round() + Vector2.ONE * (0.5 if int(wide) % 2 == 1 else 0.0)
	var rim := maxf(1.0, roundf(dense)) if style["outline"] else 0.0
	var dot := roundf(float(style["dot"]) * size * dense)
	var shape: String = style["shape"]
	if shape == "Dot" or not lines:
		dot = maxf(dot, roundf(2.0 * size * dense))
		lines = false
	on.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE / dense)
	if lines and shape == "Circle":
		if rim > 0.0:
			on.draw_arc(middle, open, 0.0, TAU, 48, edge, wide + rim * 2.0, true)
		on.draw_arc(middle, open, 0.0, TAU, 48, ink, wide, true)
	elif lines:
		var half := wide * 0.5
		var near := open + (0.5 if int(wide) % 2 == 1 else 0.0)
		var arms: Array[Rect2] = [Rect2(near, -half, long, wide), Rect2(-near - long, -half, long, wide), Rect2(-half, near, wide, long)]
		if shape != "T":
			arms.append(Rect2(-half, -near - long, wide, long))
		if rim > 0.0:
			for arm in arms:
				on.draw_rect(Rect2(middle + arm.position, arm.size).grow(rim), edge)
		for arm in arms:
			on.draw_rect(Rect2(middle + arm.position, arm.size), ink)
	if dot > 0.0:
		if dot <= 3.0:
			# A disc this small would be a blur.
			var box := Rect2((middle - Vector2.ONE * dot * 0.5).round(), Vector2.ONE * dot)
			if rim > 0.0:
				on.draw_rect(box.grow(rim), edge)
			on.draw_rect(box, ink)
		else:
			if rim > 0.0:
				on.draw_circle(middle, dot * 0.5 + rim, edge, true, -1.0, true)
			on.draw_circle(middle, dot * 0.5, ink, true, -1.0, true)
	on.draw_set_transform(Vector2.ZERO)

extends CanvasLayer
## What the player carries, top right: hardware, and scrap beside it. Under that, at a bank or at home,
## what is stored within reach. Scrap turns gold when no more of it fits. A gain or a loss shows for a moment next to it.

const Glass := preload("res://scripts/hud/glass.gd")
const Prefs := preload("res://scripts/hud_preferences.gd")
const Sheet := preload("res://scripts/hud/backpack_sheet.gd")

const AT := Vector2(-42, 34)
const NEWS_FOR := 2.4
const LOOK_EVERY := 0.25

var _world: Node
var _face := Control.new()
var _shown := Vector2i(-1, -1)
var _stored := Vector2i.ZERO
var _news := 0
var _news_left := 0.0
var _look_wait := 0.0
var _drawn := ""


func _init(world: Node) -> void:
	name = "MoneyCorner"
	layer = 8
	_world = world
	_face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_face.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_face.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_face.offset_left = AT.x
	_face.offset_right = AT.x
	_face.offset_top = AT.y
	_face.draw.connect(_draw_face)
	add_child(_face)


func _process(delta: float) -> void:
	visible = not Boot.map_open and _world.player.get("in_match") != true and not _pack_open()
	if not visible:
		return
	var wallet: Node = _world.trading
	var now := Vector2i(int(wallet.hardware), int(wallet.scrap))
	if now != _shown:
		if _shown.x >= 0 and now.x != _shown.x:
			_news = (_news if _news_left > 0.0 else 0) + now.x - _shown.x
			_news_left = NEWS_FOR
		_shown = now
	_news_left = maxf(0.0, _news_left - delta)
	_look_wait -= delta
	if _look_wait <= 0.0 and wallet.has_method("within_reach"):
		_look_wait = LOOK_EVERY
		_stored = wallet.within_reach() - now
	var state := "%s %s %d %.2f %.2f %s" % [_shown, _stored, _news, minf(_news_left, 0.5), Prefs.hud_scale(), Settings.get_value("high_contrast")]
	if state != _drawn:
		_drawn = state
		_face.scale = Vector2.ONE * Prefs.hud_scale()
		_face.queue_redraw()


func _pack_open() -> bool:
	var kit: Variant = get_parent().get("kit") if get_parent() else null
	return is_instance_valid(kit) and kit.is_open()


func _draw_face() -> void:
	var heavy: bool = _world.trading.scrap_full()
	var x := -Glass.write(_face, Vector2(0, 20), Sheet.grouped(_shown.y), 20, Glass.GOLD if heavy else Glass.SOFT, 1.0) - 22.0
	_face.draw_texture_rect(Glass.picture("nails"), Rect2(x + 1.0, 4.0, 19, 19), false, Color(0, 0, 0, 0.4))
	_face.draw_texture_rect(Glass.picture("nails"), Rect2(x, 3.0, 19, 19), false, Glass.GOLD if heavy else Glass.SOFT)
	x -= 14.0
	x -= Glass.write(_face, Vector2(x, 20), Sheet.grouped(_shown.x), 22, Glass.INK, 1.0, 700) + 24.0
	_face.draw_texture_rect(Glass.icon("hardware"), Rect2(x + 1.0, 3.0, 20, 20), false, Color(0, 0, 0, 0.4))
	_face.draw_texture_rect(Glass.icon("hardware"), Rect2(x, 2.0, 20, 20), false, Glass.INK)
	if _news_left > 0.0 and _news != 0:
		var tint := Glass.GREEN if _news > 0 else Glass.RED
		Glass.write(_face, Vector2(x - 14.0, 20), ("+" if _news > 0 else "−") + Sheet.grouped(absi(_news)), 20, Color(tint, minf(_news_left * 2.0, 1.0)), 1.0)
	if _stored != Vector2i.ZERO:
		Glass.write(_face, Vector2(0, 46), "%s hardware stored here" % Sheet.grouped(_stored.x), 16, Glass.SOFT, 1.0, 500)

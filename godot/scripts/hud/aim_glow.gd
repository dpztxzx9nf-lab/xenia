extends MeshInstance3D
## A soft light on the thing that the use key is for just now, so that it is plain which one is meant.
## It knows from aim_use.gd what that is. This is a box around the thing, and whatever surface
## lies in the box is a little brighter: so it fits a crate, a lever on a wall and a car alike, and the
## thing itself is left as it is. The floor that it stands on is not lit.

const Aim := preload("res://scripts/aim_use.gd")

const TINT := Color("FFE9C9")
const SMALL := 0.2  # How bright a hand-sized thing gets,
const LARGE := 0.07  # and a whole car.
const IN_TIME := 0.09
const OUT_TIME := 0.14
const ROOM := 0.03  # Metres around the thing, for what stands out of its box.
const LOOK := "
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, depth_test_disabled, cull_front, shadows_disabled, fog_disabled;

uniform sampler2D depths : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec3 tint : source_color;
uniform float power;
uniform vec3 size;

varying mat4 into;

void vertex() {
	into = inverse(MODEL_MATRIX);
}

void fragment() {
	float depth = textureLod(depths, SCREEN_UV, 0.0).x;
	vec4 seen = INV_PROJECTION_MATRIX * vec4(vec3(SCREEN_UV, depth) * 2.0 - 1.0, 1.0);
	seen.xyz /= seen.w;
	vec3 at = (into * (INV_VIEW_MATRIX * vec4(seen.xyz, 1.0))).xyz * size;
	vec3 left = size * 0.5 - abs(at);
	if (min(left.x, min(left.y, left.z)) < 0.0) {
		discard;
	}
	// A surface that is seen at a slant catches more of it, which keeps the shape.
	vec3 out_of = normalize(cross(dFdx(seen.xyz), dFdy(seen.xyz)));
	float slant = 1.0 - abs(dot(out_of, normalize(seen.xyz)));
	float edge = smoothstep(0.0, 0.03, min(left.x, left.z)) * smoothstep(0.03, 0.06, at.y + size.y * 0.5);
	ALBEDO = tint;
	ALPHA = power * edge * (0.75 + 0.6 * slant);
}
"

var _paint := ShaderMaterial.new()
var _part := 0.0  # How far it has come up.
var _full := 0.0
var _look: RefCounted
var _on: Node3D  # What it moves with, or null.
var _place := Transform3D.IDENTITY  # In the space of that.


func _init() -> void:
	name = "AimGlow"
	top_level = true
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh = BoxMesh.new()
	var shader := Shader.new()
	shader.code = LOOK
	_paint.shader = shader
	_paint.set_shader_parameter(&"tint", TINT)
	material_override = _paint
	visible = false


func _process(delta: float) -> void:
	var now := Aim.winner if Aim.winner and Aim.winner.lit else null
	if now != _look:
		_look = now
		if now:
			_take(now)
	_part = move_toward(_part, 1.0 if _look else 0.0, delta / (IN_TIME if _look else OUT_TIME))
	visible = _part > 0.0
	if not visible:
		return
	if is_instance_valid(_on):
		global_transform = _on.global_transform * _place
	_paint.set_shader_parameter(&"power", _full * _part)


func _take(look: Aim) -> void:
	var size: Vector3 = look.box.size * look.frame.basis.get_scale() + Vector3.ONE * ROOM * 2.0
	var box: Transform3D = look.frame.orthonormalized()
	box.origin = look.frame * look.box.get_center()
	if visible and box.origin.distance_squared_to(global_position) > 0.04:
		_part *= 0.4  # It comes up anew on the next thing.
	box.basis = box.basis.scaled_local(size)
	_on = look.node
	_place = _on.global_transform.affine_inverse() * box if is_instance_valid(_on) else box
	global_transform = box
	_full = lerpf(SMALL, LARGE, smoothstep(0.4, 3.0, size.length()))
	_paint.set_shader_parameter(&"size", size)

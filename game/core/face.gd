class_name Face
extends RefCounted
## Brings a cartoon face to life: it blinks, looks about, talks and gets dizzy.
## The face is only a material; put it on a flat picture or a solid thing.

var skin := ShaderMaterial.new()
var gaze := Vector2.ZERO  # -1 to 1; it looks around by itself while nobody sets it
var mood := 1.0

var _mood_now := 1.0
var _look := Vector2.ZERO
var _roam := Vector2.ZERO
var _roam_wait := 0.0
var _blink := randf_range(0.8, 3.0)
var _talk := 0.0
var _talk_time := 0.0
var _dizzy := 0.0
var _crossed := 0.0
var _tongue := 0.0
var _tongue_now := 0.0
var _clock := randf() * 9.0


func _init(flat: bool, lid := Color(0.5, 0.5, 0.5)) -> void:
	skin.shader = preload("res://shaders/face_flat.gdshader") if flat else preload("res://shaders/face_solid.gdshader")
	skin.set_shader_parameter("lid_colour", lid)


## A flat sticker this wide, facing forwards.
func sticker(size: float) -> MeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * size
	var node := MeshInstance3D.new()
	node.mesh = quad
	node.material_override = skin
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


func talk(seconds: float) -> void:
	_talk = seconds


func daze(seconds: float) -> void:
	_dizzy = seconds


func cross(seconds: float) -> void:
	_crossed = seconds


func tease(seconds: float) -> void:
	_tongue = seconds


func step(delta: float) -> void:
	_clock += delta
	_talk = maxf(_talk - delta, 0.0)
	_dizzy = maxf(_dizzy - delta, 0.0)
	_crossed = maxf(_crossed - delta, 0.0)
	_tongue = maxf(_tongue - delta, 0.0)
	var quick := 1.0 - exp(-delta * 14.0)
	_roam_wait -= delta
	if _roam_wait < 0.0:
		_roam_wait = randf_range(0.5, 1.8)
		_roam = Vector2(randf_range(-0.9, 0.9), randf_range(-0.6, 0.6))
	_look = _look.lerp(gaze if gaze != Vector2.ZERO else _roam, quick)
	_mood_now = lerpf(_mood_now, mood, quick)
	_tongue_now = lerpf(_tongue_now, float(_tongue > 0.0), quick)
	_talk_time = lerpf(_talk_time, (0.55 + 0.45 * sin(_clock * 27.0)) if _talk > 0.0 else 0.0, 1.0 - exp(-delta * 30.0))
	_blink -= delta
	if _blink < -0.13:
		_blink = randf_range(1.2, 3.6)
	skin.set_shader_parameter("look", _look)
	skin.set_shader_parameter("mood", _mood_now)
	skin.set_shader_parameter("open", _talk_time)
	skin.set_shader_parameter("lid", float(_blink < 0.0 and _dizzy <= 0.0))
	skin.set_shader_parameter("dizzy", float(_dizzy > 0.0))
	skin.set_shader_parameter("crossed", float(_crossed > 0.0))
	skin.set_shader_parameter("tongue", _tongue_now)

class_name Cleaner
extends Node3D
## A cheeky sponge on two legs that wipes the paint away.

var face := Face.new(false, Color(0.05, 0.50, 0.48))
var row := 0.0  # pixels from the top
var along := 0.0  # pixels from the outer edge
var wiped := 0.0  # clean up to here
var _body := Node3D.new()
var _skin := StandardMaterial3D.new()
var _feet: Array[Node3D] = []
var _clock := 0.0
var _gone := false


func _ready() -> void:
	add_child(_body)
	_skin.albedo_color = Color(0.10, 0.72, 0.68)
	_skin.roughness = 0.85
	var rough := StandardMaterial3D.new()
	rough.albedo_color = Color(0.05, 0.40, 0.20)
	rough.roughness = 1.0
	_part(Shapes.rounded_box(Vector3(1.02, 0.72, 0.36), 0.09), _skin, Vector3.ZERO)
	_part(Shapes.rounded_box(Vector3(1.05, 0.17, 0.39), 0.05), rough, Vector3(0, 0.42, 0))
	var sticker := face.sticker(0.68)
	sticker.position = Vector3(0, -0.03, 0.20)
	_body.add_child(sticker)
	for side: float in [-1.0, 1.0]:
		var leg := Node3D.new()
		leg.position = Vector3(side * 0.24, -0.34, 0)
		var shoe := Shapes.rounded_box(Vector3(0.24, 0.13, 0.30), 0.05)
		var boot := StandardMaterial3D.new()
		boot.albedo_color = Color(0.12, 0.12, 0.22)
		boot.roughness = 0.3
		var stick := MeshInstance3D.new()
		stick.mesh = Shapes.rounded_box(Vector3(0.09, 0.28, 0.09), 0.03)
		stick.material_override = _skin
		stick.position.y = -0.10
		leg.add_child(stick)
		var foot := MeshInstance3D.new()
		foot.mesh = shoe
		foot.material_override = boot
		foot.position = Vector3(0, -0.26, 0.05)
		leg.add_child(foot)
		_body.add_child(leg)
		_feet.append(leg)


func _part(mesh: Mesh, mat: Material, at: Vector3) -> void:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	node.position = at
	_body.add_child(node)


func _process(delta: float) -> void:
	_clock += delta
	face.step(delta)
	if _gone:
		return
	_body.rotation.z = 0.13 * sin(_clock * 9.0)
	_body.position.y = 0.07 * absf(sin(_clock * 9.0))
	for k in 2:
		_feet[k].rotation.x = 0.7 * sin(_clock * 9.0 + PI * k)


## Done: a wave with the tongue and away.
func leave() -> void:
	_gone = true
	face.tease(1.5)
	var t := create_tween()
	t.tween_property(_body, "rotation:y", TAU, 0.7).set_trans(Tween.TRANS_BACK)
	t.tween_property(_body, "scale", Vector3.ONE * 0.01, 0.25)
	t.tween_callback(queue_free)


## A ball in the face: it turns the colour of the paint and flies off.
func chase(paint: Color, side: float) -> void:
	_gone = true
	_skin.albedo_color = paint
	face.mood = -1.0
	face.daze(3.0)
	face.talk(1.6)
	var t := create_tween()
	t.tween_property(_body, "scale", Vector3(1.35, 0.65, 1.0), 0.08)
	t.tween_property(_body, "scale", Vector3.ONE, 0.35).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	t.tween_property(self, "position", position + Vector3(side * 1.6, 1.0, 1.4), 0.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(_body, "rotation:z", -side * TAU * 1.5, 1.1)
	t.tween_property(self, "position", position + Vector3(side * 2.6, -5.5, 2.4), 0.7).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_callback(queue_free)

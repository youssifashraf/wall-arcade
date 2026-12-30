class_name Donkey
extends Node3D
## Nobody knows why there is a donkey in the castle.

var face := Face.new(false, Color(0.32, 0.34, 0.42))
var _legs: Array[Node3D] = []
var _clock := 0.0


func _ready() -> void:
	var coat := _paint(Color(0.46, 0.49, 0.58))
	var pale := _paint(Color(0.86, 0.88, 0.92))
	var dark := _paint(Color(0.12, 0.12, 0.18))
	_part(self, Vector3(0.92, 0.50, 0.44), 0.14, coat, Vector3(0.28, 0, 0))
	_part(self, Vector3(0.28, 0.56, 0.28), 0.10, coat, Vector3(-0.18, 0.30, 0.06), 0.5)
	_part(self, Vector3(0.42, 0.52, 0.34), 0.12, coat, Vector3(-0.36, 0.58, 0.14))
	_part(self, Vector3(0.36, 0.20, 0.20), 0.08, pale, Vector3(-0.36, 0.38, 0.27))
	for side: float in [-1.0, 1.0]:
		_part(self, Vector3(0.12, 0.46, 0.08), 0.035, coat, Vector3(-0.36 + side * 0.15, 0.98, 0.08), -side * 0.28)
	_part(self, Vector3(0.10, 0.34, 0.10), 0.03, dark, Vector3(-0.14, 0.78, 0.0), 0.4)
	_part(self, Vector3(0.05, 0.42, 0.05), 0.02, dark, Vector3(0.80, -0.06, 0), 0.5)
	for k in 4:
		var leg := Node3D.new()
		leg.position = Vector3(-0.05 + 0.62 * (k / 2), -0.20, -0.13 + 0.26 * (k % 2))
		_part(leg, Vector3(0.13, 0.42, 0.13), 0.04, coat, Vector3(0, -0.18, 0))
		_part(leg, Vector3(0.15, 0.11, 0.15), 0.03, dark, Vector3(0, -0.40, 0))
		add_child(leg)
		_legs.append(leg)
	var sticker := face.sticker(0.46)
	sticker.position = Vector3(-0.36, 0.60, 0.38)
	add_child(sticker)
	face.cross(9.0)
	face.talk(9.0)


func _paint(colour: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = colour
	mat.roughness = 0.85
	return mat


func _part(parent: Node3D, size: Vector3, edge: float, mat: Material, at: Vector3, lean := 0.0) -> void:
	var node := MeshInstance3D.new()
	node.mesh = Shapes.rounded_box(size, edge)
	node.material_override = mat
	node.position = at
	node.rotation.z = lean
	parent.add_child(node)


func _process(delta: float) -> void:
	_clock += delta
	face.step(delta)
	for k in 4:
		_legs[k].rotation.z = 0.9 * sin(_clock * 26.0 + k * 1.7)


## Shot out of the castle, high over the picture's lower edge and gone.
func fly(from: Vector3, side: float) -> void:
	position = from
	scale = Vector3.ONE * 0.3
	var to := from + Vector3(-side * 3.6, -4.6, 3.2)
	var t := create_tween()
	t.tween_property(self, "scale", Vector3.ONE * 1.15, 0.35)
	t.parallel().tween_property(self, "rotation:z", side * TAU * 1.25, 2.3)
	t.parallel().tween_method(func(u: float) -> void:
		position = from.lerp(to, u) + Vector3(0, 6.4 * u * (1.0 - u) * 1.5, 0), 0.0, 1.0, 2.3)
	t.tween_callback(queue_free)

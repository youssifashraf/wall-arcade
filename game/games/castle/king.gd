class_name King
extends Node3D
## The king on top of a castle. He makes fun of the throwers, flies up when a
## fireball lands near him and falls when the stones under him are gone.

signal landed(depth: float)

const PULL := 7.0  # slower than a ball falls, or the camera takes him for one
const TALL := 1.0

var face := Face.new(false, Color(0.80, 0.55, 0.42))
var robe := Color(0.40, 0.12, 0.62)
var in_air := false
var _body := Node3D.new()
var _arms: Array[Node3D] = []
var _flag: Node3D
var _speed := 0.0
var _top := 0.0
var _clock := randf() * 5.0
var _wave := 0.0
var _squash := Spring.new(0.0, 230.0, 10.0)
var _sulk := 0.0  # seconds until he is cheerful again


func _ready() -> void:
	add_child(_body)
	var cloth := _paint(robe, 0.6)
	var fur := _paint(Color(0.97, 0.96, 0.94), 0.9)
	var skin := _paint(Color(0.90, 0.66, 0.52), 0.6)
	var silver := _paint(Color(0.72, 0.88, 0.98), 0.15)
	silver.metallic = 0.4
	_part(_body, Shapes.lathe(PackedVector2Array([Vector2(0, 0.52), Vector2(0.12, 0.51), Vector2(0.18, 0.42), Vector2(0.24, 0.20), Vector2(0.30, 0.0), Vector2(0, 0.0)]), 28), cloth)
	_part(_body, Shapes.lathe(PackedVector2Array([Vector2(0.27, 0.10), Vector2(0.33, 0.06), Vector2(0.33, 0.0), Vector2(0.27, -0.01)]), 28), fur)
	_part(_body, Shapes.lathe(PackedVector2Array([Vector2(0.10, 0.54), Vector2(0.22, 0.51), Vector2(0.24, 0.45), Vector2(0.15, 0.42)]), 28), fur)
	# A long head with a square beard and a tall crown: nothing round.
	_part(_body, Shapes.rounded_box(Vector3(0.36, 0.46, 0.30), 0.12), skin, Vector3(0, 0.72, 0))
	_part(_body, Shapes.rounded_box(Vector3(0.38, 0.17, 0.10), 0.045), fur, Vector3(0, 0.50, 0.14))
	_part(_body, Shapes.rounded_box(Vector3(0.24, 0.16, 0.10), 0.045), fur, Vector3(0, 0.38, 0.15))
	_part(_body, Shapes.lathe(PackedVector2Array([Vector2(0.17, 0.10), Vector2(0.21, 0.10), Vector2(0.20, 0.0), Vector2(0.17, 0.0)]), 24), silver, Vector3(0, 0.90, 0))
	for k in 6:
		var spike := PrismMesh.new()
		spike.size = Vector3(0.17, 0.17, 0.035)
		var node := _part(_body, spike, silver, Vector3(0, 1.07, 0) + Vector3(0, 0, 0.19).rotated(Vector3.UP, TAU * k / 6.0))
		node.rotation.y = TAU * k / 6.0
	var sticker := face.sticker(0.40)
	sticker.position = Vector3(0, 0.72, 0.17)
	_body.add_child(sticker)
	for side: float in [-1.0, 1.0]:
		var arm := Node3D.new()
		arm.position = Vector3(side * 0.17, 0.42, 0.02)
		var sleeve := CapsuleMesh.new()
		sleeve.radius = 0.065
		sleeve.height = 0.34
		_part(arm, sleeve, cloth, Vector3(0, -0.13, 0))
		_part(arm, Shapes.rounded_box(Vector3(0.10, 0.12, 0.09), 0.035), skin, Vector3(0, -0.32, 0))
		_body.add_child(arm)
		_arms.append(arm)
	Christmas.dress(_body, Vector3(0, 0.99, 0), 0.46, -0.08)
	_flag = Node3D.new()
	_part(_flag, Shapes.rounded_box(Vector3(0.03, 0.62, 0.03), 0.01), _paint(Color(0.35, 0.22, 0.12), 0.7), Vector3(0, -0.55, 0))
	_part(_flag, Shapes.rounded_box(Vector3(0.40, 0.27, 0.02), 0.008), fur, Vector3(0.21, -0.72, 0))
	_flag.visible = false
	_arms[1].add_child(_flag)


func _paint(colour: Color, rough: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = colour
	mat.roughness = rough
	return mat


func _part(parent: Node3D, mesh: Mesh, mat: Material, at := Vector3.ZERO) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	node.position = at
	parent.add_child(node)
	return node


func head() -> Vector3:
	return to_global(Vector3(0, 1.15, 0))


func middle() -> Vector3:
	return to_global(Vector3(0, 0.5, 0))


func reset(at: Vector3) -> void:
	position = at
	_top = at.y
	_speed = 0.0
	in_air = false
	_flag.visible = false
	_body.rotation.z = 0.0
	face.mood = 1.0


## Up he goes. He stays upright and only kicks about: a robe that turns over is
## as round and as fast as a ball.
func launch(speed: float) -> void:
	_speed = speed
	_top = position.y
	in_air = true
	worry(2.6)
	face.talk(1.0)


func worry(seconds: float) -> void:
	face.mood = -1.0
	_sulk = seconds


func cheer(seconds: float) -> void:
	_wave = seconds


func surrender() -> void:
	_flag.visible = true
	_wave = 99.0
	face.mood = -1.0


## floor_at is the height of what is under his feet now.
func stand(floor_at: float, delta: float) -> void:
	if not in_air and floor_at < position.y - 0.14:
		in_air = true
		_speed = 0.0
		_top = position.y
	if in_air:
		_speed -= PULL * delta
		position.y += _speed * delta
		_top = maxf(_top, position.y)
		_body.rotation.z = 0.28 * sin(_clock * 13.0)
		if _speed < 0.0 and position.y <= floor_at:
			position.y = floor_at
			in_air = false
			_body.rotation.z = 0.0
			_squash.kick(-minf(4.0, 1.0 + (_top - floor_at) * 2.0))
			landed.emit(_top - floor_at)
	else:
		position.y = move_toward(position.y, floor_at, delta * 2.5)


func _process(delta: float) -> void:
	_clock += delta
	_wave = maxf(_wave - delta, 0.0)
	if _sulk > 0.0:
		_sulk -= delta
		if _sulk <= 0.0 and not _flag.visible:
			face.mood = 1.0
	face.step(delta)
	var s := clampf(_squash.step(delta), -0.55, 0.5)
	_body.scale = Vector3(1.0 - 0.6 * s, 1.0 + s, 1.0 - 0.6 * s)
	var busy := in_air or _wave > 0.0
	if not in_air:
		_body.rotation.z = (0.16 * sin(_clock * 11.0)) if _wave > 0.0 else 0.05 * sin(_clock * 2.0)
	for k in 2:
		var side := -1.0 if k == 0 else 1.0
		var lift := (2.5 + 0.45 * sin(_clock * 17.0 + k * 2.0)) if busy else 0.45 + 0.1 * sin(_clock * 2.3 + k)
		_arms[k].rotation.z = lerp_angle(_arms[k].rotation.z, side * lift, 1.0 - exp(-delta * 16.0))

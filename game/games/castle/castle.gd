class_name Castle
extends Node3D
## One castle of loose stone blocks on a floating island. Blocks are real
## physics bodies; a block counts as knocked out once it has fallen down.

const ROW := 0.36
const FALLEN := 0.2  # metres below its place before a block counts
const PUSHED := 0.55  # the lowest blocks cannot fall, so they count when pushed this far

var tint := Color(0.85, 0.35, 0.25)
var roof := Color(0.85, 0.08, 0.05)

var blocks: Array[RigidBody3D] = []
var _homes: Array[Transform3D] = []
var _out: PackedByteArray = []
var _flags: Array[Node3D] = []
var _meshes := {}
var _solid := false  # frozen until the first hit, so it never sags by itself
var _count := 0


func _ready() -> void:
	_island()
	_build()


# -- building ----------------------------------------------------------------

func _build() -> void:
	# Two round-roofed towers, a wall with a gate between them, a keep behind.
	for side: float in [-1.0, 1.0]:
		for r in 8:
			_block(Vector3(0.74, ROW, 0.74), Vector3(side * 1.36, r, 0.1), tint, 0.0)
		_roof(Vector3(side * 1.36, 8, 0.1), 0.62, 1.0)
	for r in 5:
		var shift := 0.25 if r % 2 else 0.0
		for k in 4:
			var x := -0.75 + 0.5 * k
			if r < 3 and absf(x) < 0.5:
				continue  # the gate
			_block(Vector3(0.49, ROW, 0.46), Vector3(x, r, 0.0), tint.lightened(0.10 + shift * 0.2), 0.0)
	_block(Vector3(0.96, ROW * 3.0 - 0.01, 0.26), Vector3(0, 1, 0.05), Color(0.42, 0.22, 0.09), 1.0)
	for k in 3:
		_block(Vector3(0.32, ROW * 0.9, 0.40), Vector3(-0.66 + 0.66 * k, 5, 0.0), tint.lightened(0.16), 0.0)
	for r in 8:
		for k in 2:
			_block(Vector3(0.52, ROW, 0.62), Vector3(-0.27 + 0.54 * k, r, -0.85), tint.darkened(0.10), 0.0)
	for k in 2:
		_block(Vector3(0.52, ROW, 0.62), Vector3(-0.27 + 0.54 * k, 8, -0.85), tint.darkened(0.10), 0.0)
	_roof(Vector3(0, 9, -0.85), 0.78, 1.15)
	_out.resize(blocks.size())


## at.y counts rows; the block's middle row sits there.
func _block(size: Vector3, at: Vector3, colour: Color, grain: float) -> RigidBody3D:
	var shape := BoxShape3D.new()
	shape.size = size - Vector3.ONE * 0.012
	var key := size.snapped(Vector3.ONE * 0.001)
	if not _meshes.has(key):
		_meshes[key] = Shapes.rounded_box(size - Vector3.ONE * 0.012, 0.045)
	var mat := _stone(colour.lightened(randf() * 0.10).darkened(randf() * 0.14), grain)
	return _body(_meshes[key], mat, shape, Vector3(at.x, (at.y + 0.5) * ROW, at.z), size.x * size.y * size.z)


func _roof(at: Vector3, width: float, tall: float) -> void:
	var outline := PackedVector2Array([Vector2(0, tall), Vector2(width * 0.16, tall * 0.74), Vector2(width * 0.42, tall * 0.42), Vector2(width * 0.74, tall * 0.16), Vector2(width, 0.02), Vector2(width * 0.96, -0.04), Vector2(0, -0.04)])
	var shape := ConvexPolygonShape3D.new()
	var hull := PackedVector3Array([Vector3(0, tall, 0)])
	for k in 10:
		var a := TAU * k / 10
		hull.append(Vector3(cos(a) * width * 0.62, -0.04, sin(a) * width * 0.62))
		hull.append(Vector3(cos(a) * width * 0.42, tall * 0.42, sin(a) * width * 0.42))
	shape.points = hull
	var mat := StandardMaterial3D.new()
	mat.albedo_color = roof
	mat.roughness = 0.35
	mat.rim_enabled = true
	mat.rim = 0.3
	var body := _body(Shapes.lathe(outline, 28), mat, shape, Vector3(at.x, at.y * ROW + 0.045, at.z), 0.12)
	body.add_child(_flag(tall))


func _body(mesh: Mesh, mat: Material, shape: Shape3D, at: Vector3, volume: float) -> RigidBody3D:
	var body := RigidBody3D.new()
	var skin := MeshInstance3D.new()
	skin.mesh = mesh
	skin.material_override = mat
	body.add_child(skin)
	var solid := CollisionShape3D.new()
	solid.shape = shape
	body.add_child(solid)
	body.mass = maxf(volume * 14.0, 0.4)
	body.position = at
	body.freeze = true
	var feel := PhysicsMaterial.new()
	feel.friction = 0.95
	feel.bounce = 0.08
	body.physics_material_override = feel
	add_child(body)
	blocks.append(body)
	_homes.append(body.transform)
	return body


static func _stone(colour: Color, grain := 0.0, moss := 0.0) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/stone.gdshader")
	mat.set_shader_parameter("colour", colour)
	mat.set_shader_parameter("seed", randf() * 30.0)
	mat.set_shader_parameter("grain", grain)
	mat.set_shader_parameter("moss", moss)
	if Christmas.on():
		mat.set_shader_parameter("moss_colour", Color(0.88, 0.93, 1.0))
	return mat


func _flag(tall: float) -> Node3D:
	var root := Node3D.new()
	var pole := MeshInstance3D.new()
	var rod := CylinderMesh.new()
	rod.top_radius = 0.018
	rod.bottom_radius = 0.022
	rod.height = 0.62
	pole.mesh = rod
	pole.position.y = tall + 0.24
	var brass := StandardMaterial3D.new()
	brass.albedo_color = Color(1.0, 0.78, 0.25)
	brass.roughness = 0.3
	pole.material_override = brass
	root.add_child(pole)
	var cloth := MeshInstance3D.new()
	var sheet := PlaneMesh.new()
	sheet.size = Vector2(0.52, 0.28)
	sheet.subdivide_width = 14
	sheet.orientation = PlaneMesh.FACE_Z
	cloth.mesh = sheet
	cloth.position = Vector3(0.28, tall + 0.40, 0)
	var wave := ShaderMaterial.new()
	wave.shader = preload("res://shaders/flag.gdshader")
	wave.set_shader_parameter("colour", roof.lightened(0.12))
	cloth.material_override = wave
	root.add_child(cloth)
	return root


func _island() -> void:
	var noise := FastNoiseLite.new()
	noise.seed = randi()
	noise.frequency = 0.55
	var outline := PackedVector2Array([Vector2(0, 0), Vector2(1.2, 0), Vector2(2.15, 0), Vector2(2.42, -0.06), Vector2(2.48, -0.22), Vector2(2.25, -0.55), Vector2(1.85, -0.95), Vector2(1.45, -1.35), Vector2(0.95, -1.95), Vector2(0.45, -2.55), Vector2(0, -2.9)])
	var smooth := PackedVector2Array()
	for i in outline.size() - 1:
		for k in 4:
			smooth.append(outline[i].lerp(outline[i + 1], k / 4.0))
	smooth.append(outline[-1])
	var rock := MeshInstance3D.new()
	rock.mesh = Shapes.lathe(smooth, 72, 0.32, noise)
	rock.material_override = _stone(Color(0.62, 0.50, 0.46), 0.0, 1.0)
	rock.scale.z = 0.72
	rock.position.y = -0.03
	add_child(rock)
	Christmas.snowman(self, Vector3(-1.98, -0.03, 0.35), 0.62, 0.3)
	Christmas.fir(self, Vector3(1.95, -0.03, 0.25), 0.62)
	var floor_body := StaticBody3D.new()
	var disc := CollisionShape3D.new()
	var plate := ConvexPolygonShape3D.new()
	var hull := PackedVector3Array()
	for k in 20:
		var a := TAU * k / 20
		for y: float in [0.0, -0.5]:
			hull.append(Vector3(cos(a) * 2.35, y, sin(a) * 2.35 * 0.72))
	plate.points = hull
	disc.shape = plate
	floor_body.add_child(disc)
	add_child(floor_body)


# -- playing -----------------------------------------------------------------

func rebuild() -> void:
	_solid = false
	for i in blocks.size():
		blocks[i].freeze = true
		blocks[i].visible = true
		blocks[i].transform = _homes[i]
		_out[i] = 0
		_soot(blocks[i], 0.0)
	_count = 0


## Throws the blocks around this point. Low hits bring down more by themselves.
## power 1 is a normal ball; a stronger one reaches further and pushes harder.
func strike(at: Vector3, away: Vector3, power := 1.0) -> void:
	if not _solid:
		_solid = true
		for i in blocks.size():
			if _out[i] == 0:
				blocks[i].freeze = false
	for body in blocks:
		if not body.visible:
			continue
		body.freeze = false
		var gap := body.global_position - at
		var near := 1.0 - gap.length() / (0.62 * power)
		if near <= 0.0:
			continue
		var push := (away * 0.8 + gap.normalized() * 0.55 + Vector3(0, 0.22, 0)) * 4.6 * power * near * body.mass
		body.apply_impulse(push, (at - body.global_position) * 0.35)


func _soot(body: RigidBody3D, much: float) -> void:
	var mat := (body.get_child(0) as MeshInstance3D).material_override as ShaderMaterial
	if mat != null:
		mat.set_shader_parameter("burnt", much)
		if much == 0.0:
			mat.set_shader_parameter("heat", 0.0)


## Blackens the blocks around this point and sets the nearest ones alight.
func scorch(at: Vector3) -> void:
	var near: Array[RigidBody3D] = []
	for body in blocks:
		if body.visible and body.global_position.distance_to(at) < 0.75:
			near.append(body)
	near.sort_custom(func(a: RigidBody3D, b: RigidBody3D) -> bool:
		return a.global_position.distance_squared_to(at) < b.global_position.distance_squared_to(at))
	for i in near.size():
		var much := 1.0 - near[i].global_position.distance_to(at) / 0.9
		var mat := (near[i].get_child(0) as MeshInstance3D).material_override as ShaderMaterial
		if mat != null:
			var old: Variant = mat.get_shader_parameter("burnt")
			mat.set_shader_parameter("burnt", minf((0.0 if old == null else float(old)) + much, 1.0))
			var t := near[i].create_tween()
			t.tween_method(func(u: float) -> void: mat.set_shader_parameter("heat", u), 1.0, 0.0, 3.0)
		if i < 3:
			Fire.burn(near[i], randf_range(1.4, 2.6))


## Counts fallen blocks. Returns how many were newly lost.
func check() -> int:
	var fresh := 0
	for i in blocks.size():
		var body := blocks[i]
		if body.visible and body.position.y < -4.5:
			body.visible = false
			body.freeze = true
		var home := _homes[i].origin
		var gone := home.y - body.position.y > FALLEN
		if home.y < ROW * 1.5:
			gone = gone or body.position.distance_to(home) > PUSHED
		if _out[i] == 0 and gone:
			_out[i] = 1
			fresh += 1
	_count += fresh
	return fresh


func percent() -> int:
	return int(100.0 * _count / blocks.size())


## The magic builders: puts the lowest lost block back. False if none is lost.
func mend() -> bool:
	var best := -1
	for i in blocks.size():
		if _out[i] == 1 and (best < 0 or _homes[i].origin.y < _homes[best].origin.y):
			best = i
	if best < 0:
		return false
	var body := blocks[best]
	body.freeze = true
	body.visible = true
	_out[best] = 0
	_soot(body, 0.0)
	_count -= 1
	var t := create_tween()
	t.tween_property(body, "transform", _homes[best], 0.55).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	return true

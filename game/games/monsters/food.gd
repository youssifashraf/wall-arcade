class_name Food
extends RefCounted
## Builds the treats that thrown balls turn into. Each is about 0.5 units wide.

const ICING: Array[Color] = [Color(1.0, 0.36, 0.62), Color(0.45, 0.22, 0.10), Color(0.35, 0.82, 0.95), Color(0.70, 0.42, 0.95)]
const BRIGHT: Array[Color] = [Color(1, 0.2, 0.25), Color(1, 0.85, 0.1), Color(0.2, 0.75, 1), Color(0.3, 0.85, 0.35), Color(1, 1, 1)]


static func make() -> Node3D:
	match randi() % 3:
		0: return donut()
		1: return cupcake()
		_: return sweet()


static func _part(root: Node3D, mesh: Mesh, colour: Color, at := Vector3.ZERO, rough := 0.35) -> MeshInstance3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = colour
	mat.roughness = rough
	mat.clearcoat_enabled = rough < 0.5
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	node.position = at
	root.add_child(node)
	return node


## A green chili pepper: whoever eats it breathes fire.
static func chili() -> Node3D:
	var root := Node3D.new()
	var skin := Color(0.10, 0.62, 0.08)
	var at := Vector3(0, 0.26, 0)
	for i in 9:
		var u := i / 8.0
		var bit := SphereMesh.new()
		bit.radius = lerpf(0.13, 0.03, u * u)
		bit.height = bit.radius * 2.4
		_part(root, bit, skin, at, 0.12)
		at += Vector3(0.012 + 0.05 * u, -0.075, 0)
	var stalk := CapsuleMesh.new()
	stalk.radius = 0.03
	stalk.height = 0.22
	_part(root, stalk, Color(0.30, 0.45, 0.10), Vector3(-0.03, 0.42, 0)).rotation.z = 0.35
	return root


static func donut() -> Node3D:
	var root := Node3D.new()
	var dough := TorusMesh.new()
	dough.inner_radius = 0.09
	dough.outer_radius = 0.30
	_part(root, dough, Color(0.90, 0.60, 0.28), Vector3.ZERO, 0.7)
	var icing := TorusMesh.new()
	icing.inner_radius = 0.085
	icing.outer_radius = 0.295
	_part(root, icing, ICING.pick_random(), Vector3(0, 0.022, 0), 0.15)
	var grain := CapsuleMesh.new()
	grain.radius = 0.010
	grain.height = 0.055
	for i in 26:
		var a := randf() * TAU
		var tilt := randf_range(-0.9, 0.9)
		var ring := 0.19 + 0.105 * sin(tilt)
		var g := _part(root, grain, BRIGHT.pick_random(), Vector3(cos(a) * ring, 0.022 + 0.105 * cos(tilt), sin(a) * ring))
		g.rotation = Vector3(PI / 2, randf() * TAU, 0)
	return root


static func cupcake() -> Node3D:
	var root := Node3D.new()
	var cup := CylinderMesh.new()
	cup.top_radius = 0.22
	cup.bottom_radius = 0.15
	cup.height = 0.22
	_part(root, cup, BRIGHT[randi() % 4], Vector3(0, -0.13, 0), 0.6)
	var cream: Color = [Color(1, 0.75, 0.85), Color(1, 0.97, 0.88), Color(0.75, 0.95, 0.9)].pick_random()
	for i in 4:
		var swirl := SphereMesh.new()
		swirl.radius = 0.24 - 0.05 * i
		swirl.height = swirl.radius * 1.1
		_part(root, swirl, cream, Vector3(0.012 * (i % 2), 0.03 + 0.085 * i, 0), 0.3)
	var cherry := SphereMesh.new()
	cherry.radius = 0.065
	cherry.height = 0.13
	_part(root, cherry, Color(0.9, 0.02, 0.08), Vector3(0, 0.38, 0), 0.08)
	return root


static func sweet() -> Node3D:
	var root := Node3D.new()
	var colour := BRIGHT[randi() % 4]
	var ball := SphereMesh.new()
	ball.radius = 0.21
	ball.height = 0.36
	_part(root, ball, colour, Vector3.ZERO, 0.1)
	for i in 3:
		var stripe := TorusMesh.new()
		stripe.inner_radius = 0.165 if i != 1 else 0.19
		stripe.outer_radius = 0.195 if i != 1 else 0.225
		_part(root, stripe, Color.WHITE, Vector3((i - 1) * 0.10, 0, 0), 0.15).rotation.z = PI / 2
	for side: float in [-1.0, 1.0]:
		var twist := CylinderMesh.new()
		twist.top_radius = 0.17
		twist.bottom_radius = 0.02
		twist.height = 0.17
		twist.radial_segments = 9
		_part(root, twist, colour.lightened(0.25), Vector3(side * 0.28, 0, 0), 0.2).rotation.z = -side * PI / 2
	return root

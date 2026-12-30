class_name Christmas
extends CanvasLayer
## Snow, a garland with lights, two little trees and Santa hats, over any page.
## Nothing here is round or fast, and no light is red or yellow: the camera
## would take such things for balls.

const LIGHTS: Array[Color] = [Color(0.45, 0.85, 1.0), Color(0.75, 1.0, 0.80), Color(0.85, 0.70, 1.0), Color(1, 1, 1)]
const SWAG := 240.0

var _flakes: Array[Array] = []  # [x, y, size, speed, phase]
var _air := Control.new()
var _clock := 0.0


static func on() -> bool:
	return Program.settings.christmas


func _ready() -> void:
	layer = 0  # under the scores
	var still := Control.new()
	still.draw.connect(_draw_still.bind(still))
	_air.draw.connect(_draw_air)
	for page: Control in [still, _air]:
		page.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(page)
	for i in 70:
		_flakes.append([randf() * 1920.0, randf() * 1080.0, randf_range(5.0, 11.0), randf_range(45.0, 110.0), randf() * TAU])


func _process(delta: float) -> void:
	_clock += delta
	for f in _flakes:
		f[1] += f[3] * delta
		if f[1] > 1090.0:
			f[0] = randf() * 1920.0
			f[1] = -12.0
	_air.queue_redraw()


## The height of the garland at this x.
static func _hang(x: float) -> float:
	return 2.0 + 30.0 * absf(sin(PI * x / SWAG))


func _draw_still(page: Control) -> void:
	var random := RandomNumberGenerator.new()
	random.seed = 7
	for k in 960:
		var at := Vector2(k * 2.0, _hang(k * 2.0))
		var to := at + Vector2.from_angle(random.randf() * TAU) * random.randf_range(9.0, 19.0)
		page.draw_line(at, to, Color(0.03, 0.30, 0.12).lerp(Color(0.12, 0.52, 0.20), random.randf()), 3.0)
	for side in 2:
		var x := 62.0 if side == 0 else 1858.0
		page.draw_rect(Rect2(x - 8, 1010, 16, 50), Color(0.32, 0.18, 0.09))
		for step in 3:
			var wide := 56.0 - 14.0 * step
			var foot := 1020.0 - 38.0 * step
			page.draw_colored_polygon(PackedVector2Array([Vector2(x - wide, foot), Vector2(x, foot - 64), Vector2(x + wide, foot)]), Color(0.04, 0.34 + 0.06 * step, 0.16))
			page.draw_colored_polygon(PackedVector2Array([Vector2(x - 14, foot - 48), Vector2(x, foot - 64), Vector2(x + 14, foot - 48), Vector2(x + 5, foot - 52), Vector2(x - 4, foot - 45)]), Color(0.95, 0.98, 1.0))
		_star(page, Vector2(x, 884), 17.0, Color(0.92, 0.97, 1.0))
	var snow := PackedVector2Array([Vector2(1920, 1080), Vector2(0, 1080)])
	for k in 97:
		snow.append(Vector2(k * 20.0, 1052.0 + 11.0 * sin(k * 0.31) + 6.0 * sin(k * 0.83)))
	page.draw_colored_polygon(snow, Color(0.94, 0.97, 1.0))


static func _star(page: Control, at: Vector2, size: float, colour: Color) -> void:
	var line := PackedVector2Array()
	for k in 10:
		line.append(at + Vector2.UP.rotated(TAU * k / 10.0) * size * (1.0 if k % 2 == 0 else 0.45))
	page.draw_colored_polygon(line, colour)


func _draw_air() -> void:
	for k in 32:
		var x := 30.0 + 60.0 * k
		var lit := 0.55 + 0.45 * sin(_clock * 1.6 + k * 2.1)
		_star(_air, Vector2(x, _hang(x) + 11.0), 14.0, LIGHTS[k % LIGHTS.size()].darkened(0.55 * (1.0 - lit)))
	for f in _flakes:
		var at := Vector2(f[0] + 26.0 * sin(_clock * 0.7 + f[4]), f[1])
		for arm in 3:
			var way: Vector2 = Vector2.from_angle(f[4] + _clock * 0.4 + PI * arm / 3.0) * f[2]
			_air.draw_line(at - way, at + way, Color(0.88, 0.95, 1.0, 0.9), 2.0)


## A Santa hat, one unit wide, standing on its brim.
static func hat() -> Node3D:
	var root := Node3D.new()
	var felt := StandardMaterial3D.new()
	felt.albedo_color = Color(0.72, 0.03, 0.05)
	felt.roughness = 0.9
	var fur := StandardMaterial3D.new()
	fur.albedo_color = Color(0.96, 0.97, 1.0)
	fur.roughness = 1.0
	for part: Array in [
		[Shapes.lathe(PackedVector2Array([Vector2(0, 1.05), Vector2(0.05, 1.0), Vector2(0.22, 0.55), Vector2(0.42, 0.05), Vector2(0, 0.0)]), 28), felt, Vector3.ZERO],
		[Shapes.lathe(PackedVector2Array([Vector2(0.38, 0.14), Vector2(0.48, 0.13), Vector2(0.50, 0.0), Vector2(0.47, -0.08), Vector2(0.38, -0.08)]), 28), fur, Vector3.ZERO],
		[Shapes.star(0.17), fur, Vector3(0, 1.08, 0.05)],
	]:
		var node := MeshInstance3D.new()
		node.mesh = part[0]
		node.material_override = part[1]
		node.position = part[2]
		root.add_child(node)
	return root


## Puts a hat on somebody, if it is Christmas.
static func dress(who: Node3D, at: Vector3, size: float, lean := 0.0) -> void:
	if not on():
		return
	var h := hat()
	h.position = at
	h.scale = Vector3.ONE * size
	h.rotation.z = lean
	who.add_child(h)


static func _paint(colour: Color, rough := 0.9) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = colour
	mat.roughness = rough
	return mat


static func _part(root: Node3D, mesh: Mesh, colour: Color, at: Vector3, turn := Vector3.ZERO) -> void:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = _paint(colour)
	node.position = at
	node.rotation = turn
	root.add_child(node)


## A snowman, 1.6 units tall. He is one long body and never moves, so the
## camera does not take him for three white balls.
static func snowman(who: Node3D, at: Vector3, size: float, turn := 0.0, scarf := Color(0.05, 0.42, 0.25)) -> void:
	if not on():
		return
	var root := Node3D.new()
	var line := PackedVector2Array([Vector2(0, 1.60)])
	for k in range(1, 40):
		var y := 1.60 - 1.60 * k / 40.0
		var wide := 0.0
		for bulge: Vector3 in [Vector3(1.34, 0.265, 0), Vector3(0.90, 0.36, 0), Vector3(0.36, 0.47, 0)]:
			wide = maxf(wide, sqrt(maxf(bulge.y * bulge.y - (y - bulge.x) * (y - bulge.x), 0.0)))
		line.append(Vector2(maxf(wide, 0.02), y))
	line.append(Vector2(0, 0))
	_part(root, Shapes.lathe(line, 36), Color(0.90, 0.94, 1.0), Vector3.ZERO)
	var coal := Shapes.rounded_box(Vector3(0.065, 0.075, 0.05), 0.018)
	for spot: Vector3 in [Vector3(-0.09, 1.41, 0.245), Vector3(0.09, 1.41, 0.245), Vector3(0, 1.0, 0.345), Vector3(0, 0.86, 0.36), Vector3(-0.10, 1.235, 0.235), Vector3(-0.035, 1.215, 0.24), Vector3(0.035, 1.215, 0.24), Vector3(0.10, 1.235, 0.235)]:
		_part(root, coal, Color(0.06, 0.06, 0.08), spot)
	_part(root, Shapes.lathe(PackedVector2Array([Vector2(0, 0.30), Vector2(0.045, 0.0), Vector2(0, 0.0)]), 14), Color(0.80, 0.36, 0.10), Vector3(0, 1.33, 0.25), Vector3(PI / 2.0, 0, 0))
	_part(root, Shapes.lathe(PackedVector2Array([Vector2(0.20, 0.07), Vector2(0.29, 0.05), Vector2(0.31, -0.03), Vector2(0.22, -0.07)]), 30), scarf, Vector3(0, 1.15, 0))
	_part(root, Shapes.rounded_box(Vector3(0.12, 0.36, 0.05), 0.02), scarf, Vector3(0.14, 0.95, 0.35), Vector3(-0.12, 0, 0.12))
	for side: float in [-1.0, 1.0]:
		var twig := CylinderMesh.new()
		twig.top_radius = 0.014
		twig.bottom_radius = 0.024
		twig.height = 0.62
		_part(root, twig, Color(0.26, 0.15, 0.08), Vector3(side * 0.56, 1.10, 0.05), Vector3(0, 0, -side * 0.95))
	dress(root, Vector3(0, 1.53, 0), 0.52, -0.1)
	root.position = at
	root.scale = Vector3.ONE * size
	root.rotation.y = turn
	who.add_child(root)


## A fir tree with snow on it, 2 units tall.
static func fir(who: Node3D, at: Vector3, size: float) -> void:
	if not on():
		return
	var root := Node3D.new()
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.07
	trunk.bottom_radius = 0.09
	trunk.height = 0.4
	_part(root, trunk, Color(0.30, 0.18, 0.10), Vector3(0, 0.2, 0))
	for k in 4:
		var wide := 0.72 - 0.15 * k
		var foot := 0.30 + 0.38 * k
		_part(root, Shapes.lathe(PackedVector2Array([Vector2(0, 0.62), Vector2(wide * 0.5, 0.24), Vector2(wide, 0.0), Vector2(0, 0.06)]), 11), Color(0.05, 0.30 + 0.03 * k, 0.17), Vector3(0, foot, 0), Vector3(0, k * 0.4, 0))
		_part(root, Shapes.lathe(PackedVector2Array([Vector2(0, 0.66), Vector2(wide * 0.40, 0.34), Vector2(wide * 0.62, 0.17), Vector2(wide * 0.45, 0.20)]), 11), Color(0.93, 0.96, 1.0), Vector3(0, foot, 0), Vector3(0, k * 0.4, 0))
	root.position = at
	root.scale = Vector3.ONE * size
	who.add_child(root)


## The sky of the 3D games in winter.
static func winter_sky(sky: ShaderMaterial) -> void:
	if on():
		sky.set_shader_parameter("top_colour", Color(0.16, 0.36, 0.72))
		sky.set_shader_parameter("horizon_colour", Color(0.72, 0.85, 0.97))
		sky.set_shader_parameter("ground_colour", Color(0.82, 0.89, 0.97))

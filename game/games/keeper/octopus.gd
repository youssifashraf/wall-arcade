class_name Octopus
extends Node3D
## The goalkeeper. Its whole pose follows from one number, the phase, so the
## game can also ask where the arms were a moment ago, when the ball landed.

const ARMS := 8
const SKIN := Color(0.60, 0.09, 0.78)
const LEVELS: Array[Vector2] = [Vector2(1.12, 1.50), Vector2(1.34, 2.05), Vector2(1.50, 2.50)]  # stretch, girth
## How far an arm can still snatch at a ball beside it, and how long it then
## rests: two balls at once beat it.
const SNATCH: Array[Vector2] = [Vector2(0.14, 2.4), Vector2(0.42, 1.5), Vector2(0.62, 1.0)]
const REFLEX: Array[float] = [0.35, 0.65, 0.9]  # how far it moves to where the balls come
const THICK := 0.17
const THIN := 0.075
const STEPS := 14  # points checked along each arm

var phase := 0.0
var coat := SKIN
var stretch := 1.0  # longer and thicker arms leave fewer gaps
var girth := 1.4
var _arms: Array[ShaderMaterial] = []
var _head := Node3D.new()
var _eyes: Array[ShaderMaterial] = []
var _smile: ShaderMaterial
var _mood := 1.0  # 1 happy, -1 sad
var _mood_now := 1.0
var _blink := 2.0
var _look := Vector3(0, 0, 1)
var _shots: Array[Vector2] = []  # where the last balls came
var _worry := 0.0  # seconds it still thinks of them
var _reflex := 0.65
var _shift := Vector2.ZERO  # out of its usual place, to stop them
var _snatch := Vector2.ZERO
var _rest := 0.0
var _lunge_arm := -1
var _lunge_to := Vector3.ZERO
var _lunge := 0.0  # 1 when an arm has just shot out, then falling
var _trail: Array[Vector3] = []  # time and shift of the last second
var _now := 0.0
var _power := 0.0  # seconds of octopus power left: thicker arms
var _might := 0.0  # 0 to 1, how much of it is felt now
var _dizzy := 0.0
var _dance := 0.0
var _tongue := 0.0
var _tongue_skin: ShaderMaterial
var _glasses := Node3D.new()
var _skins: Array[ShaderMaterial] = []
var _paint := SKIN
var _child: Octopus  # its baby, which guards where it is not


func _ready() -> void:
	var tube := _tube_mesh()
	for i in ARMS:
		var mat := _skin(true)
		mat.set_shader_parameter("thick", THICK * girth)
		mat.set_shader_parameter("thin", THIN * girth)
		_arms.append(mat)
		_bent(tube, mat, self)
	add_child(_head)
	var outline := PackedVector2Array([Vector2(0, 1.30), Vector2(0.22, 1.26), Vector2(0.42, 1.12), Vector2(0.55, 0.90), Vector2(0.58, 0.66), Vector2(0.53, 0.42), Vector2(0.46, 0.22), Vector2(0.47, 0.02), Vector2(0.50, -0.16), Vector2(0.42, -0.34), Vector2(0.22, -0.44), Vector2(0, -0.47)])
	var round_line := Curve2D.new()
	for k in outline.size():
		var before := outline[maxi(k - 1, 0)]
		var after := outline[mini(k + 1, outline.size() - 1)]
		var pull := (after - before) / 6.0
		if k == 0 or k == outline.size() - 1:
			pull = Vector2(signf(pull.x) * 0.08, 0)
		round_line.add_point(outline[k], -pull, pull)
	var smooth := PackedVector2Array()
	for k in 45:
		var at := round_line.samplef(k / 44.0 * (outline.size() - 1))
		smooth.append(Vector2(maxf(at.x, 0.0), at.y))
	var head := MeshInstance3D.new()
	head.mesh = Shapes.lathe(smooth, 56)
	head.material_override = _skin(false)
	head.rotation.x = -0.12
	_head.add_child(head)
	for side: float in [-1.0, 1.0]:
		var ball := SphereMesh.new()
		ball.radius = 0.20
		ball.height = 0.40
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://shaders/eye.gdshader")
		mat.set_shader_parameter("iris_colour", Color(0.05, 0.22, 0.60))  # yellow ones were taken for yellow balls
		mat.set_shader_parameter("lid_colour", coat)
		mat.set_shader_parameter("pupil", 0.5)
		var eye := MeshInstance3D.new()
		eye.mesh = ball
		eye.material_override = mat
		eye.position = Vector3(side * 0.22, 0.20, 0.40)
		eye.scale = Vector3(0.82, 1.32, 1.0)  # oval, so it does not look like a ball
		_head.add_child(eye)
		_eyes.append(mat)
	_smile = _skin(true)
	_smile.set_shader_parameter("suckers", false)
	_smile.set_shader_parameter("colour", Color(0.16, 0.01, 0.12))
	_smile.set_shader_parameter("pale", Color(0.25, 0.02, 0.15))
	_smile.set_shader_parameter("thick", 0.028)
	_smile.set_shader_parameter("thin", 0.028)
	_bent(tube, _smile, _head)
	_tongue_skin = _skin(true)
	_tongue_skin.set_shader_parameter("suckers", false)
	_tongue_skin.set_shader_parameter("colour", Color(0.10, 0.55, 0.60))
	_tongue_skin.set_shader_parameter("pale", Color(0.30, 0.80, 0.80))
	_tongue_skin.set_shader_parameter("thick", 0.075)
	_tongue_skin.set_shader_parameter("thin", 0.085)
	_bent(tube, _tongue_skin, _head)
	_skins.pop_back()  # neither the tongue
	_skins.erase(_smile)  # nor the mouth changes colour with the skin
	_make_glasses()
	Christmas.dress(_head, Vector3(0.05, 1.10, 0.0), 0.86, -0.16)
	_apply()


func _skin(bend: bool) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/octopus.gdshader")
	mat.set_shader_parameter("bend", bend)
	mat.set_shader_parameter("colour", coat)
	_skins.append(mat)
	return mat


func _bent(mesh: Mesh, mat: Material, parent: Node3D) -> void:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	node.custom_aabb = AABB(Vector3(-6, -6, -3), Vector3(12, 12, 6))
	parent.add_child(node)


func _make_glasses() -> void:
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.02, 0.02, 0.05)
	dark.roughness = 0.08
	dark.clearcoat_enabled = true
	for bit: Array in [[Vector3(0.42, 0.44, 0.05), Vector3(-0.24, 0, 0)], [Vector3(0.42, 0.44, 0.05), Vector3(0.24, 0, 0)], [Vector3(1.0, 0.07, 0.05), Vector3(0, 0.17, 0)]]:
		var node := MeshInstance3D.new()
		node.mesh = Shapes.rounded_box(bit[0], 0.02)
		node.material_override = dark
		node.position = bit[1]
		_glasses.add_child(node)
	_glasses.visible = false
	_head.add_child(_glasses)


static func _tube_mesh() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 49:
		for k in 21:
			var a := TAU * (k % 20) / 20.0
			tool.set_normal(Vector3(cos(a), 0, sin(a)))
			tool.add_vertex(Vector3(cos(a), i / 48.0, sin(a)))
	for i in 48:
		for k in 20:
			var a := i * 21 + k
			for j: int in [a, a + 1, a + 21, a + 1, a + 22, a + 21]:
				tool.add_index(j)
	return tool.commit()


# -- pose --------------------------------------------------------------------

const BABY := 0.52  # its size


## Where the middle of the baby's own little goal is, seen from the big one's.
static func _nursery(p: float) -> Vector2:
	return Vector2(-1.45 * sin(p * 0.62), -0.10 - 0.30 * sin(p * 0.93 + 1.0))


## The baby joins in, or leaves.
func bring_baby(yes: bool) -> void:
	if yes == (_child != null):
		return
	if not yes:
		_child.queue_free()
		_child = null
		return
	_child = Octopus.new()
	_child.coat = Color(0.05, 0.58, 0.45)
	_child.stretch = 1.15
	_child.girth = 1.7
	_child._reflex = 0.0
	_child.scale = Vector3.ONE * 0.01
	_follow()
	add_child(_child)
	_child.create_tween().tween_property(_child, "scale", Vector3.ONE * BABY, 0.9).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


func baby() -> Octopus:
	return _child


func _follow() -> void:
	var at := _nursery(phase)
	_child.position = Vector3(at.x, at.y, 0.42)
	_child.phase = phase * 1.7 + 3.0


## The same as covers, for the baby.
func baby_covers(spot: Vector2, p: float, ball: float) -> int:
	if _child == null:
		return -1
	return _child.covers((spot - _nursery(p)) / BABY, p * 1.7 + 3.0, ball / BABY)


func _usual(p: float) -> Vector2:
	return Vector2(1.75 * sin(p * 0.62) + 0.35 * sin(p * 1.7), -0.35 + 0.35 * sin(p * 0.93 + 1.0))


func middle(p: float, shift := Vector2.ZERO) -> Vector3:
	var at := _usual(p) + shift
	return Vector3(clampf(at.x, -2.3, 2.3), clampf(at.y, -0.95, 0.35), 0)


## The four points that shape arm i.
func arm(i: int, p: float, shift := Vector2.ZERO) -> Array[Vector3]:
	var body := middle(p, shift)
	var fan := TAU * (i + 0.5) / ARMS
	var swing := fan + 0.42 * sin(p * (0.9 + 0.13 * (i % 3)) + i * 2.1)
	var reach := (1.62 + 0.42 * sin(p * (1.1 + 0.09 * i) + i * 1.3)) * stretch
	var tip := body + Vector3(cos(swing) * reach * 1.35, sin(swing) * reach * 0.92 - 0.1, 0.12)
	tip.x = clampf(tip.x, -3.35, 3.35)
	tip.y = clampf(tip.y, -1.95, 1.40)
	var root := body + Vector3(cos(fan) * 0.30, -0.12 + sin(fan) * 0.18, -0.05)
	var across := Vector3(-(tip - root).y, (tip - root).x, 0).normalized()
	var curl := 0.55 * sin(p * 1.5 + i * 1.7)
	return [root, root.lerp(tip, 0.33) + across * curl * 0.7 + Vector3(0, 0, 0.12), root.lerp(tip, 0.72) - across * curl, tip]


static func _on_curve(c: Array[Vector3], u: float) -> Vector3:
	return c[0].bezier_interpolate(c[1], c[2], c[3], u)


## How far it was out of its usual place this many seconds ago.
func shift_at(ago: float) -> Vector2:
	for k in range(_trail.size() - 1, -1, -1):
		if _trail[k].x <= _now - ago:
			return Vector2(_trail[k].y, _trail[k].z)
	return _shift


func _girth() -> float:
	return girth * (1.0 + 0.30 * _might)


## Which arm covers this spot (8 is the head), or -1 for a gap.
func covers(spot: Vector2, p: float, ball: float, shift := Vector2.ZERO) -> int:
	var near := _nearest(spot, p, shift)
	return int(near.x) if near.y < ball else -1


## A quick arm for a ball that would just get past. Also -1 for none.
func snatch(spot: Vector2, p: float, ball: float, shift := Vector2.ZERO) -> int:
	if _rest > 0.0 or _dizzy > 0.0:
		return -1
	var near := _nearest(spot, p, shift, false)
	if near.y > ball + _snatch.x * (1.0 + 0.4 * _might):
		return -1
	_rest = _snatch.y
	_lunge = 1.0
	_lunge_arm = int(near.x)
	_lunge_to = Vector3(spot.x, spot.y, 0.35)
	return _lunge_arm


## The arm nearest to this spot, and how far its skin is away.
func _nearest(spot: Vector2, p: float, shift: Vector2, with_head := true) -> Vector2:
	var best := Vector2(-1, INF)
	var thick := _girth()
	var body := middle(p, shift)
	var head := Vector2(spot.x - body.x, spot.y - body.y)
	if with_head and Vector2(head.x / 0.56, (head.y - 0.42) / 0.88).length() < 1.13:
		return Vector2(ARMS, 0.0)
	for i in ARMS:
		var c := arm(i, p, shift)
		var before := _on_curve(c, 0.0)
		for k in range(1, STEPS + 1):
			var u := float(k) / STEPS
			var now := _on_curve(c, u)
			var near := Geometry2D.get_closest_point_to_segment(spot, Vector2(before.x, before.y), Vector2(now.x, now.y))
			var away := near.distance_to(spot) - lerpf(THICK, THIN, pow(u, 0.8)) * thick
			if away < best.y:
				best = Vector2(i, away)
			before = now
	return best


func _apply() -> void:
	for i in ARMS:
		var c := arm(i, phase, _shift)
		if i == _lunge_arm and _lunge > 0.0:
			var much := smoothstep(0.0, 0.7, _lunge)
			c[2] = c[2].lerp(c[0].lerp(_lunge_to, 0.75), much)
			c[3] = c[3].lerp(_lunge_to, much)
		for k in 4:
			_arms[i].set_shader_parameter("p%d" % k, c[k])
		_arms[i].set_shader_parameter("thick", THICK * _girth())
		_arms[i].set_shader_parameter("thin", THIN * _girth())
	_head.position = middle(phase, _shift)


func _process(delta: float) -> void:
	_now += delta
	_power = maxf(_power - delta, 0.0)
	_might = move_toward(_might, float(_power > 0.0), delta * 3.0)
	_dizzy = maxf(_dizzy - delta, 0.0)
	_dance = maxf(_dance - delta, 0.0)
	_tongue = move_toward(_tongue, 0.0, delta)
	_guard(delta)
	if _child != null:
		_follow()
	_apply()
	var tilt := -0.22 * cos(phase * 0.62)
	if _dance > 0.0 or _dizzy > 0.0:
		tilt = 0.38 * sin(_now * (13.0 if _dance > 0.0 else 6.0))
	_head.rotation.z = lerpf(_head.rotation.z, tilt, 1.0 - exp(-delta * (18.0 if _dance > 0.0 else 6.0)))
	var out := clampf(_tongue * 3.0, 0.0, 1.0)
	for k in 4:
		var u := k / 3.0 * out
		_tongue_skin.set_shader_parameter("p%d" % k, Vector3(0.05 * sin(_now * 21.0) * u, -0.14 - 0.36 * u, 0.47 + 0.16 * sin(minf(u * 2.0, 1.0) * PI * 0.5) * out))
	var want := coat.lerp(Color(0.05, 0.45, 0.62), _might)
	if _dizzy > 0.0:
		want = Color(0.30, 0.62, 0.22)
	_paint = _paint.lerp(want, 1.0 - exp(-delta * 9.0))
	for skin in _skins:
		skin.set_shader_parameter("colour", _paint)
	_mood_now = lerpf(_mood_now, _mood, 1.0 - exp(-delta * 9.0))
	var dip := -0.075 * _mood_now
	for k in 4:
		var x := -0.13 + 0.26 * k / 3.0
		_smile.set_shader_parameter("p%d" % k, Vector3(x, -0.13 + (dip if k == 1 or k == 2 else -dip * 0.5), 0.52))
	_blink -= delta
	if _blink < -0.14:
		_blink = randf_range(1.5, 4.0)
	var lid := 0.12 + 0.88 * float(_blink < 0.0) + 0.25 * clampf(-_mood_now, 0.0, 1.0)
	for eye in _eyes:
		eye.set_shader_parameter("lid", clampf(lid, 0.0, 1.0))
		eye.set_shader_parameter("look", _look)
		eye.set_shader_parameter("dizzy", float(_dizzy > 0.0))
		eye.set_shader_parameter("lid_colour", _paint)


## It learns: the more balls come to one side, the more it stands there.
func _guard(delta: float) -> void:
	_rest = maxf(_rest - delta, 0.0)
	_lunge = maxf(_lunge - delta * 2.0, 0.0)
	_worry = maxf(_worry - delta, 0.0)
	var aim := Vector2.ZERO
	if _worry > 0.0 and _dizzy <= 0.0 and not _shots.is_empty():
		for shot in _shots:
			aim += shot / _shots.size()
		aim = (aim - _usual(phase)) * _reflex
	_shift = _shift.lerp(aim, 1.0 - exp(-delta * 2.6))
	_trail.append(Vector3(_now, _shift.x, _shift.y))
	while _trail.size() > 2 and _trail[1].x < _now - 1.0:
		_trail.pop_front()


func expect(spot: Vector2) -> void:
	_shots.append(spot)
	if _shots.size() > 3:
		_shots.pop_front()
	_worry = 3.5


## Fresh for a new match.
func calm() -> void:
	_shots.clear()
	_worry = 0.0
	_rest = 0.0
	_lunge = 0.0
	_power = 0.0
	_dizzy = 0.0
	_glasses.visible = false
	bring_baby(false)


func power(seconds: float) -> void:
	_power = seconds
	_bounce(1.35)


func powerful() -> bool:
	return _might > 0.5


## A ball on the head: green, dizzy and slow for a moment.
func bonk(seconds: float) -> void:
	_dizzy = seconds
	_bounce(0.62)


func is_dizzy() -> bool:
	return _dizzy > 0.0


## Shows its tongue and dances.
func tease(seconds: float) -> void:
	_tongue = seconds
	_dance = seconds


func wear_glasses(on: bool) -> void:
	if on == _glasses.visible:
		return
	_glasses.visible = on
	if on:
		create_tween().tween_property(_glasses, "position", Vector3(0, 0.21, 0.62), 0.5).from(Vector3(0, 2.4, 0.62)).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)


func crown_spot() -> Vector3:
	return _head.global_position + Vector3(0, 1.0, 0.3)


func set_level(level: int) -> void:
	_reflex = REFLEX[level]
	_snatch = SNATCH[level]
	stretch = LEVELS[level].x
	girth = LEVELS[level].y


func watch(spot: Vector3) -> void:
	_look = (spot - _head.position + Vector3(0, 0, 2.6)).normalized()


func saved(i: int) -> void:
	_mood = 1.0
	if i < ARMS:
		var mat := _arms[i]
		create_tween().tween_method(func(u: float) -> void: mat.set_shader_parameter("flash", u), 1.0, 0.0, 0.6)
	_bounce(1.16)


func beaten() -> void:
	_mood = -1.0
	_bounce(0.84)
	get_tree().create_timer(1.3).timeout.connect(func() -> void: _mood = 1.0)


func _bounce(tall: float) -> void:
	_head.scale = Vector3(1.0 / tall, tall, 1.0 / tall)
	create_tween().tween_property(_head, "scale", Vector3.ONE, 0.8).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)

class_name Monster
extends Node3D
## One Hungry Monster: fur, eyes, mouth and moods. Its origin is on the ground
## between its feet.

enum Mood { CALM, HUNGRY, HAPPY, GRUMPY, SAD }

const MODEL := preload("res://assets/monster.glb")
const FUR := preload("res://shaders/fur.gdshader")
const EYE := preload("res://shaders/eye.gdshader")
const GROUND := 0.98

var base := Color(0.90, 0.05, 0.02)
var tip := Color(1.0, 0.36, 0.06)
var belly := Color(1.0, 0.72, 0.34)
var iris := Color(0.06, 0.55, 0.90)
var shells := 18

var mood := Mood.CALM
## What the game wants: mouth open for food or not.
var wants_food := false
var gaze := Vector3(0, 1.5, 9)

var _model: Node3D
var _keyed: Array[MeshInstance3D] = []
var _fur: Array[ShaderMaterial] = []
var _eyes: Array[ShaderMaterial] = []
var _limb := {}
var _rest := {}

var _mouth := Spring.new(0.0, 260.0, 17.0)
var _squash := Spring.new(0.0, 210.0, 9.0)
var _size := Spring.new(1.0, 120.0, 9.0)
var _lean := Spring.new(0.0, 90.0, 7.0)
var _nod := Spring.new(0.0, 90.0, 7.0)
var _hop := Spring.new(0.0, 160.0, 14.0)
var _chew := 0.0
var _shut := 0.0
var _blink := 2.0
var _look := Vector3(0, 0, 1)
var _clock := randf() * 10.0
# Silly moments
var _off := Vector3.ZERO  # thrown up or blown away
var _turn := Vector3.ZERO
var _gape := 0.0  # the mouth stands open this long, whatever the game wants
var _dizzy := 0.0
var _giggle := 0.0
var _hot := 0.0
var _flame: GPUParticles3D
var _stars := Node3D.new()
var _act: Tween


func _ready() -> void:
	_model = MODEL.instantiate()
	_model.position.y = GROUND
	add_child(_model)
	for mesh: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh.get_blend_shape_count() > 0:
			_keyed.append(mesh)
		if mesh.name.begins_with("Body"):
			mesh.set_surface_override_material(0, _coat(shells, 0.2, base, tip))
			mesh.extra_cull_margin = 1.0
			_plain_shadow(mesh)
		elif mesh.name.begins_with("Furry_"):
			var part := mesh.name.trim_prefix("Furry_")
			var brow := part.begins_with("Brow")
			var a := base.darkened(0.55) if brow else base
			var b := base.darkened(0.25) if brow else tip
			mesh.set_surface_override_material(0, _coat(8 if brow else 12, 0.09 if brow else 0.15, a, b))
			_plain_shadow(mesh)
			_limb[part] = mesh
			_rest[part] = mesh.transform
		elif mesh.name.begins_with("Eye"):
			var eye := ShaderMaterial.new()
			eye.shader = EYE
			eye.set_shader_parameter("iris_colour", iris)
			eye.set_shader_parameter("lid_colour", base.darkened(0.25))
			mesh.set_surface_override_material(0, eye)
			_eyes.append(eye)
		else:
			_polish(mesh)
	Christmas.dress(_model, Vector3(0, 0.98, 0.0), 0.95, -0.12)
	_model.add_child(_stars)
	_stars.position.y = 1.25
	_stars.visible = false
	var shine := StandardMaterial3D.new()
	shine.albedo_color = Color(0.75, 0.95, 1.0)
	shine.emission_enabled = true
	shine.emission = Color(0.3, 0.6, 0.7)
	shine.cull_mode = BaseMaterial3D.CULL_DISABLED
	var star := Shapes.star(0.17)
	star.surface_set_material(0, shine)
	for i in 5:
		var node := MeshInstance3D.new()
		node.mesh = star
		node.position = Vector3(0.95, 0, 0).rotated(Vector3.UP, TAU * i / 5.0)
		_stars.add_child(node)


## Drawing every fur layer into the shadow map is slow and looks the same.
func _plain_shadow(mesh: MeshInstance3D) -> void:
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var caster := MeshInstance3D.new()
	caster.mesh = mesh.mesh
	caster.material_override = StandardMaterial3D.new()
	caster.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	mesh.add_child(caster)


func _polish(mesh: MeshInstance3D) -> void:
	var mat := StandardMaterial3D.new()
	mat.clearcoat_enabled = true
	mat.clearcoat_roughness = 0.15
	if mesh.name.begins_with("Tongue"):
		mat.albedo_color = Color(0.05, 0.22, 0.52)  # not pink: the red team's balls are
		mat.roughness = 0.25
	elif mesh.name.begins_with("Teeth"):
		mat.albedo_color = Color(1.0, 0.96, 0.85)
		mat.emission_enabled = true
		mat.emission = Color(0.30, 0.27, 0.22)
		mat.roughness = 0.2
	else:
		mat.albedo_color = Color(0.98, 0.84, 0.56)
		mat.roughness = 0.4
	mesh.set_surface_override_material(0, mat)


func _coat(count: int, length: float, a: Color, b: Color) -> ShaderMaterial:
	var next: ShaderMaterial = null
	for i in range(count - 1, -1, -1):
		var mat := ShaderMaterial.new()
		mat.shader = FUR
		mat.set_shader_parameter("shell", float(i) / (count - 1))
		mat.set_shader_parameter("fur_length", length)
		mat.set_shader_parameter("base_colour", a)
		mat.set_shader_parameter("tip_colour", b)
		mat.set_shader_parameter("belly_colour", belly)
		mat.next_pass = next
		_fur.append(mat)
		next = mat
	return next


# -- what the game can ask for ---------------------------------------------

func mouth_open() -> bool:
	return _gape > 0.0 or (wants_food and _shut <= 0.0)


func mouth_centre() -> Vector3:
	return _model.to_global(Vector3(0, -0.24, 0.75))


## Half width and half height of the mouth, in world units.
func mouth_reach() -> Vector2:
	return Vector2(0.62, 0.48) * _model.global_basis.get_scale().x


func body_centre() -> Vector3:
	return _model.to_global(Vector3(0, 0.1, 0.2))


func body_reach() -> float:
	return 1.2 * _model.global_basis.get_scale().x


func grow_to(size: float) -> void:
	_size.target = size


func eat() -> void:
	mood = Mood.HAPPY
	_chew = 0.75
	_squash.kick(-3.2)
	_nod.kick(-1.6)


## A ball bounced off: from is -1 for the left side to 1 for the right.
func refuse(from: float) -> void:
	mood = Mood.GRUMPY
	_squash.kick(-2.4)
	_lean.kick(-from * 3.2)
	_shut = maxf(_shut, 0.25)


func celebrate() -> void:
	mood = Mood.HAPPY
	wants_food = true
	_hop.kick(7.0)


func sulk() -> void:
	mood = Mood.SAD
	wants_food = false


# -- silly moments ------------------------------------------------------------

func _fresh() -> Tween:
	if _act != null:
		_act.kill()
	_act = create_tween()
	return _act


## Everything back to normal at once.
func compose() -> void:
	if _act != null:
		_act.kill()
	_off = Vector3.ZERO
	_turn = Vector3.ZERO
	_gape = 0.0
	_dizzy = 0.0
	_giggle = 0.0
	_hot = 0.0


## Hit too often: the eyes spin and stars circle around the head.
func daze(seconds: float) -> void:
	_dizzy = seconds


func giggle(seconds: float) -> void:
	mood = Mood.HAPPY
	_giggle = seconds


func burp() -> void:
	_gape = 0.9
	_squash.kick(3.0)
	_nod.kick(5.0)


## Ate a chili: hops about with fire coming out of the mouth.
func burn(seconds: float) -> void:
	_gape = seconds
	_hot = seconds
	if _flame == null:
		_flame = Fire.flames(60, 0.55, 0.75, 0.14, 1.0)
		var skin: ShaderMaterial = (_flame.draw_pass_1 as QuadMesh).material
		skin.set_shader_parameter("cool", 1.0)
		var move: ParticleProcessMaterial = _flame.process_material
		move.direction = Vector3(0, 0.25, 1)
		move.spread = 20.0
		move.initial_velocity_min = 2.0
		move.initial_velocity_max = 4.0
		_flame.position = Vector3(0, -0.22, 0.95)
		_model.add_child(_flame)


## Takes off like a rocket, turns once in the air and drops down again.
func rocket() -> void:
	_gape = 1.1
	var t := _fresh()
	t.tween_property(self, "_off:y", 0.85, 0.5).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(self, "_turn:y", TAU, 0.85).from(0.0)
	t.tween_property(self, "_off:y", 0.0, 0.32).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_callback(func() -> void:
		_turn.y = 0.0
		_squash.kick(-5.0))


## Leans back for a second; the sneeze itself comes at its end.
func sneeze() -> void:
	_gape = 0.85
	var t := _fresh()
	t.tween_property(self, "_turn:x", -0.42, 0.9).set_trans(Tween.TRANS_SINE)
	t.tween_property(self, "_turn:x", 0.42, 0.07)
	t.tween_callback(_squash.kick.bind(-4.0))
	t.tween_property(self, "_turn:x", 0.0, 0.5).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


## Something blew at it: from is -1 for the left side to 1 for the right.
func sway(from: float) -> void:
	_lean.kick(-from * 6.0)
	_squash.kick(-1.5)


## Tumbles out of the picture, and after a while looks in again.
func fly_away(side: float) -> void:
	_gape = 1.4
	var size := maxf(scale.x, 0.1)
	var t := _fresh()
	t.tween_property(self, "_off", Vector3(side * 5.2, 1.6, 0) / size, 1.0).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.parallel().tween_property(self, "_turn:z", -side * TAU * 2.0, 1.0).from(0.0)
	t.tween_callback(func() -> void:
		_turn.z = side * 0.5
		_off = Vector3(side * 5.2, 0, 0) / size)
	t.tween_interval(0.9)
	t.tween_property(self, "_off:x", side * 2.7 / size, 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


# -- acting ------------------------------------------------------------------

func _process(delta: float) -> void:
	_clock += delta
	_chew = maxf(_chew - delta, 0.0)
	_shut = maxf(_shut - delta, 0.0)
	_gape = maxf(_gape - delta, 0.0)
	_dizzy = maxf(_dizzy - delta, 0.0)
	_giggle = maxf(_giggle - delta, 0.0)
	_hot = maxf(_hot - delta, 0.0)
	if _flame != null:
		_flame.emitting = _hot > 0.0
	if _hot > 0.0 and _hop.value <= 0.02 and _hop.speed <= 0.1:
		_hop.kick(3.4)
	_stars.visible = _dizzy > 0.0
	_stars.rotation.y += delta * 5.5
	for star: Node3D in _stars.get_children():
		star.rotation.y = -_stars.rotation.y  # always facing forwards

	if _chew > 0.0:
		_mouth.target = 0.22 + 0.22 * sin(_chew * 34.0)
	elif mouth_open():
		_mouth.target = 0.94 + 0.06 * sin(_clock * 6.0)
	else:
		_mouth.target = 0.0
	var m := clampf(_mouth.step(delta), -0.08, 1.12)
	for mesh in _keyed:
		mesh.set_blend_shape_value(0, m)

	var breath := 0.018 * sin(_clock * 2.3)
	if _giggle > 0.0:
		breath += 0.05 * sin(_clock * 42.0)
	var s := _squash.step(delta) + breath
	var size := _size.step(delta)
	_hop.step(delta)
	if _hop.value < 0.0 and _hop.speed < 0.0:
		_squash.kick(_hop.speed * 0.25)
		_hop.value = 0.0
		_hop.speed = 0.0
	position.y = _hop.value
	scale = Vector3(size * (1.0 - 0.55 * s), size * (1.0 + s), size * (1.0 - 0.55 * s))
	rotation.z = _lean.step(delta) * 0.25 + 0.015 * sin(_clock * 1.1)
	var reel := minf(_dizzy, 1.0)
	_model.position = Vector3(0.10 * reel * sin(_clock * 5.0), GROUND, 0) + _off
	_model.rotation = Vector3(_nod.step(delta) * 0.2 - 0.10 * m, 0.0, 0.16 * reel * sin(_clock * 5.0 + 1.0)) + _turn

	_act_eyes(delta)
	_act_limbs()
	var push := Vector3(-_lean.speed * 0.12, 0, -_nod.speed * 0.12).limit_length(1.2)
	for mat in _fur:
		mat.set_shader_parameter("push", push)


func _act_eyes(delta: float) -> void:
	var want := (_model.to_local(gaze) - Vector3(0, 0.62, 0.6)).normalized()
	want = Vector3(clampf(want.x, -0.6, 0.6), clampf(want.y, -0.5, 0.5), maxf(want.z, 0.4)).normalized()
	_look = _look.lerp(want, 1.0 - exp(-14.0 * delta)).normalized()
	_blink -= delta
	if _blink < -0.16:
		_blink = randf_range(1.4, 4.0)
	var lid: float = [0.10, 0.0, 0.28, 0.42, 0.50][mood]
	if _blink < 0.0:
		lid = lerpf(lid, 1.0, sin(-_blink / 0.16 * PI))
	var pupil: float = [0.45, 0.62, 0.55, 0.32, 0.60][mood]
	for eye in _eyes:
		eye.set_shader_parameter("look", _look)
		eye.set_shader_parameter("dizzy", float(_dizzy > 0.0))
		eye.set_shader_parameter("lid", lid)
		eye.set_shader_parameter("pupil", pupil)


func _act_limbs() -> void:
	var lift: float = [0.0, 0.04, 0.06, -0.09, 0.02][mood]
	var tilt: float = [0.0, 0.05, 0.12, -0.42, 0.45][mood]
	# Hungry monsters reach for food and happy ones wave both arms.
	var raise: float = [0.25, 1.15, 2.1, 0.5, 0.05][mood]
	var wave := sin(_clock * (11.0 if mood == Mood.HAPPY else 3.0)) * (0.35 if mood == Mood.HAPPY else 0.10)
	for side: float in [-1.0, 1.0]:
		# Blender's left is at +x once the model faces the camera.
		var key := "L" if side > 0.0 else "R"
		var arm: Transform3D = _rest["Arm" + key]
		var bend := Basis(Vector3.BACK, side * (raise + wave)) * Basis(Vector3.RIGHT, -0.35 * minf(raise, 1.0))
		_limb["Arm" + key].transform = Transform3D(bend * arm.basis, arm.origin)
		var brow: Transform3D = _rest["Brow" + key]
		_limb["Brow" + key].transform = Transform3D(Basis(Vector3.BACK, -side * tilt) * brow.basis, brow.origin + Vector3(0, lift, 0))

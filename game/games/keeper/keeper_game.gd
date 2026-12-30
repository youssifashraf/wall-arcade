class_name KeeperGame
extends WallGame
## Beat the Keeper: an octopus guards the goal. Both teams shoot at once, and
## a ball that lands in a gap between the arms is a goal for its colour.

const GOAL := Rect2(-3.5, -2.05, 7.0, 3.5)  # metres in the plane of the wall
const BALL := 0.13
const FAR := 8.6  # from the camera to the plane of the goal

var _keeper := Octopus.new()
var _net := ShaderMaterial.new()
var _pace := 0.7
var _sudden := false
var _streak := 0  # saves in a row
var _goals := 0
var _power_at: Array[float] = []  # seconds on the clock when octopus power comes
var _ink := CanvasLayer.new()
var _baby_at := 0.0  # seconds on the clock when the baby comes to help

const TEASES: Array[String] = ["TOO SLOW!", "HA HA HA!", "NOT TODAY!", "IS THAT ALL?", "EIGHT ARMS, BABY!", "BLEEEEH!"]
const LOSSES: Array[String] = ["NOOOOO!", "AWWWWT!", "MY NET!", "I WASN'T READY!", "WHO DID THAT?"]


func _build() -> void:
	_title = "BEAT THE KEEPER"
	if Program.settings.teams == "side":
		_wake_hint = "Red stands left, Blue stands right. Press SPACE!"
	_go_hint = "Shoot into the gaps between the arms!"
	_tune = "music_sea"
	_by_colour = true
	_look(Vector3(0, 0, FAR), Vector3.ZERO, 32)
	_sea()
	_goal()
	_keeper.position.z = -0.1
	_keeper.set_level(level)
	add_child(_keeper)
	_ink.layer = 0  # over the sea, under the scores
	add_child(_ink)


# -- the sea -----------------------------------------------------------------

func _sea() -> void:
	var back := CanvasLayer.new()
	back.layer = -1
	add_child(back)
	var sheet := ColorRect.new()
	sheet.set_anchors_preset(Control.PRESET_FULL_RECT)
	sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var water := ShaderMaterial.new()
	water.shader = preload("res://shaders/winter_back.gdshader") if Christmas.on() else preload("res://shaders/sea_back.gdshader")
	sheet.material = water
	back.add_child(sheet)
	var env := Environment.new()
	env.background_mode = Environment.BG_CANVAS
	env.background_canvas_max_layer = -1
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.45, 0.80, 1.0)
	env.ambient_light_energy = 0.75
	env.glow_enabled = true
	env.glow_intensity = 0.3
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color(0.92, 1.0, 0.92)
	sun.light_energy = 1.35
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 18.0
	sun.rotation_degrees = Vector3(-55, -28, 0)
	add_child(sun)

	var bed := PlaneMesh.new()
	bed.size = Vector2(40, 16)
	var sand := ShaderMaterial.new()
	sand.shader = preload("res://shaders/sea_sand.gdshader")
	sand.set_shader_parameter("snow", 1.0 if Christmas.on() else 0.0)
	var ground := MeshInstance3D.new()
	ground.mesh = bed
	ground.material_override = sand
	ground.position = Vector3(0, -2.12, -3.5)
	add_child(ground)
	if Christmas.on():  # the octopus plays in the snow
		for side: float in [-1.0, 1.0]:
			Christmas.snowman(self, Vector3(side * 4.05, -2.12, -0.4), 0.85, -side * 0.4, Color(0.05, 0.42, 0.25) if side < 0.0 else Color(0.42, 0.14, 0.55))
			Christmas.fir(self, Vector3(side * 5.0, -2.12, -2.6), 1.5)
			Christmas.fir(self, Vector3(side * 3.6, -2.12, -5.0), 1.3)
		Christmas.snowman(self, Vector3(0.9, -2.12, -5.5), 1.0, -0.1, Color(0.10, 0.25, 0.62))
		return
	_weeds()
	_corals()
	_bubbles()


func _weeds() -> void:
	var blade := QuadMesh.new()
	blade.size = Vector2(0.15, 1.0)
	blade.center_offset = Vector3(0, 0.5, 0)
	blade.subdivide_depth = 14
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_colors = true
	many.mesh = blade
	many.instance_count = 130
	var tones: Array[Color] = [Color(0.10, 0.55, 0.12), Color(0.35, 0.65, 0.08), Color(0.02, 0.42, 0.30)]
	for i in many.instance_count:
		var clump := i % 13
		var side := -1.0 if clump % 2 == 0 else 1.0
		var at := Vector3(side * (3.85 + 0.27 * (clump / 2)), -2.12, -0.3 - 0.33 * (clump / 2) * (clump % 3))
		at += Vector3(randf_range(-0.22, 0.22), 0, randf_range(-0.22, 0.22))
		var tall := randf_range(0.7, 2.1)
		many.set_instance_transform(i, Transform3D(Basis(Vector3.UP, randf_range(-0.7, 0.7)).scaled(Vector3(1, tall, 1)), at))
		many.set_instance_color(i, tones[clump % 3])
	var node := MultiMeshInstance3D.new()
	node.multimesh = many
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/seaweed.gdshader")
	node.material_override = mat
	add_child(node)


func _corals() -> void:
	var tones: Array[Color] = [Color(1.0, 0.28, 0.30), Color(1.0, 0.55, 0.12), Color(0.98, 0.35, 0.72), Color(1.0, 0.82, 0.25)]
	var tube := Octopus._tube_mesh()
	var spots: Array[Vector3] = [Vector3(-3.95, -2.15, 0.35), Vector3(3.95, -2.15, 0.45), Vector3(-2.5, -2.15, -1.9), Vector3(2.7, -2.15, -2.2), Vector3(0.4, -2.15, -2.8)]
	for n in spots.size():
		for k in 9:
			var mat := ShaderMaterial.new()
			mat.shader = preload("res://shaders/octopus.gdshader")
			mat.set_shader_parameter("suckers", false)
			mat.set_shader_parameter("colour", tones[n % 4])
			mat.set_shader_parameter("pale", tones[n % 4].lightened(0.4))
			mat.set_shader_parameter("thick", 0.085)
			mat.set_shader_parameter("thin", 0.05)
			var lean := Vector3(randf_range(-0.6, 0.6), 0, randf_range(-0.3, 0.3))
			var tall := randf_range(0.45, 1.0)
			mat.set_shader_parameter("p0", Vector3.ZERO)
			mat.set_shader_parameter("p1", Vector3(lean.x * 0.7, tall * 0.25, lean.z))
			mat.set_shader_parameter("p2", lean + Vector3(0, tall * 0.55, 0))
			mat.set_shader_parameter("p3", lean + Vector3(randf_range(-0.12, 0.12), tall, 0))
			var branch := MeshInstance3D.new()
			branch.mesh = tube
			branch.material_override = mat
			branch.custom_aabb = AABB(Vector3(-1.2, 0, -1), Vector3(2.4, 1.5, 2))
			branch.position = spots[n]
			add_child(branch)
	for spot: Vector3 in [Vector3(-3.4, -2.2, -1.1), Vector3(3.5, -2.2, -1.3), Vector3(-1.2, -2.25, -3.0)]:
		var noise := FastNoiseLite.new()
		noise.seed = int(spot.x * 7)
		noise.frequency = 0.9
		var rock := MeshInstance3D.new()
		rock.mesh = Shapes.lathe(PackedVector2Array([Vector2(0, 0.55), Vector2(0.3, 0.5), Vector2(0.55, 0.34), Vector2(0.72, 0.1), Vector2(0.78, -0.2)]), 40, 0.25, noise)
		rock.material_override = Castle._stone(Color(0.32, 0.42, 0.55), 0.0, 0.7)
		rock.position = spot
		add_child(rock)


func _bubbles() -> void:
	var ball := Shapes.star(0.05)  # round bubbles look just like balls to the camera
	ball.surface_set_material(0, _bubble_skin())
	var move := ParticleProcessMaterial.new()
	move.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	move.emission_box_extents = Vector3(5.0, 0.1, 1.5)
	move.direction = Vector3.UP
	move.spread = 4.0
	move.initial_velocity_min = 0.4
	move.initial_velocity_max = 0.9
	move.gravity = Vector3.ZERO
	move.scale_min = 0.3
	move.scale_max = 1.6
	move.turbulence_enabled = true
	move.turbulence_noise_strength = 0.35
	var fx := GPUParticles3D.new()
	fx.amount = 60
	fx.lifetime = 7.0
	fx.preprocess = 7.0
	fx.process_material = move
	fx.draw_pass_1 = ball
	fx.position = Vector3(0, -2.4, -1.2)
	fx.visibility_aabb = AABB(Vector3(-7, -1, -4), Vector3(14, 9, 8))
	add_child(fx)


func _bubble_skin() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.75, 0.95, 1.0, 0.28)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 0.05
	mat.rim_enabled = true
	mat.rim = 1.0
	return mat


func _burst_bubbles(at: Vector3) -> void:
	var bit := Shapes.star(0.07)
	bit.surface_set_material(0, _bubble_skin())
	var move := ParticleProcessMaterial.new()
	move.direction = Vector3(0, 0.6, 0.6)
	move.spread = 90.0
	move.initial_velocity_min = 0.6
	move.initial_velocity_max = 3.2
	move.damping_min = 2.0
	move.damping_max = 4.0
	move.gravity = Vector3(0, 1.8, 0)
	move.scale_min = 0.4
	move.scale_max = 1.6
	_burst(at, 36, 1.3, bit, move)


func _goal() -> void:
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color(1.0, 0.97, 0.90)
	paint.roughness = 0.25
	paint.clearcoat_enabled = true
	var left := GOAL.position.x
	var right := GOAL.end.x
	var top := GOAL.end.y
	for bar: Array in [[Vector3(left, -2.2, 0), Vector3(left, top, 0)], [Vector3(right, -2.2, 0), Vector3(right, top, 0)], [Vector3(left, top, 0), Vector3(right, top, 0)]]:
		var a: Vector3 = bar[0]
		var b: Vector3 = bar[1]
		var rod := CapsuleMesh.new()
		rod.radius = 0.075
		rod.height = a.distance_to(b) + 0.15
		var post := MeshInstance3D.new()
		post.mesh = rod
		post.material_override = paint
		post.position = (a + b) * 0.5
		post.rotation.z = 0.0 if a.x == b.x else PI / 2.0
		add_child(post)
	var sheet := PlaneMesh.new()
	sheet.size = Vector2(7.1, 3.6)
	sheet.orientation = PlaneMesh.FACE_Z
	sheet.subdivide_width = 70
	sheet.subdivide_depth = 36
	_net.shader = preload("res://shaders/net.gdshader")
	var net := MeshInstance3D.new()
	net.mesh = sheet
	net.material_override = _net
	net.position = Vector3(0, GOAL.get_center().y, -0.75)
	net.custom_aabb = AABB(Vector3(-4, -2, -2), Vector3(8, 4, 3))
	add_child(net)


# -- stages ------------------------------------------------------------------

func _on_wake() -> void:
	_pace = 0.7
	_sudden = false
	_streak = 0
	_goals = 0
	_keeper.calm()
	for blot in _ink.get_children():
		blot.queue_free()


func _on_play() -> void:
	_power_at = [round_length * 0.72, round_length * 0.44, minf(round_length * 0.18, FRENZY)]
	_later(1.2, _keeper_says.bind("COME ON, TRY!", "laugh_6", 1.0))
	_baby_at = round_length * _by_level(0.35, 0.80, 0.94)


func _process(delta: float) -> void:
	super(delta)
	_keeper.phase += delta * _pace


func _run_round(delta: float) -> void:
	# The keeper wakes up slowly and is wild at the end.
	_pace = lerpf(1.6, 0.95, time_left / round_length) * _by_level(0.75, 1.1, 1.5)
	if _keeper.is_dizzy():
		_pace *= 0.35
	if _keeper.baby() == null and time_left < _baby_at:
		_keeper.bring_baby(true)
		_hud.message("BABY HELPS!", Color(0.45, 1.0, 0.75), 1.4)
		_sounds.play("spring")
		_later(0.6, _baby_says.bind("MUMMY, I HELP!", "hiya", 1.2))
	if not _power_at.is_empty() and time_left < _power_at[0]:
		_power_at.pop_front()
		_keeper.power(_by_level(3.0, 4.5, 6.0))
		_hud.message("OCTOPUS POWER!", Color(0.45, 0.95, 1.0), 1.4)
		_shake = 0.8
		_keeper_says("GRRRRR!", "laugh_low", 1.2)
	if not _sudden and _tick_clock(delta):
		if _winner() >= 0:
			_finish()
		else:
			_sudden = true
			_hud.message("NEXT GOAL WINS!", Color(1, 0.88, 0.2), 1.6)
			_sounds.play("golden")


func _on_finish(_w: int) -> void:
	_pace = 0.5
	_keeper.beaten()
	_later(2.6, func() -> void:
		var proud := _goals < 6
		_keeper.tease(2.0 if proud else 0.0)
		_keeper_says("I AM THE BEST KEEPER!" if proud else "I NEED A HOLIDAY...", "laugh_big" if proud else "sob", 2.2), Stage.RESULT)


# -- what the keeper says ------------------------------------------------------

func _keeper_says(text: String, sound: String, hold := 0.8) -> void:
	_say("keeper", _keeper.crown_spot(), text, sound, 0.9, hold)


func _baby_says(text: String, sound: String, hold := 0.8) -> void:
	if _keeper.baby() != null:
		_say("baby", _keeper.baby().crown_spot() - Vector3(0, 0.45, 0), text, sound, 1.6, hold)


## A cloud of ink hides a part of the goal for a moment.
func _squirt() -> void:
	_sounds.play("toot_1", 2.0, 0.1)
	_keeper_says("OOPS! INK!", _sounds.pick(Sounds.LAUGHS), 1.2)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/splat.gdshader")
	mat.set_shader_parameter("seed", randf() * 100.0)
	mat.set_shader_parameter("paint", Color(0.09, 0.05, 0.20))
	var blot := Sprite2D.new()
	blot.texture = SplatGame._square()
	blot.material = mat
	blot.position = _camera.unproject_position(_keeper.crown_spot() - Vector3(0, 1.1, 0))
	blot.scale = Vector2.ONE * 1150.0 / 8.0
	_ink.add_child(blot)
	var t := blot.create_tween()
	t.tween_method(func(u: float) -> void: mat.set_shader_parameter("grow", u), 0.1, 1.0, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_method(func(u: float) -> void: mat.set_shader_parameter("run", u), 0.0, 1.0, _by_level(0.8, 1.6, 2.4))
	t.tween_method(func(u: float) -> void: mat.set_shader_parameter("grow", u), 1.0, 0.0, 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	t.tween_callback(blot.queue_free)


func _on_save(arm: int) -> void:
	_streak += 1
	if arm == Octopus.ARMS:
		_keeper.bonk(1.5)
		_sounds.play("boing", 0.0, 0.1)
		_sounds.play("dizzy", -5.0)
		_keeper_says(["AWWWWT! MY HEAD!", "BONK!", "I SEE FISH..."].pick_random(), _sounds.pick(Sounds.OWS), 1.2)
	elif _streak == 4:
		_keeper.wear_glasses(true)
		_keeper.tease(1.8)
		_keeper_says("I AM SO COOL!", "laugh_low", 1.6)
	elif _streak == 1 or _streak % 3 == 0 or randf() < 0.3:
		_keeper.tease(1.1)
		_keeper_says(TEASES.pick_random(), _sounds.pick(Sounds.LAUGHS), 0.9)


func _on_goal() -> void:
	_streak = 0
	_goals += 1
	_keeper.wear_glasses(false)
	if _goals % int(_by_level(5, 3, 3)) == 0:
		_later(0.7, _squirt)
	_keeper_says(LOSSES.pick_random(), ["nonono", "sob", _sounds.pick(Sounds.OWS)].pick_random(), 1.0)


# -- balls -------------------------------------------------------------------

func _wake_hit(place: Vector2) -> void:
	_sounds.play("bubbles")
	_burst_bubbles(_behind(place, FAR - 0.4))
	_keeper.watch(_behind(place, FAR))


func _play_hit(place: Vector2, age: float, team: int) -> void:
	var spot := _behind(place, FAR)
	var inside := GOAL.grow(-0.05).has_point(Vector2(spot.x, spot.y))
	# The ball touched the wall a moment ago, so the arms of that moment count.
	var arm := _keeper.covers(Vector2(spot.x, spot.y), _keeper.phase - age * _pace, BALL, _keeper.shift_at(age)) if inside else -1
	var small := _keeper.baby_covers(Vector2(spot.x, spot.y), _keeper.phase - age * _pace, BALL) if inside and arm < 0 else -1
	var grabbed := false
	if inside and arm < 0 and small < 0:
		arm = _keeper.snatch(Vector2(spot.x, spot.y), _keeper.phase - age * _pace, BALL, _keeper.shift_at(age))
		grabbed = arm >= 0
	if inside:
		_keeper.expect(Vector2(spot.x, spot.y))
	if _keeper.baby() != null:
		_keeper.baby().watch(spot)
	_keeper.watch(spot)
	_burst_bubbles(spot + Vector3(0, 0, 0.3))
	_sounds.play("splash", -6.0, 0.15)
	var ball_node := _ball(team)
	ball_node.position = spot + Vector3(0, 0, 0.6)
	var t := ball_node.create_tween()
	if not inside or arm >= 0 or small >= 0:
		# It sinks a little and shrinks. If it flew off, the camera would take it for a ball.
		t.tween_property(ball_node, "position:y", spot.y - 0.35, 0.6)
		t.parallel().tween_property(ball_node, "scale", Vector3.ONE * 0.01, 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
		t.tween_callback(ball_node.queue_free)
		if arm >= 0:
			_keeper.saved(arm)
			_sounds.play("slap", 0.0, 0.1)
			_hud.points_at(place, "GRABBED!" if grabbed else "SAVED!", Color(0.90, 0.72, 1.0))
			_shake = maxf(_shake, 0.4)
			_on_save(arm)
		elif small >= 0:
			_keeper.baby().saved(small)
			_sounds.play("slap", -3.0, 0.1, 1.4)
			_hud.points_at(place, "SAVED!", Color(0.70, 1.0, 0.85))
			if small == Octopus.ARMS:
				_keeper.baby().bonk(1.4)
				_baby_says("AWWWT! MUMMY!", _sounds.pick(Sounds.OWS), 1.0)
			else:
				_keeper.baby().tease(1.0)
				_baby_says(["I DID IT!", "HEE HEE!", "BLEEEH!", "ME TOO!"].pick_random(), ["yay", "laugh_3", "laugh_7", "kid"].pick_random(), 0.9)
		return
	t.tween_property(ball_node, "position:z", -1.25, 0.14)
	t.tween_property(ball_node, "position", Vector3(spot.x, -1.95, -0.55), 0.9).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	t.tween_property(ball_node, "scale", Vector3.ONE * 0.01, 0.3).set_delay(0.8)
	t.tween_callback(ball_node.queue_free)
	_net.set_shader_parameter("dent", Vector2(spot.x, spot.y - GOAL.get_center().y))
	create_tween().tween_method(func(u: float) -> void: _net.set_shader_parameter("depth", u), 1.1, 0.0, 1.1).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	_keeper.beaten()
	_on_goal()
	_sounds.play("goal", -3.0)
	_shake = maxf(_shake, 0.7)
	if team < 0:
		_hud.points_at(place, "WHOSE BALL?", Color.WHITE)  # colour not recognised
		return
	points[team] += 1
	_hud.score(team, points[team])
	_hud.points_at(place, "GOAL!", COLOURS[team].lightened(0.45))
	if _sudden:
		_finish()


func _ball(team: int) -> MeshInstance3D:
	var star := Shapes.star(0.26)  # a starfish, not a ball: the camera must not count it
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color.WHITE if team < 0 else COLOURS[team]
	mat.roughness = 0.2
	mat.emission_enabled = true
	mat.emission = mat.albedo_color * 0.35
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	star.surface_set_material(0, mat)
	var node := MeshInstance3D.new()
	node.mesh = star
	add_child(node)
	return node

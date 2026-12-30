class_name CastleGame
extends WallGame
## Castle Crash: each team knocks down the castle on its side. Magic builders
## put blocks back when a team slows down. First to flatten its castle wins.

const GOAL := 85  # percent of blocks knocked out
const MEGA_EVERY := 14.0  # seconds between mega fireballs
const MEGA := 1.7  # how much stronger they are

var _castles: Array[Castle] = []
var _quiet: Array[float] = [0.0, 0.0]
var _rumble := 0.0
var _patience := 5.0  # seconds without a hit before the builders start
var _mend_every := 0.9
var _mega_wait := 0.0
var _megas: Array[Node3D] = [null, null]  # waiting for each team's next throw
var _kings: Array[King] = []
var _taunt: Array[float] = [0.0, 0.0]  # seconds until the king makes fun again
var _begged: Array[int] = [0, 0]
var _hits: Array[int] = [0, 0]

const THRONE := Vector3(0, 6 * Castle.ROW, 0.0)
const PITCH: Array[float] = [0.85, 1.12]
const TAUNTS: Array[Array] = [["NA NA NA NAAA!", "laugh_2"], ["YOU THROW LIKE A CHICKEN!", "laugh_8"], ["MY CASTLE IS STRONG!", "laugh_low"], ["CAN'T CATCH ME!", "laugh_6"], ["IS THAT ALL?", "yawn"], ["EXCUSE ME...", "toot_1"]]
const MISSES: Array[String] = ["MISSED ME!", "HA HA! MISSED!", "OVER HERE!"]


func _build() -> void:
	_title = "CASTLE CRASH"
	_go_hint = "Knock your castle down. Aim low!"
	_tune = "music_castle"
	_patience = _by_level(8.0, 5.0, 3.0)
	_mend_every = _by_level(1.5, 0.9, 0.55)
	_look(Vector3(0, 2.2, 11.6), Vector3(0, 1.55, 0), 33)
	_world()
	for i in 2:
		var c := Castle.new()
		c.tint = Color(0.93, 0.62, 0.46) if i == 0 else Color(0.55, 0.68, 0.92)
		c.roof = COLOURS[i]
		c.position = Vector3(-2.65 if i == 0 else 2.65, -0.35, 0)
		c.rotation.y = 0.16 if i == 0 else -0.16
		add_child(c)
		_castles.append(c)
		var king := King.new()
		king.robe = Color(0.42, 0.12, 0.66) if i == 0 else Color(0.02, 0.45, 0.42)
		king.position = THRONE
		king.landed.connect(_king_landed.bind(i))
		c.add_child(king)
		_kings.append(king)


func _world() -> void:
	var sun := DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.95, 0.90) if Christmas.on() else Color(1.0, 0.86, 0.68)
	sun.light_energy = 1.45
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 22.0
	sun.rotation_degrees = Vector3(-38, 38, 0)
	add_child(sun)
	var paint := ShaderMaterial.new()
	paint.shader = preload("res://shaders/sky.gdshader")
	paint.set_shader_parameter("top_colour", Color(0.16, 0.25, 0.78))
	paint.set_shader_parameter("horizon_colour", Color(1.0, 0.62, 0.48))
	paint.set_shader_parameter("ground_colour", Color(0.98, 0.72, 0.66))
	Christmas.winter_sky(paint)
	var sky := Sky.new()
	sky.sky_material = paint
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.80, 0.70, 0.88)
	env.ambient_light_energy = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_white = 5.0
	env.ssao_enabled = true
	env.ssao_radius = 0.5
	env.ssao_intensity = 2.2
	env.glow_enabled = true
	env.glow_intensity = 0.35
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.12
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)
	_clouds(-3.1, 2.0, -16.0, 520, Vector2(0.55, 1.5), 13.0)
	# Small islands far away give the sky its depth.
	for spot: Vector3 in [Vector3(-9.5, 4.4, -18), Vector3(8.8, 5.4, -21), Vector3(1.4, 2.7, -26), Vector3(-3.6, 6.0, -32)]:
		var far := MeshInstance3D.new()
		var outline := PackedVector2Array([Vector2(0, 0.25), Vector2(0.8, 0.2), Vector2(1.4, 0.0), Vector2(1.2, -0.5), Vector2(0.6, -1.3), Vector2(0, -2.0)])
		var noise := FastNoiseLite.new()
		noise.seed = int(spot.x * 10)
		noise.frequency = 0.8
		far.mesh = Shapes.lathe(outline, 32, 0.35, noise)
		far.material_override = Castle._stone(Color(0.72, 0.56, 0.60), 0.0, 1.0)
		far.position = spot
		add_child(far)
		var bob := far.create_tween().set_loops()
		bob.tween_property(far, "position:y", spot.y + 0.35, 4.0 + absf(spot.x) * 0.2).set_trans(Tween.TRANS_SINE)
		bob.tween_property(far, "position:y", spot.y, 4.0 + absf(spot.x) * 0.2).set_trans(Tween.TRANS_SINE)


func _clouds(y: float, near: float, far: float, count: int, sizes: Vector2, spread: float) -> void:
	var ball := SphereMesh.new()
	ball.radial_segments = 20
	ball.rings = 10
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = ball
	many.instance_count = count
	for i in count:
		var z := lerpf(near, far, pow(randf(), 1.3))
		var size := randf_range(sizes.x, sizes.y) * (1.0 + maxf(-z, 0.0) * 0.06)
		var at := Vector3(randf_range(-1, 1) * (spread * 0.6 + maxf(-z, 0.0) * 0.8), y + randf_range(-0.5, 0.35), z)
		many.set_instance_transform(i, Transform3D(Basis().scaled(Vector3(size * 1.7, size, size * 1.3)), at))
	var node := MultiMeshInstance3D.new()
	node.multimesh = many
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/cloud_puff.gdshader")
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)


# -- stages ------------------------------------------------------------------

func _on_wake() -> void:
	_hud.unit = "%"
	for c in _castles:
		c.rebuild()
	for king in _kings:
		king.reset(THRONE)


func _on_play() -> void:
	_quiet = [0.0, 0.0]
	_mega_wait = 10.0
	_taunt = [2.5, 5.0]
	_begged = [0, 0]
	_hits = [0, 0]


func _run_round(delta: float) -> void:
	_mega_wait -= delta
	if _mega_wait <= 0.0:
		_mega_wait = MEGA_EVERY
		_light_megas()
	for i in 2:
		_taunt[i] -= delta
		if _taunt[i] <= 0.0 and not _kings[i].in_air:
			_taunt[i] = randf_range(7.0, 11.0)
			_mock(i)
		_quiet[i] += delta
		if _quiet[i] > _patience:
			_quiet[i] = _patience - _mend_every
			if _castles[i].mend():
				_sounds.play("tick", -10.0, 0.2)
	if _tick_clock(delta) or maxi(points[0], points[1]) >= GOAL:
		_finish()


func _on_finish(winner: int) -> void:
	for i in 2:
		_take_mega(i)
		if winner < 0 or winner == i:
			# The last stones go in one big blast.
			for y: float in [0.3, 1.2, 2.2]:
				_castles[i].strike(_castles[i].global_position + Vector3(0, y, 0.6), Vector3(0, 0.1, -1))
				Fire.explode(self, _castles[i].global_position + Vector3(randf_range(-0.9, 0.9), y, 0.8), 1.5)
	_sounds.play("collapse")
	_shake = 1.0
	_later(2.7, func() -> void:
		for i in 2:
			var beaten := winner < 0 or winner == i
			if beaten:
				_kings[i].surrender()
			else:
				_kings[i].cheer(6.0)
			_kings[i].face.talk(1.5)
			_say(i, _kings[i].head(), "I GIVE UP!" if beaten else "MY CASTLE STANDS!", "sob" if beaten else "laugh_big", PITCH[i], 2.2), Stage.RESULT)


# -- kings ---------------------------------------------------------------------

func _mock(i: int) -> void:
	var king := _kings[i]
	var line: Array = TAUNTS.pick_random()
	king.cheer(1.4)
	king.face.tease(1.6)
	_say(i, king.head(), line[0], line[1], PITCH[i], 1.3)


func _king_landed(depth: float, i: int) -> void:
	if depth < 0.3:
		return
	var king := _kings[i]
	king.face.daze(1.3)
	_puff(king.global_position + Vector3(0, 0.1, 0.3), Color(0.9, 0.85, 0.8), 14, 0.05, 2.5)
	_sounds.play("spring", -4.0, 0.1)
	_say(i, king.head(), ["AWWWWT! MY BOTTOM!", "OUCHIE!", "WHO TURNED OFF THE FLOOR?", "MY CROWN!"].pick_random(), _sounds.pick(Sounds.OWS), PITCH[i], 1.1)


## What the fireball does to the king: near him he takes off, otherwise he may
## laugh at a miss or start to worry about his castle.
func _tell_king(i: int, at: Vector3, touched: bool, mega: bool) -> void:
	var king := _kings[i]
	_taunt[i] = maxf(_taunt[i], 2.5)
	if touched and king.middle().distance_to(at) < (1.7 if mega else 0.95):
		if not king.in_air:
			king.launch(7.2 if mega else randf_range(4.2, 5.4))
			_say(i, king.head(), "WAAAAAH!", "fall_1" if mega else "fall_2", PITCH[i] * 1.1, 0.8)
	elif not touched and not king.in_air:
		king.cheer(1.0)
		king.face.tease(1.2)
		_say(i, king.head(), MISSES.pick_random(), _sounds.pick(Sounds.LAUGHS), PITCH[i], 1.0)
	elif points[i] >= 30 * (_begged[i] + 1) and not king.in_air:
		_begged[i] += 1
		king.worry(1.8)
		king.face.talk(1.2)
		_say(i, king.head(), ["NO NO NO!", "STOP IT, PLEASE!", "HEEEELP!"][mini(_begged[i] - 1, 2)], "nonono", PITCH[i], 1.2)


func _free_donkey(i: int) -> void:
	var donkey := Donkey.new()
	add_child(donkey)
	var side := -1.0 if i == 0 else 1.0
	donkey.fly(_castles[i].global_position + Vector3(0, 1.0, 0.9), side)
	_sounds.voice("donkey", "donkey")
	_hud.say("donkey", _camera.unproject_position(donkey.position) - Vector2(0, 170), "HEE-HAAAAW!", 1.2)


## Both teams get theirs at the same moment, so it stays fair.
func _light_megas() -> void:
	_hud.message("MEGA FIREBALL!", Color(1.0, 0.55, 0.1), 1.3)
	_sounds.play("golden")
	for i in 2:
		if _megas[i] != null:
			continue
		var side := -1.0 if i == 0 else 1.0
		var orb := Node3D.new()
		orb.position = Vector3(side * 0.42, 1.75, 1.6)
		var core := MeshInstance3D.new()
		var ball_mesh := Shapes.star(0.30)  # a round one would look like a real ball
		var hot := StandardMaterial3D.new()
		hot.albedo_color = COLOURS[i]
		hot.emission_enabled = true
		hot.emission = COLOURS[i]
		hot.emission_energy_multiplier = 1.6
		hot.roughness = 0.2
		hot.cull_mode = BaseMaterial3D.CULL_DISABLED
		ball_mesh.surface_set_material(0, hot)
		core.mesh = ball_mesh
		core.position.z = 0.35  # in front of its own flames
		orb.add_child(core)
		orb.add_child(Fire.flames(46, 0.6, 0.52, 0.20, 1.0))
		add_child(orb)
		orb.scale = Vector3.ONE * 0.05
		var t := orb.create_tween()
		t.tween_property(orb, "scale", Vector3.ONE, 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		var beat := core.create_tween().set_loops()
		beat.tween_property(core, "scale", Vector3.ONE * 1.18, 0.3).set_trans(Tween.TRANS_SINE)
		beat.tween_property(core, "scale", Vector3.ONE, 0.3).set_trans(Tween.TRANS_SINE)
		_megas[i] = orb


## True if this team had one waiting; it is used up.
func _take_mega(i: int) -> bool:
	if _megas[i] == null:
		return false
	_megas[i].queue_free()
	_megas[i] = null
	return true


func _floor_under(king: King) -> float:
	var from := king.global_position + Vector3(0, 0.5, 0)
	var query := PhysicsRayQueryParameters3D.create(from, from + Vector3(0, -9, 0))
	var found := get_world_3d().direct_space_state.intersect_ray(query)
	var castle: Node3D = king.get_parent()
	return castle.to_local(found.position).y if found else 0.0


func _physics_process(delta: float) -> void:
	if stage != Stage.PLAY and stage != Stage.RESULT:
		return
	for i in 2:
		_kings[i].stand(_floor_under(_kings[i]), delta)
		var fresh := _castles[i].check()
		if fresh > 0 and _now > _rumble:
			_rumble = _now + 0.35
			_sounds.play("crumble", -9.0 + minf(fresh, 9.0), 0.15)
		if stage == Stage.PLAY and _castles[i].percent() != points[i]:
			var up := _castles[i].percent() > points[i]
			points[i] = _castles[i].percent()
			_hud.score(i, points[i], up)


# -- balls -------------------------------------------------------------------

func _wake_hit(place: Vector2) -> void:
	var i := 0 if place.x < 960 else 1
	_fireball(place, i, false)


func _play_hit(place: Vector2, _age: float, _team: int) -> void:
	var i := 0 if place.x < 960 else 1
	_quiet[i] = 0.0
	_fireball(place, i, true)


## The ball flies on into the picture as a fireball and hits whatever is there.
func _fireball(place: Vector2, side: int, real: bool) -> void:
	var from := _behind(place, 5.0)
	var ahead := _camera.project_ray_normal(place)
	var query := PhysicsRayQueryParameters3D.create(from, from + ahead * 9.0)
	var found := get_world_3d().direct_space_state.intersect_ray(query)
	var at: Vector3 = found.position if found else from + ahead * 14.0
	# A throw that misses the castle does not waste the mega fireball.
	var waiting := _megas[side].global_position if _megas[side] != null else from
	var mega := real and not found.is_empty() and _take_mega(side)
	var power := (MEGA if mega else 1.0) * _by_level(1.12, 1.0, 0.85)
	_sounds.play("whoosh", -6.0, 0.1)
	Fire.ball(self, waiting if mega else from, at, 0.16 if found else 0.6, 2.4 if mega else 1.0, func() -> void:
		if real and stage == Stage.PLAY:
			_tell_king(side, at, not found.is_empty(), mega)
		if found.is_empty():
			return
		Fire.explode(self, at - ahead * 0.15, 2.0 if mega else 1.0)
		if mega:
			_hud.points_at(place, "MEGA!", Color(1.0, 0.75, 0.15))
			_sounds.play("collapse", -4.0)
		_puff(at, Color(0.95, 0.86, 0.74), 16, 0.06, 3.6)
		_sounds.play("boom", 0.0, 0.12)
		_sounds.play("stone_%d" % randi_range(1, 3), -4.0, 0.12)
		_shake = maxf(_shake, 1.2 if mega else 0.6)
		if real and stage == Stage.PLAY:
			_castles[side].scorch(at)
			_castles[side].strike(at, ahead, power)
			_hits[side] += 1
			if mega or _hits[side] % 9 == 6:
				_free_donkey(side))


## Used by the automatic player: mostly aims at the castles.
func test_aim() -> Vector2:
	var c := _castles[randi() % 2]
	return _camera.unproject_position(c.global_position + Vector3(randf_range(-1.7, 1.7), randf_range(0.1, 2.9), 0))

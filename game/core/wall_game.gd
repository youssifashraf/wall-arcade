class_name WallGame
extends Node3D
## What every wall game shares: the stages of a match, scores, clock, balls from
## the camera (or the mouse while testing), screen shake and sparkle.

enum Stage { WAKE, COUNTDOWN, PLAY, RESULT }

const FRENZY := 15.0
const NAMES: Array[String] = ["RED", "BLUE"]
const COLOURS: Array[Color] = [Color(0.90, 0.10, 0.06), Color(0.05, 0.32, 0.92)]
const PARTY: Array[Color] = [Color(1, 0.2, 0.25), Color(1, 0.85, 0.1), Color(0.2, 0.7, 1), Color(0.35, 0.9, 0.35), Color(1, 0.4, 0.85)]

var stage := Stage.WAKE
var points: Array[int] = [0, 0]
var round_length := 90.0
var time_left := 90.0

var level := 1  # 0 easy, 1 medium, 2 hard
var _title := ""
var _wake_hint := "Press SPACE to start!"
var _go_hint := ""
var _tune := "music"
var _result_time := 9.0
var _by_colour := false  # teams share the wall, so the ball's colour matters
var _now := 0.0
var _stage_time := 0.0
var _count := 0
var _shake := 0.0
var _camera := Camera3D.new()
var _hud := GameHud.new()
var _sounds := Sounds.new()


# -- for each game to fill in ------------------------------------------------

func _build() -> void:
	pass


func _on_wake() -> void:
	pass


func _on_countdown() -> void:
	pass


func _on_play() -> void:
	pass


func _run_round(_delta: float) -> void:
	pass


## winner is 0, 1, or -1 for a tie.
func _on_finish(_winner: int) -> void:
	pass


## A ball landed at this pixel before the match: only a warm-up.
func _wake_hit(_place: Vector2) -> void:
	pass


## age is how long ago the camera saw it land. team is -1 when nobody knows.
func _play_hit(_place: Vector2, _age: float, _team: int) -> void:
	pass


func _winner() -> int:
	return -1 if points[0] == points[1] else (0 if points[0] > points[1] else 1)


# -- the match ---------------------------------------------------------------

func _ready() -> void:
	randomize()
	level = Program.level
	add_child(_camera)
	add_child(_hud)
	_hud.setup(NAMES, COLOURS)
	add_child(_sounds)
	_build()
	if Christmas.on():
		add_child(Christmas.new())
	var look := Program.look(true)
	if look != null:
		add_child(look)
	Link.tell_grey(Program.settings.grey)
	Link.hit.connect(_from_camera)
	_wake()


func _exit_tree() -> void:
	Link.hit.disconnect(_from_camera)
	Link.tell_grey(false)


func _from_camera(place: Vector2, team: int, age: float) -> void:
	ball(place * get_viewport().get_visible_rect().size, age, team)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		# The mouse stands in for balls: left button red, right button blue.
		if event.button_index == MOUSE_BUTTON_LEFT:
			ball(event.position, 0.0, 0)
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			ball(event.position, 0.0, 1)
	elif event.is_action_pressed("ui_accept") and stage == Stage.WAKE:
		_countdown()


func ball(place: Vector2, age := 0.0, team := -1) -> void:
	if stage == Stage.PLAY:
		_play_hit(place, age, team if _by_colour else -1)
	elif stage == Stage.WAKE:
		_wake_hit(place)


func _wake() -> void:
	stage = Stage.WAKE
	Link.tell_stage("wake")
	points = [0, 0]
	_hud.show_scores(false)
	_hud.message("")
	_hud.title(_title)
	_hud.hint(_wake_hint)
	_on_wake()


func _countdown() -> void:
	stage = Stage.COUNTDOWN
	Link.tell_stage("countdown")
	_stage_time = 0.0
	_count = 4
	_hud.hint(_go_hint)
	_hud.title("")
	_hud.show_scores(true)
	time_left = round_length
	_hud.clock(ceili(time_left), false)
	for i in 2:
		_hud.score(i, 0, false)
	_on_countdown()


func _play() -> void:
	stage = Stage.PLAY
	Link.tell_stage("play")
	_hud.hint("")
	_hud.message("GO!", Color(0.45, 1.0, 0.35), 0.8)
	_sounds.start_music(_tune)
	_sounds.speak("voice_go")
	_on_play()


func _finish() -> void:
	stage = Stage.RESULT
	Link.tell_stage("result")
	_stage_time = 0.0
	_sounds.stop_music()
	_sounds.play("win", -4.0)
	_sounds.play("cheer", -10.0)
	var w := _winner()
	if w < 0:
		_hud.message("IT'S A TIE!", Color(1, 0.88, 0.2))
	else:
		_hud.message(NAMES[w] + " WINS!", Color(1, 0.86, 0.15))
		get_tree().create_timer(0.9).timeout.connect(_sounds.speak.bind("voice_win"))
	_on_finish(w)
	for i in 5:
		_confetti(_sky_spot())


func _process(delta: float) -> void:
	_now += delta
	_stage_time += delta
	_shake = maxf(_shake - delta * 2.4, 0.0)
	var wobble := _shake * _shake * 0.16
	_camera.h_offset = wobble * sin(_now * 61.0)
	_camera.v_offset = wobble * sin(_now * 73.0 + 1.0)
	match stage:
		Stage.COUNTDOWN:
			var n := 3 - int(_stage_time / 0.9)
			if n <= 0:
				_play()
			elif n != _count:
				_count = n
				_hud.message(str(n), Color.WHITE)
				_sounds.play("tick")
		Stage.PLAY:
			_run_round(delta)
		Stage.RESULT:
			if fmod(_stage_time, 1.5) < delta:
				_confetti(_sky_spot())
			if _stage_time > _result_time:
				if get_tree().current_scene == self:
					Program.open(Program.MENU)  # the children choose the next game
				else:
					_wake()


## Runs the clock; true when time is up. Games with turns do not call this.
func _tick_clock(delta: float) -> bool:
	var before := time_left
	time_left = maxf(time_left - delta, 0.0)
	_hud.clock(ceili(time_left), time_left <= 10.0)
	if time_left <= 10.0 and time_left > 0.0 and ceili(before) != ceili(time_left):
		_sounds.play("tick", -4.0)
	if before > FRENZY and time_left <= FRENZY:
		_sounds.music_speed(1.18)
	return time_left <= 0.0


# -- helpers -----------------------------------------------------------------

## A character in the scene says something, in a bubble and with a funny voice.
func _say(who: Variant, head: Vector3, text: String, file := "", pitch := 1.0, hold := 0.8) -> void:
	_hud.say(who, _camera.unproject_position(head), text, hold)
	if file != "":
		_sounds.voice(who, file, pitch)


## Does something a little later, unless the match has moved on by then.
func _later(seconds: float, what: Callable, during := Stage.PLAY) -> void:
	var t := create_tween()  # unlike a timer, it ends with the game
	t.tween_interval(seconds)
	t.tween_callback(func() -> void:
		if stage == during:
			what.call())


func _by_level(easy: float, medium: float, hard: float) -> float:
	return [easy, medium, hard][level]


func _look(from: Vector3, at: Vector3, fov: float) -> void:
	_camera.fov = fov
	_camera.position = from
	_camera.look_at(at)


func _on_screen(point: Vector3, reach: Vector2) -> Rect2:
	var mid := _camera.unproject_position(point)
	var x := absf(_camera.unproject_position(point + _camera.global_basis.x * reach.x).x - mid.x)
	var y := absf(_camera.unproject_position(point + _camera.global_basis.y * reach.y).y - mid.y)
	return Rect2(mid - Vector2(x, y), Vector2(x, y) * 2.0)


static func _inside(area: Rect2, place: Vector2, ease := 1.0) -> bool:
	return ((place - area.get_center()) / (area.size * 0.5 * ease)).length() <= 1.0


## The point this deep into the scene behind a pixel.
func _behind(place: Vector2, depth: float) -> Vector3:
	return _camera.project_position(place, depth)


## Somewhere in the upper part of the picture, for confetti.
func _sky_spot() -> Vector3:
	return _behind(Vector2(randf_range(200, 1720), randf_range(120, 420)), 7.0)


func _burst(at: Vector3, amount: int, life: float, mesh: Mesh, move: ParticleProcessMaterial) -> void:
	var fx := GPUParticles3D.new()
	fx.amount = amount
	fx.lifetime = life
	fx.one_shot = true
	fx.explosiveness = 0.95
	fx.process_material = move
	fx.draw_pass_1 = mesh
	fx.position = at
	fx.visibility_aabb = AABB(Vector3(-6, -6, -6), Vector3(12, 12, 12))
	add_child(fx)
	fx.emitting = true
	fx.finished.connect(fx.queue_free)


func _puff(at: Vector3, colour: Color, amount: int, size := 0.045, speed := 3.4) -> void:
	var bit := Shapes.star(size * 1.7)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = colour
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	bit.surface_set_material(0, mat)
	var move := ParticleProcessMaterial.new()
	move.direction = Vector3(0, 0.6, 1)
	move.spread = 65.0
	move.initial_velocity_min = speed * 0.3
	move.initial_velocity_max = speed
	move.gravity = Vector3(0, -7, 0)
	move.scale_min = 0.4
	move.scale_max = 1.3
	move.angle_min = -180.0
	move.angle_max = 180.0
	_burst(at, amount, 0.8, bit, move)


func _confetti(at: Vector3) -> void:
	var bit := QuadMesh.new()
	bit.size = Vector2(0.09, 0.055)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bit.material = mat
	var ramp := Gradient.new()
	ramp.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	ramp.offsets = PackedFloat32Array([0.0, 0.2, 0.4, 0.6, 0.8])
	ramp.colors = PackedColorArray(PARTY)
	var tex := GradientTexture1D.new()
	tex.gradient = ramp
	var move := ParticleProcessMaterial.new()
	move.color_initial_ramp = tex
	move.direction = Vector3(0, 1, 0.2)
	move.spread = 180.0
	move.initial_velocity_min = 1.0
	move.initial_velocity_max = 4.5
	move.gravity = Vector3(0, -2.2, 0)
	move.damping_min = 0.8
	move.damping_max = 1.8
	move.angle_max = 360.0
	move.particle_flag_rotate_y = true
	move.angular_velocity_min = -400.0
	move.angular_velocity_max = 400.0
	_burst(at, 130, 3.2, bit, move)

class_name XoGame
extends WallGame
## XO Race: no turns. Everybody throws at once, and a hit takes the square even
## if the other team has it. Three in a row wins the round; three rounds win.
## The camera tells the teams apart by the colour of their balls.

const WINS := 3
const STEP := 1.25
const LASTS := 12.0  # seconds a square stays lit on hard
const MIDDLE := Vector3(0, -0.36, 0)
const LINES: Array[Array] = [[0, 1, 2], [3, 4, 5], [6, 7, 8], [0, 3, 6], [1, 4, 7], [2, 5, 8], [0, 4, 8], [2, 4, 6]]
const GLASS := Color(0.35, 0.42, 1.0)
const NEON: Array[Color] = [Color(1.0, 0.06, 0.12), Color(0.04, 0.42, 1.0)]

var _tiles: Array[Node3D] = []
var _board: Array[int] = []
var _flips: Array[int] = []  # half turns each tile has made
var _moves: Array[Tween] = []
var _sudden := false  # time is up on a tie: the next round decides
var _wait := 0.0  # nobody can throw while this runs
var _signs: Array[Node3D] = []
var _back := ShaderMaterial.new()
var _lean := 0.0
var _slide := 0.0  # the board moves sideways on medium and hard
var _born: Array[float] = []  # when each square was taken; on hard they go out again
var _faces: Array[Array] = []  # [symbol, face]
var _sign_faces: Array[Face] = []
var _prank_wait := 0.0
var _pranks := 0
var _glad: Array[float] = [0.0, 0.0]  # how long each big sign still dances

const PITCH: Array[float] = [0.85, 1.2]
const ANGRY: Array[String] = ["AWWWWT!", "HEY! THAT WAS MINE!", "THIEF!", "GIVE IT BACK!", "NOT FAIR!"]


func _build() -> void:
	_title = "XO RACE"
	_wake_hint = "Red X stands left, Blue O stands right. Press SPACE!" if Program.settings.teams == "side" else "Red is X, Blue is O. Press SPACE to start!"
	_go_hint = "No turns! Get three in a row. You can steal squares!"
	_tune = "music_neon"
	_by_colour = true
	_look(Vector3(0, 0, 8.6), Vector3.ZERO, 32)
	_world()
	var glass := Shapes.rounded_box(Vector3(1.17, 1.17, 0.16), 0.06)
	for i in 9:
		var tile := Node3D.new()
		tile.position = _spot(i)
		var plate := MeshInstance3D.new()
		plate.mesh = glass
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://shaders/neon_tile.gdshader")
		mat.set_shader_parameter("line", GLASS)
		plate.material_override = mat
		tile.add_child(plate)
		add_child(tile)
		_tiles.append(tile)
		_board.append(-1)
		_flips.append(0)
		_moves.append(null)
		_born.append(0.0)
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var sign_node := _symbol(i, 0.62, 0.085)
		sign_node.position = Vector3(side * 3.12, -0.15, 0)
		add_child(sign_node)
		_signs.append(sign_node)
		Christmas.dress(sign_node, Vector3(0, [0.42, 0.66][i], 0.05), 0.55, -0.12)
		_sign_faces.append(_give_face(sign_node, 0.92, 0.17, i))


func _spot(i: int) -> Vector3:
	return MIDDLE + Vector3((i % 3 - 1) * STEP + _slide, (1 - i / 3) * STEP, 0)


func _world() -> void:
	var back := CanvasLayer.new()
	back.layer = -1
	add_child(back)
	var sheet := ColorRect.new()
	sheet.set_anchors_preset(Control.PRESET_FULL_RECT)
	sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_back.shader = preload("res://shaders/neon_back.gdshader")
	_back.set_shader_parameter("left_colour", NEON[0])
	_back.set_shader_parameter("right_colour", NEON[1])
	sheet.material = _back
	_back.set_shader_parameter("snow", 1.0 if Christmas.on() else 0.0)
	for side: float in [-1.0, 1.0]:
		Christmas.snowman(self, Vector3(side * 3.15, -2.25, -0.6), 0.66, -side * 0.3, Color(0.05, 0.42, 0.25) if side < 0.0 else Color(0.42, 0.14, 0.55))
	back.add_child(sheet)
	var env := Environment.new()
	env.background_mode = Environment.BG_CANVAS
	env.background_canvas_max_layer = -1
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.35, 0.35, 0.75)
	env.ambient_light_energy = 0.7
	env.glow_enabled = true
	env.glow_intensity = 0.75
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.0
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)
	for i in 2:
		var lamp := OmniLight3D.new()
		lamp.light_color = NEON[i].lightened(0.2)
		lamp.light_energy = 3.0
		lamp.omni_range = 7.0
		lamp.position = Vector3(-3.6 if i == 0 else 3.6, 1.6, 2.4)
		add_child(lamp)


func _tube(mesh: Mesh, mat: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	return node


func _symbol(team: int, size: float, thick: float) -> Node3D:
	var root := Node3D.new()
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/neon_tube.gdshader")
	mat.set_shader_parameter("colour", NEON[team])
	root.set_meta("glow", mat)
	if team == 0:
		for turn: float in [-1.0, 1.0]:
			var bar := CapsuleMesh.new()
			bar.radius = thick
			bar.height = size * 2.5
			var node := _tube(bar, mat)
			node.rotation.z = turn * PI / 4.0
			node.position.z = turn * thick * 0.5
			root.add_child(node)
	else:
		var ring := TorusMesh.new()
		ring.inner_radius = size - thick
		ring.outer_radius = size + thick
		ring.rings = 64
		ring.ring_segments = 20
		var node := _tube(ring, mat)
		node.rotation.x = PI / 2.0
		root.add_child(node)
	return root


func _give_face(mark: Node3D, size: float, front: float, team: int) -> Face:
	var face := Face.new(false, NEON[team].darkened(0.5))
	face.skin.set_shader_parameter("line_colour", NEON[team].lightened(0.55))
	var sticker := face.sticker(size)
	sticker.position.z = front
	mark.add_child(sticker)
	_faces.append([mark, face])
	mark.set_meta("face", face)
	return face


# -- stages ------------------------------------------------------------------

func _on_wake() -> void:
	_sudden = false
	for i in 9:
		_empty(i, 0.0)


func _on_play() -> void:
	_wait = 0.0
	_prank_wait = randf_range(10.0, 13.0)
	_pranks = randi() % 2


func _wake_hit(place: Vector2) -> void:
	_puff(_behind(place, 7.8), GLASS, 20, 0.04, 4.0)


func _run_round(delta: float) -> void:
	if _wait > 0.0:
		_wait -= delta  # the clock rests while a round is being celebrated
		return
	_slide = 0.52 * sin((round_length - time_left) * _by_level(0.0, 0.7, 1.3)) if not _sudden else _slide
	for i in 9:
		_tiles[i].position.x = _spot(i).x
		if level == 2 and _board[i] >= 0:
			_burn_out(i)
	_prank_wait -= delta
	if _prank_wait <= 0.0:
		_prank()
	if not _sudden and _tick_clock(delta):
		if _winner() >= 0:
			_finish()
		else:
			_sudden = true
			_hud.message("NEXT LINE WINS!", Color(1, 0.88, 0.2), 1.6)
			_sounds.play("golden")


func _process(delta: float) -> void:
	super(delta)
	# The light leans towards the team that holds more squares.
	var ahead := 0.0
	if stage == Stage.PLAY:
		ahead = clampf((_board.count(1) - _board.count(0)) / 3.0, -1.0, 1.0)
	_lean = lerpf(_lean, ahead, 1.0 - exp(-delta * 5.0))
	_back.set_shader_parameter("turn", _lean)
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var lit := 0.75 + 0.25 * _lean * side
		var mat: ShaderMaterial = _signs[i].get_meta("glow")
		mat.set_shader_parameter("power", lit)
		_signs[i].position.y = -0.15 + absf(sin(_now * 4.2 + i * 1.6)) * 0.28 * lit
		_signs[i].rotation.y = sin(_now * 2.1 + i) * 0.35
		_signs[i].scale = Vector3.ONE * (0.75 + 0.3 * lit)
		_glad[i] = maxf(_glad[i] - delta, 0.0)
		_signs[i].rotation.z = 0.35 * sin(_now * 15.0) * minf(_glad[i], 1.0)
	for k in range(_faces.size() - 1, -1, -1):
		if not is_instance_valid(_faces[k][0]):
			_faces.remove_at(k)
		else:
			(_faces[k][1] as Face).step(delta)


# -- balls -------------------------------------------------------------------

func _tile_at(place: Vector2) -> int:
	for i in 9:
		var half := _on_screen(_spot(i), Vector2.ONE * STEP * 0.5)
		if half.has_point(place):
			return i
	return -1


func _play_hit(place: Vector2, _age: float, team: int) -> void:
	if _wait > 0.0:
		return
	if team < 0:
		_puff(_behind(place, 7.8), Color.WHITE, 14, 0.04, 3.0)  # colour not recognised
		return
	_puff(_behind(place, 7.8), NEON[team].lightened(0.2), 20, 0.04, 4.0)
	var i := _tile_at(place)
	if i < 0 or _board[i] == team:
		if i >= 0:
			_wobble(i, 0.35)
		_sounds.play("tick", -6.0)
		return
	if _board[i] >= 0:
		_hud.points_at(place, "STOLEN!", NEON[team].lightened(0.45))
		_kick_off(i)
		_sign_says(1 - team, ANGRY.pick_random(), _sounds.pick(Sounds.OWS), -1.0)
	elif randf() < 0.3:
		_sign_says(team, ["YES!", "YEAH!", "HA HA!"].pick_random(), ["yes", "yay", "laugh_3"].pick_random(), 1.0)
	_claim(i, team)
	var line := _line_of(team)
	if not line.is_empty():
		_win_round(line, team)


# -- silly moments --------------------------------------------------------------

func _sign_says(team: int, text: String, sound: String, mood: float, hold := 0.8) -> void:
	var face := _sign_faces[team]
	face.mood = mood
	face.talk(hold)
	_later(hold + 0.4, face.set.bind("mood", 1.0))
	_say(team, _signs[team].position + Vector3(0, 0.75, 0), text, sound, PITCH[team], hold)


## The symbol on this square swells up, cries and lets out its air. It stays
## in its place: what flies through the picture, the camera takes for a ball.
func _kick_off(i: int) -> void:
	var mark := _tiles[i].get_node_or_null("Mark") as Node3D
	if mark == null:
		return
	_tiles[i].remove_child(mark)
	mark.name = "Gone"
	add_child(mark)
	var from := _spot(i) + Vector3(0, 0, 0.5)
	mark.position = from
	mark.rotation = Vector3.ZERO
	var face: Face = mark.get_meta("face")
	face.mood = -1.0
	face.daze(2.0)
	face.talk(2.0)
	(mark.get_child(-1) as Node3D).rotation.y = 0.0
	(mark.get_child(-1) as Node3D).position.z = absf((mark.get_child(-1) as Node3D).position.z)
	var t := mark.create_tween()
	t.tween_property(mark, "scale", Vector3.ONE * 1.75, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(mark, "position", from + Vector3(0, 0.12, 0.5), 0.45)
	t.tween_method(func(u: float) -> void:
		mark.rotation.z = 0.22 * sin(u * 26.0)
		mark.scale = Vector3(1.0 + 0.14 * sin(u * 34.0), 1.0 - 0.14 * sin(u * 34.0), 1.0) * 1.75 * (1.0 - u * u), 0.0, 1.0, 0.9)
	t.tween_callback(mark.queue_free)


## Now and then the big signs do something naughty. It always costs both teams
## the same: one square each, or everything changes hands.
func _prank() -> void:
	if not _board.has(0) or not _board.has(1):
		_prank_wait = 1.5
		return
	_prank_wait = randf_range(13.0, 17.0)
	_pranks += 1
	if _pranks % 2 == 0:
		_swap()
	else:
		for team in 2:
			_later(0.9 * team, _sneeze.bind(team))


## Both signs sneeze, and each blows a square of the other team away.
func _sneeze(team: int) -> void:
	if _wait > 0.0:
		return
	_sign_says(team, "AAAH... TCHOOOO!", ["sneeze_big", "sneeze_1"][team], 1.0, 0.9)
	_shake = maxf(_shake, 0.8)
	var side := -1.0 if team == 0 else 1.0
	_puff(_signs[team].position + Vector3(-side * 0.4, -0.1, 0.4), Color(0.7, 1.0, 0.9), 40, 0.05, 6.0)
	var theirs := range(9).filter(func(i: int) -> bool: return _board[i] == 1 - team)
	for i in 9:
		_wobble(i, -0.35)
	if theirs.is_empty():
		return
	var i: int = theirs.pick_random()
	_kick_off(i)
	_empty(i, 0.0)
	_sounds.voice("mark", "fall_2", 1.5, -2.0)


## Every X becomes an O and every O an X.
func _swap() -> void:
	_hud.message("SWAAAAP!", Color(0.55, 1.0, 0.85), 1.4)
	_sounds.play("slide", 2.0)
	_shake = maxf(_shake, 0.7)
	for i in 9:
		if _board[i] < 0:
			continue
		var team := 1 - _board[i]
		_board[i] = team
		_born[i] = _now
		_flip(i, 0.06 * i, _mark(team))
		_light(i, team)
	for team in 2:
		_later(0.35 + 0.5 * team, _sign_says.bind(team, ["WHAAAT?", "WHO DID THAT?"][team], ["gasp", "laugh_7"][team], [-1.0, 1.0][team], 1.0))


## A square flickers for two seconds and then goes out.
func _burn_out(i: int) -> void:
	var left := LASTS - (_now - _born[i])
	if left <= 0.0:
		_empty(i, 0.0)
		_sounds.play("tick", -8.0)
	elif left < 2.0:
		var mat: ShaderMaterial = (_tiles[i].get_child(0) as MeshInstance3D).material_override
		mat.set_shader_parameter("power", 2.2 if fmod(left, 0.3) < 0.15 else 0.5)


func _claim(i: int, team: int) -> void:
	_board[i] = team
	_born[i] = _now
	_flip(i, 0.0, _mark(team))
	_light(i, team)
	_sounds.play("zap_x" if team == 0 else "zap_o")
	_shake = maxf(_shake, 0.45)
	for other in 9:
		if other != i:
			_wobble(other, 0.22 / _spot(other).distance_to(_spot(i)))


func _mark(team: int) -> Node3D:
	var mark := _symbol(team, 0.33, 0.052)
	_give_face(mark, 0.52, 0.09, team)
	return mark


func _light(i: int, team: int) -> void:
	var mat: ShaderMaterial = (_tiles[i].get_child(0) as MeshInstance3D).material_override
	mat.set_shader_parameter("line", NEON[team])
	mat.set_shader_parameter("fill", 0.22)
	mat.set_shader_parameter("power", 2.2)


## Turns a tile over. What was on it goes away; mark (or nothing) comes up.
func _flip(i: int, delay: float, mark: Node3D) -> void:
	var tile := _tiles[i]
	if _moves[i] != null:
		_moves[i].kill()
	var old := tile.get_node_or_null("Mark")
	for k in range(tile.get_child_count() - 1, 0, -1):
		if tile.get_child(k) != old:
			tile.get_child(k).free()  # left over from a flip that was cut short
	if old != null:
		old.name = "Old"
	tile.rotation.y = _flips[i] * PI
	_flips[i] += 1
	if mark != null:
		mark.name = "Mark"
		mark.position.z = 0.15 if _flips[i] % 2 == 0 else -0.15  # the hidden face
		if _flips[i] % 2 == 1:
			var sticker := mark.get_child(-1) as Node3D
			sticker.rotation.y = PI
			sticker.position.z = -sticker.position.z
		tile.add_child(mark)
	var t := tile.create_tween()
	_moves[i] = t
	t.tween_interval(delay + 0.001)
	t.tween_property(tile, "rotation:y", _flips[i] * PI, 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(tile, "position:z", 0.0, 0.6).from(0.9 if mark != null else 0.3).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	if old != null:
		t.tween_callback(old.queue_free)


func _wobble(i: int, much: float) -> void:
	var t := _tiles[i].create_tween()
	t.tween_property(_tiles[i], "rotation:x", 0.0, 0.9).from(much).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


func _line_of(team: int) -> Array:
	for line: Array in LINES:
		if line.all(func(i: int) -> bool: return _board[i] == team):
			return line
	return []


func _win_round(line: Array, team: int) -> void:
	_wait = 3.4
	points[team] += 1
	_hud.score(team, points[team])
	_sounds.play("line")
	_glad[team] = 2.8
	_later(0.5, _sign_says.bind(team, "HA HA HAAAA!", "laugh_big", 1.0, 1.8))
	_later(1.0, _sign_says.bind(1 - team, "OH NO...", "sob", -1.0, 1.4))
	for k in 3:
		var tile := _tiles[line[k]]
		(tile.get_node("Mark").get_meta("face") as Face).talk(2.2)
		var mat: ShaderMaterial = tile.get_node("Mark").get_meta("glow")
		var t := tile.create_tween().set_loops(5)
		t.tween_method(func(u: float) -> void: mat.set_shader_parameter("power", u), 1.0, 2.6, 0.25).set_delay(0.05 * k)
		t.tween_method(func(u: float) -> void: mat.set_shader_parameter("power", u), 2.6, 1.0, 0.25)
		_puff(_spot(line[k]) + Vector3(0, 0, 0.5), NEON[team].lightened(0.3), 30, 0.05, 5.0)
	# A beam of light joins the three.
	var a := _spot(line[0])
	var b := _spot(line[2])
	var bar := CapsuleMesh.new()
	bar.radius = 0.045
	bar.height = a.distance_to(b) + 0.9
	var mat_beam := ShaderMaterial.new()
	mat_beam.shader = preload("res://shaders/neon_tube.gdshader")
	mat_beam.set_shader_parameter("colour", Color(1.0, 0.85, 0.25))
	var beam := _tube(bar, mat_beam)
	beam.position = (a + b) * 0.5 + Vector3(0, 0, 0.42)
	beam.rotation.z = Vector2(b.x - a.x, b.y - a.y).angle() - PI / 2.0
	add_child(beam)
	var grow := beam.create_tween()
	grow.tween_property(beam, "scale:y", 1.0, 0.35).from(0.01).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	grow.tween_interval(1.9)
	grow.tween_property(beam, "scale", Vector3.ONE * 0.01, 0.15)
	grow.tween_callback(beam.queue_free)
	_shake = 1.0
	if points[team] >= WINS or _sudden:
		get_tree().create_timer(1.6).timeout.connect(func() -> void:
			if stage == Stage.PLAY:
				_finish())
	else:
		_hud.message(NAMES[team] + " GETS THE ROUND!", Color(1, 0.86, 0.15), 2.0)
		_confetti(_sky_spot())
		get_tree().create_timer(2.4).timeout.connect(_next_round)


func _next_round() -> void:
	if stage != Stage.PLAY:
		return
	for i in 9:
		_empty(i, 0.05 * i)


func _empty(i: int, delay: float) -> void:
	if _board[i] < 0:
		return
	_board[i] = -1
	_flip(i, delay, null)
	var mat: ShaderMaterial = (_tiles[i].get_child(0) as MeshInstance3D).material_override
	mat.set_shader_parameter("line", GLASS)
	mat.set_shader_parameter("fill", 0.0)
	mat.set_shader_parameter("power", 1.6)


## Used by the automatic player.
func test_aim() -> Vector2:
	return _camera.unproject_position(_spot(randi() % 9)) + Vector2(randf_range(-90, 90), randf_range(-90, 90))

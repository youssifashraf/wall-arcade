class_name SplatGame
extends WallGame
## Splat Battle: a white wall. Every ball leaves a splat in the team's colour.
## The first team to paint its half, or the one with the most paint, wins.

const GOAL := 90  # percent; the last corners would take forever
const CELL := 30
const HALF := Vector2(960, 1080)

var _halves: Array[Control] = [null, null]
var _cells: Array[PackedByteArray] = [PackedByteArray(), PackedByteArray()]
var _cans: Array[Node3D] = [null, null]
var _shadows: Array[Sprite2D] = [null, null]
var _can_wait: Array[float] = [0.0, 0.0]
var _radius := 150.0  # pixels a normal splat is sure to cover
var _back := CanvasLayer.new()
# Some splats wake up: [half, picture, face, place, seconds left]
var _faces: Array[Array] = []
var _throws: Array[int] = [0, 0]
var _cleaners: Array[Cleaner] = [null, null]
var _cleaner_wait := 0.0


func _build() -> void:
	_title = "SPLAT BATTLE"
	_go_hint = "Paint your half of the wall!"
	_tune = "music_splat"
	_radius = _by_level(185, 150, 118)
	_look(Vector3(0, 0, 8.6), Vector3.ZERO, 32)

	var view := SubViewport.new()
	view.size = Vector2i(1920, 1080)
	view.transparent_bg = true
	view.disable_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(view)
	# The wall is a flat picture behind the 3D cans and paint drops.
	var back := _back
	back.layer = -1
	add_child(back)
	var sheet := ColorRect.new()
	sheet.set_anchors_preset(Control.PRESET_FULL_RECT)
	sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var wall := ShaderMaterial.new()
	wall.shader = preload("res://shaders/white_wall.gdshader")
	wall.set_shader_parameter("painted", view.get_texture())
	sheet.material = wall
	back.add_child(sheet)
	for i in 2:
		var half := Control.new()
		half.clip_contents = true  # paint never spills onto the other team
		half.position = Vector2(HALF.x * i, 0)
		half.size = HALF
		view.add_child(half)
		_halves[i] = half
		var shadow := Sprite2D.new()
		shadow.texture = Meadow.soft_dot()
		shadow.modulate = Color(0.05, 0.05, 0.15, 0.45)
		shadow.scale = Vector2(3.4, 4.6)
		shadow.visible = false
		back.add_child(shadow)
		_shadows[i] = shadow

	var env := Environment.new()
	env.background_mode = Environment.BG_CANVAS
	env.background_canvas_max_layer = -1
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.85, 0.90, 1.0)
	env.ambient_light_energy = 0.65
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.light_energy = 1.2
	sun.rotation_degrees = Vector3(-48, -30, 0)
	add_child(sun)
	for side: float in [-1.0, 1.0]:
		Christmas.snowman(self, Vector3(side * 3.55, -2.42, 0.0), 0.60, -side * 0.35, Color(0.05, 0.42, 0.25) if side < 0.0 else Color(0.42, 0.14, 0.55))


# -- stages ------------------------------------------------------------------

func _on_wake() -> void:
	_hud.unit = "%"
	for i in 2:
		_cells[i] = PackedByteArray()
		_cells[i].resize(int(HALF.x * HALF.y) / (CELL * CELL))
		for splat in _halves[i].get_children():
			splat.queue_free()
		_drop_can(i)
		_drop_cleaner(i)
	_faces.clear()


func _on_play() -> void:
	var first := randf_range(9, 12)
	_can_wait = [first, first]  # both teams get their can at the same time
	_cleaner_wait = randf_range(17, 21)
	_throws = [0, 0]
	_faces.clear()


func _run_round(delta: float) -> void:
	for i in 2:
		_can_wait[i] -= delta
		if _can_wait[i] <= 0.0:
			if _cans[i] == null:
				_fly_can(i)
				_can_wait[i] = 8.0
			else:
				_drop_can(i)
				_can_wait[i] = 11.0
	_cleaner_wait -= delta
	if _cleaner_wait <= 0.0:
		_cleaner_wait = randf_range(19, 24)
		_send_cleaners()
	for i in 2:
		if _cleaners[i] != null:
			_clean(i, delta)
	if _tick_clock(delta) or maxi(points[0], points[1]) >= GOAL:
		_finish()


## The winners' half fills up completely in a last shower of paint.
func _on_finish(winner: int) -> void:
	_later(2.4, _last_laugh.bind(winner), Stage.RESULT)
	for i in 2:
		_drop_can(i)
		_drop_cleaner(i)
		if winner >= 0 and winner != i:
			continue
		for k in 16:
			var spot := Vector2(HALF.x * i + (k % 4 + randf()) * HALF.x / 4.0, (k / 4 + randf()) * HALF.y / 4.0)
			get_tree().create_timer(0.07 * k).timeout.connect(_splat.bind(i, spot, 1.9))


## A giant face on each half: one laughs, the other cries.
func _last_laugh(winner: int) -> void:
	_sounds.play("trombone", -4.0)
	for i in 2:
		var middle := Vector2(HALF.x * (i + 0.5), 620)
		var won := winner < 0 or winner == i
		var face := _wake_splat(i, middle, 560.0, 6.0)
		face.mood = 1.0 if won else -1.0
		face.talk(2.4)
		_hud.say(i, middle - Vector2(0, 230), "HA HA HAAA!" if won else "I WANT MY MUMMY!", 2.4)
		_later(1.2, _sounds.voice.bind(i, "laugh_big" if won else "sob", 1.0 if i == 0 else 1.2), Stage.RESULT)


func _process(delta: float) -> void:
	super(delta)
	for k in range(_faces.size() - 1, -1, -1):
		var entry := _faces[k]
		entry[4] -= delta
		(entry[2] as Face).step(delta)
		if entry[4] <= 0.0:
			var t := (entry[1] as Sprite2D).create_tween()
			t.tween_property(entry[1], "scale", Vector2.ZERO, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
			t.tween_callback((entry[1] as Sprite2D).queue_free)
			_faces.remove_at(k)
	for i in 2:
		_shadows[i].visible = _cans[i] != null
		if _cans[i] != null:
			_shadows[i].position = _camera.unproject_position(_cans[i].global_position) + Vector2(38, 52)


# -- paint -------------------------------------------------------------------

func _wake_hit(place: Vector2) -> void:
	var i := 0 if place.x < HALF.x else 1
	_splat(i, place, 0.7)


func _on_countdown() -> void:
	# The match starts on a clean wall.
	for half in _halves:
		for splat: Sprite2D in half.get_children():
			var t := splat.create_tween()
			t.tween_property(splat, "modulate:a", 0.0, 0.8)
			t.tween_callback(splat.queue_free)


func _play_hit(place: Vector2, _age: float, _team: int) -> void:
	var i := 0 if place.x < HALF.x else 1
	var before := points[i]
	var big := _cans[i] != null and _camera.unproject_position(_cans[i].global_position).distance_to(place) < 135.0
	if big:
		_drop_can(i)
		_can_wait[i] = 11.0
		_sounds.play("golden", -4.0)
		_sounds.play("clown", 3.0)
		_shake = 1.0
	_splat(i, place, 2.2 if big else 1.0)
	_cover(i, place, _radius * (2.2 if big else 1.0))
	if points[i] > before:
		_hud.points_at(place, "+%d%%" % (points[i] - before), Color.WHITE)
	_throws[i] += 1
	if _hit_cleaner(i, place) or _hurt_splat(i, place):
		return
	if big or _throws[i] % 3 == 0:
		_greet(i, place, big)


# -- paint that wakes up ------------------------------------------------------

func _wake_splat(i: int, place: Vector2, size: float, seconds: float) -> Face:
	var face := Face.new(true, COLOURS[i].darkened(0.25))
	var node := Sprite2D.new()
	node.texture = _square()
	node.material = face.skin
	node.position = place - Vector2(HALF.x * i, 0)
	node.scale = Vector2.ZERO
	_halves[i].add_child(node)
	var t := node.create_tween()
	t.tween_interval(0.12)
	t.tween_property(node, "scale", Vector2.ONE * size / 8.0, 0.45).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	_faces.append([i, node, face, place, seconds])
	return face


func _greet(i: int, place: Vector2, big: bool) -> void:
	var face := _wake_splat(i, place + Vector2(0, 10), _radius * (2.2 if big else 1.25), 3.0)
	var words: Array = [["HIYA!", "hiya"], ["WHEEEE!", "yay"], ["BLUB BLUB!", "gibberish"], ["HA HA HA!", _sounds.pick(Sounds.LAUGHS)], ["MWAH!", "kiss"], ["OOPS, SORRY!", _sounds.pick(Sounds.TOOTS)], ["TCHOO!", "sneeze_2"], ["HA HA HA!", _sounds.pick(Sounds.LAUGHS)]].pick_random()
	if big:
		words = ["I AM HUUUGE!", "laugh_low"]
	face.talk(1.0)
	if randf() < 0.4:
		_later(1.1, face.tease.bind(1.2))
	_hud.say("splat%d" % i, place - Vector2(0, _radius * (1.0 if big else 0.55)), words[0], 0.9)
	_sounds.voice("splat%d" % i, words[1], 0.9 if big else randf_range(0.95, 1.3))


## The ball hit a splat that is awake.
func _hurt_splat(i: int, place: Vector2) -> bool:
	for entry in _faces:
		if entry[0] == i and place.distance_to(entry[3]) < _radius * 0.9:
			var face: Face = entry[2]
			face.mood = -1.0
			face.daze(1.4)
			entry[4] = minf(entry[4], 1.4)
			_halves[i].move_child(entry[1], -1)  # the new paint must not hide it
			_hud.say("splat%d" % i, entry[3] - Vector2(0, _radius * 0.55), ["AWWWWT!", "MY EYE!", "HEEEY!", "I WAS SLEEPING!"].pick_random(), 0.9)
			_sounds.voice("splat%d" % i, _sounds.pick(Sounds.OWS), randf_range(1.0, 1.35))
			return true
	return false


# -- the cleaner --------------------------------------------------------------

## A cheeky sponge crosses each half and paints a strip white again, until a
## ball chases it away. Both halves get theirs at the same height and moment.
func _send_cleaners() -> void:
	var y := randf_range(330, 800)
	_sounds.play("slide")
	for i in 2:
		var c := Cleaner.new()
		c.row = y
		c.along = -70.0
		c.wiped = 0.0
		add_child(c)
		_cleaners[i] = c
		_place_cleaner(i)
	_later(0.5, func() -> void:
		for i in 2:
			if _cleaners[i] != null:
				_cleaners[i].face.talk(1.2)
				_hud.say("cleaner%d" % i, _cleaner_spot(i) - Vector2(0, 80), "TIME TO CLEAN!", 1.3)
		_sounds.voice("cleaner", "laugh_9", 1.15))


func _cleaner_spot(i: int) -> Vector2:
	var c := _cleaners[i]
	return Vector2(c.along if i == 0 else 1920.0 - c.along, c.row)


func _place_cleaner(i: int) -> void:
	_cleaners[i].position = _behind(_cleaner_spot(i), 7.4)


func _clean(i: int, delta: float) -> void:
	var c := _cleaners[i]
	c.along += delta * _by_level(150, 185, 225)
	_place_cleaner(i)
	var to := minf(c.along - 20.0, HALF.x)
	if to - c.wiped >= CELL:
		_whiten(i, c.wiped, to, c.row, _by_level(75, 95, 110))
		c.wiped = to
	if c.along > HALF.x - 95.0:
		_cleaners[i] = null
		c.leave()
		_hud.say("cleaner%d" % i, _camera.unproject_position(c.position) - Vector2(0, 80), "ALL CLEAN! BYE!", 0.9)
		_sounds.voice("cleaner", "kiss", 1.2)


## from and to count from the outer edge of this half.
func _whiten(i: int, from: float, to: float, y: float, half_high: float) -> void:
	var left := from if i == 0 else HALF.x - to
	var node := Sprite2D.new()
	node.texture = _square()
	node.modulate = Color(1.0, 0.99, 0.97)
	node.position = Vector2(left + (to - from) / 2.0, y)
	node.scale = Vector2(to - from + 6.0, half_high * 2.0 + randf_range(-8, 8)) / 8.0
	_halves[i].add_child(node)
	var wide := int(HALF.x) / CELL
	var cells := _cells[i]
	for c in cells.size():
		var at := Vector2(c % wide + 0.5, c / wide + 0.5) * CELL
		if absf(at.y - y) < half_high and at.x >= left and at.x < left + to - from:
			cells[c] = 0
	_cells[i] = cells
	var before := points[i]
	points[i] = int(100.0 * cells.count(1) / cells.size())
	if points[i] != before:
		_hud.score(i, points[i], false)


func _hit_cleaner(i: int, place: Vector2) -> bool:
	if _cleaners[i] == null or _cleaner_spot(i).distance_to(place) > 165.0:
		return false
	var c := _cleaners[i]
	_cleaners[i] = null
	c.chase(COLOURS[i], -1.0 if i == 0 else 1.0)
	_hud.say("cleaner%d" % i, _camera.unproject_position(c.position) - Vector2(0, 80), ["AWWWWT! I GIVE UP!", "NOT IN MY FACE!", "MUMMYYYY!"].pick_random(), 1.0)
	_sounds.voice("cleaner", "ow_5", 1.3)
	_later(0.45, _sounds.voice.bind("cleaner", "fall_2", 1.4))
	_shake = maxf(_shake, 0.7)
	return true


func _drop_cleaner(i: int) -> void:
	if _cleaners[i] != null:
		_cleaners[i].queue_free()
		_cleaners[i] = null


# -- splats --------------------------------------------------------------------


func _splat(team: int, place: Vector2, size: float) -> void:
	# Small changes of shade keep overlapping splats apart.
	var paint := COLOURS[team].lightened(randf() * 0.14).darkened(randf() * 0.10)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/splat.gdshader")
	mat.set_shader_parameter("seed", randf() * 100.0)
	mat.set_shader_parameter("paint", paint)
	var node := Sprite2D.new()
	node.texture = _square()
	node.material = mat
	# The splat's body fills about 0.42 of the square.
	node.scale = Vector2.ONE * (_radius * size / 0.42) * 2.0 / 8.0
	node.rotation = randf_range(-0.10, 0.10)
	node.position = place - Vector2(HALF.x * team, 0)
	_halves[team].add_child(node)
	var t := node.create_tween()
	t.tween_method(func(u: float) -> void: mat.set_shader_parameter("grow", u), 0.25, 1.0, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_method(func(u: float) -> void: mat.set_shader_parameter("run", u), 0.0, 1.0, 1.9).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_puff(_behind(place, 7.6), paint, 26, 0.05, 4.2)
	_sounds.play("splat_%d" % randi_range(1, 3), 0.0 if size < 2.0 else 4.0, 0.12)
	if randf() < 0.35:
		_sounds.play(["squelch", "toot_3"].pick_random(), -5.0, 0.2)
	_shake = maxf(_shake, 0.25)


static var _white: ImageTexture


static func _square() -> ImageTexture:
	if _white == null:
		var img := Image.create(8, 8, false, Image.FORMAT_RGBA8)
		img.fill(Color.WHITE)
		_white = ImageTexture.create_from_image(img)
	return _white


func _cover(team: int, place: Vector2, reach: float) -> void:
	var wide := int(HALF.x) / CELL
	var local := place - Vector2(HALF.x * team, 0)
	var cells := _cells[team]
	for c in cells.size():
		if (Vector2(c % wide + 0.5, c / wide + 0.5) * CELL).distance_to(local) < reach:
			cells[c] = 1
	_cells[team] = cells
	points[team] = int(100.0 * cells.count(1) / cells.size())
	_hud.score(team, points[team])


# -- paint cans --------------------------------------------------------------

func _fly_can(i: int) -> void:
	var can := _make_can(COLOURS[i])
	add_child(can)
	_cans[i] = can
	var side := -1.0 if i == 0 else 1.0
	var y := randf_range(-0.5, 0.5)
	can.position = Vector3(side * 0.7, y, 1.2)
	can.scale = Vector3.ONE * 0.01
	var t := can.create_tween()
	t.tween_property(can, "scale", Vector3.ONE * 1.1, 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var fly := can.create_tween().set_loops()
	fly.tween_property(can, "position:x", side * 2.9, 2.8).set_trans(Tween.TRANS_SINE)
	fly.tween_property(can, "position:x", side * 0.7, 2.8).set_trans(Tween.TRANS_SINE)
	var bob := can.create_tween().set_loops()
	bob.tween_property(can, "position:y", y + 0.22, 0.7).set_trans(Tween.TRANS_SINE)
	bob.tween_property(can, "position:y", y - 0.22, 0.7).set_trans(Tween.TRANS_SINE)
	_sounds.play("go", -8.0)


func _drop_can(i: int) -> void:
	if _cans[i] != null:
		_cans[i].queue_free()
		_cans[i] = null


func _make_can(paint: Color) -> Node3D:
	var root := Node3D.new()
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.80, 0.83, 0.90)
	metal.metallic = 0.3
	metal.roughness = 0.25
	var wet := StandardMaterial3D.new()
	wet.albedo_color = paint
	wet.roughness = 0.08
	wet.clearcoat_enabled = true
	_solid(root, 0.24, 0.24, 0.46, metal, Vector3.ZERO)
	_solid(root, 0.248, 0.248, 0.24, wet, Vector3(0, -0.02, 0))
	_solid(root, 0.262, 0.262, 0.04, metal, Vector3(0, 0.23, 0))
	_solid(root, 0.225, 0.225, 0.03, wet, Vector3(0, 0.245, 0))
	for k in 5:
		var a := 0.6 + k * 0.55
		var run := CapsuleMesh.new()
		run.radius = 0.035
		run.height = 0.16 + 0.10 * (k % 3)
		var node := MeshInstance3D.new()
		node.mesh = run
		node.material_override = wet
		node.position = Vector3(0.25 * cos(a), 0.20 - run.height * 0.35, 0.25 * sin(a))
		root.add_child(node)
	for side: float in [-1.0, 1.0]:
		# Wings, not balloons: the camera would take anything round for a ball.
		var feather := StandardMaterial3D.new()
		feather.albedo_color = Color(1, 0.97, 0.88)
		feather.roughness = 0.6
		for k in 3:
			var wing := PrismMesh.new()
			wing.size = Vector3(0.16, 0.46 - k * 0.09, 0.04)
			var node := MeshInstance3D.new()
			node.mesh = wing
			node.material_override = feather
			node.rotation.z = -side * (0.75 + k * 0.42)
			node.position = Vector3(side * 0.24, 0.12 - k * 0.05, -0.05) + Vector3(0, wing.size.y * 0.5, 0).rotated(Vector3.BACK, node.rotation.z)
			root.add_child(node)
	return root


func _solid(root: Node3D, top: float, bottom: float, height: float, mat: Material, at: Vector3) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	node.position = at
	root.add_child(node)
	return node

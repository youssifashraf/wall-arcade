extends Control
## Start setup: shows on the wall what the camera sees and how well it measures.
## 1 aim the camera, 2 find the wall, 3 hold a ball on targets, 4 throw balls.

enum Step { AIM, WALL, HOLD, THROW }

const NAMES: Array[String] = ["1  Camera", "2  Wall", "3  Hold", "4  Throw"]
const TARGETS: Array[Vector2] = [Vector2(0.15, 0.36), Vector2(0.85, 0.36), Vector2(0.5, 0.56), Vector2(0.15, 0.82), Vector2(0.85, 0.82)]
const SCREEN := Vector2(1920, 1080)
const STILL := 12  # pictures that must agree while a ball is held
const GOOD := 6.0  # centimetres
const FAIR := 15.0
const TEAM: Array[Color] = [Color(1.0, 0.25, 0.20), Color(0.20, 0.55, 1.0)]

var _step := Step.AIM
var _tabs: Array[Label] = []
var _text: Label
var _state: Label
var _camera_row: HBoxContainer
var _picture := TextureRect.new()
var _next_button: Button
var _sounds := Sounds.new()
var _balls: Array = []  # what the camera sees now: x, y, r, team
var _balls_at := -9.0
var _trail: Array[Array] = []  # [time, place, colour]
var _target := 0
var _held: Array[Vector2] = []
var _held_at := 0.0  # a hand may hide the ball for a moment
var _widths: Array[float] = []  # of the held ball, in centimetres
var _results: Array[Vector2] = []  # error of each target, in centimetres
var _hits: Array[Dictionary] = []
var _count: Array[int] = [0, 0, 0]  # red, blue, unclear
var _fit := ""
var _problem := ""  # why the wall was not found, shown for a while
var _problem_until := 0.0
var _now := 0.0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = Ui.theme()
	add_child(_sounds)
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_picture.show_behind_parent = false
	add_child(_picture)
	for i in NAMES.size():
		var tab := GameHud.label(NAMES[i], 46, Color.WHITE, 0)
		tab.position = Vector2(400 + i * 280, 28)
		tab.size = Vector2(280, 60)
		add_child(tab)
		_tabs.append(tab)
	_text = GameHud.label("", 46, Color(1, 0.90, 0.45), 12)
	add_child(_text)
	_state = GameHud.label("", 28, Color(0.75, 0.82, 1.0), 0)
	_state.position = Vector2(200, 1022)
	_state.size = Vector2(1520, 44)
	add_child(_state)
	_camera_row = HBoxContainer.new()
	_camera_row.position = Vector2(560, 940)
	_camera_row.custom_minimum_size = Vector2(800, 0)
	_camera_row.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(_camera_row)
	_camera_row.add_child(Ui.camera_list(_use_camera))
	var back := Ui.button("Back", Color(0.45, 0.42, 0.60), _back)
	back.position = Vector2(40, 966)
	back.size = Vector2(134, 80)
	add_child(back)
	_next_button = Ui.button("Next", Color(0.16, 0.60, 0.30), _next)
	_next_button.position = Vector2(1746, 966)
	_next_button.size = Vector2(134, 80)
	add_child(_next_button)
	Link.hit.connect(_on_hit)
	Link.seen.connect(_on_seen)
	Link.picture.connect(_on_picture)
	Link.wall_found.connect(_on_wall)
	Link.wall_lost.connect(_on_no_wall)
	Program.start_camera()
	var look := Program.look(false)
	if look != null:
		add_child(look)
	_go(Step.AIM)


func _exit_tree() -> void:
	Link.hit.disconnect(_on_hit)
	Link.seen.disconnect(_on_seen)
	Link.picture.disconnect(_on_picture)
	Link.wall_found.disconnect(_on_wall)
	Link.wall_lost.disconnect(_on_no_wall)
	Link.setup("")


func _use_camera(address: String) -> void:
	Program.settings.camera = address
	Program.save_settings()
	_picture.texture = null
	Program.stop_camera()
	Program.start_camera()


func _go(step: Step) -> void:
	_step = step
	_balls = []
	_trail = []
	_hits = []
	Link.setup(["aim", "wall", "throw", "throw"][step])
	_camera_row.visible = step == Step.AIM
	_picture.visible = step != Step.WALL
	_next_button.text = "Done" if step == Step.THROW else "Next"
	for i in _tabs.size():
		_tabs[i].label_settings.font_color = Color(0.45, 0.95, 0.50) if i < step else (Color.WHITE if i == step else Color(0.45, 0.45, 0.60))
	if step == Step.AIM:
		_picture.position = Vector2(400, 235)
		_picture.size = Vector2(1120, 630)
		_text.position = Vector2(100, 90)
		_text.size = Vector2(1720, 130)
	else:
		_text.position = Vector2(100, 100)  # left of the small picture
		_text.size = Vector2(1380, 130)
		_picture.position = Vector2(1500, 24)
		_picture.size = Vector2(384, 216)
	if step == Step.HOLD:
		_target = 0
		_results = []
		_widths = []
		_held = []
		_text.text = "Touch the middle of the bright circle with a ball.\nHold it with your fingertips so the camera can see it."
	if step == Step.THROW:
		_count = [0, 0, 0]
		_text.text = "Now throw balls. A cross must appear where each ball lands." if Program.settings.teams == "colour" else "Now throw balls: red team from the left half, blue from the right.\nA cross must appear where each ball lands."


func _next() -> void:
	match _step:
		Step.THROW:
			Program.open(Program.MENU)
		_:
			_go((_step + 1) as Step)


func _back() -> void:
	if _step == Step.AIM:
		Program.open(Program.MENU)
	else:
		_go(Step.AIM if _step == Step.HOLD else (_step - 1) as Step)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_back()
	elif event.is_action_pressed("ui_accept") and not _next_button.disabled:
		_next()


# -- from the camera program -------------------------------------------------

func _on_picture(image: Texture2D) -> void:
	_picture.texture = image


func _on_wall(fit: String) -> void:
	_fit = fit
	if _step == Step.WALL:
		_sounds.play("win", -6.0)
		_go(Step.HOLD)


func _on_no_wall(problem: String) -> void:
	if _step == Step.AIM:
		return
	_problem = problem
	_problem_until = _now + 12.0
	_sounds.play("no")
	_go(Step.AIM)


func _on_seen(balls: Array) -> void:
	_balls = balls
	_balls_at = _now
	for b: Dictionary in balls:
		_trail.append([_now, Vector2(b.x, b.y) * SCREEN, _tone(b.team)])
	if _step == Step.HOLD and _target < TARGETS.size():
		_measure()


## Collects the places of a ball that is held on the present target.
func _measure() -> void:
	var metres := Vector2(Program.settings.width, Program.settings.width * 9.0 / 16.0)
	var best := Vector2.INF
	var width := 0.0
	for b: Dictionary in _balls:
		var off: Vector2 = (Vector2(b.x, b.y) - TARGETS[_target]) * metres
		if off.length() < minf(best.length(), 0.40):
			best = off
			width = b.cm
	if best == Vector2.INF:
		if _now - _held_at > 0.7:
			_held.clear()
		return
	if not _held.is_empty() and best.distance_to(_held[-1]) > 0.05:
		_held.clear()
	_held_at = _now
	_held.append(best)
	_widths.append(width)
	if _held.size() < STILL:
		return
	var mean := Vector2.ZERO
	for h in _held:
		mean += h * 100.0 / _held.size()
	_results.append(mean)
	_held.clear()
	_target += 1
	_sounds.play("tick" if mean.length() <= FAIR else "no")
	if _target == TARGETS.size():
		_text.text = _verdict() + "\n" + _take_ball_size()
		_sounds.play("win", -6.0)


## The balls' real size matters: their distance is judged by it.
func _take_ball_size() -> String:
	_widths.sort()
	# Fingers can only make a ball look smaller.
	var cm := snappedf(clampf(_widths[int(_widths.size() * 0.7)], 4.0, 40.0), 0.5)
	Program.settings.ball = cm
	Program.save_settings()
	Link.ball_size(cm)
	return "The ball is about %.1f cm wide. Press Next and throw." % cm


func _verdict() -> String:
	var shift := Vector2.ZERO
	var worst := 0.0
	var total := 0.0
	for r in _results:
		shift += r / _results.size()
		worst = maxf(worst, r.length())
		total += r.length() / _results.size()
	if total <= GOOD and worst <= FAIR:
		return "Everything is well! On average %.0f cm off." % total
	if shift.length() > 0.7 * total:
		return "All places are shifted by about %.0f cm: find the wall again." % shift.length()
	return "On average %.0f cm off: find the wall again." % total


func _on_hit(place: Vector2, team: int, _age: float) -> void:
	if _step != Step.THROW:
		return
	_hits.append({"at": place * SCREEN, "team": team, "time": _now})
	if _hits.size() > 12:
		_hits.pop_front()
	_count[team if team >= 0 else 2] += 1
	_sounds.play("splat_1")
	_text.text = "Red %d     Blue %d" % [_count[0], _count[1]]
	if _count[2] > 0:
		_text.text += "     Unclear colour %d\nCheck the lamp, and the ball colours in Settings." % _count[2]


# -- drawing -----------------------------------------------------------------

func _tone(team: Variant) -> Color:
	return Color.WHITE if team == null or int(team) < 0 else TEAM[int(team)]


func _process(delta: float) -> void:
	_now += delta
	_state.text = Program.camera_state() + (("   |   " + _fit) if _step >= Step.HOLD and _fit != "" else "")
	if _step == Step.AIM:
		_next_button.disabled = _picture.texture == null
		if Program.settings.camera == "":
			_text.text = "Choose your camera in the list below."
		elif _picture.texture == null:
			_text.text = "Waiting for the camera's picture...\n" + Link.status
		elif _now < _problem_until:
			_text.text = "The wall was not found: %s.\nPoint the camera at the projector's picture, then press Next." % _problem
		else:
			_text.text = "Move the camera until the whole bright frame is in the picture,\nwith a little wall around it. Then keep the camera still."
	if _now - _balls_at > 0.4:
		_balls = []
	while not _trail.is_empty() and _now - float(_trail[0][0]) > 0.6:
		_trail.pop_front()
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, SCREEN), Color(0.035, 0.03, 0.10))
	for x in range(0, 1921, 120):
		draw_line(Vector2(x, 0), Vector2(x, 1080), Color(0.10, 0.10, 0.22), 2.0)
	for y in range(0, 1081, 120):
		draw_line(Vector2(0, y), Vector2(1920, y), Color(0.10, 0.10, 0.22), 2.0)
	if _step == Step.AIM:
		draw_rect(Rect2(Vector2(8, 8), SCREEN - Vector2(16, 16)), Color(1.0, 0.85, 0.1), false, 16.0)
	if _step == Step.HOLD:
		_draw_targets()
	for t: Array in _trail:
		var c: Color = t[2]
		c.a = 0.5 * (1.0 - (_now - float(t[0])) / 0.6)
		draw_circle(t[1], 9.0, c)
	for b: Dictionary in _balls:
		var at := Vector2(b.x, b.y) * SCREEN
		draw_arc(at, maxf(float(b.r) * SCREEN.x, 14.0) + 14.0, 0, TAU, 48, _tone(b.team), 7.0, true)
	for h in _hits:
		var old := clampf((_now - float(h.time)) / 14.0, 0.0, 0.85)
		var c := _tone(h.team)
		c.a = 1.0 - old
		var pop := 1.0 + 1.2 * exp(-(_now - float(h.time)) * 7.0)
		var at: Vector2 = h.at
		for d: Vector2 in [Vector2(1, 1), Vector2(1, -1)]:
			draw_line(at - d * 34.0 * pop, at + d * 34.0 * pop, c, 12.0, true)
		draw_arc(at, 62.0 * pop, 0, TAU, 48, c, 7.0, true)


func _draw_targets() -> void:
	for i in TARGETS.size():
		var at := TARGETS[i] * SCREEN
		if i < _results.size():
			var off := _results[i].length()
			var c := Color(0.35, 0.95, 0.45) if off <= GOOD else (Color(1.0, 0.8, 0.2) if off <= FAIR else Color(1.0, 0.35, 0.3))
			draw_arc(at, 80, 0, TAU, 64, c, 9.0, true)
			var words := "%.0f cm" % off
			var wide := GameHud.FONT.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, 52).x
			draw_string(GameHud.FONT, at + Vector2(-wide / 2.0, 18), words, HORIZONTAL_ALIGNMENT_LEFT, -1, 52, c)
		elif i == _target:
			var beat := 80.0 + 8.0 * sin(_now * 5.0)
			draw_arc(at, beat, 0, TAU, 64, Color(1.0, 0.85, 0.1), 9.0, true)
			draw_circle(at, 8.0, Color(1.0, 0.85, 0.1))
			if not _held.is_empty():
				draw_arc(at, 104, -PI / 2.0, -PI / 2.0 + TAU * _held.size() / STILL, 64, Color(0.35, 0.95, 0.45), 14.0, true)
		else:
			draw_arc(at, 80, 0, TAU, 64, Color(0.35, 0.35, 0.55), 5.0, true)

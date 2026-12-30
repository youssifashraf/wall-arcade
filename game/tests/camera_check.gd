extends Node
## Runs the real program with a recording as its camera: the menu starts the
## camera program, which finds the wall and reports the balls.
## godot --path game res://tests/camera_check.tscn -- VIDEO FOLDER [setup]

var folder := ""
var clock := 0.0
var said := ""
var where := ""
var first_hit := -1.0
var shots := 0
var for_setup := false
var step := -1
var aimed := 0.0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	folder = args[1]
	for_setup = args.size() > 2
	# Only for this run: nothing is saved.
	Program.settings.camera = args[0]
	Program.settings.width = 3.2
	Program.settings.bottom = 0.45
	Program.settings.ball = 16.0
	Link.hit.connect(func(place: Vector2, team: int, age: float) -> void:
		if first_hit < 0.0:
			first_hit = clock
		print("%5.1f  hit x=%.2f y=%.2f team=%d, %d ms ago" % [clock - first_hit, place.x, place.y, team, int(age * 1000)])
		await get_tree().create_timer(0.7).timeout
		shots += 1
		get_viewport().get_texture().get_image().save_png(folder.path_join("hit_%02d.png" % shots)))
	_start.call_deferred()


func _start() -> void:
	get_tree().current_scene = null  # this node must outlive the scenes
	Program.open(Program.SETUP if for_setup else Program.MENU)
	get_viewport().gui_disable_input = true  # a real mouse must not join in


func _process(delta: float) -> void:
	clock += delta
	var state := Program.camera_state()
	if state != said:
		said = state
		print("%5.1f s  %s" % [clock, state])
	var scene := get_tree().current_scene
	if for_setup and scene != null and scene.name == "Setup":
		_walk_setup(scene, delta)
	if not for_setup and scene is WallGame and first_hit >= 0.0 and scene.stage == WallGame.Stage.WAKE and clock - first_hit > 5.5:
		scene._countdown()
	elif not for_setup and scene != null and scene.name == "Menu" and first_hit >= 0.0 and not scene._chosen:
		scene._choose(3)
		scene._play(0)
	if scene != null:
		var now := String(scene.name)
		if scene is WallGame:
			now += " level %d stage %d points %s" % [scene.level, scene.stage, scene.points]
		if now != where:
			where = now
			print("%5.1f s  -> %s" % [clock, now])
	if clock > 100.0 or "recording has ended" in state:
		print("camera program running: ", Program.camera_running(), " pid ", Program._pid)
		get_tree().quit()


## Presses Next at the right moments and takes a picture of every step.
func _walk_setup(scene: Node, delta: float) -> void:
	if scene._step != step:
		step = scene._step
		print("%5.1f s  setup step %d" % [clock, step + 1])
	if step == 0 and scene._picture.texture != null:
		aimed += delta
		if aimed > 1.0:
			_save("setup_1")
			scene._next()
	elif step == 2:
		if scene._target == 3:
			_save("setup_3")
		if scene._target == 5:
			await get_tree().create_timer(0.8).timeout
			if scene._step == 2:
				_save("setup_3_done")
				print("cm off: ", scene._results.map(func(r: Vector2) -> String: return "%.1f" % r.length()), "  ", scene._text.text)
				scene._next()


func _save(file: String) -> void:
	get_viewport().get_texture().get_image().save_png(folder.path_join(file + ".png"))

extends Node
## How long does one picture of each game take the computer and the graphics
## card? Draws in a minimised window too. godot --path game res://tests/pace.tscn -- GAME [throws a second]

var game: WallGame
var draw: Array[float] = []
var gpu: Array[float] = []
var whole: Array[float] = []
var last := 0
var next := 0.0
var clock := 0.0
var rate := 2.0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	seed(3)
	Program.settings.camera = ""
	Link.set_process(false)
	Program.settings.brightness = 100.0
	Program.settings.teams = "colour"
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	game = (load("res://games/%s/%s.tscn" % [args[0], args[0]]) as PackedScene).instantiate()
	add_child(game)
	game.set_process_unhandled_input(false)
	game.round_length = 45.0
	if args.size() > 1:
		rate = float(args[1])
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	game._countdown()


func _process(delta: float) -> void:
	clock += delta
	var now := Time.get_ticks_usec()
	if last > 0 and game.stage == WallGame.Stage.PLAY:
		whole.append((now - last) / 1000.0)
	last = now
	if game.stage == WallGame.Stage.PLAY and clock > next:
		next = clock + randf_range(0.4, 1.6) / rate
		game.ball(game.call("test_aim") if game.has_method("test_aim") else Vector2(randf_range(80, 1840), randf_range(120, 1000)), 0.0, randi() % 2)
	RenderingServer.force_draw(false, delta)
	if game.stage == WallGame.Stage.PLAY:
		draw.append((Time.get_ticks_usec() - now) / 1000.0)
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid()))
	if game.stage == WallGame.Stage.RESULT or clock > 60.0:
		for row: Array in [["whole", whole], ["draw", draw], ["graphics card", gpu]]:
			var all: Array[float] = row[1]
			all.sort()
			print("%s %-14s median %.1f ms, 95%% %.1f, worst %.1f" % [game.name, row[0], all[all.size() / 2], all[int(all.size() * 0.95)], all[-1]])
		get_tree().quit()

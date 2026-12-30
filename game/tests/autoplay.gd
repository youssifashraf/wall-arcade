extends Node
## Plays any game by itself with pretend throws, checks that the match ends,
## and saves pictures and the frame rate.
## godot --path game res://tests/autoplay.tscn -- scene folder [seconds] [throws a second] [level 0-2] [plain]
## With film (and --fixed-fps 30) the pictures of the match go into folder.rgb, to look for things that the camera could take for balls.

var game: WallGame
var folder := ""
var rate := 2.2
var clock := 0.0
var next := 1.5
var seen := {}
var frames := 0
var busy := 0.0
var worst := 0.0
var skip := 0
var quarter := 0
var result_seen := 0.0
var film := false
var reel: FileAccess
var shot := 0
var throws: Array = []  # [picture, x, y] of every pretend ball


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	folder = args[1]
	seed(6 if args.has("again") else 5)
	if args.size() > 4:
		Program.level = int(args[4])
	Program.settings.grey = args.has("grey")  # pictures must not depend on the saved settings
	Program.settings.neon = args.has("neon")
	film = args.has("film")
	if film:
		reel = FileAccess.open(folder + ".rgb", FileAccess.WRITE)
		Link.set_process(false)
		Program.settings.teams = "colour"
	Program.settings.brightness = 30.0 if film else (50.0 if args.has("dim") else 100.0)
	game = (load(args[0]) as PackedScene).instantiate()
	add_child(game)
	game.set_process_unhandled_input(false)  # a real mouse must not join in
	if args.size() > 2:
		game.round_length = float(args[2])
	if args.size() > 3:
		rate = float(args[3])
	if args.has("plain"):
		game._hud.visible = false  # for the menu's pictures


func _shoot(file: String) -> void:
	if seen.has(file) or DisplayServer.get_name() == "headless":
		return
	seen[file] = true
	skip = 3
	get_viewport().get_texture().get_image().save_png(folder.path_join(file + ".png"))


func _process(delta: float) -> void:
	if film:
		RenderingServer.force_draw(false, delta)
		if game.stage == WallGame.Stage.PLAY:
			var picture := get_viewport().get_texture().get_image()
			picture.convert(Image.FORMAT_RGB8)
			picture.resize(960, 540, Image.INTERPOLATE_BILINEAR)
			reel.store_buffer(picture.get_data())
			shot += 1
	clock += delta
	skip -= 1
	if game.stage == WallGame.Stage.PLAY:
		busy += delta
		frames += 1
		if busy > 0.5 and skip < 0:
			worst = maxf(worst, delta)
		for mark: float in [3.0, 9.0, 11.2, 12.2, 18.0, 30.0]:
			if busy > mark:
				_shoot("play_%s" % mark)
	if clock > 1.2:
		_shoot("wake")
	if clock > 3.0 and game.stage == WallGame.Stage.WAKE:
		game._countdown()
	if clock > next:
		next = clock + randf_range(0.4, 1.6) / rate
		var place := _aim()
		if film and game.stage == WallGame.Stage.PLAY:
			throws.append([shot, place.x / 1920.0, place.y / 1080.0])
		game.ball(place, 0.0, randi() % 2)
	if game.stage == WallGame.Stage.RESULT:
		result_seen += delta
		if result_seen > 2.2:
			_shoot("result")
			if film:
				FileAccess.open(folder + ".json", FileAccess.WRITE).store_string(JSON.stringify(throws))
			print("points ", game.points, " play seconds ", snappedf(busy, 0.1), " fps ", snappedf(frames / busy, 0.1), " worst frame ms ", snappedf(worst * 1000.0, 0.1))
			get_tree().quit()
	if clock > 170.0:
		push_error("the match never ended")
		_shoot("stuck")
		get_tree().quit(1)


func _aim() -> Vector2:
	if game.has_method("test_aim"):
		return game.call("test_aim")
	return Vector2(randf_range(80, 1840), randf_range(120, 1000))

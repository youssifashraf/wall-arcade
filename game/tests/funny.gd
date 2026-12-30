extends Node
## Plays the silly moments of a game on purpose and takes a picture of each.
## Works in a minimised window too, as it draws every frame itself.
## godot --path game res://tests/funny.tscn -- GAME FOLDER [card]
## With card it only takes the picture for the menu.

var game: WallGame
var kind := ""
var folder := ""
var clock := 0.0
var plan: Array[Array] = []  # [second, what to do or the name of a picture]


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	kind = args[0]
	folder = args[1]
	seed(11)
	Engine.max_fps = 30
	Program.settings.camera = ""
	Program.settings.grey = false
	Program.settings.neon = false
	Program.settings.brightness = 100.0
	Program.settings.teams = "colour"
	Link.set_process(false)
	Program.level = 1
	game = (load("res://games/%s/%s.tscn" % [kind, kind]) as PackedScene).instantiate()
	add_child(game)
	game.set_process_unhandled_input(false)
	game.round_length = 60.0
	plan.append([0.3, "wake"])
	plan.append([0.6, game._countdown])
	if args.has("card"):
		plan.pop_front()
		game._hud.visible = false
		_card(4.0)
	else:
		call("_plan_" + kind, 4.0)
	plan.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])


func _at(second: float, what: Variant) -> void:
	plan.append([second, what])


func _pixel(at: Vector3) -> Vector2:
	return game._camera.unproject_position(at)


func _card(t: float) -> void:
	match kind:
		"monsters":
			var g := game as MonstersGame
			_at(t + 1.0, g._treat.bind(1, "hot"))
			_at(t + 1.2, g.monsters[0].celebrate)
			_at(t + 1.9, "card")
		"splat":
			var g := game as SplatGame
			for k in 9:
				_at(t + 0.2 * k, func() -> void:
					g.ball(Vector2(200 + 110 * (k % 7), 330 + 170 * (k % 4)))
					g.ball(Vector2(1720 - 105 * (k % 7), 400 + 150 * (k % 4))))
			_at(t + 1.9, func() -> void:
				for i in 2:
					g._wake_splat(i, Vector2(500 + 930 * i, 560), 520.0, 5.0).talk(2.0))
			_at(t + 2.9, "card")
		"castle":
			var g := game as CastleGame
			_at(t + 0.3, g._mock.bind(1))
			_at(t + 0.4, func() -> void: g.ball(_pixel(g._castles[0].global_position + Vector3(0, 0.9, 0))))
			_at(t + 0.6, g._free_donkey.bind(0))
			_at(t + 1.35, "card")
		"xo":
			var g := game as XoGame
			for k in 5:
				_at(t + 0.3 * k, func() -> void: g.ball(_pixel(g._spot([0, 4, 2, 7, 3][k])), 0.0, k % 2))
			_at(t + 2.3, g._sign_says.bind(1, "", "yes", 1.0, 1.0))
			_at(t + 2.5, "card")
		"keeper":
			var g := game as KeeperGame
			_at(t + 0.2, func() -> void: g._baby_at = 99.0)
			_at(t + 0.4, g._keeper.wear_glasses.bind(true))
			_at(t + 1.7, g._keeper.tease.bind(1.5))
			_at(t + 2.4, "card")


func _plan_monsters(t: float) -> void:
	var g := game as MonstersGame
	var hit := func(i: int) -> void: g.ball(_pixel(g.monsters[i].body_centre()) + Vector2(120, -60), 0.0, i)
	for m in 2:
		_at(t + 0.1 + 1.2 * m, hit.bind(m))
	_at(t + 0.4, "hit_1")
	_at(t + 1.6, "hit_2")
	_at(t + 1.9, hit.bind(1))
	_at(t + 2.3, hit.bind(1))
	_at(t + 2.9, "dizzy")
	var k := 0
	for what: String in ["burp", "hot", "rocket", "sneeze", "giggle"]:
		var s := t + 4.5 + 2.8 * k
		_at(s, g._treat.bind(k % 2, what))
		for late: float in [0.3, 0.75, 1.15]:
			_at(s + late, "%s_%s" % [what, late])
		k += 1
	_at(t + 18.6, func() -> void:
		g.points = [5, 3]
		g._finish())
	_at(t + 18.6 + 3.3, "end_1")
	_at(t + 18.6 + 4.0, "end_2")
	_at(t + 18.6 + 4.3, "end_3")
	_at(t + 18.6 + 6.3, "end_4")


func _plan_splat(t: float) -> void:
	var g := game as SplatGame
	for k in 9:
		_at(t + 0.35 * k, func() -> void:
			g.ball(Vector2(200 + 110 * (k % 7), 330 + 170 * (k % 4)))
			g.ball(Vector2(1720 - 105 * (k % 7), 400 + 150 * (k % 4))))
	_at(t + 1.6, "faces_1")
	_at(t + 2.6, "faces_2")
	_at(t + 3.0, func() -> void:
		if not g._faces.is_empty():
			g.ball(g._faces[-1][3]))
	_at(t + 3.35, "face_hurt")
	_at(t + 4.0, g._send_cleaners)
	_at(t + 5.4, "clean_1")
	_at(t + 7.0, "clean_2")
	_at(t + 7.1, func() -> void: g.ball(g._cleaner_spot(0)))
	_at(t + 7.5, "clean_hit_1")
	_at(t + 7.9, "clean_hit_2")
	_at(t + 9.6, "clean_done")
	_at(t + 10.0, func() -> void:
		g.points = [60, 40]
		g._finish())
	_at(t + 13.6, "end")


func _plan_castle(t: float) -> void:
	var g := game as CastleGame
	_at(t + 0.2, g._mock.bind(0))
	_at(t + 0.7, "mock")
	_at(t + 1.2, func() -> void: g.ball(_pixel(g._kings[1].middle())))
	_at(t + 1.7, "launch_1")
	_at(t + 2.1, "launch_2")
	_at(t + 2.8, "landed")
	_at(t + 3.0, g._light_megas)
	_at(t + 3.9, func() -> void: g.ball(_pixel(g._castles[0].global_position + Vector3(0, 1.0, 0))))
	for late: float in [0.35, 0.7, 1.1, 1.6]:
		_at(t + 3.9 + late, "mega_%s" % late)
	_at(t + 6.4, func() -> void: g.ball(Vector2(1500, 190)))
	_at(t + 7.4, "missed")
	for k in 10:
		_at(t + 7.6 + 0.4 * k, func() -> void: g.ball(_pixel(g._castles[1].global_position + Vector3(-0.9 + 0.2 * k, 0.4 + 0.12 * k, 0))))
	_at(t + 11.8, "worried")
	_at(t + 12.0, g._finish)
	_at(t + 15.6, "end")


func _plan_xo(t: float) -> void:
	var g := game as XoGame
	var put := func(i: int, team: int) -> void: g.ball(_pixel(g._spot(i)), 0.0, team)
	for k in 4:
		_at(t + 0.4 * k, put.bind([0, 4, 5, 7][k], k % 2))
	_at(t + 2.2, "marks")
	_at(t + 2.4, put.bind(4, 0))
	_at(t + 2.8, "stolen_1")
	_at(t + 3.2, "stolen_2")
	_at(t + 4.2, g._swap)
	_at(t + 4.9, "swap")
	_at(t + 6.4, g._sneeze.bind(0))
	_at(t + 6.9, "sneeze")
	_at(t + 8.0, func() -> void:
		for i: int in [6, 7, 8]:
			put.call(i, 0))
	_at(t + 9.2, "line_1")
	_at(t + 10.0, "line_2")


func _plan_keeper(t: float) -> void:
	var g := game as KeeperGame
	var head := func() -> void: g.ball(_pixel(g._keeper.middle(g._keeper.phase, g._keeper._shift) + Vector3(0, 0.5, 0)), 0.0, 0)
	var shoot := func(goal: bool) -> void:
		for n in 300:
			var spot := Vector2(randf_range(-3.2, 3.2), randf_range(-1.8, 1.2))
			var free := g._keeper.covers(spot, g._keeper.phase, KeeperGame.BALL + 0.02, g._keeper._shift) < 0
			if free and g._keeper.baby_covers(spot, g._keeper.phase, KeeperGame.BALL) < 0 and goal:
				g._keeper._rest = 1.0
				g.ball(_pixel(Vector3(spot.x, spot.y, 0)), 0.0, 1)
				return
			var near: float = g._keeper._nearest(spot, g._keeper.phase, g._keeper._shift, false).y
			if not goal and near > 0.25 and near < 0.45:
				g._keeper._rest = 0.0
				g.ball(_pixel(Vector3(spot.x, spot.y, 0)), 0.0, 0)
				return
	_at(t + 0.2, "start")
	_at(t + 0.6, shoot.bind(false))
	_at(t + 0.75, "grab")
	_at(t + 1.3, "tease")
	_at(t + 2.0, head)
	_at(t + 2.5, "bonk")
	_at(t + 4.0, shoot.bind(false))
	_at(t + 5.2, shoot.bind(false))
	_at(t + 5.9, "glasses")
	_at(t + 7.4, func() -> void: g._baby_at = 99.0)
	_at(t + 8.4, "baby")
	for k in 3:
		_at(t + 9.6 + 0.7 * k, shoot.bind(true))
	_at(t + 9.9, "goal")
	_at(t + 12.6, "ink")
	_at(t + 15.0, func() -> void: g._power_at = [99.0])
	_at(t + 16.0, "power")
	_at(t + 17.0, g._finish)
	_at(t + 20.2, "end")


func _process(delta: float) -> void:
	RenderingServer.force_draw(false)
	clock += delta
	while not plan.is_empty() and plan[0][0] <= clock:
		var what: Variant = plan.pop_front()[1]
		if what is Callable:
			(what as Callable).call()
		else:
			get_viewport().get_texture().get_image().save_png(folder.path_join("%s_%s.png" % [kind, what]))
	if plan.is_empty():
		print(kind, " done")
		get_tree().quit()

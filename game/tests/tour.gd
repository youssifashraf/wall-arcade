extends Node
## Walks through the real program with pretend balls: menu, settings, levels,
## a game, and back. godot --path game res://tests/tour.tscn -- folder

var folder := ""


func _ready() -> void:
	folder = OS.get_cmdline_user_args()[0]
	Program.settings.camera = ""  # only the pretend balls
	Link.set_process(false)  # nor the camera of a game that is open now
	get_tree().root.add_child.call_deferred(Node.new())
	_walk.call_deferred()


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _shoot(file: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	RenderingServer.force_draw(false)  # a minimised window does not draw by itself
	get_viewport().get_texture().get_image().save_png(folder.path_join(file + ".png"))


func _click(at: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	event.position = at
	get_viewport().push_input(event, true)
	event = event.duplicate()
	event.pressed = false
	get_viewport().push_input(event, true)


func _press_space() -> void:
	var event := InputEventKey.new()
	event.keycode = KEY_SPACE
	event.pressed = true
	get_viewport().push_input(event, true)
	event = event.duplicate()
	event.pressed = false
	get_viewport().push_input(event, true)


func _walk() -> void:
	# This node must outlive the scenes it opens.
	get_tree().current_scene = null
	Program.open(Program.MENU)
	await _wait(2.0)
	_shoot("menu")
	var f9 := InputEventKey.new()
	f9.keycode = KEY_F9
	f9.pressed = true
	get_viewport().push_input(f9, true)
	await _wait(0.3)
	_shoot("f9_no_camera")
	get_tree().current_scene._page.visible = true
	await _wait(0.3)
	_shoot("settings")
	var menu_now := get_tree().current_scene
	for button: Button in menu_now._page.find_children("*", "Button", true, false):
		assert(button.get_global_rect().end.y < 1080.0)  # nothing is pushed out of the picture
	for on: bool in [false, true]:  # the theme can be switched off and on
		menu_now._page.visible = true
		menu_now._fields.christmas.button_pressed = on
		menu_now._save()
		assert(Program.settings.christmas == on and menu_now.has_node("Christmas") == on)
		await _wait(0.2)
		_shoot("menu_christmas_%s" % on)
	get_tree().current_scene._page.visible = false
	get_tree().current_scene._songs.visible = true
	await _wait(0.3)
	_shoot("music")
	get_tree().current_scene._songs.visible = false
	Program.open(Program.SETUP)
	await _wait(1.5)
	_shoot("setup_no_camera")
	assert(get_tree().current_scene._next_button.disabled)
	Program.open(Program.MENU)
	await _wait(2.0)
	for i in 5:
		var menu := get_tree().current_scene
		var at: Vector2 = menu._place(i) + Vector2(280, 150)
		Link.hit.emit(at / Vector2(1920, 1080), 0, 0.1)
		await _wait(0.2)
		assert(menu._game == -1)  # a stray ball chooses nothing
		_click(at)
		await _wait(0.1)
		assert(menu._game == i and not menu._chosen)
		await _wait(1.2)
		if i == 2:
			_shoot("levels")
		_click(Vector2([384, 960, 1536][i % 3], 594))
		await _wait(2.5)
		var game := get_tree().current_scene as WallGame
		print(game.name, " level ", game.level, " stage ", game.stage)
		assert(game.level == i % 3)
		game.round_length = 3.0
		for x: float in [0.25, 0.75]:
			Link.hit.emit(Vector2(x, 0.6), 0 if x < 0.5 else 1, 0.1)
		await _wait(1.5)
		assert(game.stage == WallGame.Stage.WAKE)  # balls do not start the match
		if i == 0:
			_shoot("before_space")
		_press_space()
		await _wait(0.2)
		assert(game.stage == WallGame.Stage.COUNTDOWN)
		await _wait(6.0)
		if game.stage == WallGame.Stage.PLAY and i >= 3:
			game._sudden = false
			game._finish()  # nobody threw, so it would wait for a deciding goal
		assert(game.stage == WallGame.Stage.RESULT)
		game._result_time = 1.0
		await _wait(3.0)
		assert(get_tree().current_scene.name == "Menu")
	print("the tour is complete")
	get_tree().quit()

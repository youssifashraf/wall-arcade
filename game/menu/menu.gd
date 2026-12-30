extends Control
## The start page: click a picture to choose that game, then a level to play it.
## Balls do nothing here, so a stray one cannot start a game.

const GAMES: Array[Array] = [
	["Hungry Monsters", "monsters", Color(1.0, 0.45, 0.10)],
	["Splat Battle", "splat", Color(0.95, 0.15, 0.35)],
	["Castle Crash", "castle", Color(0.95, 0.62, 0.10)],
	["XO Race", "xo", Color(0.20, 0.45, 1.0)],
	["Beat the Keeper", "keeper", Color(0.58, 0.25, 0.95)],
]
const PAINTS: Array[String] = ["orange", "green", "pink", "yellow", "red", "blue", "purple"]
const WIFI := "wifi"
const CARD := Vector2(560, 385)
const LEVELS: Array[Array] = [["EASY", Color(0.15, 0.68, 0.30)], ["MEDIUM", Color(0.98, 0.62, 0.05)], ["HARD", Color(0.90, 0.15, 0.20)]]
const LEVEL_CARD := Vector2(520, 430)

var _cards: Array[Control] = []
var _state: Label
var _sounds := Sounds.new()
var _chosen := false
var _game := -1  # waiting for a level once a game is chosen
var _ready_at := 0.0  # a double click must not choose the level too
var _levels: Control
var _level_cards: Array[Control] = []
var _now := 0.0
var _page: Control
var _songs: Control  # the page for the background song
var _song_name: Label
var _song_note: Label
var _own_tunes: Button
var _dialog := FileDialog.new()
var _fields := {}
var _camera := ""
var _teams := ""
var _neon := false


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE  # clicks go on to _unhandled_input
	var back := ColorRect.new()
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/menu_back.gdshader")
	back.material = mat
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var behind := CanvasLayer.new()
	behind.layer = -2  # the snow falls between this and everything else
	add_child(behind)
	behind.add_child(back)
	add_child(_sounds)
	_dress()
	_sounds.start_music("music_splat", -16.0)

	var title := GameHud.label("WALL ARCADE", 150, Color(1, 0.86, 0.15), 40)
	title.position = Vector2(0, 8)
	title.size = Vector2(1920, 190)
	add_child(title)
	var credit := GameHud.label("Designed by Youssef Ashraf", 30, Color(1, 1, 1, 0.85), 8)
	credit.position = Vector2(0, 1022)
	credit.size = Vector2(1920, 46)
	add_child(credit)
	for i in GAMES.size():
		_cards.append(_card(i))
	_side_box()
	_levels_page()
	_settings_page()
	_songs_page()
	Link.tell_stage("wake")
	Program.start_camera()


## Christmas, or not, as the settings say now.
func _dress() -> void:
	var old := get_node_or_null("Christmas")
	if old != null:
		old.free()
	if Christmas.on():
		var theme_layer := Christmas.new()
		theme_layer.name = "Christmas"
		add_child(theme_layer)
		theme_layer.layer = -1


func _exit_tree() -> void:
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)


func _place(i: int) -> Vector2:
	return Vector2(80 + (i % 3) * 600, 205 + (i / 3) * 420)


func _card(i: int) -> Control:
	var colour: Color = GAMES[i][2]
	var card := Control.new()
	card.position = _place(i)
	card.size = CARD
	card.pivot_offset = CARD / 2.0
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(card)
	var frame := Panel.new()
	frame.size = CARD
	frame.add_theme_stylebox_override("panel", Ui.box(colour, 38, 0))
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(frame)
	var window := Panel.new()  # rounds the corners of the picture
	window.position = Vector2(12, 12)
	window.size = Vector2(CARD.x - 24, 302)
	window.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	window.add_theme_stylebox_override("panel", Ui.box(Color.WHITE, 28, 0, false))
	window.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(window)
	var picture := TextureRect.new()
	picture.texture = _picture(i)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	picture.size = window.size
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	window.add_child(picture)
	var text := GameHud.label("%d  %s" % [i + 1, GAMES[i][0]], 50, Color.WHITE, 12)
	text.position = Vector2(0, 308)
	text.size = Vector2(CARD.x, 76)
	card.add_child(text)
	return card


static func _picture(i: int) -> Texture2D:
	return load("res://assets/menu/%s%s.jpg" % ["winter/" if Christmas.on() else "", GAMES[i][1]])


func _side_box() -> void:
	var place := _place(5)
	var how := GameHud.label("Choose\na game!", 66, Color.WHITE, 18)
	how.position = place
	how.size = Vector2(CARD.x, 170)
	add_child(how)
	_state = GameHud.label("", 28, Color(0.85, 0.88, 1.0), 0)
	_state.position = place + Vector2(0, 180)
	_state.size = Vector2(CARD.x, 90)
	_state.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_state)
	var settings := Ui.button("Settings", Color(0.36, 0.34, 0.62), func() -> void: _page.visible = true)
	settings.position = place + Vector2(28, 285)
	settings.size = Vector2(205, 90)
	add_child(settings)
	var music := Ui.button("Music", Color(0.10, 0.48, 0.55), func() -> void: _songs.visible = true)
	music.position = place + Vector2(245, 285)
	music.size = Vector2(155, 90)
	add_child(music)
	var quit := Ui.button("Quit", Color(0.62, 0.20, 0.34), func() -> void: get_tree().quit())
	quit.position = place + Vector2(412, 285)
	quit.size = Vector2(120, 90)
	add_child(quit)


func _process(delta: float) -> void:
	_now += delta
	_state.text = Program.camera_state()
	if _chosen:
		return
	var cursor := get_global_mouse_position()
	var over := false
	for i in _level_cards.size():
		_level_cards[i].position.y = _level_place(i).y + 8.0 * sin(_now * 2.0 + i * 1.1)
		var on := _game >= 0 and not _covered() and Rect2(_level_place(i), LEVEL_CARD).grow(16).has_point(cursor)
		over = over or on
		_level_cards[i].modulate = _level_cards[i].modulate.lerp(Color(1.25, 1.25, 1.25) if on else Color.WHITE, minf(delta * 12.0, 1.0))
	for i in _cards.size():
		_cards[i].position.y = _place(i).y + 6.0 * sin(_now * 1.8 + i * 1.1)
		_cards[i].rotation = 0.008 * sin(_now * 1.3 + i * 1.7)
		var on := _game < 0 and not _covered() and Rect2(_place(i), CARD).grow(12).has_point(cursor)
		over = over or on
		_cards[i].scale = _cards[i].scale.lerp(Vector2.ONE * (1.05 if on else 1.0), minf(delta * 12.0, 1.0))
	var shape := Control.CURSOR_POINTING_HAND if over else Control.CURSOR_ARROW
	Input.set_default_cursor_shape(shape as Input.CursorShape)
	_levels.mouse_default_cursor_shape = shape


## A page lies over the games.
func _covered() -> bool:
	return _page.visible or _songs.visible


# -- the background song ------------------------------------------------------

func _songs_page() -> void:
	_songs = Control.new()
	_songs.set_anchors_preset(Control.PRESET_FULL_RECT)
	_songs.visible = false
	add_child(_songs)
	var shade := ColorRect.new()
	shade.color = Color(0.03, 0.02, 0.10, 0.75)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_songs.add_child(shade)
	var sheet := PanelContainer.new()
	sheet.add_theme_stylebox_override("panel", Ui.box(Color(0.16, 0.13, 0.34), 40, 5))
	sheet.position = Vector2(360, 190)
	sheet.custom_minimum_size = Vector2(1200, 0)
	sheet.theme = Ui.theme()
	_songs.add_child(sheet)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 22)
	sheet.add_child(column)
	column.add_child(GameHud.label("Background song", 60, Color(1, 0.86, 0.15), 0))
	_song_name = GameHud.label("", 46, Color.WHITE, 0)
	_song_name.custom_minimum_size = Vector2(1100, 120)
	_song_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_song_name)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 30)
	column.add_child(row)
	row.add_child(Ui.button("Choose a song...", Color(0.16, 0.60, 0.30), func() -> void: _dialog.popup_centered_ratio(0.7)))
	_own_tunes = Ui.button("Back to the games' tunes", Color(0.45, 0.42, 0.60), func() -> void:
		Program.forget_song()
		_song_changed(""))
	row.add_child(_own_tunes)
	var loud := HBoxContainer.new()
	loud.alignment = BoxContainer.ALIGNMENT_CENTER
	loud.add_theme_constant_override("separation", 30)
	column.add_child(loud)
	var words := Label.new()
	words.text = "How loud"
	loud.add_child(words)
	var slider := HSlider.new()
	slider.min_value = 5
	slider.max_value = 100
	slider.step = 5
	slider.value = Program.settings.song_volume
	slider.custom_minimum_size = Vector2(620, 60)
	slider.focus_mode = Control.FOCUS_NONE
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.value_changed.connect(func(value: float) -> void:
		Program.settings.song_volume = value
		_sounds.song_volume())
	slider.drag_ended.connect(func(_changed: bool) -> void: Program.save_settings())
	loud.add_child(slider)
	_song_note = GameHud.label("", 30, Color(0.85, 0.88, 1.0), 0)
	column.add_child(_song_note)
	var close := HBoxContainer.new()
	close.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_child(close)
	close.add_child(Ui.button("Close", Color(0.45, 0.42, 0.60), func() -> void:
		Program.save_settings()
		_songs.visible = false))

	_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_dialog.use_native_dialog = true
	_dialog.title = "Choose a song"
	_dialog.filters = PackedStringArray(["*.mp3, *.ogg, *.wav ; Songs"])
	_dialog.current_dir = OS.get_system_dir(OS.SYSTEM_DIR_MUSIC)
	_dialog.file_selected.connect(_take_song)
	add_child(_dialog)
	get_window().files_dropped.connect(_dropped)
	_song_changed("", false)


## A file dropped anywhere on the menu is taken as the song.
func _dropped(files: PackedStringArray) -> void:
	if not _chosen and not files.is_empty():
		_songs.visible = true
		_take_song(files[0])


func _take_song(path: String) -> void:
	_song_changed(Program.take_song(path))


func _song_changed(problem: String, play := true) -> void:
	var own := Program.song() != null
	_song_name.text = "\u266a  " + Program.settings.song if own else "The games play their own tunes."
	_own_tunes.disabled = not own
	_song_note.text = problem if problem != "" else "An MP3, OGG or WAV file. You can also drop one onto this window."
	_song_note.label_settings.font_color = Color(1.0, 0.6, 0.45) if problem != "" else Color(0.85, 0.88, 1.0)
	if play and problem == "":
		_sounds.start_music("music_splat", -16.0)


# -- choosing ----------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if _covered():
		if event.is_action_pressed("ui_cancel"):
			_page.visible = false
			_songs.visible = false
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_pick(event.position)
	elif event is InputEventKey and event.pressed and not event.echo:
		var n: int = event.keycode - KEY_1
		if event.keycode == KEY_ESCAPE:
			_leave_levels()
		elif _game >= 0 and n >= 0 and n < LEVELS.size():
			_play(n)
		elif _game < 0 and n >= 0 and n < GAMES.size():
			_choose(n)


func _pick(place: Vector2) -> void:
	if _covered() or _chosen or _now < _ready_at:
		return
	if _game >= 0:
		for i in LEVELS.size():
			if Rect2(_level_place(i), LEVEL_CARD).grow(16).has_point(place):
				_play(i)
		return
	for i in _cards.size():
		if Rect2(_place(i), CARD).grow(12).has_point(place):
			_choose(i)
			return


func _choose(i: int) -> void:
	_game = i
	_ready_at = _now + 0.35
	_sounds.play("go")
	(_levels.get_node("Picture") as TextureRect).texture = _picture(i)
	(_levels.get_node("Name") as Label).text = GAMES[i][0]
	_levels.visible = true
	_levels.modulate.a = 0.0
	create_tween().tween_property(_levels, "modulate:a", 1.0, 0.25)
	for k in _level_cards.size():
		var t := _level_cards[k].create_tween()
		t.tween_property(_level_cards[k], "scale", Vector2.ONE, 0.5).from(Vector2.ONE * 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).set_delay(0.08 * k)


func _leave_levels() -> void:
	if not _chosen:
		_game = -1
		_levels.visible = false


func _play(which: int) -> void:
	if _chosen or _covered():
		return
	_chosen = true
	Program.level = which
	_sounds.play("golden")
	_sounds.stop_music()
	var card := _level_cards[which]
	var t := card.create_tween()
	t.tween_property(card, "scale", Vector2.ONE * 1.25, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_callback(Program.open.bind("res://games/%s/%s.tscn" % [GAMES[_game][1], GAMES[_game][1]]))


# -- levels ------------------------------------------------------------------

func _level_place(i: int) -> Vector2:
	return Vector2(120 + i * 580, 400)


func _levels_page() -> void:
	_levels = Control.new()
	_levels.set_anchors_preset(Control.PRESET_FULL_RECT)
	_levels.mouse_filter = Control.MOUSE_FILTER_STOP
	_levels.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			_pick(event.position))
	_levels.visible = false
	add_child(_levels)
	var picture := TextureRect.new()
	picture.name = "Picture"
	picture.set_anchors_preset(Control.PRESET_FULL_RECT)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	picture.modulate = Color(0.38, 0.36, 0.52)
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_levels.add_child(picture)
	var name_label := GameHud.label("", 160, Color(1, 0.86, 0.15), 40)
	name_label.name = "Name"
	name_label.position = Vector2(0, 60)
	name_label.size = Vector2(1920, 200)
	_levels.add_child(name_label)
	var how := GameHud.label("Choose a level!", 66, Color.WHITE, 20)
	how.position = Vector2(0, 265)
	how.size = Vector2(1920, 90)
	_levels.add_child(how)
	for i in LEVELS.size():
		var card := Panel.new()
		card.add_theme_stylebox_override("panel", Ui.box(LEVELS[i][1], 60, 12))
		card.position = _level_place(i)
		card.size = LEVEL_CARD
		card.pivot_offset = LEVEL_CARD / 2.0
		card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_levels.add_child(card)
		_level_cards.append(card)
		for k in i + 1:
			var star := Polygon2D.new()
			var points := PackedVector2Array()
			for c in 10:
				var r := 66.0 if c % 2 == 0 else 30.0
				points.append(Vector2(0, -r).rotated(TAU * c / 10.0))
			star.polygon = points
			star.color = Color(1.0, 0.93, 0.45)
			star.position = Vector2(LEVEL_CARD.x / 2.0 + (k - i / 2.0) * 145.0, 150)
			card.add_child(star)
		var text := GameHud.label(LEVELS[i][0], 104, Color.WHITE, 22)
		text.position = Vector2(0, 240)
		text.size = Vector2(LEVEL_CARD.x, 150)
		card.add_child(text)


# -- settings ----------------------------------------------------------------

func _settings_page() -> void:
	_page = Control.new()
	_page.set_anchors_preset(Control.PRESET_FULL_RECT)
	_page.visible = false
	add_child(_page)
	var shade := ColorRect.new()
	shade.color = Color(0.03, 0.02, 0.10, 0.75)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_page.add_child(shade)
	var sheet := PanelContainer.new()
	sheet.add_theme_stylebox_override("panel", Ui.box(Color(0.16, 0.13, 0.34), 40, 5))
	sheet.position = Vector2(310, 10)
	sheet.custom_minimum_size = Vector2(1300, 0)
	_page.add_child(sheet)
	sheet.theme = Ui.theme()
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	sheet.add_child(column)
	column.add_child(GameHud.label("Settings", 60, Color(1, 0.86, 0.15), 0))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 30)
	grid.add_theme_constant_override("v_separation", 7)
	column.add_child(grid)

	var address := LineEdit.new()
	address.placeholder_text = "for example http://192.168.1.20:8080/video"
	address.text = Program.settings.address
	address.custom_minimum_size = Vector2(700, 0)
	_camera = Program.settings.camera
	var cameras := Ui.camera_list(func(chosen: String) -> void: _camera = chosen)
	cameras.add_item("Phone over Wi-Fi, address below")
	cameras.set_item_metadata(cameras.item_count - 1, WIFI)
	_row(grid, "Camera", "", cameras)
	_row(grid, "Phone address (Wi-Fi only)", "address", address)
	_row(grid, "Picture width on the wall", "width", _number(0.5, 10.0, 0.01, " m"))
	_row(grid, "Height of the picture's lower edge", "bottom", _number(0.0, 3.0, 0.05, " m"))
	_row(grid, "Ball diameter", "ball", _number(4.0, 40.0, 0.5, " cm"))
	var grey := CheckButton.new()
	grey.toggled.connect(func(on: bool) -> void: grey.text = "On" if on else "Off")
	grey.text = "Off"
	var christmas := CheckButton.new()
	christmas.toggled.connect(func(on: bool) -> void: christmas.text = "On" if on else "Off")
	christmas.text = "Off"
	# Side by side: one more row would push the buttons out of the picture.
	var both := HBoxContainer.new()
	both.add_theme_constant_override("separation", 40)
	var words := Label.new()
	words.text = "Christmas theme"
	for part: Control in [grey, words, christmas]:
		both.add_child(part)
	_row(grid, "Greyscale games", "", both)
	_fields.grey = grey
	_fields.christmas = christmas
	grey.button_pressed = Program.settings.grey
	christmas.button_pressed = Program.settings.christmas
	_row(grid, "Brightness of the games", "brightness", _number(10.0, 100.0, 5.0, " %"))
	var kinds := OptionButton.new()
	kinds.add_item("Any colours")
	kinds.add_item("Neon orange and yellow, with a UV lamp")
	kinds.get_popup().add_theme_font_size_override("font_size", 34)
	_neon = Program.settings.neon
	kinds.select(1 if _neon else 0)
	_row(grid, "The balls", "", kinds)
	var teams := OptionButton.new()
	teams.add_item("Red throws from the left, blue from the right")
	teams.add_item("Each team has its own ball colour")
	teams.get_popup().add_theme_font_size_override("font_size", 34)
	_teams = Program.settings.teams
	_row(grid, "How to tell the teams apart", "", teams)
	_row(grid, "Red team's ball colour", "red_ball", _paints())
	_row(grid, "Blue team's ball colour", "blue_ball", _paints())
	kinds.item_selected.connect(func(i: int) -> void:
		_neon = i == 1
		if _neon:  # the only two colours that count now
			_fields.red_ball.select(PAINTS.find("orange"))
			_fields.blue_ball.select(PAINTS.find("yellow")))
	var chosen := func(i: int) -> void:
		_teams = ["side", "colour"][i]
		_fields.red_ball.disabled = i == 0
		_fields.blue_ball.disabled = i == 0
	teams.item_selected.connect(chosen)
	teams.select(0 if _teams == "side" else 1)
	chosen.call(teams.selected)

	var note := GameHud.label("", 28, Color(1.0, 0.6, 0.45), 0)
	column.add_child(note)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 30)
	column.add_child(buttons)
	var save := func() -> bool:
		if _teams == "colour" and _fields.red_ball.selected == _fields.blue_ball.selected:
			note.text = "The two teams need different ball colours."
			return false
		if _teams == "colour" and _neon and [_fields.red_ball, _fields.blue_ball].any(func(f: OptionButton) -> bool: return PAINTS[f.selected] not in ["orange", "yellow"]):
			note.text = "With neon balls, one team has orange and the other yellow."
			return false
		if _camera == WIFI and _fields.address.text.strip_edges() == "":
			note.text = "Type the phone's address first."
			return false
		note.text = ""
		_save()
		return true
	buttons.add_child(Ui.button("Save", Color(0.16, 0.60, 0.30), save))
	buttons.add_child(Ui.button("Start setup", Color(0.95, 0.50, 0.08), func() -> void:
		if save.call():
			Program.open(Program.SETUP)))
	buttons.add_child(Ui.button("Close", Color(0.45, 0.42, 0.60), func() -> void: _page.visible = false))


func _row(grid: GridContainer, text: String, key: String, field: Control) -> void:
	var name_label := Label.new()
	name_label.text = text
	name_label.custom_minimum_size = Vector2(520, 0)
	grid.add_child(name_label)
	grid.add_child(field)
	if key == "":
		return
	_fields[key] = field
	if field is SpinBox:
		(field as SpinBox).value = Program.settings[key]
	elif field is CheckButton:
		(field as CheckButton).button_pressed = Program.settings[key]
	elif field is OptionButton:
		(field as OptionButton).select(maxi(PAINTS.find(Program.settings[key]), 0))


func _number(low: float, high: float, step: float, unit: String) -> SpinBox:
	var box := SpinBox.new()
	box.min_value = low
	box.max_value = high
	box.step = step
	box.suffix = unit
	return box


func _paints() -> OptionButton:
	var list := OptionButton.new()
	for paint in PAINTS:
		list.add_item(paint.capitalize())
	list.get_popup().add_theme_font_size_override("font_size", 34)
	return list


func _save() -> void:
	for key: String in _fields:
		var field: Control = _fields[key]
		if field is SpinBox:
			(field as SpinBox).apply()
			Program.settings[key] = (field as SpinBox).value
		elif field is CheckButton:
			Program.settings[key] = (field as CheckButton).button_pressed
		elif field is OptionButton:
			Program.settings[key] = PAINTS[(field as OptionButton).selected]
		else:
			Program.settings[key] = (field as LineEdit).text.strip_edges()
	Program.settings.camera = Program.settings.address if _camera == WIFI else _camera
	Program.settings.teams = _teams
	Program.settings.neon = _neon
	Program.save_settings()
	_dress()
	_sounds.start_music("music_splat", -16.0)
	Program.stop_camera()
	Program.start_camera()
	_page.visible = false

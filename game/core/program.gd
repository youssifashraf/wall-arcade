extends Node
## The program around the games: opens games and the menu, remembers the
## settings, and runs the camera program in the background.

const MENU := "res://menu/menu.tscn"
const SETUP := "res://menu/setup.tscn"
const FILE := "user://settings.cfg"
const RECORD := 60.0  # seconds
const SONG_KINDS: Array[String] = ["mp3", "ogg", "wav"]

## camera is empty when the mouse stands in for balls, a number for a camera
## of this computer, or an address. address remembers the last one typed.
var settings := {
	"camera": "",
	"address": "",
	"width": 3.0,  # metres
	"ball": 16.0,  # centimetres
	"bottom": 0.5,  # metres
	"grey": false,  # games without colours: everything colourful is a ball
	"neon": false,  # only orange and yellow balls count, and the games avoid these colours
	"brightness": 100.0,  # percent, of the games' light on the wall
	"teams": "side",  # "side": where the thrower stands, or "colour" of the ball
	"red_ball": "orange",
	"blue_ball": "green",
	"christmas": true,  # snow, lights, Santa hats and Jingle Bells
	"song": "",  # the name of the user's own background song; empty for the games' tunes
	"song_kind": "",
	"song_volume": 35.0,  # percent
}
var level := 1  # 0 easy, 1 medium, 2 hard: chosen in the menu
var _song: AudioStream  # loaded once
var _pid := -1
var _iriun_opened := false
var _fade := ColorRect.new()
var _busy := false
var _recording := 0.0  # seconds left
var _note := GameHud.label("", 24, Color(1, 1, 1, 0.7), 6)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var file := ConfigFile.new()
	if file.load(FILE) == OK:
		for key: String in settings:
			var value: Variant = file.get_value("room", key, settings[key])
			if typeof(value) == typeof(settings[key]):
				settings[key] = value
	var layer := CanvasLayer.new()
	layer.layer = 90
	add_child(layer)
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.color = Color(0.05, 0.03, 0.12, 0.0)
	layer.add_child(_fade)
	_note.position = Vector2(24, 1040)  # beside the designer's name in the menu
	_note.size = Vector2(500, 32)
	_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_note.visible = false
	layer.add_child(_note)


func _exit_tree() -> void:
	stop_camera()


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo():
		return
	var key := (event as InputEventKey).keycode
	if key == KEY_F11:
		var full := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if full else DisplayServer.WINDOW_MODE_FULLSCREEN)
	elif key == KEY_F9 and _recording <= 0.0:
		var on := Link.record(RECORD)
		_recording = RECORD if on else 3.0
		_note.text = "Recording" if on else "No camera to record"
		_note.visible = true
	elif key == KEY_ESCAPE and get_tree().current_scene is WallGame:
		open(MENU)


## F9 films a minute of play, to improve the ball finding with. It stays on this computer.
func _process(delta: float) -> void:
	if _recording > 0.0:
		_recording -= delta
		_note.visible = _recording > 0.0


func open(scene: String) -> void:
	if _busy:
		return
	_busy = true
	var t := create_tween()
	t.tween_property(_fade, "color:a", 1.0, 0.25)
	t.tween_callback(func() -> void: get_tree().change_scene_to_file(scene))
	t.tween_interval(0.15)
	t.tween_property(_fade, "color:a", 0.0, 0.35)
	t.parallel().tween_callback(func() -> void: _busy = false)


## A layer over a page that changes its colours as the settings say, or null.
func look(is_game: bool) -> CanvasLayer:
	var grey: bool = settings.grey and is_game
	var light: float = settings.brightness / 100.0 if is_game else 1.0
	if not grey and not settings.neon and light > 0.99:
		return null
	var layer := CanvasLayer.new()
	layer.layer = 80  # above the page and its texts
	var cover := ColorRect.new()
	cover.set_anchors_preset(Control.PRESET_FULL_RECT)
	cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/look.gdshader")
	mat.set_shader_parameter("grey", grey)
	mat.set_shader_parameter("neon", settings.neon)
	mat.set_shader_parameter("brightness", light)
	cover.material = mat
	layer.add_child(cover)
	return layer


func save_settings() -> void:
	var file := ConfigFile.new()
	for key: String in settings:
		file.set_value("room", key, settings[key])
	file.save(FILE)


# -- the background song ------------------------------------------------------

func _song_file(kind: String) -> String:
	return ProjectSettings.globalize_path("user://song." + kind)


## The user's own song, or null when the games play their own tunes.
func song() -> AudioStream:
	if settings.song == "":
		return null
	if _song == null:
		_song = _read_song(_song_file(settings.song_kind))
	return _song


func _read_song(path: String) -> AudioStream:
	if not FileAccess.file_exists(path):
		return null
	var stream: AudioStream
	match path.get_extension().to_lower():
		"mp3":
			var mp3 := AudioStreamMP3.load_from_file(path)
			if mp3 != null:
				mp3.loop = true
			stream = mp3
		"ogg":
			var ogg := AudioStreamOggVorbis.load_from_file(path)
			if ogg != null:
				ogg.loop = true
			stream = ogg
		"wav":
			var wav := AudioStreamWAV.load_from_file(path)
			if wav != null:
				wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
				wav.loop_end = int(wav.get_length() * wav.mix_rate)
			stream = wav
	return stream if stream != null and stream.get_length() > 1.0 else null


## Takes a copy of this file as the background song, so the original may be
## moved or deleted. Returns what is wrong with it, or nothing.
func take_song(path: String) -> String:
	var kind := path.get_extension().to_lower()
	if kind not in SONG_KINDS:
		return "This kind of file cannot be played. Please choose an MP3, OGG or WAV file."
	var stream := _read_song(path)
	if stream == null:
		return "This file cannot be played. Please try another one."
	var target := _song_file(kind)
	if path.simplify_path() != target and DirAccess.copy_absolute(path, target) != OK:
		return "The song could not be copied. Is the disk full?"
	for other in SONG_KINDS:
		if other != kind and FileAccess.file_exists(_song_file(other)):
			DirAccess.remove_absolute(_song_file(other))
	_song = stream
	settings.song = path.get_file().get_basename()
	settings.song_kind = kind
	save_settings()
	return ""


func forget_song() -> void:
	if settings.song != "" and FileAccess.file_exists(_song_file(settings.song_kind)):
		DirAccess.remove_absolute(_song_file(settings.song_kind))
	_song = null
	settings.song = ""
	settings.song_kind = ""
	save_settings()


## Every camera that can be chosen, as [name, address].
func cameras() -> Array[Array]:
	var list: Array[Array] = [["No camera (mouse)", ""]]
	if OS.get_name() == "Windows":
		var output := []
		if OS.execute(_python(), [_folder().path_join("list_cameras.py")], output) == 0:
			var names: Variant = JSON.parse_string(output[0])
			if names is Array:
				for i in names.size():
					list.append([str(names[i]), str(i)])
	var folder := "/sys/class/video4linux"
	for device in DirAccess.get_directories_at(folder) if OS.get_name() == "Linux" else PackedStringArray():
		# One camera shows up as several devices; only its first gives pictures.
		var index := FileAccess.open(folder.path_join(device).path_join("index"), FileAccess.READ)
		var title := FileAccess.open(folder.path_join(device).path_join("name"), FileAccess.READ)
		if index != null and title != null and index.get_line().strip_edges() == "0":
			list.append([title.get_line().strip_edges().get_slice(":", 0), device.trim_prefix("video")])
	if settings.address != "":
		list.append(["Phone: " + settings.address, settings.address])
	if not list.any(func(c: Array) -> bool: return c[1] == settings.camera):
		var known: String = settings.camera
		list.append([("Camera %s (not connected)" % known) if known.is_valid_int() else known, known])
	return list


# -- the camera program ------------------------------------------------------

func _folder() -> String:
	if not OS.has_feature("editor"):  # installed: it sits beside the program
		return OS.get_executable_path().get_base_dir().path_join("vision")
	return ProjectSettings.globalize_path("res://").path_join("../vision").simplify_path()


func _python() -> String:
	return _folder().path_join("python/python.exe" if OS.get_name() == "Windows" else ".venv/bin/python")


func _log() -> String:
	return ProjectSettings.globalize_path("user://camera.log")


## Iriun makes the phone a camera of this computer, but only while it is open.
## The camera program waits for its pictures, so nothing has to wait here.
func _open_iriun() -> void:
	var path := _find_iriun()
	if path == "":
		return
	if OS.get_name() == "Windows":
		var output := []
		OS.execute("tasklist.exe", ["/NH", "/FI", "IMAGENAME eq IriunWebcam.exe"], output)
		if "iriunwebcam" in str(output).to_lower():
			return
		# Minimised. The first name is only a title, which "start" wants before a path in quotes.
		OS.create_process("cmd.exe", ["/c", "start", "Iriun Webcam", "/min", path.replace("/", "\\")])
	else:
		if OS.execute("pgrep", ["-x", "iriunwebcam"]) == 0:
			return
		OS.create_process(path, [])
	await get_tree().create_timer(2.0).timeout
	get_window().grab_focus()  # its window must not cover the games


func _find_iriun() -> String:
	if OS.get_name() == "Linux":
		return "/usr/local/bin/iriunwebcam" if FileAccess.file_exists("/usr/local/bin/iriunwebcam") else ""
	for place: String in ["ProgramFiles(x86)", "ProgramFiles"]:
		var path := OS.get_environment(place).replace("\\", "/").path_join("Iriun Webcam/IriunWebcam.exe")
		if FileAccess.file_exists(path):
			return path
	# Installed somewhere else: its shortcut in the start menu knows where.
	for place: String in ["ProgramData", "APPDATA"]:
		var menu := OS.get_environment(place).replace("\\", "/").path_join("Microsoft/Windows/Start Menu/Programs")
		for folder: String in [menu, menu.path_join("Iriun Webcam")]:
			var path := folder.path_join("Iriun Webcam.lnk")
			if FileAccess.file_exists(path):
				return path
	return ""


func start_camera() -> void:
	if settings.camera.is_valid_int() and not _iriun_opened:
		_iriun_opened = true  # once: whoever closes it means it
		_open_iriun()
	if camera_running() or settings.camera == "":
		return
	var python := _python()
	if not FileAccess.file_exists(python):
		push_error("the camera program is missing: " + python)
		return
	var args: Array[String] = [
		"-E", "-u", _folder().path_join("serve.py"),
		"--camera", settings.camera, "--width", str(settings.width), "--ball", str(settings.ball),
		"--bottom", str(settings.bottom), "--teams", settings.teams, "--colours", settings.red_ball, settings.blue_ball,
		"--log", _log(), "--with-parent"]
	if settings.neon:
		args.append("--neon")
	_pid = OS.create_process(python, args)


func stop_camera() -> void:
	if camera_running():
		OS.kill(_pid)
	_pid = -1


func camera_running() -> bool:
	return _pid > 0 and OS.is_process_running(_pid)


## One line for the menu.
func camera_state() -> String:
	if settings.camera == "":
		return "No camera: the mouse throws the balls"
	if Link.online:
		return Link.status if Link.status != "" else "Camera program connected"
	if camera_running():
		return "Starting the camera program..."
	if _pid < 0:
		return "The camera program is not running"
	var lines := FileAccess.get_file_as_string(_log()).strip_edges().split("\n")
	return "The camera program stopped: " + lines[-1].left(90)

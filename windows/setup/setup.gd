extends Control
## The Windows setup program. build.py packs the games into payload.bin and
## exports this project as one file. It installs for the current user only, so
## it needs no administrator; Iriun's own installer asks for that itself.
##
## To test the unpacking on any system: godot --headless --main-pack SETUP.exe -- FOLDER

const VERSION := "1.0.0"
const MAKER := "Youssef Ashraf"
const SPACE := 1_000_000_000  # bytes

var folder := OS.get_environment("LOCALAPPDATA").replace("\\", "/").path_join("Programs/Wall Arcade")

var _text := Label.new()
var _bar := ProgressBar.new()
var _iriun := CheckBox.new()
var _desktop := CheckBox.new()
var _go := Button.new()
var _by_hand := Button.new()


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		folder = args[0]
		var problem := await _unpack()
		print("unpacked" if problem == "" else problem)
		get_tree().quit(0 if problem == "" else 1)
		return
	_build()


func _build() -> void:
	theme = Theme.new()
	theme.default_font = load("res://font.ttf")
	theme.default_font_size = 22
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 44)
	box.add_theme_constant_override("separation", 14)
	add_child(box)
	var title := Label.new()
	title.text = "Wall Arcade"
	title.add_theme_font_size_override("font_size", 60)
	title.add_theme_color_override("font_color", Color(1.0, 0.85, 0.15))
	box.add_child(title)
	var maker := Label.new()
	maker.text = "Designed by " + MAKER
	box.add_child(maker)
	_text.text = "Five ball-throwing games for a projector on a wall.\nThey will be installed in " + folder.replace("/", "\\")
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	box.add_child(_text)
	_iriun.text = "Install Iriun Webcam, which makes a phone the camera"
	_desktop.text = "Put a shortcut on the desktop"
	for choice: CheckBox in [_iriun, _desktop]:
		choice.button_pressed = true
		box.add_child(choice)
	if _has_iriun():
		_iriun.text = "Install Iriun Webcam again (it is on this computer already)"
		_iriun.button_pressed = false
	_bar.visible = false
	_bar.max_value = 1.0
	_bar.step = 0.001
	box.add_child(_bar)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_theme_constant_override("separation", 14)
	box.add_child(row)
	_by_hand.text = "Install Iriun by hand"
	_by_hand.visible = false
	_by_hand.pressed.connect(func() -> void: OS.shell_open(folder.path_join("iriun/IriunWebcam-setup.exe")))
	_go.text = "Install"
	_go.pressed.connect(_install)
	for button: Button in [_by_hand, _go]:
		button.custom_minimum_size = Vector2(190, 56)
		row.add_child(button)


func _install() -> void:
	get_tree().auto_accept_quit = false  # half an installation is of no use
	_go.disabled = true
	_iriun.visible = false
	_desktop.visible = false
	_bar.visible = true
	_text.text = "Installing the games..."
	var problem := await _unpack()
	if problem == "" and OS.get_name() == "Windows":
		_text.text = "Making the shortcuts..."
		await _drawn()
		if not _register():
			problem = "The games are installed, but Windows did not allow the shortcuts. Start them from:\n" + folder.replace("/", "\\")
	if problem != "":
		_text.text = problem
		_go.text = "Try again"
		_go.disabled = false
		get_tree().auto_accept_quit = true
		return
	var iriun := true
	if _iriun.button_pressed and OS.get_name() == "Windows":
		_text.text = "Installing Iriun Webcam...\nWindows asks for permission: choose Yes."
		iriun = await _install_iriun()
	get_tree().auto_accept_quit = true
	_bar.visible = false
	_by_hand.visible = not iriun
	_text.text = ("Wall Arcade is installed." if iriun else "Wall Arcade is installed, but Iriun Webcam could not be installed by itself. Press the button to install it by hand.") \
			+ "\n\n1. On the phone, install the free app Iriun Webcam and open it.\n2. In the game, open Settings, choose the camera and press Start setup."
	_go.text = "Start the games"
	_go.disabled = false
	_go.pressed.disconnect(_install)
	_go.pressed.connect(func() -> void:
		OS.create_process(folder.path_join("WallArcade.exe"), [])
		get_tree().quit())


## Writes all the files, and returns what went wrong, or nothing.
func _unpack() -> String:
	var program := folder.path_join("WallArcade.exe")
	if FileAccess.file_exists(program) and FileAccess.open(program, FileAccess.READ_WRITE) == null:
		return "Wall Arcade is open. Close it, then try again."
	if DirAccess.make_dir_recursive_absolute(folder) != OK:
		return "This folder cannot be made:\n" + folder
	if DirAccess.open(folder).get_space_left() < SPACE:
		return "The disk is too full: the games need 1 GB."
	# An older version may have files that are gone now. Films and settings stay.
	for old: String in ["vision/python", "vision/wallvision"]:
		_remove(folder.path_join(old))
	var index: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://payload.json"))
	var pack := FileAccess.open("res://payload.bin", FileAccess.READ)
	if pack == null or not index is Array:
		return "This setup file is damaged. Copy it again."
	var drawn := Time.get_ticks_msec()
	for i in index.size():
		var file: Array = index[i]  # path, place, packed size, size
		var data := PackedByteArray()
		if int(file[3]) > 0:
			pack.seek(int(file[1]))
			data = pack.get_buffer(int(file[2])).decompress(int(file[3]), FileAccess.COMPRESSION_DEFLATE)
		if data.size() != int(file[3]):
			return "This setup file is damaged. Copy it again."
		var path := folder.path_join(file[0])
		DirAccess.make_dir_recursive_absolute(path.get_base_dir())
		var out := FileAccess.open(path, FileAccess.WRITE)
		if out == null or not (data.is_empty() or out.store_buffer(data)):
			return "This file cannot be written:\n" + path
		out.close()
		if Time.get_ticks_msec() - drawn > 50:
			_bar.value = float(i) / index.size()
			await get_tree().process_frame
			drawn = Time.get_ticks_msec()
	_bar.value = 1.0
	return ""


func _remove(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	dir.include_hidden = true
	for file in dir.get_files():
		dir.remove(file)
	for sub in dir.get_directories():
		if dir.is_link(sub):
			dir.remove(sub)
		else:
			_remove(path.path_join(sub))
	DirAccess.remove_absolute(path)


func _drawn() -> void:
	await get_tree().process_frame
	await get_tree().process_frame


## The start menu, the desktop, and Windows' list of installed programs.
func _register() -> bool:
	return OS.execute("powershell.exe", ["-NoProfile", "-ExecutionPolicy", "Bypass", "-File", folder.path_join("register.ps1").replace("/", "\\"),
			"-Version", VERSION, "-Maker", MAKER, "-Desktop", "yes" if _desktop.button_pressed else "no"]) == 0


## The maker's own installer, which is packed with the games: no internet is needed.
func _install_iriun() -> bool:
	var pid := OS.create_process("powershell.exe", ["-NoProfile", "-ExecutionPolicy", "Bypass", "-File", folder.path_join("iriun.ps1").replace("/", "\\")])
	if pid <= 0:
		return false
	while OS.is_process_running(pid):
		await get_tree().create_timer(0.3).timeout
	return OS.get_process_exit_code(pid) == 0 or _has_iriun()


func _has_iriun() -> bool:
	return ["ProgramFiles(x86)", "ProgramFiles"].any(func(place: String) -> bool:
		return FileAccess.file_exists(OS.get_environment(place).replace("\\", "/").path_join("Iriun Webcam/IriunWebcam.exe")))

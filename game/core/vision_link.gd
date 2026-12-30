class_name VisionLink
extends Node
## Receives ball hits from the camera program over a local WebSocket.
## Message: {"type": "hit", "x": 0..1, "y": 0..1, "team": 0 | 1 | null, "age": seconds}
## x and y run from the top left of the projected picture.
## The game answers with {"type": "stage", "name": ...} so teams are learned at the countdown.
## {"type": "markers", "show": bool} covers the screen with the calibration picture.

signal hit(place: Vector2, team: int, age: float)
signal seen(balls: Array)  ## during setup: every ball in the newest camera picture
signal picture(image: Texture2D)  ## during setup: the camera's view
signal wall_found(fit: String)
signal wall_lost(problem: String)

const ADDRESS := "ws://127.0.0.1:8777"

var online := false
var status := ""  # what the camera program is doing, in words
var _socket := WebSocketPeer.new()
var _retry := 0.0
var _cover := CanvasLayer.new()
var _stage := ""
var _setup := ""
var _grey := false
var _note := GameHud.label("", 26, Color(0.35, 0.35, 0.40), 0)


func _ready() -> void:
	var page := TextureRect.new()
	page.texture = preload("res://assets/calibration.png")
	page.set_anchors_preset(Control.PRESET_FULL_RECT)
	page.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_cover.layer = 100
	_cover.visible = false
	_cover.add_child(page)
	add_child(_cover)
	# Below the markers, where it cannot disturb them.
	_note.position = Vector2(0, 1034)
	_note.size = Vector2(1920, 40)
	_cover.add_child(_note)
	_socket.inbound_buffer_size = 1 << 20  # camera pictures


func _process(delta: float) -> void:
	_socket.poll()
	match _socket.get_ready_state():
		WebSocketPeer.STATE_OPEN:
			if not online:
				online = true
				_socket.send_text(JSON.stringify({"type": "setup", "step": _setup}))
				_tell()
				_socket.send_text(JSON.stringify({"type": "grey", "on": _grey}))
			while _socket.get_available_packet_count() > 0:
				var packet := _socket.get_packet()
				if _socket.was_string_packet():
					_read(packet.get_string_from_utf8())
				else:
					_show(packet)
		WebSocketPeer.STATE_CLOSED:
			online = false
			status = ""
			_cover.visible = false
			_retry -= delta
			if _retry <= 0.0:
				_retry = 1.5
				_socket.connect_to_url(ADDRESS)


## Tells the camera program what the game is doing now.
func tell_stage(stage_name: String) -> void:
	_stage = stage_name
	if online:
		_tell()


## Which part of the setup is open: "aim", "wall", "throw", or "" for none.
func setup(step: String) -> void:
	_setup = step
	if online:
		_socket.send_text(JSON.stringify({"type": "setup", "step": step}))


## Whether the picture on the wall has no colours, so all colours are balls.
func tell_grey(on: bool) -> void:
	_grey = on
	if online:
		_socket.send_text(JSON.stringify({"type": "grey", "on": on}))


## Keep the next seconds of the camera as a film on this computer.
func record(seconds: float) -> bool:
	if online:
		_socket.send_text(JSON.stringify({"type": "record", "seconds": seconds}))
	return online


## The diameter of the balls in centimetres, once it was measured.
func ball_size(cm: float) -> void:
	if online:
		_socket.send_text(JSON.stringify({"type": "ball", "cm": cm}))


## Esc leaves the marker page, which hides everything else.
func _unhandled_key_input(event: InputEvent) -> void:
	if _cover.visible and event.is_action_pressed("ui_cancel"):
		_cover.visible = false
		get_viewport().set_input_as_handled()
		Program.open(Program.SETUP)


func _show(packet: PackedByteArray) -> void:
	var image := Image.new()
	if image.load_jpg_from_buffer(packet) == OK:
		picture.emit(ImageTexture.create_from_image(image))


func _tell() -> void:
	if _stage != "":
		_socket.send_text(JSON.stringify({"type": "stage", "name": _stage}))


func _read(text: String) -> void:
	var m: Variant = JSON.parse_string(text)
	if not m is Dictionary:
		return
	if m.get("type") == "markers":
		_cover.visible = m.get("show") == true
		return
	if m.get("type") == "status":
		status = str(m.get("text", ""))
		_note.text = status + "      Esc: back to the setup"
		return
	if m.get("type") == "wall":
		if m.has("fit"):
			wall_found.emit(str(m.fit))
		else:
			wall_lost.emit(str(m.get("problem", "")))
		return
	if m.get("type") == "seen":
		if m.get("balls") is Array:
			seen.emit(m.balls)
		return
	if m.get("type") != "hit" or _cover.visible:
		return
	if not (m.get("x") is float and m.get("y") is float):
		return
	var place := Vector2(m.x, m.y)
	if not Rect2(0, 0, 1, 1).has_point(place):
		return
	var team: Variant = m.get("team")
	var age: Variant = m.get("age")
	hit.emit(place, int(team) if team is float else -1, clampf(age, 0.0, 0.5) if age is float else 0.0)

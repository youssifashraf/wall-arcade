class_name GameHud
extends CanvasLayer
## Scores, clock and big messages. Sized to be read across a room.

const FONT := preload("res://assets/fonts/Baloo2.ttf")
const INK := Color(0.10, 0.08, 0.20)

## Written after each score, such as %.
var unit := ""
var _root := Control.new()
var _points: Array[Label] = []
var _plates: Array[PanelContainer] = []
var _clock: Label
var _clock_plate: PanelContainer
var _message: Label
var _title: Label
var _small: Label
var _says := {}  # the speech bubble of each character


func setup(names: Array[String], colours: Array[Color]) -> void:
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	for i in 2:
		var plate := _plate(colours[i], 44)
		var column := VBoxContainer.new()
		column.add_theme_constant_override("separation", -38)
		plate.add_child(column)
		column.add_child(label(names[i], 38, Color.WHITE, 0))
		var points := label("0", 112, Color.WHITE, 0)
		column.add_child(points)
		plate.custom_minimum_size = Vector2(210, 0)
		_root.add_child(plate)
		if i == 0:
			plate.position = Vector2(32, 24)
		else:
			# Pinned to the right edge, so a wide score grows inwards.
			plate.set_anchors_preset(Control.PRESET_TOP_RIGHT)
			plate.grow_horizontal = Control.GROW_DIRECTION_BEGIN
			plate.offset_left = -32
			plate.offset_right = -32
			plate.offset_top = 24
		plate.pivot_offset = Vector2(105, 80)
		_points.append(points)
		_plates.append(plate)
	_clock_plate = _plate(Color(1, 1, 1, 0.96), 60)
	_clock = label("90", 96, INK, 0)
	_clock_plate.add_child(_clock)
	_clock_plate.custom_minimum_size = Vector2(190, 0)
	_clock_plate.position = Vector2(960 - 95, 24)
	_clock_plate.pivot_offset = Vector2(95, 60)
	_root.add_child(_clock_plate)
	# Messages sit on the grass, clear of the faces.
	_message = _banner(170, 800, 230)
	_title = _banner(210, 20, 270)
	_small = label("", 62, Color.WHITE, 20)
	_small.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_small.offset_top = -160
	_small.offset_bottom = -50
	_root.add_child(_small)


static func label(text: String, size: int, colour: Color, outline: int) -> Label:
	var look := LabelSettings.new()
	var heavy := FontVariation.new()
	heavy.base_font = FONT
	heavy.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 800}
	look.font = heavy
	look.font_size = size
	look.font_color = colour
	if outline > 0:
		look.outline_size = outline
		look.outline_color = INK
		look.shadow_size = 10
		look.shadow_color = Color(0, 0, 0, 0.35)
		look.shadow_offset = Vector2(0, 8)
	var node := Label.new()
	node.text = text
	node.label_settings = look
	node.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	node.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return node


func _banner(size: int, top: float, height: float) -> Label:
	var node := label("", size, Color.WHITE, 40)
	node.position = Vector2(0, top)
	node.size = Vector2(1920, height)
	node.pivot_offset = Vector2(960, height / 2)
	_root.add_child(node)
	return node


func _plate(colour: Color, radius: int) -> PanelContainer:
	var box := StyleBoxFlat.new()
	box.bg_color = colour
	box.set_corner_radius_all(radius)
	box.border_color = Color.WHITE
	box.set_border_width_all(8)
	box.shadow_color = Color(0, 0, 0, 0.3)
	box.shadow_size = 16
	box.shadow_offset = Vector2(0, 8)
	box.content_margin_left = 26
	box.content_margin_right = 26
	box.content_margin_top = 4
	box.content_margin_bottom = 0
	var plate := PanelContainer.new()
	plate.add_theme_stylebox_override("panel", box)
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return plate


func _pop(node: CanvasItem, size: float) -> void:
	node.scale = Vector2.ONE * size
	var t := node.create_tween()
	t.tween_property(node, "scale", Vector2.ONE, 0.45).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


func score(team: int, points: int, pop := true) -> void:
	_points[team].text = str(points) + unit
	if pop:
		_pop(_plates[team], 1.18)


func clock(seconds: int, urgent: bool) -> void:
	var text := str(seconds)
	if text == _clock.text:
		return
	_clock.text = text
	_clock.label_settings.font_color = Color(0.90, 0.10, 0.08) if urgent else INK
	if urgent:
		_pop(_clock_plate, 1.25)


func show_scores(yes: bool) -> void:
	for p in _plates:
		p.visible = yes
	_clock_plate.visible = yes


func message(text: String, colour := Color.WHITE, hold := 0.0) -> void:
	_message.text = text
	_message.label_settings.font_color = colour
	_message.modulate.a = 1.0
	if text != "":
		_pop(_message, 1.5)
	if hold > 0.0:
		var t := create_tween()
		t.tween_interval(hold)
		t.tween_callback(func() -> void:
			if _message.text == text:
				_message.text = "")


func title(text: String) -> void:
	_title.text = text
	_title.label_settings.font_color = Color(1, 0.86, 0.15)
	if text != "":
		_pop(_title, 1.3)


func hint(text: String) -> void:
	_small.text = text


## A speech bubble whose tail points at this pixel. who is any name for the
## speaker; saying something new takes the old bubble away.
func say(who: Variant, at: Vector2, text: String, hold := 0.8) -> void:
	if is_instance_valid(_says.get(who)):
		_says[who].queue_free()
	var words := label(text, 66, INK, 0)
	var size := words.get_minimum_size() + Vector2(64, 14)
	var middle := Vector2(clampf(at.x, size.x / 2.0 + 24.0, 1896.0 - size.x / 2.0), maxf(at.y - 62.0 - size.y / 2.0, size.y / 2.0 + 20.0))
	# Never over the scores or the clock.
	for plate: Control in [_plates[0], _plates[1], _clock_plate]:
		var taken := plate.get_rect().grow(14.0)
		if plate.visible and taken.intersects(Rect2(middle - size / 2.0, size)):
			middle.y = maxf(middle.y, taken.end.y + size.y / 2.0)
	var bubble := Node2D.new()
	bubble.position = at
	_says[who] = bubble
	_root.add_child(bubble)
	var corner := middle - at - size / 2.0
	var foot := clampf(0.0, corner.x + 70.0, corner.x + size.x - 70.0)
	for edge: float in [8.0, 0.0]:  # the dark outline first, the white over it
		var tail := Polygon2D.new()
		var top := corner.y + size.y - 14.0
		tail.polygon = PackedVector2Array([Vector2(foot - 26.0 - edge, top), Vector2(foot + 26.0 + edge, top), Vector2(0, -4.0 + edge * 1.8)])
		tail.color = INK if edge > 0.0 else Color.WHITE
		bubble.add_child(tail)
		var box := StyleBoxFlat.new()
		box.bg_color = tail.color
		box.set_corner_radius_all(int(34 + edge))
		var panel := Panel.new()
		panel.add_theme_stylebox_override("panel", box)
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.position = corner - Vector2.ONE * edge
		panel.size = size + Vector2.ONE * edge * 2.0
		bubble.add_child(panel)
		bubble.move_child(tail, -1)
	words.position = corner
	words.size = size
	bubble.add_child(words)
	bubble.rotation = randf_range(-0.07, 0.07)
	_pop(bubble, 0.3)
	var t := bubble.create_tween()
	t.tween_interval(hold)
	t.tween_property(bubble, "scale", Vector2.ZERO, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	t.tween_callback(bubble.queue_free)


## Points that jump up from where the ball landed.
func points_at(place: Vector2, text: String, colour: Color) -> void:
	var node := label(text, 110, colour, 24)
	node.size = Vector2(300, 140)
	node.position = place - Vector2(150, 110)
	node.pivot_offset = Vector2(150, 70)
	_root.add_child(node)
	_pop(node, 1.7)
	var t := create_tween()
	t.tween_property(node, "position:y", node.position.y - 150, 0.9).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(node, "modulate:a", 0.0, 0.35).set_delay(0.55)
	t.tween_callback(node.queue_free)

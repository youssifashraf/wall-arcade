class_name Ui
extends RefCounted
## Boxes and buttons shared by the menu and the setup.


static func box(colour: Color, radius: int, border := 0, shadow := true) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = colour
	style.set_corner_radius_all(radius)
	style.set_border_width_all(border)
	style.border_color = Color.WHITE
	if shadow:
		style.shadow_color = Color(0, 0, 0, 0.35)
		style.shadow_size = 18
		style.shadow_offset = Vector2(0, 10)
	style.set_content_margin_all(18)
	return style


static func button(text: String, colour: Color, pressed: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", GameHud.FONT)
	b.add_theme_font_size_override("font_size", 40)
	b.add_theme_stylebox_override("normal", box(colour, 26))
	b.add_theme_stylebox_override("hover", box(colour.lightened(0.15), 26))
	b.add_theme_stylebox_override("pressed", box(colour.darkened(0.15), 26))
	b.add_theme_stylebox_override("disabled", box(Color(0.25, 0.24, 0.32), 26))
	b.pressed.connect(pressed)
	return b


static func theme() -> Theme:
	var look := Theme.new()
	look.default_font = GameHud.FONT
	look.default_font_size = 34
	return look


## A list of all cameras. chosen is called with the camera's address.
static func camera_list(chosen: Callable) -> OptionButton:
	var list := OptionButton.new()
	list.theme = theme()
	list.custom_minimum_size = Vector2(700, 0)
	list.fit_to_longest_item = false
	list.clip_text = true
	var choices := Program.cameras()
	for i in choices.size():
		list.add_item(choices[i][0])
		list.set_item_metadata(i, choices[i][1])
		if choices[i][1] == Program.settings.camera:
			list.select(i)
	list.get_popup().add_theme_font_size_override("font_size", 34)
	list.item_selected.connect(func(i: int) -> void: chosen.call(String(list.get_item_metadata(i))))
	return list

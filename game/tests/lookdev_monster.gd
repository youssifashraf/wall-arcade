extends Node3D
## Renders the monsters in the meadow, saves a picture and reports the speed.
## godot --path game res://tests/lookdev_monster.tscn -- out.png

func _ready() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var meadow := Meadow.new()
	meadow.clearings = [Vector3(-2.1, 0, 1.0), Vector3(2.1, 0, 1.0)]
	add_child(meadow)

	var red := Monster.new()
	red.position = Vector3(-2.1, 0, 0)
	red.rotation.y = 0.14
	add_child(red)
	red.wants_food = true
	red.mood = Monster.Mood.HUNGRY

	var blue := Monster.new()
	blue.base = Color(0.02, 0.16, 0.85)
	blue.tip = Color(0.08, 0.62, 1.0)
	blue.belly = Color(0.62, 0.90, 1.0)
	blue.iris = Color(1.0, 0.50, 0.04)
	blue.position = Vector3(2.1, 0, 0)
	blue.rotation.y = -0.14
	add_child(blue)
	blue.mood = Monster.Mood.GRUMPY

	var cam := Camera3D.new()
	cam.fov = 32
	cam.position = Vector3(0, 1.75, 8.6)
	add_child(cam)
	cam.look_at(Vector3(0, 1.42, 0))

	await get_tree().create_timer(1.5).timeout
	var from := Engine.get_frames_drawn()
	await get_tree().create_timer(2.0).timeout
	print("fps ", (Engine.get_frames_drawn() - from) / 2.0, " at ", get_viewport().get_visible_rect().size, " window ", DisplayServer.window_get_size())
	get_viewport().get_texture().get_image().save_png(OS.get_cmdline_user_args()[0])
	get_tree().quit()

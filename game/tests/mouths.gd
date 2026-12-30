extends Node
## Films the monsters with open mouths in several mouth colours, one after the
## other, to measure on which of them the camera finds the balls best.
## godot --path game --fixed-fps 30 res://tests/mouths.tscn -- FOLDER

const EACH := 60  # pictures of each colour; the first ones settle and are not kept
const SETTLE := 10
const LOOKS: Array[Array] = [  # mouth, tongue
	[Color(0.62, 0.04, 0.10), Color(0.95, 0.22, 0.32)],
	[Color(0.02, 0.10, 0.15), Color(0.08, 0.34, 0.46)],
	[Color(0.06, 0.03, 0.20), Color(0.26, 0.20, 0.62)],
	[Color(0.50, 0.78, 0.90), Color(0.22, 0.52, 0.76)],
	[Color(0.10, 0.52, 0.62), Color(0.05, 0.22, 0.52)],  # the one in the game
]

var game: MonstersGame
var count := -1


func _ready() -> void:
	seed(5)
	Program.settings.grey = false  # pictures must not depend on the saved settings
	Program.settings.neon = false
	Program.settings.brightness = 100.0
	game = (load("res://games/monsters/monsters.tscn") as PackedScene).instantiate()
	add_child(game)
	game.set_process_unhandled_input(false)
	game.round_length = 60.0
	game._countdown()


func _process(_delta: float) -> void:
	if game.stage != WallGame.Stage.PLAY:
		return
	if count < 0:
		game._plan = [[[99.0, true]], [[99.0, true]]]
		game._plan_left = [0.0, 0.0]
	count += 1
	if count < 60:
		return
	var i := (count - 60) / EACH
	if i >= LOOKS.size():
		get_tree().quit()
		return
	if (count - 60) % EACH == 0:
		for m in game.monsters:
			for mat in m._fur:
				mat.set_shader_parameter("mouth_colour", LOOKS[i][0])
			for mesh: MeshInstance3D in m.find_children("Tongue*", "MeshInstance3D", true, false):
				(mesh.get_surface_override_material(0) as StandardMaterial3D).albedo_color = LOOKS[i][1]
			print("mouth ", game._on_screen(m.mouth_centre(), m.mouth_reach()))
	elif (count - 60) % EACH >= SETTLE:
		RenderingServer.force_draw(false)  # also when the window is covered
		var shot := get_viewport().get_texture().get_image()
		shot.save_jpg(OS.get_cmdline_user_args()[0].path_join("%d_%03d.jpg" % [i, (count - 60) % EACH - SETTLE]), 0.95)

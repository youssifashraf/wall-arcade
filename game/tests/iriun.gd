extends Node
## Opens Iriun as the program does, twice: the second time it must not open again.
## godot --path game --windowed res://tests/iriun.tscn


func _ready() -> void:
	Program.settings.camera = ""
	for i in 2:
		await Program._open_iriun()
		await get_tree().create_timer(1.0).timeout
		var output := []
		OS.execute("pgrep", ["-x", "iriunwebcam"], output)
		print("Iriun runs as ", str(output[0]).split("\n", false), ", game in front: ", get_window().has_focus())
	get_tree().quit()

extends Node
## Runs the real game and prints every hit the camera program sends.
## godot --path game res://tests/watch_link.tscn -- folder

var folder := ""
var link: VisionLink = Link
var game: MonstersGame
var clock := 0.0
var idle := 0.0
var hits := 0
var saw_markers := false
var was_online := false


func _ready() -> void:
	folder = OS.get_cmdline_user_args()[0]
	game = (load("res://games/monsters/monsters.tscn") as PackedScene).instantiate()
	add_child(game)
	link.hit.connect(_on_hit)


func _on_hit(place: Vector2, team: int, age: float) -> void:
	hits += 1
	idle = 0.0
	print("game got hit x=%.3f y=%.3f team=%d age=%.2f stage=%d points=%s" % [place.x, place.y, team, age, game.stage, game.points])


func _process(delta: float) -> void:
	clock += delta
	if link.online:
		was_online = true
		idle += delta
	if link._cover.visible and not saw_markers and idle > 0.3:
		saw_markers = true
		get_viewport().get_texture().get_image().save_png(folder.path_join("markers.png"))
	if clock > 150.0 or (was_online and not link.online):
		print("game saw markers: ", saw_markers, ", hits: ", hits)
		get_tree().quit()

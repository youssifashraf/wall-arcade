extends Node
## Two pretend teams play a short match; checks the rules and saves pictures.
## godot --path game res://tests/play_demo.tscn -- folder

var game: MonstersGame
var folder := ""
var clock := 0.0
var next_throw := [0.0, 0.4]
var shots := {"wake": 1.5, "count": 5.0}
var fed := [0, 0]
var bounced := 0
var worst := 0.0
var frames := 0
var play_time := 0.0
var done := false
var skip := 0  # frames slowed by saving a picture


func _ready() -> void:
	folder = OS.get_cmdline_user_args()[0]
	seed(5)
	game = (load("res://games/monsters/monsters.tscn") as PackedScene).instantiate()
	add_child(game)
	game.round_length = 40.0


func _throw(team: int) -> void:
	var m := game.monsters[team]
	var area: Rect2 = game._on_screen(m.mouth_centre(), m.mouth_reach())
	var place := area.get_center() + Vector2(randfn(0, 60), randfn(0, 60))
	var before := game.points[team]
	var open := m.mouth_open()
	game.ball(place)
	if game.stage == MonstersGame.Stage.PLAY:
		if game.points[team] > before:
			fed[team] += 1
		else:
			bounced += 1
			if open and WallGame._inside(area, place):
				push_error("a ball inside an open mouth did not score")


func _shoot(file: String) -> void:
	skip = 3
	get_viewport().get_texture().get_image().save_png(folder.path_join(file + ".png"))


func _process(delta: float) -> void:
	clock += delta
	if game.stage == MonstersGame.Stage.PLAY:
		frames += 1
		play_time += delta
		skip -= 1
		if play_time > 0.5 and skip < 0:
			worst = maxf(worst, delta)
	if clock > 2.0:
		for i in 2:
			if clock > next_throw[i] and (game.stage == MonstersGame.Stage.PLAY or game.stage == MonstersGame.Stage.WAKE):
				next_throw[i] = clock + randf_range(0.5, 1.3) * (0.85 if i == 0 else 1.0)
				_throw(i)
	for key: String in shots.keys():
		if clock > shots[key]:
			shots.erase(key)
			_shoot(key)
	if game.stage == MonstersGame.Stage.PLAY:
		var left := game.time_left
		for mark: Array in [["play", 37.0], ["feed", 30.3], ["frenzy", 14.0], ["late", 5.0]]:
			if left < mark[1] and not has_meta(mark[0]):
				set_meta(mark[0], true)
				_shoot(mark[0])
	if game.stage == MonstersGame.Stage.RESULT and not done and game._stage_time > 1.4:
		done = true
		_shoot("result")
		print("points ", game.points, " fed ", fed, " bounced ", bounced, " fps ", snappedf(frames / play_time, 0.1), " worst frame ms ", snappedf(worst * 1000, 0.1))
		get_tree().quit()
	if clock > 75:
		push_error("the match never ended")
		get_tree().quit(1)

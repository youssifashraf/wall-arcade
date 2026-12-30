extends Node
## Does the user's own background song work? Takes files of every kind, good
## and bad. godot --headless --path game res://tests/song.tscn -- FOLDER
## FOLDER holds good.mp3, good.ogg, good.wav, broken.mp3 and picture.png.


func _check(what: String, right: bool) -> void:
	print("ok   " if right else "WRONG ", what)


func _ready() -> void:
	if Program.settings.song != "":
		print("a song is chosen already; this test would replace it")
		get_tree().quit(1)
		return
	var folder := OS.get_cmdline_user_args()[0]
	var sounds := Sounds.new()
	add_child(sounds)
	sounds.start_music("music")
	_check("the games' tune plays without a song", sounds._tune.playing and not sounds._own)
	for kind in Program.SONG_KINDS:
		var problem := Program.take_song(folder.path_join("good." + kind))
		_check("%s is taken: '%s'" % [kind, problem], problem == "" and Program.settings.song == "good")
		var kept := Program.SONG_KINDS.filter(func(k: String) -> bool: return FileAccess.file_exists(Program._song_file(k)))
		_check("only one copy is kept: %s" % [kept], kept == [kind])
		Program._song = null  # as after a new start
		var stream := Program.song()
		_check("%s is read back, %.1f s long" % [kind, stream.get_length() if stream != null else 0.0], stream != null)
		sounds.start_music("music")
		await get_tree().create_timer(0.5).timeout
		_check("%s plays" % kind, sounds._own and sounds._tune.playing and sounds._tune.get_playback_position() > 0.1)
		sounds.speak("voice_go")
		_check("it steps back for a voice", sounds._tune.volume_db < sounds._loud - 5.0)
		sounds._tune.seek(stream.get_length() - 0.3)
		await get_tree().create_timer(0.8).timeout
		_check("%s starts again at its end" % kind, sounds._tune.playing and sounds._tune.get_playback_position() < 2.0)
	var before: String = Program.settings.song_kind
	_check("a broken file is refused: '%s'" % Program.take_song(folder.path_join("broken.mp3")), Program.settings.song_kind == before)
	_check("a picture is refused: '%s'" % Program.take_song(folder.path_join("picture.png")), Program.settings.song_kind == before)
	_check("the song's own copy can be chosen again", Program.take_song(Program._song_file(before)) == "" and Program.song() != null)
	Program.forget_song()
	sounds.start_music("music")
	_check("back to the games' tune", not sounds._own and not FileAccess.file_exists(Program._song_file(before)))
	get_tree().quit()

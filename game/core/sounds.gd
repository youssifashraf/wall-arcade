class_name Sounds
extends Node
## Plays effects from a small pool of voices, and one looping tune.

const FOLDER := "res://assets/sounds/"
const OWS: Array[String] = ["ow_1", "ow_2", "ow_3", "ow_4", "ow_5", "ow_6", "ow_7"]
const LAUGHS: Array[String] = ["laugh_1", "laugh_2", "laugh_3", "laugh_4", "laugh_5", "laugh_6", "laugh_7", "laugh_8", "laugh_9"]
const TOOTS: Array[String] = ["toot_1", "toot_2", "toot_3"]

static var _song_at := 0.0  # the user's song goes on where the last game left it

var _voices: Array[AudioStreamPlayer] = []
var _next := 0
var _tune := AudioStreamPlayer.new()
var _loud := -11.0  # of the tune, when nobody speaks
var _duck: Tween
var _own := false  # the tune is the user's song
var _mouths := {}  # one player for each character, so it never talks over itself
var _last := {}


func _ready() -> void:
	for i in 14:
		var v := AudioStreamPlayer.new()
		add_child(v)
		_voices.append(v)
	add_child(_tune)


func _exit_tree() -> void:
	_remember()


## Some sounds are fetched by setup.sh. Without them the games are only quieter.
func _sound(file: String) -> AudioStream:
	var path := FOLDER + file + ".wav"
	return load(path) if ResourceLoader.exists(path) else null


func play(file: String, volume := 0.0, vary := 0.0, pitch := 1.0) -> void:
	var stream := _sound(file)
	if stream == null:
		return
	var v := _voices[_next]
	_next = (_next + 1) % _voices.size()
	v.stream = stream
	v.volume_db = volume
	v.pitch_scale = pitch * (1.0 + randf_range(-vary, vary))
	v.play()


## A character says something: who is any name for it. It stops what it said before.
func voice(who: Variant, file: String, pitch := 1.0, volume := 1.0) -> void:
	var stream := _sound(file)
	if stream == null:
		return
	if not _mouths.has(who):
		var mouth := AudioStreamPlayer.new()
		add_child(mouth)
		_mouths[who] = mouth
	var v: AudioStreamPlayer = _mouths[who]
	v.stream = stream
	v.volume_db = volume
	v.pitch_scale = pitch * randf_range(0.93, 1.07)
	v.play()


## One of these, but never the same one twice in a row.
func pick(files: Array[String]) -> String:
	var file := files[0]
	while files.size() > 1 and (file == _last.get(files[0], "") or file == files[0] and randf() > 1.0 / files.size()):
		file = files.pick_random()
	_last[files[0]] = file
	return file


## The user's song if there is one, otherwise the game's own tune.
func start_music(file := "music", volume := -11.0) -> void:
	var song: AudioStream = Program.song()
	_own = song != null
	if _own:
		_tune.stream = song
		_loud = linear_to_db(maxf(Program.settings.song_volume / 100.0, 0.001))
	else:
		if Christmas.on():
			file = "music_christmas"
		var stream: AudioStreamWAV = load(FOLDER + file + ".wav")
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_end = int(stream.get_length() * stream.mix_rate)
		_tune.stream = stream
		_loud = volume
	_quiet_down()
	_tune.volume_db = _loud
	_tune.pitch_scale = 1.0
	_tune.play(_song_at if _own and _song_at < _tune.stream.get_length() - 5.0 else 0.0)


## The loudness of the user's song has been changed in the menu.
func song_volume() -> void:
	if _own:
		_quiet_down()
		_loud = linear_to_db(maxf(Program.settings.song_volume / 100.0, 0.001))
		_tune.volume_db = _loud


func _quiet_down() -> void:
	if _duck != null:
		_duck.kill()


func _remember() -> void:
	if _own and _tune.playing:
		_song_at = _tune.get_playback_position()


## Lets a voice be heard: the tune steps back, then returns.
func speak(file: String) -> void:
	var stream := _sound(file)
	if stream == null:
		return
	play(file, 3.0)
	if not _tune.playing:
		return
	_quiet_down()
	_tune.volume_db = _loud - 12.0
	_duck = create_tween()
	_duck.tween_interval(stream.get_length())
	_duck.tween_property(_tune, "volume_db", _loud, 0.6)


## Speeds the tune up for a tense finish. A song of the user's own stays as it is.
func music_speed(speed: float) -> void:
	if not _own:
		_tune.pitch_scale = speed


func stop_music() -> void:
	_remember()
	_quiet_down()
	_duck = create_tween()
	_duck.tween_property(_tune, "volume_db", -50.0, 0.8)
	_duck.tween_callback(_tune.stop)

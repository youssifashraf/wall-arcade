class_name MonstersGame
extends WallGame
## Hungry Monsters: two teams feed their own monster while its mouth is open.

## A ball that left the hand while the mouth was open still counts.
const GRACE := 0.30
const SPOT: Array[Vector3] = [Vector3(-2.1, 0, 0), Vector3(2.1, 0, 0)]

## Each fourth bite brings a silly moment, for both teams in the same order.
const TREAT_EVERY := 4
const PITCH: Array[float] = [0.80, 1.28]  # the voices of the two monsters
const CRIES: Array[String] = ["AWWWWT!", "OUCH!", "MY NOSE!", "HEEEY!", "NOT THE BELLY!", "OW OW OW!", "THAT TICKLES!"]
const YUMS: Array[String] = ["YUMMY!", "MORE!", "MMMMH!", "TASTY!"]

var monsters: Array[Monster] = []
var _treats: Array[String] = ["burp", "hot", "rocket", "sneeze", "giggle"]
var _fed: Array[int] = [0, 0]
var _sore: Array[int] = [0, 0]  # hits in a row
var _sore_at: Array[float] = [-9.0, -9.0]
var _open_seen: Array[float] = [-9.0, -9.0]
var _plan: Array[Array] = [[], []]  # [seconds, open?] still to come
var _plan_left: Array[float] = [0.0, 0.0]


func _build() -> void:
	_title = "HUNGRY MONSTERS"
	_go_hint = "Feed your monster when its mouth is open!"
	var meadow := Meadow.new()
	meadow.clearings = [Vector3(-2.1, 0.1, 1.05), Vector3(2.1, 0.1, 1.05)]
	add_child(meadow)
	for i in 2:
		var m := Monster.new()
		if i == 1:
			m.base = Color(0.02, 0.16, 0.85)
			m.tip = Color(0.08, 0.62, 1.0)
			m.belly = Color(0.62, 0.90, 1.0)
			m.iris = Color(1.0, 0.50, 0.04)
		m.position = SPOT[i]
		m.rotation.y = 0.14 if i == 0 else -0.14
		add_child(m)
		monsters.append(m)
	_look(Vector3(0, 1.75, 8.6), Vector3(0, 1.50, 0), 32)


func _on_wake() -> void:
	for m in monsters:
		m.compose()
		m.wants_food = false
		m.mood = Monster.Mood.CALM
		m.grow_to(1.0)
		m.gaze = Vector3(0, 1.5, 9)


func _on_countdown() -> void:
	_plan_mouths()
	_treats.shuffle()
	_fed = [0, 0]
	_sore = [0, 0]


func _on_finish(winner: int) -> void:
	for i in 2:
		monsters[i].gaze = Vector3(0, 1.5, 9)
		if winner < 0 or winner == i:
			monsters[i].celebrate()
		else:
			monsters[i].sulk()
			_sounds.voice(i, "sob", PITCH[i])
	_later(3.1, _last_burp.bind(winner), Stage.RESULT)


## The winner burps so hard that the loser flies away.
func _last_burp(winner: int) -> void:
	for i in 2:
		if winner < 0 or winner == i:
			_burp(i)
		if winner != i:
			var side := -1.0 if i == 0 else 1.0
			_later(0.35, func() -> void:
				monsters[i].fly_away(side)
				_say(i, _head(i), "WAAAAH!", "fall_1", PITCH[i]), Stage.RESULT)
	_later(1.6, _sounds.play.bind("laugh_crowd", -4.0), Stage.RESULT)


## Both mouths get the same openings, taken in a different order, so neither
## team is luckier.
func _plan_mouths() -> void:
	_plan = [[], []]
	var total := 0.0
	while total < round_length + 10.0:
		var pair: Array = []
		for k in 2:
			var step := [[randf_range(0.8, 1.7) * _by_level(0.7, 1.0, 1.4), false], [randf_range(1.9, 3.4) * _by_level(1.5, 1.0, 0.6), true]]
			pair.append(step)
			total += float(step[0][0]) + float(step[1][0])
		for step: Array in pair:
			_plan[0].append_array(step)
		pair.reverse()
		for step: Array in pair:
			_plan[1].append_array(step)
	_plan_left = [0.0, 0.0]


func _process(delta: float) -> void:
	super(delta)
	if stage == Stage.RESULT and fmod(_stage_time, 1.5) < delta:
		for m in monsters:
			if m.mood == Monster.Mood.HAPPY:
				m.celebrate()


func _run_round(delta: float) -> void:
	if time_left > FRENZY and time_left - delta <= FRENZY:
		_hud.message("DOUBLE POINTS!", Color(1, 0.55, 0.9), 1.6)
		_sounds.play("golden")
	if _tick_clock(delta):
		_finish()
		return
	for i in 2:
		if monsters[i]._gape <= 0.0:
			_plan_left[i] -= delta
		if _plan_left[i] <= 0.0 and not _plan[i].is_empty():
			var step: Array = _plan[i].pop_front()
			_plan_left[i] = step[0]
			monsters[i].wants_food = step[1]
			monsters[i].mood = Monster.Mood.HUNGRY if step[1] else Monster.Mood.CALM
		if monsters[i].mouth_open():
			_open_seen[i] = _now


# -- balls -------------------------------------------------------------------

func _body(i: int) -> Rect2:
	return _on_screen(monsters[i].body_centre(), Vector2.ONE * monsters[i].body_reach())


func _wake_hit(place: Vector2) -> void:
	for i in 2:
		if _inside(_body(i), place):
			_bounce(i, place)
			return
	_miss(place)


## A monster only eats from its own team, or from a thrower nobody could name.
func _play_hit(place: Vector2, age: float, team: int) -> void:
	for i in 2:
		var m := monsters[i]
		if not _inside(_body(i), place):
			continue
		m.gaze = _behind(place, 6.0)
		# Children aim at a mouth, not at its exact edge.
		var mouth := _on_screen(m.mouth_centre(), m.mouth_reach())
		var open := m.mouth_open() or _now - _open_seen[i] <= GRACE + age
		if open and _inside(mouth, place, _by_level(1.5, 1.25, 1.05)) and (team == -1 or team == i):
			_feed(i, place)
		else:
			_bounce(i, place)
		return
	_miss(place)


func _miss(place: Vector2) -> void:
	_puff(_behind(place, 6.5), Color(1, 1, 1), 14)
	_sounds.play("miss", -6.0, 0.15)


func _feed(i: int, place: Vector2) -> void:
	var worth := 2 if time_left <= FRENZY else 1
	points[i] += worth
	_hud.score(i, points[i])
	_hud.points_at(place, "+%d" % worth, Color(1, 0.9, 0.25) if worth > 1 else Color.WHITE)
	var m := monsters[i]
	m.grow_to(1.0 + 0.30 * (1.0 - exp(-points[i] / 28.0)))
	_fed[i] += 1
	_sore[i] = 0
	var treat := _treats[(_fed[i] / TREAT_EVERY - 1) % _treats.size()] if _fed[i] % TREAT_EVERY == 0 else ""
	var food := Food.chili() if treat == "hot" else Food.make()
	add_child(food)
	var from := _behind(place, 5.6)
	food.position = from
	food.rotation = Vector3(randf_range(0.6, 1.2), randf() * TAU, 0)
	var t := create_tween()
	t.tween_method(func(u: float) -> void:
		food.position = from.lerp(m.mouth_centre() - Vector3(0, 0.05, 0.35), u)
		food.scale = Vector3.ONE * lerpf(1.25, 0.6, u)
		food.rotation.x += 0.25, 0.0, 1.0, 0.20)
	t.tween_callback(func() -> void:
		food.queue_free()
		m.eat()
		_shake = minf(_shake + 0.35, 1.0)
		_puff(m.mouth_centre() + Vector3(0, 0, 0.45), Color(1.0, 0.72, 0.35), 26)
		_sounds.play("chomp_%d" % randi_range(1, 3), 0.0, 0.08)
		if treat != "":
			_later(0.7, _treat.bind(i, treat))
		elif randf() < 0.3:
			_say(i, _head(i), YUMS.pick_random(), ["yes", "kid", "kiss"].pick_random(), PITCH[i], 0.5))


# -- silly moments ------------------------------------------------------------

func _head(i: int) -> Vector3:
	var m := monsters[i]
	return m.body_centre() + Vector3(0.35 if i == 0 else -0.35, m.body_reach() * 0.85, 0.3)


func _treat(i: int, kind: String) -> void:
	var m := monsters[i]
	match kind:
		"burp":
			_burp(i)
		"hot":
			m.burn(2.0)
			_say(i, _head(i), "HOT! HOT! HOT!", "squeak", PITCH[i], 1.6)
			_later(0.8, _sounds.voice.bind(i, "nonono", PITCH[i] * 1.15))
		"rocket":
			m.rocket()
			_sounds.play("toot_2", 4.0, 0.1)
			_puff(m.global_position + Vector3(0, 0.3, 0.9), Color(0.70, 1.0, 0.55), 40, 0.07, 4.0)
			_say(i, _head(i), "OOOPS!", "fall_2", PITCH[i] * 1.2, 0.9)
			_later(0.9, func() -> void:
				_shake = 1.0
				_sounds.play("boom", -8.0)
				_sounds.voice(i, "laugh_big", PITCH[i]))
		"sneeze":
			m.sneeze()
			_say(i, _head(i), "AAAH... AAAAH...", "gasp", PITCH[i], 0.8)
			_later(0.9, func() -> void:
				_shake = 1.2
				_say(i, _head(i), "TCHOOOO!", "sneeze_big", PITCH[i], 0.8)
				_puff(m.mouth_centre() + Vector3(0, 0, 0.5), Color(0.75, 1.0, 0.85), 60, 0.05, 7.0)
				_blow_at(1 - i))
		"giggle":
			m.giggle(1.6)
			_say(i, _head(i), "HEE HEE HEE!", _sounds.pick(Sounds.LAUGHS), PITCH[i], 1.2)


func _burp(i: int) -> void:
	var m := monsters[i]
	m.burp()
	_shake = 1.2
	_say(i, _head(i), "BUUUUURP!", "", 1.0, 1.0)
	_sounds.play("burp", 5.0, 0.06, 0.85 if i == 0 else 1.1)
	_puff(m.mouth_centre() + Vector3(0, 0, 0.5), Color(0.55, 0.95, 0.35), 60, 0.08, 6.0)
	_blow_at(1 - i)


## The other monster feels it too.
func _blow_at(i: int) -> void:
	if stage != Stage.PLAY:
		return
	_later(0.3, func() -> void:
		monsters[i].sway(1.0 if i == 0 else -1.0)
		_say(i, _head(i), ["EWWWW!", "YUCK!", "STINKY!"].pick_random(), _sounds.pick(Sounds.OWS), PITCH[i], 0.7))


func _bounce(i: int, place: Vector2) -> void:
	var body := _body(i)
	monsters[i].refuse(clampf((place.x - body.get_center().x) / (body.size.x * 0.5), -1, 1))
	_puff(_behind(place, 6.2), monsters[i].tip, 16)
	_sounds.play("boing", -8.0, 0.12)
	_sore[i] = _sore[i] + 1 if _now - _sore_at[i] < 3.0 else 1
	_sore_at[i] = _now
	if _sore[i] >= 3:
		_sore[i] = 0
		monsters[i].daze(2.2)
		_say(i, _head(i), "SO MANY STARS...", _sounds.pick(Sounds.OWS), PITCH[i], 1.6)
		_sounds.play("dizzy", -2.0)
	else:
		_say(i, _head(i), CRIES.pick_random(), _sounds.pick(Sounds.OWS), PITCH[i])

extends Node
## How hard is the octopus to beat on each level? Counts balls that get past it:
## thrown anywhere, always at one corner, or at a gap the thrower saw a moment ago.
## godot --headless --path game res://tests/keeper_cover.tscn

const PACE: Array[float] = [0.95, 1.4, 1.9]  # in the middle of a match
const DELAY := 0.9  # from seeing a gap to the ball landing, with a child's aim


func _ready() -> void:
	for level in 3:
		for baby: bool in [false, true]:
			print("level %d%s: past it go %.0f%% thrown anywhere, %.0f%% at one corner, %.0f%% at a gap; with octopus power %.0f%% at a gap" % [
				level, " and baby" if baby else "", _try(level, "any", false, baby), _try(level, "corner", false, baby), _try(level, "gap", false, baby), _try(level, "gap", true, baby)])
	get_tree().quit()


func _anywhere() -> Vector2:
	return Vector2(randf_range(-3.3, 3.3), randf_range(-1.9, 1.3))


func _try(level: int, how: String, power: bool, baby: bool) -> float:
	var keeper := Octopus.new()
	if baby:
		keeper.bring_baby(true)
	keeper.set_level(level)
	keeper._might = float(power)
	var past := 0
	var throws := 1500
	for n in throws:
		var aim := Vector2(2.7, 0.8) if how == "corner" else _anywhere()
		if how == "gap":
			for k in 30:  # the child looks for a gap with some room around it
				if keeper.covers(aim, keeper.phase, KeeperGame.BALL + 0.12, keeper._shift) < 0 and keeper.baby_covers(aim, keeper.phase, KeeperGame.BALL + 0.12) < 0:
					break
				aim = _anywhere()
		for k in 36:  # 1.2 seconds between throws, the ball lands halfway
			keeper.phase += PACE[level] / 30.0
			keeper._now += 1.0 / 30.0
			keeper._guard(1.0 / 30.0)
			if k == int(DELAY * 30.0):
				var spot := aim + Vector2(randfn(0.0, 0.22), randfn(0.0, 0.22))
				spot = spot.clamp(Vector2(-3.4, -2.0), Vector2(3.4, 1.4))
				past += int(keeper.covers(spot, keeper.phase, KeeperGame.BALL, keeper._shift) < 0 and keeper.baby_covers(spot, keeper.phase, KeeperGame.BALL) < 0 and keeper.snatch(spot, keeper.phase, KeeperGame.BALL, keeper._shift) < 0)
				keeper.expect(spot)
	keeper.free()
	return 100.0 * past / throws

class_name Spring
extends RefCounted
## A damped spring: the source of all the bounce and overshoot in the show.

var value: float
var target: float
var speed := 0.0
var stiffness: float
var damping: float


func _init(start := 0.0, k := 180.0, c := 12.0) -> void:
	value = start
	target = start
	stiffness = k
	damping = c


func step(delta: float) -> float:
	# Small fixed steps keep stiff springs stable when a frame runs long.
	var left := minf(delta, 0.1)
	while left > 0.0:
		var h := minf(left, 0.004)
		speed += (stiffness * (target - value) - damping * speed) * h
		value += speed * h
		left -= h
	return value


func kick(amount: float) -> void:
	speed += amount

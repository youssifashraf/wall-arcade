class_name Fire
extends RefCounted
## Fireballs, explosions and small flames, made of particles.


## Particles that stream until told to stop.
static func flames(amount: int, life: float, size: float, spread: float, rise: float, smoke := false) -> GPUParticles3D:
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * size
	var skin := ShaderMaterial.new()
	skin.shader = preload("res://shaders/fire.gdshader")
	skin.set_shader_parameter("smoke", 1.0 if smoke else 0.0)
	quad.material = skin
	var move := ParticleProcessMaterial.new()
	move.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	move.emission_sphere_radius = spread
	move.direction = Vector3.UP
	move.spread = 40.0
	move.initial_velocity_min = rise * 0.4
	move.initial_velocity_max = rise
	move.gravity = Vector3(0, rise * 0.8, 0)
	move.scale_min = 0.55
	move.scale_max = 1.2
	var fx := GPUParticles3D.new()
	fx.amount = amount
	fx.lifetime = life
	fx.process_material = move
	fx.draw_pass_1 = quad
	fx.local_coords = false
	fx.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fx.visibility_aabb = AABB(Vector3(-5, -5, -5), Vector3(10, 10, 10))
	return fx


static func _once(world: Node3D, at: Vector3, fx: GPUParticles3D, speed: float) -> void:
	var move: ParticleProcessMaterial = fx.process_material
	move.direction = Vector3(0, 0.5, 0.6)
	move.spread = 180.0
	move.initial_velocity_min = speed * 0.2
	move.initial_velocity_max = speed
	move.damping_min = speed * 1.2
	move.damping_max = speed * 2.0
	fx.one_shot = true
	fx.explosiveness = 0.92
	fx.position = at
	world.add_child(fx)
	fx.finished.connect(fx.queue_free)
	fx.emitting = true


static func _light(size: float, strength: float) -> OmniLight3D:
	var glow := OmniLight3D.new()
	glow.light_color = Color(1.0, 0.48, 0.12)
	glow.light_energy = strength
	glow.omni_range = size
	return glow


## Flies from one place to the other, then calls landed.
static func ball(world: Node3D, from: Vector3, to: Vector3, seconds: float, size: float, landed: Callable) -> void:
	var core := MeshInstance3D.new()
	var round_mesh := SphereMesh.new()
	round_mesh.radius = 0.15 * size
	round_mesh.height = 0.30 * size
	var hot := StandardMaterial3D.new()
	hot.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hot.albedo_color = Color(2.6, 1.7, 0.5)
	round_mesh.material = hot
	core.mesh = round_mesh
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	core.position = from
	var trail := flames(70, 0.38, 0.52 * size, 0.13 * size, 0.5)
	core.add_child(trail)
	core.add_child(_light(3.5, 3.0))
	world.add_child(core)
	var t := core.create_tween()
	t.tween_property(core, "position", to, seconds).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_callback(func() -> void:
		landed.call()
		# The trail burns out after the ball itself is gone.
		core.mesh = null
		core.get_child(1).queue_free()
		trail.emitting = false)
	t.tween_interval(0.5)
	t.tween_callback(core.queue_free)


static func explode(world: Node3D, at: Vector3, size := 1.0) -> void:
	_once(world, at, flames(34, 0.55, 0.80 * size, 0.12 * size, 0.6), 3.4 * size)
	_once(world, at, flames(16, 1.5, 0.95 * size, 0.25 * size, 0.7, true), 1.8 * size)
	var spark := BoxMesh.new()
	spark.size = Vector3.ONE * 0.035
	var hot := StandardMaterial3D.new()
	hot.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hot.albedo_color = Color(2.6, 1.2, 0.2)
	spark.material = hot
	var sparks := flames(40, 0.9, 1.0, 0.05, 1.0)
	sparks.draw_pass_1 = spark
	_once(world, at, sparks, 6.5)
	var move: ParticleProcessMaterial = sparks.process_material
	move.gravity = Vector3(0, -8, 0)
	move.damping_min = 0.0
	move.damping_max = 0.5
	var flash := _light(5.0, 9.0)
	flash.position = at
	world.add_child(flash)
	var t := flash.create_tween()
	t.tween_property(flash, "light_energy", 0.0, 0.45)
	t.tween_callback(flash.queue_free)


## Sets something alight for a while.
static func burn(thing: Node3D, seconds: float) -> void:
	var fx := flames(16, 0.55, 0.36, 0.17, 0.9)
	thing.add_child(fx)
	var t := fx.create_tween()
	t.tween_interval(seconds)
	t.tween_callback(func() -> void: fx.emitting = false)
	t.tween_interval(0.6)
	t.tween_callback(fx.queue_free)

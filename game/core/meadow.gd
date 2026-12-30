class_name Meadow
extends Node3D
## The sunny meadow stage. Bright on purpose: it must hold up on a projector
## with the room lights on.

const PIECES := "res://assets/meadow/"

## Circles (x, z, radius) kept free of grass, where characters stand.
var clearings: Array[Vector3] = []
var sun: DirectionalLight3D

var _rng := RandomNumberGenerator.new()
var _hills := FastNoiseLite.new()


func _ready() -> void:
	_rng.seed = 7
	_hills.seed = 3
	_hills.frequency = 0.07
	_light()
	_ground()
	_grass()
	_props()
	_pollen()


## Ground height: flat where the show happens, hills behind and at the sides.
func height(x: float, z: float) -> float:
	var away := maxf(absf(x) - 5.0, -z - 2.2)
	var rise := smoothstep(0.0, 11.0, away)
	return rise * (2.6 + 2.2 * _hills.get_noise_2d(x, z)) + 0.05 * _hills.get_noise_2d(x * 9.0, z * 9.0)


func _light() -> void:
	sun = DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.95, 0.84)
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	sun.shadow_blur = 1.6
	sun.directional_shadow_max_distance = 22.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	add_child(sun)
	sun.rotation_degrees = Vector3(-46, 34, 0)

	var rim := DirectionalLight3D.new()
	rim.light_color = Color(0.75, 0.88, 1.0)
	rim.light_energy = 0.30
	rim.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	add_child(rim)
	rim.rotation_degrees = Vector3(-24, 200, 0)

	var sky_material := ShaderMaterial.new()
	sky_material.shader = preload("res://shaders/sky.gdshader")
	Christmas.winter_sky(sky_material)
	var sky := Sky.new()
	sky.sky_material = sky_material
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.95
	env.tonemap_white = 5.0
	env.ssao_enabled = true
	env.ssao_radius = 0.6
	env.ssao_intensity = 1.8
	env.glow_enabled = true
	env.glow_intensity = 0.35
	env.glow_bloom = 0.02
	env.fog_enabled = true
	env.fog_light_color = Color(0.70, 0.88, 1.0)
	env.fog_density = 0.0
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = 14.0
	env.fog_depth_end = 70.0
	env.fog_density = 0.55
	env.fog_sky_affect = 0.0
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.18
	env.adjustment_contrast = 1.04
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)


func _ground() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(90, 60)
	plane.subdivide_width = 179
	plane.subdivide_depth = 119
	var tool := SurfaceTool.new()
	tool.create_from(plane, 0)
	var data := MeshDataTool.new()
	data.create_from_surface(tool.commit(), 0)
	for i in data.get_vertex_count():
		var v := data.get_vertex(i) + Vector3(0, 0, -20)
		v.y = height(v.x, v.z)
		data.set_vertex(i, v)
		var patch := 0.5 + 0.5 * _hills.get_noise_2d(v.x * 5.0, v.z * 5.0)
		data.set_vertex_color(i, Color(0.74, 0.83, 0.94).lerp(Color(0.92, 0.96, 1.0), patch) if Christmas.on() else Color(0.13, 0.36, 0.06).lerp(Color(0.42, 0.70, 0.13), patch))
	var mesh := ArrayMesh.new()
	data.commit_to_surface(mesh)
	tool.clear()
	tool.create_from(mesh, 0)
	tool.generate_normals()
	var ground := MeshInstance3D.new()
	ground.mesh = tool.commit()
	ground.material_override = paint(0.95)
	add_child(ground)


## A material that shows the colours painted on the mesh.
static func paint(roughness := 0.6, tint := Color.WHITE) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.albedo_color = tint
	mat.roughness = roughness
	mat.rim_enabled = true
	mat.rim = 0.12
	mat.rim_tint = 0.6
	return mat


func _free(x: float, z: float) -> bool:
	for c in clearings:
		if Vector2(x - c.x, z - c.y).length() < c.z:
			return false
	return true


func _scatter(mesh: Mesh, material: Material, count: int, spread: float, sizes: Vector2) -> void:
	var places: Array[Transform3D] = []
	while places.size() < count:
		var z := 5.2 - pow(_rng.randf(), 1.7) * 30.0
		var x := _rng.randf_range(-1, 1) * spread * (0.55 + (5.2 - z) * 0.09)
		if not _free(x, z):
			continue
		var size := _rng.randf_range(sizes.x, sizes.y)
		var turn := Basis(Vector3.UP, _rng.randf() * TAU) * Basis(Vector3.RIGHT, _rng.randf_range(-0.25, 0.25))
		places.append(Transform3D(turn.scaled(Vector3.ONE * size), Vector3(x, height(x, z) - 0.01, z)))
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_custom_data = true
	many.mesh = mesh
	many.instance_count = count
	for i in count:
		many.set_instance_transform(i, places[i])
		many.set_instance_custom_data(i, Color(_rng.randf(), 0, 0))
	var node := MultiMeshInstance3D.new()
	node.multimesh = many
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)


func _grass() -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows := 4
	for i in rows + 1:
		var t := float(i) / rows
		var half := 0.017 * (1.0 - pow(t, 1.8))
		for side: float in [-1.0, 1.0]:
			tool.set_uv(Vector2(side * 0.5 + 0.5, t))
			tool.set_normal(Vector3(side * 0.4, 0.2, 1).normalized())
			tool.add_vertex(Vector3(side * half, 0.30 * t, 0.10 * t * t))
	for i in rows:
		var a := i * 2
		for k: int in [a, a + 1, a + 2, a + 1, a + 3, a + 2]:
			tool.add_index(k)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/grass.gdshader")
	if Christmas.on():  # a few frozen blades look out of the snow
		mat.set_shader_parameter("root_colour", Color(0.80, 0.87, 0.96))
		mat.set_shader_parameter("tip_colour", Color(0.93, 0.97, 1.0))
		mat.set_shader_parameter("dry_colour", Color(0.62, 0.80, 0.90))
		_scatter(tool.commit(), mat, 2500, 9.5, Vector2(0.3, 0.6))
	else:
		_scatter(tool.commit(), mat, 60000, 9.5, Vector2(0.55, 1.35))


static func piece(file: String) -> Node3D:
	var node: Node3D = (load(PIECES + file + ".glb") as PackedScene).instantiate()
	for mesh: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		var rough := (mesh.mesh.surface_get_material(0) as BaseMaterial3D).roughness
		mesh.material_override = paint(rough)
	return node


func _put(file: String, x: float, z: float, size: float, turn: float, sink := 0.0) -> void:
	var node := piece(file)
	add_child(node)
	node.position = Vector3(x, height(x, z) - sink, z)
	node.rotation.y = turn
	node.scale = Vector3.ONE * size


func _winter() -> void:
	for tree: Vector3 in [Vector3(-5.0, -2.4, 1.5), Vector3(-3.9, -4.4, 1.6), Vector3(5.1, -2.2, 1.5), Vector3(4.0, -4.6, 1.7), Vector3(-1.9, -8.5, 1.5), Vector3(2.1, -9.0, 1.6), Vector3(-9.0, -8.0, 2.4), Vector3(9.3, -9.0, 2.5), Vector3(-6.4, -7.5, 2.0), Vector3(6.6, -7.0, 1.9)]:
		Christmas.fir(self, Vector3(tree.x, height(tree.x, tree.y) - 0.05, tree.y), tree.z)
	Christmas.snowman(self, Vector3(0.0, height(0, -2.6) - 0.05, -2.6), 1.15)
	Christmas.snowman(self, Vector3(-4.35, height(-4.35, -0.6) - 0.05, -0.6), 0.95, 0.35, Color(0.10, 0.25, 0.62))
	Christmas.snowman(self, Vector3(4.4, height(4.4, -0.6) - 0.05, -0.6), 0.95, -0.35, Color(0.42, 0.14, 0.55))
	_put("rock_a", -6.4, -0.4, 0.8, 4.2, 0.1)
	_put("rock_b", 6.4, -0.6, 0.7, 2.5, 0.1)


func _props() -> void:
	if Christmas.on():
		_winter()
		return
	_put("mushroom_red", -5.0, -2.4, 1.35, 0.3)
	_put("mushroom_gold", -4.1, 0.7, 0.55, 2.0)
	_put("mushroom_violet", -3.7, -3.6, 1.1, 1.2)
	_put("mushroom_violet", 5.1, -2.2, 1.45, 2.6)
	_put("mushroom_red", 4.1, -4.2, 1.15, 3.4)
	_put("mushroom_gold", 4.25, 0.8, 0.6, 0.4)
	_put("mushroom_red", 0.2, -8.5, 1.5, 1.0)
	_put("mushroom_gold", -1.4, -7.0, 1.2, 5.2)
	_put("mushroom_violet", 1.9, -7.4, 1.0, 5.0)
	_put("mushroom_red", -9.5, -8.0, 2.2, 0.8)
	_put("mushroom_violet", 9.8, -9.0, 2.4, 2.2)
	_put("rock_a", -3.4, 1.7, 0.30, 0.6, 0.05)
	_put("rock_b", 3.5, 1.9, 0.26, 1.9, 0.05)
	_put("rock_b", 6.4, -0.6, 0.7, 2.5, 0.1)
	_put("rock_a", -6.4, -0.4, 0.8, 4.2, 0.1)
	_put("rock_a", 0.3, -4.6, 0.5, 3.1, 0.1)
	for file: String in ["flower_pink", "flower_white", "flower_blue"]:
		var node := piece(file)
		var mesh: MeshInstance3D = node.find_children("*", "MeshInstance3D", true, false)[0]
		_scatter(mesh.mesh, paint(0.55), 70, 9.5, Vector2(0.45, 0.8))
		node.queue_free()


func _pollen() -> void:
	var dust := GPUParticles3D.new()
	dust.amount = 90
	dust.lifetime = 9.0
	dust.preprocess = 9.0
	dust.position = Vector3(0, 1.6, 1.5)
	dust.visibility_aabb = AABB(Vector3(-8, -4, -6), Vector3(16, 8, 12))
	var move := ParticleProcessMaterial.new()
	move.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	move.emission_box_extents = Vector3(5.5, 1.8, 3)
	move.gravity = Vector3(0.04, 0.03, 0)
	move.initial_velocity_min = 0.02
	move.initial_velocity_max = 0.12
	move.spread = 180.0
	move.turbulence_enabled = true
	move.turbulence_noise_strength = 0.3
	dust.process_material = move
	var quad := QuadMesh.new()
	quad.size = Vector2(0.035, 0.035)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.albedo_color = Color(1, 0.97, 0.75, 0.8)
	mat.albedo_texture = soft_dot()
	quad.material = mat
	dust.draw_pass_1 = quad
	add_child(dust)


static func soft_dot() -> GradientTexture2D:
	var ramp := Gradient.new()
	ramp.set_color(0, Color.WHITE)
	ramp.set_color(1, Color(1, 1, 1, 0))
	var tex := GradientTexture2D.new()
	tex.gradient = ramp
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 64
	tex.height = 64
	return tex

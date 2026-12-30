class_name Shapes
extends RefCounted
## Meshes the engine does not have ready-made.


## A star with five points, facing the viewer. Used wherever a ball would be
## nicer to draw: the camera must never see a round thing that is not a ball.
static func star(radius: float, thick := 0.3) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side: float in [1.0, -1.0]:
		var middle := Vector3(0, 0, radius * thick * side)
		for k in 10:
			var ends: Array[Vector3] = []
			for i: int in [k, k + 1]:
				ends.append(Vector3(0, radius * (1.0 if i % 2 == 0 else 0.45), 0).rotated(Vector3.BACK, TAU * i / 10.0))
			if side > 0.0:
				ends.reverse()
			tool.set_normal((ends[0] - middle).cross(ends[1] - middle).normalized() * -1.0)
			for p: Vector3 in [middle, ends[0], ends[1]]:
				tool.add_vertex(p)
	return tool.commit()


## A box with rounded edges: catches light far better than a sharp one.
static func rounded_box(size: Vector3, radius: float, steps := 3) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var inner := size * 0.5 - Vector3.ONE * radius
	# Each face is a grid whose outer rings bend around the edge.
	var line: Array[float] = []
	for i in steps + 1:
		line.append(-1.0 - tan((1.0 - float(i) / steps) * PI / 4.0))
	for i in steps + 1:
		line.append(1.0 + tan(float(i) / steps * PI / 4.0))
	var n := line.size()
	var base := 0
	for face in 6:
		var axis := face % 3
		var side := 1.0 if face < 3 else -1.0
		for a in n:
			for b in n:
				# Within +-1 the point lies on the flat part, beyond it on the bend.
				var p := Vector3.ZERO
				p[axis] = side
				p[(axis + 1) % 3] = signf(line[a]) * (absf(line[a]) - 1.0)
				p[(axis + 2) % 3] = signf(line[b]) * (absf(line[b]) - 1.0)
				var normal := p.normalized()
				var core := Vector3.ZERO
				core[axis] = side * inner[axis]
				core[(axis + 1) % 3] = signf(line[a]) * inner[(axis + 1) % 3]
				core[(axis + 2) % 3] = signf(line[b]) * inner[(axis + 2) % 3]
				tool.set_normal(normal)
				tool.add_vertex(core + normal * radius)
		for a in n - 1:
			for b in n - 1:
				var i := base + a * n + b
				var quad: Array[int] = [i, i + n, i + 1, i + 1, i + n, i + n + 1]
				if side > 0.0:
					quad.reverse()
				for k in quad:
					tool.add_index(k)
		base += n * n
	return tool.commit()


## Spins a (radius, height) outline around the y axis.
static func lathe(outline: PackedVector2Array, sides := 48, wobble := 0.0, noise: FastNoiseLite = null) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in outline.size():
		for k in sides + 1:
			var a := TAU * (k % sides) / sides
			var r := outline[i].x
			var p := Vector3(cos(a) * r, outline[i].y, sin(a) * r)
			if noise != null and r > 0.0:
				var bump := noise.get_noise_3dv(p) * wobble
				p += Vector3(cos(a), 0.35, sin(a)) * bump
			tool.set_uv(Vector2(float(k) / sides, float(i) / (outline.size() - 1)))
			tool.add_vertex(p)
	for i in outline.size() - 1:
		for k in sides:
			var a := i * (sides + 1) + k
			for j: int in [a, a + sides + 1, a + 1, a + 1, a + sides + 1, a + sides + 2]:
				tool.add_index(j)
	tool.generate_normals()
	return tool.commit()

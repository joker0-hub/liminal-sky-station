extends RefCounted

## 轨道立体玄武岩道砟碎石生成器（多面体棱石 + 三维随机倾角 + 级配层次）。

const SHALE := preload("res://shaders/v048_ballast.gdshader")
const BED_Y := 10.514
const X_MIN := -59.38
const X_MAX := 59.38
const Z_MIN := 4.955
const ROWS := 12
const SPACING := 0.106
const CHUNK_COLUMNS := 90
const VARIANTS := 5


static func build(parent: Node3D) -> void:
	var ballast := Node3D.new()
	ballast.name = "V048_Crushed_Stone"
	parent.add_child(ballast)
	var rng := RandomNumberGenerator.new()
	rng.seed = 480965
	var appearance := ShaderMaterial.new()
	appearance.shader = SHALE
	var stones: Array[ArrayMesh] = []
	for variant in VARIANTS:
		var shape := _rock(rng)
		shape.surface_set_material(0, appearance)
		stones.append(shape)
	var column_count := ceili((X_MAX - X_MIN) / SPACING)
	for first_column in range(0, column_count, CHUNK_COLUMNS):
		var end_column := mini(first_column + CHUNK_COLUMNS, column_count)
		var groups: Array[Array] = []
		for variant in VARIANTS:
			groups.append([])
		var center_x := X_MIN + (first_column + end_column) * 0.5 * SPACING
		for column in range(first_column, end_column):
			for row in ROWS:
				var x := X_MIN + (float(column) + rng.randf_range(0.12, 0.88)) * SPACING - center_x
				var z := Z_MIN + float(row) * SPACING + rng.randf_range(-0.030, 0.030)
				# 轨床中间略饱满、紧靠两侧边缘轻微收低，呈现真实道砟坡度
				var edge_t := clampf(minf(float(row), float(ROWS - 1 - row)) / 2.2, 0.0, 1.0)
				var crown_y := BED_Y + lerpf(-0.008, 0.012, edge_t) + rng.randf_range(-0.008, 0.013)
				var position := Vector3(x, crown_y, z)
				# 拉开大小级配：穿插大块棱石与中小碎砾
				var coarse := rng.randf() < 0.28
				var radius := rng.randf_range(0.056, 0.088) if coarse else rng.randf_range(0.036, 0.064)
				var height_scale := rng.randf_range(0.055, 0.092) if coarse else rng.randf_range(0.042, 0.072)
				var scale := Vector3(radius * rng.randf_range(0.74, 1.28), height_scale, radius * rng.randf_range(0.76, 1.24))
				# 三维随机倾角，打破整齐平铺感，让碎石断口棱面错落受光
				var yaw := rng.randf_range(0.0, TAU)
				var tilt_x := rng.randf_range(-0.44, 0.44)
				var tilt_z := rng.randf_range(-0.44, 0.44)
				var basis := Basis.from_euler(Vector3(tilt_x, yaw, tilt_z)).scaled_local(scale)
				var height_ao := clampf(0.45 + edge_t * 0.30 + (0.25 if coarse else rng.randf_range(0.0, 0.22)), 0.2, 1.0)
				groups[rng.randi_range(0, VARIANTS - 1)].append([
					Transform3D(basis, position),
					Color(rng.randf(), rng.randf(), height_ao, 1.0),
				])
		for variant in VARIANTS:
			_add_batch(ballast, stones[variant], groups[variant], center_x)


static func _add_batch(parent: Node3D, stone: Mesh, placements: Array, center_x: float) -> void:
	var instances := MultiMesh.new()
	instances.transform_format = MultiMesh.TRANSFORM_3D
	instances.use_custom_data = true
	instances.mesh = stone
	instances.instance_count = placements.size()
	for index in placements.size():
		instances.set_instance_transform(index, placements[index][0])
		instances.set_instance_custom_data(index, placements[index][1])
	var segment := MultiMeshInstance3D.new()
	segment.position.x = center_x
	segment.layers = 16
	# The continuous ballast bed remains at distance. Individual stones below
	# a few pixels only add noise between the rails and in the shadow atlas.
	segment.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	segment.visibility_range_end = 34.0
	segment.visibility_range_end_margin = 2.0
	segment.multimesh = instances
	parent.add_child(segment)


## 构造锐利折面多面体玄武岩碎石，每面独立硬法线以突出清晰断口高光。
static func _rock(rng: RandomNumberGenerator) -> ArrayMesh:
	const SIDES := 6
	var rings: Array[PackedVector3Array] = []
	for row in 3:
		var ring := PackedVector3Array()
		for side in SIDES:
			var angle := TAU * float(side) / float(SIDES) + (0.42 if row == 2 else rng.randf_range(-0.14, 0.14))
			var radius: float = rng.randf_range(0.68, 1.12) * [0.70, 1.02, 0.54][row]
			var height: float = [-0.30, 0.08, 0.62][row] + rng.randf_range(-0.22, 0.22)
			ring.append(Vector3(cos(angle) * radius, height, sin(angle) * radius))
		rings.append(ring)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var peak := Vector3(rng.randf_range(-0.16, 0.16), rng.randf_range(0.76, 0.90), rng.randf_range(-0.16, 0.16))
	for side in SIDES:
		var next := (side + 1) % SIDES
		for row in 2:
			_triangle(surface, rings[row][side], rings[row + 1][side], rings[row + 1][next])
			_triangle(surface, rings[row][side], rings[row + 1][next], rings[row][next])
		_triangle(surface, rings[2][side], peak, rings[2][next])
		_triangle(surface, rings[0][side], Vector3(0.0, -0.42, 0.0), rings[0][next])
	return surface.commit()


static func _triangle(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	var normal := (c - a).cross(b - a)
	if normal.dot(a + b + c) < 0.0:
		var swap := b
		b = c
		c = swap
		normal = -normal
	normal = normal.normalized()
	for vertex: Vector3 in [a, b, c]:
		surface.set_normal(normal)
		surface.add_vertex(vertex)

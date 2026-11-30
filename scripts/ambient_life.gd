extends RefCounted

## 车站微动态与生命感装配器：负责拱窗光束金色浮尘与远空滑翔飞鸟。

const DUST_SHADER := preload("res://shaders/v048_dust_motes.gdshader")
const BIRD_SHADER := preload("res://shaders/v048_sky_birds.gdshader")
const SUN_FROM := Vector3(-0.69, 0.45, -0.56)


## 在场景根节点下安装浮尘微粒与远空飞鸟（各自仅占 1 个 Draw Call）。
static func install(target: Node3D) -> void:
	var life_root := Node3D.new()
	life_root.name = "V048_AmbientLife"
	target.add_child(life_root)
	_add_sunbeam_dust(life_root)
	_add_sky_birds(life_root)


## 在主拱窗斜射光束与月台前中景空气域内布置双层暖金浮尘。
static func _add_sunbeam_dust(parent: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4802026

	var count := 240
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	var mat := ShaderMaterial.new()
	mat.shader = DUST_SHADER
	mat.render_priority = -8
	mat.set_shader_parameter("sun_from", SUN_FROM.normalized())
	mat.set_shader_parameter("brightness", 1.65 if OS.has_feature("web") else 1.38)
	quad.material = mat

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = quad
	mm.instance_count = count

	for i in count:
		var pos: Vector3
		if i < 105:
			# 前中景斜光核心带（进站落定月台时眼前最直观的暖金光尘层）
			var along := rng.randf()
			var bx := rng.randf_range(20.0, 33.6)
			var by := lerpf(15.2, 10.9, along) + rng.randf_range(-0.65, 0.65)
			var bz := lerpf(-3.65, 2.25, along) + rng.randf_range(-0.65, 0.65)
			pos = Vector3(bx, clampf(by, 10.85, 15.6), clampf(bz, -3.85, 2.5))
		elif i < 190:
			# 中远景拱窗光束带
			var along := rng.randf()
			var bx := rng.randf_range(12.0, 26.5)
			var by := lerpf(15.8, 10.9, along) + rng.randf_range(-0.7, 0.7)
			var bz := lerpf(-3.75, 2.1, along) + rng.randf_range(-0.6, 0.6)
			pos = Vector3(bx, clampf(by, 10.85, 16.0), clampf(bz, -3.9, 2.3))
		else:
			# 其余月台走廊稀疏光尘，步行漫游时全程有金色微尘相伴
			pos = Vector3(
				rng.randf_range(2.0, 35.0),
				rng.randf_range(10.95, 14.8),
				rng.randf_range(-3.6, 2.2)
			)
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, pos))
		# custom: x=相位种子, y=速度倍率, z=微粒尺寸, w=摇曳半径
		mm.set_instance_custom_data(i, Color(
			rng.randf(),
			rng.randf_range(0.65, 1.30),
			rng.randf_range(0.045, 0.095),
			rng.randf_range(0.16, 0.34)
		))

	var node := MultiMeshInstance3D.new()
	node.name = "ArchSunbeamDust"
	node.multimesh = mm
	node.layers = 8
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.custom_aabb = AABB(Vector3(-2.0, 10.0, -5.5), Vector3(42.0, 9.0, 10.0))
	parent.add_child(node)


## 在轨外云海上空与远天布置两组优雅滑翔的白鸟剪影。
static func _add_sky_birds(parent: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4809091

	var mat := ShaderMaterial.new()
	mat.shader = BIRD_SHADER
	mat.set_shader_parameter("sun_from", SUN_FROM.normalized())
	var bird_mesh := _build_bird_mesh(mat)

	# 两组鸟群：A 群在月台左侧蓝天云海上空（默认月台与云海视角均清晰可见），B 群在更远处高空
	var specs := [
		# [center_pos, radius_x, angular_speed, scale]
		[Vector3(-16.0, 21.8, 36.0), 23.0, 0.14, 1.08],
		[Vector3(-13.5, 22.7, 38.0), 25.5, 0.135, 1.00],
		[Vector3(-19.0, 21.2, 34.5), 21.5, 0.145, 0.96],
		[Vector3(-10.5, 23.5, 40.5), 27.0, 0.13, 0.92],
		[Vector3(-22.0, 22.4, 39.0), 24.5, 0.138, 1.02],
		[Vector3(-14.5, 24.2, 43.0), 29.0, 0.125, 0.90],
		# 远景高空鸟群
		[Vector3(-56.0, 31.0, 72.0), 42.0, -0.095, 1.25],
		[Vector3(-51.0, 32.2, 76.0), 45.0, -0.09, 1.15],
		[Vector3(24.0, 29.5, -52.0), 36.0, 0.11, 1.10],
		[Vector3(28.0, 31.0, -48.0), 39.0, 0.105, 1.02],
	]

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = bird_mesh
	mm.instance_count = specs.size()

	for i in specs.size():
		var spec: Array = specs[i]
		var center: Vector3 = spec[0]
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, center))
		# 同群落保持相近的初始相位形成结伴队列，又各自错开避免机械齐步
		var base_phase := (0.12 + float(i) * 0.045) if i < 6 else rng.randf()
		mm.set_instance_custom_data(i, Color(
			fmod(base_phase + rng.randf_range(-0.015, 0.015), 1.0),
			float(spec[2]),
			float(spec[1]),
			float(spec[3])
		))

	var node := MultiMeshInstance3D.new()
	node.name = "SkyGlidingBirds"
	node.multimesh = mm
	node.layers = 8
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.custom_aabb = AABB(Vector3(-140.0, 10.0, -120.0), Vector3(260.0, 45.0, 260.0))
	parent.add_child(node)


## 程序化构建一只精致的展翼海鸥低模剪影（仅 10 个三角形）。
static func _build_bird_mesh(material: Material) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_material(material)

	# 机身中轴点（+Z 为飞行前进方向）
	var nose := Vector3(0.0, 0.0, 0.34)
	var neck := Vector3(0.0, 0.01, 0.12)
	var back := Vector3(0.0, 0.0, -0.14)
	var tail := Vector3(0.0, 0.01, -0.44)
	var tail_l := Vector3(-0.09, 0.01, -0.42)
	var tail_r := Vector3(0.09, 0.01, -0.42)

	# 左右双翼：内翼段 + 掠翼尖
	for side in [-1.0, 1.0]:
		var mid_front := Vector3(0.46 * side, 0.05, 0.08)
		var mid_back := Vector3(0.42 * side, 0.03, -0.11)
		var tip := Vector3(0.96 * side, 0.02, -0.19)
		_tri(st, neck, mid_front, mid_back)
		_tri(st, neck, mid_back, back)
		_tri(st, mid_front, tip, mid_back)

	# 细长机身与燕尾
	_tri(st, nose, Vector3(-0.05, 0.0, 0.04), back)
	_tri(st, nose, back, Vector3(0.05, 0.0, 0.04))
	_tri(st, back, tail_l, tail)
	_tri(st, back, tail, tail_r)

	st.generate_normals()
	return st.commit()


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)

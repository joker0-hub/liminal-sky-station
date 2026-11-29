extends RefCounted

const Collision := preload("res://scripts/station_collision.gd")
const FloorReflection := preload("res://scripts/floor_reflection.gd")

const BAY_WIDTH := 1.82
const BAYS_PER_MESH := 8
const ROUTE := [
	Vector2(-59.57, 3.12), Vector2(-59.57, -4.36), Vector2(-59.02, -4.93),
	Vector2(59.02, -4.93), Vector2(59.57, -4.36), Vector2(59.57, 3.12),
]
const BEAM_PROFILE := [
	Vector2(-0.50, -0.31), Vector2(-0.31, -0.50), Vector2(0.31, -0.50),
	Vector2(0.50, -0.31), Vector2(0.50, 0.31), Vector2(0.31, 0.50),
	Vector2(-0.31, 0.50), Vector2(-0.50, 0.31),
]


static func build(station: Node3D, iron: Material, blue: Material, brass: Material) -> void:
	var railing := Node3D.new()
	railing.name = "PlatformRailings"
	station.add_child(railing)
	var beam := _chamfered_beam()
	var shaft := _octagon(0.079, 0.062)
	var collar := _octagon(0.083, 0.083)
	var plinth := _octagon(0.115, 0.089)
	var finial := _octagon(0.087, 0.030)

	for leg in ROUTE.size() - 1:
		var from := Vector3(ROUTE[leg].x, Collision.PLATFORM_TOP - 0.008, ROUTE[leg].y)
		var to := Vector3(ROUTE[leg + 1].x, from.y, ROUTE[leg + 1].y)
		var bays := maxi(1, roundi(from.distance_to(to) / BAY_WIDTH))
		var depth_axis := (to - from).normalized().cross(Vector3.UP)
		for first in range(0, bays, BAYS_PER_MESH):
			var painted := _surface(iron)
			var grilles := _surface(blue)
			var trim := _surface(brass)
			var last := mini(first + BAYS_PER_MESH, bays)
			for bay in range(first, last):
				var left := from.lerp(to, float(bay) / bays)
				var right := from.lerp(to, float(bay + 1) / bays)
				_post(left, 1.13 if bay == 0 else 1.0, painted, trim, shaft, collar, plinth, finial)
				_panel(left, right, depth_axis, painted, grilles, trim, beam)
			if leg == ROUTE.size() - 2 and last == bays:
				_post(to, 1.13, painted, trim, shaft, collar, plinth, finial)
			var mesh := painted.commit()
			grilles.commit(mesh)
			trim.commit(mesh)
			var instance := MeshInstance3D.new()
			instance.name = "Railing_%02d_%02d" % [leg, first]
			instance.layers = 1 | FloorReflection.PLATFORM_LAYER
			instance.mesh = mesh
			railing.add_child(instance)


static func _post(origin: Vector3, width: float, iron: SurfaceTool, brass: SurfaceTool,
		shaft: CylinderMesh, collar: CylinderMesh, plinth: CylinderMesh, finial: CylinderMesh) -> void:
	var size := Vector3(width, 1.0, width)
	for part in [[iron, plinth, 0.045, 0.090], [brass, collar, 0.090, 0.018],
			[iron, shaft, 0.53, 0.912], [brass, collar, 0.914, 0.024],
			[iron, collar, 1.015, 0.080], [brass, finial, 1.074, 0.052]]:
		var scale := size * Vector3(1.0, part[3], 1.0)
		var transform := Transform3D(Basis.from_scale(scale), origin + Vector3.UP * part[2])
		part[0].append_from(part[1], 0, transform)


static func _panel(left: Vector3, right: Vector3, depth_axis: Vector3, iron: SurfaceTool,
		blue: SurfaceTool, brass: SurfaceTool, beam: ArrayMesh) -> void:
	var span := right - left
	var length := span.length()
	var axis := span / length
	var center := (left + right) * 0.5
	_beam(iron, beam, left + Vector3.UP * 1.001, right + Vector3.UP * 1.001, depth_axis, 0.084, 0.106)
	_beam(brass, beam, left + Vector3.UP * 1.044, right + Vector3.UP * 1.044, depth_axis, 0.014, 0.057)
	_beam(iron, beam, left + Vector3.UP * 0.182, right + Vector3.UP * 0.182, depth_axis, 0.063, 0.082)
	_beam(brass, beam, left + Vector3.UP * 0.215, right + Vector3.UP * 0.215, depth_axis, 0.010, 0.041)

	if length < 0.9:
		for offset: float in [-0.19, 0.19]:
			var upright := center + span * offset
			_beam(blue, beam, upright + Vector3.UP * 0.20, upright + Vector3.UP * 0.98, depth_axis, 0.025, 0.036)
		return

	for side: float in [-1.0, 1.0]:
		for offset: float in [0.27, 0.405]:
			var upright := center + span * offset * side
			_beam(blue, beam, upright + Vector3.UP * 0.20, upright + Vector3.UP * 0.98, depth_axis, 0.031, 0.044)
		var neck := center + span * 0.269 * side
		var shoulder := center + span * 0.168 * side
		for height: float in [0.365, 0.785]:
			_beam(blue, beam, neck + Vector3.UP * height, shoulder + Vector3.UP * 0.575, depth_axis, 0.025, 0.035)
	_beam(blue, beam, center + Vector3.UP * 0.20, center + Vector3.UP * 0.365, depth_axis, 0.031, 0.04)
	_beam(blue, beam, center + Vector3.UP * 0.785, center + Vector3.UP * 0.978, depth_axis, 0.031, 0.04)

	var hub := center + Vector3.UP * 0.575
	var corners: Array[Vector3] = [hub + Vector3.UP * 0.214, hub + span * 0.17,
		hub - Vector3.UP * 0.214, hub - span * 0.17]
	for point in corners.size():
		_beam(iron, beam, corners[point], corners[(point + 1) % corners.size()], depth_axis, 0.048, 0.053)
		_beam(brass, beam, hub.lerp(corners[point], 0.15), hub.lerp(corners[point], 0.73), depth_axis, 0.018, 0.062)
	var diamond: Array[Vector3] = [hub + Vector3.UP * 0.071, hub + axis * 0.075,
		hub - Vector3.UP * 0.071, hub - axis * 0.075]
	for point in diamond.size():
		_beam(brass, beam, diamond[point], diamond[(point + 1) % diamond.size()], depth_axis, 0.020, 0.072)


static func _beam(surface: SurfaceTool, mesh: ArrayMesh, from: Vector3, to: Vector3,
		depth_axis: Vector3, width: float, depth: float) -> void:
	var direction := to - from
	var along := direction.normalized()
	var basis := Basis(along.cross(depth_axis) * width, direction, depth_axis * depth)
	surface.append_from(mesh, 0, Transform3D(basis, (from + to) * 0.5))


static func _surface(material: Material) -> SurfaceTool:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_material(material)
	return surface


static func _octagon(bottom_radius: float, top_radius: float) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.height = 1.0
	mesh.bottom_radius = bottom_radius
	mesh.top_radius = top_radius
	mesh.radial_segments = 8
	mesh.rings = 0
	return mesh


static func _chamfered_beam() -> ArrayMesh:
	var surface := _surface(null)
	for edge in BEAM_PROFILE.size():
		var a: Vector2 = BEAM_PROFILE[edge]
		var b: Vector2 = BEAM_PROFILE[(edge + 1) % BEAM_PROFILE.size()]
		var low_a := Vector3(a.x, -0.5, a.y)
		var low_b := Vector3(b.x, -0.5, b.y)
		var high_a := low_a + Vector3.UP
		var high_b := low_b + Vector3.UP
		var normal := Vector3(b.y - a.y, 0.0, a.x - b.x).normalized()
		_face(surface, normal, [low_a, low_b, high_b, low_a, high_b, high_a])
		_face(surface, Vector3.DOWN, [Vector3.DOWN * 0.5, low_b, low_a])
		_face(surface, Vector3.UP, [Vector3.UP * 0.5, high_a, high_b])
	# Use indexed geometry throughout each batch, including the stock octagonal posts.
	surface.index()
	return surface.commit()


static func _face(surface: SurfaceTool, normal: Vector3, vertices: Array[Vector3]) -> void:
	for vertex in vertices:
		surface.set_normal(normal)
		surface.set_uv(Vector2(vertex.x + 0.5, vertex.y + 0.5))
		surface.add_vertex(vertex)

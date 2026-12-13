extends RefCounted

## The exported glTF keeps every fitting editable. Share meshes and cull in short
## runs at runtime. No copies of the authored station geometry are created.
const CASTINGS := preload("res://shaders/v048_castings.gdshader")
const GRAIN := preload("res://assets/textures/v048-microfinish.png")


static func mount(parent: Node3D, source: PackedScene, title: String, layer: int) -> Node3D:
	var group := Node3D.new()
	group.name = title
	parent.add_child(group)
	var model := source.instantiate() as Node3D
	var material := ShaderMaterial.new()
	material.shader = CASTINGS
	material.set_shader_parameter("microfinish", GRAIN)
	var batches := {}
	for child: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var name := String(child.name).get_slice("_", 0)
		var transform := child.transform
		var ancestor := child.get_parent()
		while ancestor != model:
			transform = ancestor.transform * transform
			ancestor = ancestor.get_parent()
		var section := floori(transform.origin.x / 12.0)
		var key := "%s_%d" % [name, section]
		if not batches.has(key):
			batches[key] = {"name": name, "mesh": child.mesh, "poses": []}
		batches[key].poses.append(transform)
	for key in batches:
		var item: Dictionary = batches[key]
		var poses: Array = item.poses
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = item.mesh
		batch.instance_count = poses.size()
		for index in poses.size():
			batch.set_instance_transform(index, poses[index])
		var node := MultiMeshInstance3D.new()
		node.name = key
		node.multimesh = batch
		node.material_override = material
		if item.name == "Bloom":
			var petals := material.duplicate() as ShaderMaterial
			petals.set_shader_parameter("blossom", true)
			node.material_override = petals
		node.layers = layer
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var reach := 48.0
		match item.name:
			"Wiper", "Shoe": reach = 16.0
			"Piping84", "Piping85", "Lacing": reach = 8.5
			"Latch", "RowsA", "RowsB": reach = 14.0
			"Bogie", "Hose", "Louvre": reach = 23.0
			"Bench", "Belt", "Tub", "Bloom": reach = 10.5
			"Tag0", "Tag2", "Enamel": reach = 17.0
			"Dial", "Second": reach = 32.0
			"Fastener", "Tactile": reach = 9.0
			"Drain", "Hatch", "Splice": reach = 22.0
			"Web": reach = 34.0
			"Corbel", "Bearing": reach = 28.0
			"Tie": reach = 38.0
			"Pier": reach = 65.0
		node.visibility_range_end = 12.0 if title == "DrivingDesk" else reach
		node.visibility_range_end_margin = 1.25
		group.add_child(node)
	model.free()
	return group

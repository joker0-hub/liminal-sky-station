extends RefCounted

## Small, localised additions to the existing waiting area and east platform.
const Kit := preload("res://scripts/detail_kit.gd")
const MODEL := preload("res://assets/detail/platform-life.glb")
const GRAIN := preload("res://assets/textures/v048-microfinish.png")
const PRINTS := preload("res://assets/textures/platform-print.png")
const FITTINGS := preload("res://shaders/platform_fittings.gdshader")
const LETTERING := preload("res://shaders/platform_paper.gdshader")
const VAPOUR := preload("res://shaders/coffee_steam.gdshader")

var group: Node3D
var _body := StaticBody3D.new()
var _lantern := OmniLight3D.new()
var _lamp_holder: OmniLight3D
var _surfaces: Array[ShaderMaterial] = []


func _material(shader: Shader) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = shader
	if shader != VAPOUR:
		mat.set_shader_parameter("finish_map", GRAIN)
		if shader == FITTINGS:
			mat.set_shader_parameter("veneer", preload("res://assets/textures/wood_table_001_diff_1k.jpg"))
			mat.set_shader_parameter("varnish", preload("res://assets/textures/wood_table_001_rough_1k.jpg"))
			mat.set_shader_parameter("iron_scuffs", preload("res://assets/textures/blue_metal_plate_rough_1k.jpg"))
		_surfaces.append(mat)
	if shader == LETTERING:
		mat.set_shader_parameter("artwork", PRINTS)
	return mat


func install(station: Node3D, layers: int, wind: Array[ShaderMaterial]) -> void:
	group = Kit.mount(station, MODEL, "PlatformLife", layers)
	var finish := _material(FITTINGS)
	var paper := _material(LETTERING)
	for part: MultiMeshInstance3D in group.get_children():
		var key := String(part.name).get_slice("_", 0)
		var pose := part.multimesh.get_instance_transform(0)
		var reach := 14.
		part.material_override = finish
		match key:
			"Kiosk":
				reach = 125.
				part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
				_block(pose, Vector3(0,1.117,0), Vector3(2.09,2.234,1.46))
				_block(pose, Vector3(0,.98,.823), Vector3(1.78,.084,.20))
				_lantern.name = "TicketOfficeLamp"
				_lantern.position = pose * Vector3(-.13,1.752,.117)
				_lantern.light_color = Color("#ffe0b5")
				_lantern.light_specular = .18
				_lantern.omni_range = 1.55
				_lantern.distance_fade_enabled = true
				_lantern.distance_fade_begin = 17.
				_lantern.distance_fade_length = 5.
			"Counter":
				reach = 72.
			"EnamelSigns":
				part.material_override = paper
				reach = 72.
			"Office":
				reach = 72.
				var reading := OmniLight3D.new()
				reading.name = "TicketDeskLight"
				reading.position = pose * Vector3(-.287,1.296,.171)
				reading.light_color = Color("#ffdcaa")
				reading.light_energy = .22
				reading.light_specular = .21
				reading.omni_range = .57
				reading.light_volumetric_fog_energy = 0.
				reading.distance_fade_enabled = true
				reading.distance_fade_begin = 7.
				reading.distance_fade_length = 3.
				# Add the light after iterating the multimeshes.
				_lamp_holder = reading
			"Cafe":
				var table := _material(FITTINGS)
				table.set_shader_parameter("cafe", true)
				part.material_override = table
				part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
				var foot := CylinderShape3D.new()
				foot.height = .735
				foot.radius = .329
				var shape := CollisionShape3D.new()
				shape.transform = pose.translated_local(Vector3(0,.367,0))
				shape.shape = foot
				_body.add_child(shape)
				reach = 25.
			"Parasol":
				part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
				_block(pose, Vector3(-.13,.45,-.17), Vector3(.22,.9,.24))
				reach = 22.
			"Letters", "Pages", "Porcelain":
				part.material_override = paper
			"News":
				var news := _material(LETTERING)
				news.set_shader_parameter("newspaper", true)
				part.material_override = news
				part.extra_cull_margin = .14
				part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
				wind.append(news)
			"Steam":
				var steam := _material(VAPOUR)
				part.material_override = steam
				part.extra_cull_margin = .18
				part.layers = 1
				reach = 7.
				wind.append(steam)
			"Binding", "Post":
				part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		part.visibility_range_end = reach
	_body.name = "Fixtures"
	_body.collision_mask = 0
	group.add_child(_body)
	group.add_child(_lantern)
	group.add_child(_lamp_holder)


func _block(pose: Transform3D, offset: Vector3, size: Vector3) -> void:
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collider.shape = shape
	collider.transform = pose.translated_local(offset)
	_body.add_child(collider)


func set_enabled(value: bool) -> void:
	group.visible = value
	_body.collision_layer = 1 if value else 0


func set_lamplight(value: float) -> void:
	for material in _surfaces:
		material.set_shader_parameter("lamplight", value)
	_lantern.light_energy = .78 + .74*value

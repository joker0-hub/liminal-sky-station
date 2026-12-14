extends RefCounted

## 增量精修，所有变化均在运行时叠加。原始模型、动画轨道、UV 和色图保持不变。
const Kit := preload("res://scripts/detail_kit.gd")
const TRACK := preload("res://assets/detail/track.glb")
const WAITING := preload("res://assets/detail/waiting.glb")
const CAR := preload("res://assets/detail/carriage.glb")
const CAB := preload("res://assets/detail/cab.glb")
const GEAR := preload("res://assets/detail/running-gear.glb")
const IRONWORK := preload("res://assets/detail/ironwork.glb")
const Visuals := preload("res://scripts/stage_visuals.gd")
const Lamps := preload("res://scripts/wall_lanterns.gd")
const ATLAS := preload("res://assets/textures/v048-microfinish.png")
const RAIL_DETAIL := preload("res://shaders/v048_track_detail.gdshader")
const CLOTH := preload("res://shaders/v048_upholstery.gdshader")
const SURFACES := [Visuals.PLATFORM_PROPS, Visuals.STONE, Visuals.TRAIN_PAINT, Visuals.ARCHITECTURE]
const SEATS := ["左侧座椅｜GLB 材质", "右侧座椅｜GLB 材质"]

const LENS := preload("res://shaders/v048_headlamp_lens.gdshader")
var _lenses: Array[MeshInstance3D] = []
var _glass := ShaderMaterial.new()
var enabled := false
var _wind_materials: Array[ShaderMaterial] = []
var _wake := Vector2.ZERO
var _surfaces: Array[ShaderMaterial] = []
var _seats: Array[Dictionary] = []
var _track_materials: Array[Dictionary] = []
var _ornaments: Array[MeshInstance3D] = []
var _original_view: Dictionary
var _rivets: Node3D
var _ironwork: Node3D
var _waiting: Node3D
var platform_life := preload("res://scripts/platform_life.gd").new()
var _track: Node3D
var _second_hands: MultiMesh
var _dial_poses: Array[Transform3D] = []
var _last_tick := -1
var _gear: Node3D
var _cab: Node3D
var _car: Node3D
const CAB_AXIS := Vector3(-0.8872168, 0.4613527, 0.)
var _mechanism := {}
var _brake := 1.0
var _power := 0.0
var _acceleration := 0.0
var _lamp: Light3D
var _lamp_specular := 1.0
var _lamplight := -1.0
var _cab_finish := ShaderMaterial.new()
var _printing := ShaderMaterial.new()
var _speed := 0.0


func install(scene: Node3D, initial: bool) -> void:
	var view := scene.get_viewport()
	if RenderingServer.get_current_rendering_method() == "forward_plus":
		for property in [&"use_taa", &"msaa_3d", &"use_debanding", &"texture_mipmap_bias"]:
			_original_view[property] = view.get(property)
	_glass.shader = LENS
	var seats := {}
	var seen := {}
	for part: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		if part.mesh == null:
			continue
		if String(part.name).begins_with("前照灯 ") and part.material_overlay == null:
			_lenses.append(part)
		if part.name == &"Brass_Inlay":
			_ornaments.append(part)
		for i in part.mesh.get_surface_count():
			var source := part.get_active_material(i)
			if source is BaseMaterial3D and (source.resource_name.begins_with("精修｜轨头") or source.resource_name.begins_with("精修｜轨腰") or source.resource_name.begins_with("精修｜盲道 ｜砂面")):
				var track_material := ShaderMaterial.new()
				track_material.shader = RAIL_DETAIL
				track_material.resource_name = source.resource_name
				var tactile := source.resource_name.begins_with("精修｜盲道")
				track_material.set_shader_parameter("surface_type", 0 if tactile else 1)
				track_material.set_shader_parameter("tile", source.albedo_texture)
				track_material.set_shader_parameter("grain_map", ATLAS)
				var tint: Color = source.albedo_color.srgb_to_linear()
				track_material.set_shader_parameter("pigment", Vector3(tint.r, tint.g, tint.b))
				_track_materials.append({"part":part, "index":i, "old":part.get_surface_override_material(i), "new":track_material})
			if source is BaseMaterial3D and source.resource_name in SEATS and source.albedo_texture:
				if not seats.has(source):
					var cloth := ShaderMaterial.new()
					cloth.shader = CLOTH
					cloth.resource_name = source.resource_name
					cloth.set_shader_parameter("original_albedo", source.albedo_texture)
					cloth.set_shader_parameter("finish_atlas", ATLAS)
					cloth.set_shader_parameter("fine_detail", true)
					seats[source] = cloth
				_seats.append({"part": part, "index": i, "old": part.get_surface_override_material(i), "new": seats[source]})
			if not source is ShaderMaterial or seen.has(source):
				continue
			seen[source] = true
			if source.shader == Visuals.WIND_PROP:
				_wind_materials.append(source)
			if source.shader in SURFACES:
				source.set_shader_parameter("finish_atlas", ATLAS)
				if source.shader == Visuals.PLATFORM_PROPS:
					source.set_shader_parameter("wooden_slats", source.resource_name == "长条椅｜GLB 材质")
			elif source.shader not in [Lamps.GLASS, Lamps.BULB, Visuals.GLASS, Visuals.SOLID_GLASS, Visuals.BALLAST, Visuals.SLEEPER_WOOD, Visuals.STATION_GOLD]:
				continue
			_surfaces.append(source)
	_rivets = _install_rivets(scene.train)
	_ironwork = Kit.mount(scene.station, IRONWORK, "Ironwork", 1 | Visuals.FloorReflection.PLATFORM_LAYER)
	for batch: MultiMeshInstance3D in scene.station.get_node("V048_Crushed_Stone").get_children():
		var rock := batch.multimesh.mesh.surface_get_material(0) as ShaderMaterial
		if rock and rock.shader == Visuals.BALLAST and not seen.has(rock):
			seen[rock] = true
			_surfaces.append(rock)
	_track = Kit.mount(scene.station, TRACK, "TrackFittings", 1 | Visuals.FloorReflection.PLATFORM_LAYER)
	_waiting = Kit.mount(scene.station, WAITING, "WaitingArea", 1 | Visuals.FloorReflection.PLATFORM_LAYER)
	platform_life.install(scene.station, 1 | Visuals.FloorReflection.PLATFORM_LAYER, _wind_materials)
	for batch: MultiMeshInstance3D in _waiting.get_children():
		if String(batch.name).begins_with("Bloom_"):
			_wind_materials.append(batch.material_override)
		if String(batch.name).begins_with("Second_"):
			_second_hands = batch.multimesh
			for i in _second_hands.instance_count:
				_dial_poses.append(_second_hands.get_instance_transform(i))
	var dust := scene.get_node("V048_AmbientLife/ArchSunbeamDust") as MultiMeshInstance3D
	_wind_materials.append(dust.multimesh.mesh.surface_get_material(0))
	_car = Kit.mount(scene.train, CAR, "CarriageDetails", 2)
	_cab = Kit.mount(scene.train, CAB, "DrivingDesk", 2)
	_cab_finish.shader = preload("res://shaders/cab_fittings.gdshader")
	_cab_finish.set_shader_parameter("finish_map", ATLAS)
	_printing.shader = preload("res://shaders/cab_lettering.gdshader")
	_printing.set_shader_parameter("artwork", preload("res://assets/textures/cab-print.png"))
	_lamp = scene.train.get_node_or_null("司机室暖光")
	if _lamp:
		_lamp_specular = _lamp.light_specular
	var crystal := ShaderMaterial.new()
	crystal.shader = preload("res://shaders/cab_crystal.gdshader")
	for batch: MultiMeshInstance3D in _cab.get_children():
		var key := String(batch.name).get_slice("_", 0)
		batch.material_override = _printing if key == "Print" else _cab_finish
		if key == "Crystal":
			batch.material_override = crystal
		elif key not in ["Desk", "Trim", "Seat", "Print"]:
			_mechanism[key] = batch
			batch.position = batch.multimesh.get_instance_transform(0).origin
			batch.multimesh.set_instance_transform(0, Transform3D.IDENTITY)
	tick_clock(scene.station_clock.last_seconds)
	_set_speed(0.0)
	_gear = Kit.mount(scene.train, GEAR, "RunningGear", 2)
	for wheel: ShaderMaterial in scene.wheel_surfaces.values():
		if wheel.shader == Visuals.TRAIN_WHEEL:
			for batch: MultiMeshInstance3D in _gear.get_children():
				if String(batch.name).begins_with("Web_"):
					batch.material_override = wheel
			break
	apply(scene, initial)


func tick_clock(seconds: int) -> void:
	if _second_hands == null or seconds == _last_tick:
		return
	_last_tick = seconds
	_mechanism.Hour.quaternion = Quaternion(Vector3.RIGHT, TAU * float(seconds % 43200) / 43200.)
	_mechanism.Minute.quaternion = Quaternion(Vector3.RIGHT, TAU * float(seconds % 3600) / 3600.)
	_mechanism.Tick.quaternion = Quaternion(Vector3.RIGHT, TAU * float(seconds % 60) / 60.)
	var roll := Basis(Vector3.BACK, -TAU * float(seconds % 60) / 60.0)
	for i in _dial_poses.size():
		var pose := _dial_poses[i]
		pose.basis *= roll
		_second_hands.set_instance_transform(i, pose)


func _set_speed(metres_per_second: float) -> void:
	_speed = metres_per_second
	var fraction := clampf(_speed * 3.6 / 60.0, 0.0, 1.0)
	_mechanism.Speed.quaternion = Quaternion(CAB_AXIS, lerpf(2.28, -2.28, fraction))
	_mechanism.Air.quaternion = Quaternion(CAB_AXIS, lerpf(1.97, -.57, _brake))
	_mechanism.Amps.quaternion = Quaternion(CAB_AXIS, lerpf(2.28, -1.71, _power))
	_mechanism.Valve.rotation.y = lerpf(.4, -1.73, _brake)
	_mechanism.Throttle.rotation.z = lerpf(.095, -.72, _power)


func driving_instruments(metres_per_second: float, delta: float, light: float) -> void:
	if not is_equal_approx(light, _lamplight):
		_lamplight = light
		_cab_finish.set_shader_parameter("lamplight", light)
		_printing.set_shader_parameter("lamplight", light)
		platform_life.set_lamplight(light)
	if _speed == 0. and metres_per_second == 0. and _brake == 1. and _power == 0.:
		return
	# Follow actual motion. Pressure and current are visual approximations.
	var filtered := lerpf(_speed, metres_per_second, 1. - exp(-8. * delta))
	_acceleration = lerpf(_acceleration, (filtered - _speed) / maxf(delta, .001), 1. - exp(-5. * delta))
	var drive := smoothstep(.05, 2.2, filtered)
	var braking := clampf(-_acceleration / 2., 0., 1.)
	var effort := drive * clampf(.35 + _acceleration * .23, 0., 1.) * (1. - braking)
	var blend := 1. - exp(-5. * delta)
	_brake = lerpf(_brake, maxf(1. - drive, braking), blend)
	_power = lerpf(_power, effort, blend)
	if filtered < .005 and _brake > .999 and _power < .001:
		_brake = 1.
		_power = 0.
		_acceleration = 0.
	_set_speed(filtered if filtered > .005 else 0.)


func stir_air(offset: float, signed_speed: float, dt: float) -> void:
	var strength := lerpf(_wake.y, clampf(signed_speed / 8., -1., 1.), 1. - exp(-3.1 * dt))
	if absf(strength) < .001:
		strength = 0.
	var next := Vector2(offset, strength)
	if _wake.is_equal_approx(next):
		return
	_wake = next
	for mat in _wind_materials:
		mat.set_shader_parameter("train_wake", _wake)


# Select once at a camera cut. TAA jitter makes sunlit filigree pulse against
# the sky when looking straight up, even with a stationary first-person camera.
func sync_camera_aa(scene: Node3D) -> void:
	if not enabled or _original_view.is_empty():
		return
	var view := scene.get_viewport()
	var walking: bool = scene.walker.walking
	view.use_taa = not walking
	view.msaa_3d = Viewport.MSAA_4X if walking else Viewport.MSAA_DISABLED


func apply(scene: Node3D, value: bool) -> void:
	enabled = value
	for mat in _wind_materials:
		mat.set_shader_parameter("fine_air", enabled)
	scene.atmosphere.set_fine_light(enabled)
	_rivets.visible = enabled
	_ironwork.visible = enabled
	_waiting.visible = enabled
	platform_life.set_enabled(enabled)
	_track.visible = enabled
	_gear.visible = enabled
	_cab.visible = enabled
	if _lamp:
		_lamp.light_specular = .12 if enabled else _lamp_specular
	_car.visible = enabled
	for wheel: ShaderMaterial in scene.wheel_surfaces.values():
		if wheel.shader == Visuals.TRAIN_WHEEL:
			wheel.set_shader_parameter("fine_detail", enabled)
	for surface in _surfaces:
		surface.set_shader_parameter("fine_detail", enabled)
	for track in _track_materials:
		track.part.set_surface_override_material(track.index, track.new if enabled else track.old)
	for seat in _seats:
		seat.part.set_surface_override_material(seat.index, seat.new if enabled else seat.old)
	for lens in _lenses:
		lens.material_overlay = _glass if enabled else null
	for trim in _ornaments:
		trim.visible = enabled
	if not _original_view.is_empty():
		var view := scene.get_viewport()
		if enabled:
			sync_camera_aa(scene)
			view.use_debanding = true
			view.texture_mipmap_bias = -0.24
		else:
			for property: StringName in _original_view:
				view.set(property, _original_view[property])
	if scene.reflection:
		scene.reflection.needs_refresh = true
	if scene.native_cloud:
		var cloud: ShaderMaterial = scene.native_cloud.material_override
		cloud.set_shader_parameter("fine_detail", enabled and cloud.get_shader_parameter("billow_field") != null)
	scene.soundscape.fine_detail = enabled

## Match the positions of the painted rivets, grouped in short sections so only
## the domes close to the viewer have to be drawn. The base maps remain at all distances.
static func _install_rivets(train: Node3D) -> Node3D:
	var group := Node3D.new()
	group.name = "RivetHeads"
	train.add_child(group)
	var iron := StandardMaterial3D.new()
	iron.albedo_color = Color("#826345")
	iron.metallic = 0.62
	iron.roughness = 0.37
	var cap := SphereMesh.new()
	cap.material = iron
	cap.radius = 1.0
	cap.height = 0.46
	cap.is_hemisphere = true
	cap.radial_segments = 12
	cap.rings = 4
	var vectors: PackedVector3Array = preload("res://assets/train-rivets.tres").get_meta("rivets")
	var sections := {}
	for i in range(0, vectors.size(), 2):
		var p := vectors[i]
		var n := vectors[i + 1].normalized()
		var key := floori(p.x / 3.0)
		if not sections.has(key):
			sections[key] = []
		var radius := vectors[i + 1].length()
		var basis := Basis(Quaternion(Vector3.UP, n)).scaled(Vector3.ONE * radius)
		sections[key].append(Transform3D(basis, p - n * 0.00035))
	for key in sections:
		var transforms: Array = sections[key]
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = cap
		batch.instance_count = transforms.size()
		for i in transforms.size():
			batch.set_instance_transform(i, transforms[i])
		var segment := MultiMeshInstance3D.new()
		segment.multimesh = batch
		segment.layers = 2
		segment.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		segment.visibility_range_end = 9.0
		segment.visibility_range_end_margin = 0.7
		group.add_child(segment)
	return group

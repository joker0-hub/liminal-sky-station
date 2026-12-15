extends RefCounted

# A shared optical profile across the framing and walking cameras.
var _lens := ShaderMaterial.new()
var _sun_disc: MeshInstance3D
var _focus := CameraAttributesPractical.new()
var _sky: ShaderMaterial
var _air: ShaderMaterial
var _edges: ColorRect
var _eye: Camera3D
var _forward := false
var _distance := 18.
var _night_seconds := 0.
var _elapsed := 0.
var _target := 18.


func install(scene: Node3D) -> void:
	_forward = RenderingServer.get_current_rendering_method() == "forward_plus"
	_sky = scene.world_env.sky.sky_material
	_lens.shader = preload("res://shaders/sun_lens.gdshader")
	_lens.render_priority = 80
	var quad := QuadMesh.new()
	quad.size = Vector2(2.,2.)
	_sun_disc = MeshInstance3D.new()
	_sun_disc.name = "SunAperture"
	_sun_disc.layers = 8
	_sun_disc.mesh = quad
	_sun_disc.material_override = _lens
	_sun_disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sun_disc.custom_aabb = AABB(Vector3.ONE*-2000.,Vector3.ONE*4000.)
	scene.add_child(_sun_disc)
	var air := scene.get_node_or_null("MainArchWindowShafts")
	if air == null:
		air = scene.get_node_or_null("PlatformSunlight")
	if air is MeshInstance3D:
		_air = air.material_override
	if RenderingServer.get_current_rendering_method() == "gl_compatibility":
		var material := ShaderMaterial.new()
		material.shader = preload("res://shaders/compat_edges.gdshader")
		_edges = ColorRect.new()
		_edges.name = "StationEdges"
		_edges.material = material
		_edges.mouse_filter = Control.MOUSE_FILTER_IGNORE
		scene.add_child(_edges)
		_edges.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if _forward:
		_focus.dof_blur_far_enabled = true
		_focus.dof_blur_near_enabled = true
		_focus.dof_blur_near_distance = .32
		_focus.dof_blur_near_transition = .24
		_focus.dof_blur_far_distance = 33.
		_focus.dof_blur_far_transition = 98.
		_focus.dof_blur_amount = .0014
		scene.framing.attributes = _focus
		scene.walker.eye.attributes = _focus


func tick(scene: Node3D, dt: float) -> void:
	if _edges:
		# The ticket backdrop needs its own mipmapped screen copy.
		_edges.visible = not scene.booking.visible
	var camera := scene.get_viewport().get_camera_3d()
	if not camera:
		return
	var d: float = scene.atmosphere.dusk_blend
	var n: float = scene.atmosphere.night_blend
	var sun := Vector3(-.69,.45,-.56).normalized().lerp(Vector3(-.74,.165,-.65).normalized(),d).normalized()
	_elapsed += dt
	if d > .001 or n > .001:
		_night_seconds += dt
		_sky.set_shader_parameter("sidereal_seconds",_night_seconds)
	var facing := -camera.global_basis.z.dot(sun)
	_sun_disc.visible = facing > .25 and n < .998 and camera.global_position.y > 10.4
	if _sun_disc.visible:
		_lens.set_shader_parameter("sun_from",sun)
		_lens.set_shader_parameter("dusk_blend",d)
		_lens.set_shader_parameter("night_blend",n)
		var p := camera.global_position
		var phase := (p.x+1.05*(p.y-10.5))*.029 - (p.z+.62*(p.y-10.5))*.017 - _elapsed*TAU/150. - 1.4
		var shadow := smoothstep(.58,1.12,cos(phase)+.13*cos(3.*phase-p.z*.041))
		_lens.set_shader_parameter("passing",shadow)
		_lens.set_shader_parameter("strength",smoothstep(10.4,11.55,p.y))
	if _air:
		_air.set_shader_parameter("sun_from",sun)
	if not _forward:
		return
	if camera != _eye:
		_distance = _target
		_eye = camera
	_distance = lerpf(_distance,_target,1.-exp(-3.8*dt))
	var close := 1.-smoothstep(1.5,7.,_distance)
	_focus.dof_blur_amount = lerpf(.0014,.0145,close)*smoothstep(9.5,11.45,camera.global_position.y)
	_focus.dof_blur_far_distance = _distance + lerpf(14.,1.15,close)
	_focus.dof_blur_far_transition = lerpf(108.,8.5,close)


func focus_at(scene: Node3D) -> void:
	if not _forward:
		return
	var cam := scene.get_viewport().get_camera_3d()
	if not cam:
		return
	var origin := cam.global_position
	var query := PhysicsRayQueryParameters3D.create(origin,origin-cam.global_basis.z*22.,1)
	query.exclude = [scene.walker.get_rid()]
	var hit := scene.get_world_3d().direct_space_state.intersect_ray(query)
	_target = clampf(origin.distance_to(hit.position),.6,22.) if not hit.is_empty() else 22.
	if scene.active_view == 4:
		_target = 2.2

extends RefCounted

const SCALES := [1.0, 1.0, 1.0, 0.875, 0.75]
const CLOUD_STEPS := [54, 46, 40, 38, 36]
const TARGET_FPS := 90.0
const SAMPLE_SECONDS := 1.0
const RECOVERY_SECONDS := 12.0
const SCALE_DOWN_SECONDS := 2.0

var viewport: Viewport
var clouds: ShaderMaterial
var metrics: JavaScriptObject
var target_fps := TARGET_FPS
var native_resolution := false
var level := 0
var frame_count := 0
var sample_time := 0.0
var stable_time := 0.0
var slow_time := 0.0
var warmup := 2.0
var last_tick := 0
var highest_level := SCALES.size() - 1
var fps_before_scaling := 0.0


func configure(target: Viewport, cloud: MeshInstance3D) -> void:
	viewport = target
	if cloud:
		clouds = cloud.material_override as ShaderMaterial
	var browser := JavaScriptBridge.get_interface("window")
	if browser:
		var refresh: Variant = browser.stationDisplayHz
		if refresh is float or refresh is int:
			target_fps = clampf(float(refresh), 30.0, TARGET_FPS)
		native_resolution = browser.stationNativeResolution == true
		metrics = browser.liminalRender
	_apply_quality()


func tick(hold_quality: bool) -> void:
	if native_resolution and not metrics:
		return
	var now := Time.get_ticks_usec()
	var seconds := float(now - last_tick) / 1000000.0
	last_tick = now
	if seconds > 0.4:
		frame_count = 0
		sample_time = 0.0
		stable_time = 0.0
		slow_time = 0.0
		return
	if warmup > 0.0:
		warmup -= seconds
		return
	frame_count += 1
	sample_time += seconds
	if sample_time < SAMPLE_SECONDS:
		return
	var fps := frame_count / sample_time
	# A close-up of the ticket is much cheaper than the platform. Do not
	# resize a render target in the middle of the fly-in or a ticket cut.
	if hold_quality or native_resolution:
		stable_time = 0.0
		slow_time = 0.0
		fps_before_scaling = 0.0
	elif fps_before_scaling > 0.0 and fps < fps_before_scaling * 1.04:
		# Internal scaling adds a resolve pass on WebGL. Keep the previous
		# resolution when lowering it costs more time than it saves.
		highest_level = level - 1
		level = highest_level
		fps_before_scaling = 0.0
		_apply_quality()
	elif fps < target_fps * 0.90 and level < highest_level:
		stable_time = 0.0
		fps_before_scaling = 0.0
		# On fast displays, favour native detail once we can sustain 60 fps.
		var scaling: bool = SCALES[level + 1] < SCALES[level]
		var pixel_bound := viewport.get_visible_rect().size.y > 1000.0 or fps < 36.0
		slow_time = slow_time + sample_time if pixel_bound and fps < minf(60.0, target_fps) * 0.84 else 0.0
		if not scaling or slow_time >= SCALE_DOWN_SECONDS:
			fps_before_scaling = fps if scaling else 0.0
			level += 1
			slow_time = 0.0
			_apply_quality()
	elif fps >= target_fps * 0.98:
		fps_before_scaling = 0.0
		slow_time = 0.0
		stable_time += sample_time
		if stable_time >= RECOVERY_SECONDS and level > 0:
			level -= 1
			stable_time = 0.0
			_apply_quality()
	else:
		fps_before_scaling = 0.0
		stable_time = 0.0
		slow_time = 0.0
	if metrics:
		metrics.fps = snappedf(fps, 0.1)
		metrics.target = target_fps
		metrics.drawCalls = viewport.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)
		metrics.triangles = viewport.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)
	frame_count = 0
	sample_time = 0.0


func _apply_quality() -> void:
	if not is_equal_approx(viewport.scaling_3d_scale, SCALES[level]):
		viewport.scaling_3d_scale = SCALES[level]
	if clouds:
		clouds.set_shader_parameter("march_steps", CLOUD_STEPS[level])
	if metrics:
		metrics.scale = SCALES[level]

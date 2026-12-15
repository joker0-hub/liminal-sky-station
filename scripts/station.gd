extends Node3D

const Visuals := preload("res://scripts/stage_visuals.gd")
const Collision := preload("res://scripts/station_collision.gd")
const StationHUD := preload("res://scripts/station_hud.gd")
const StationClock := preload("res://scripts/station_clock.gd")
const FloorReflection := preload("res://scripts/floor_reflection.gd")
const BoardingMotion := preload("res://scripts/boarding_motion.gd")
const WebRenderBudget := preload("res://scripts/web_render_budget.gd")
const AmbientLife := preload("res://scripts/ambient_life.gd")
const DetailPass := preload("res://scripts/detail_pass.gd")
const Soundscape := preload("res://scripts/station_soundscape.gd")
const TimeAtmosphere := preload("res://scripts/time_atmosphere.gd")
const KEYS := ["platform", "overlook", "viaduct", "carriage", "cab"]
const CAB_EYE := Vector3(16.303, 13.038, 5.57)
const CAB_FOV := 84.0
const CAB_TARGET := Vector3(17.01, 12.69, 5.57)
const CAPTURE_KEYS := ["platform", "overlook", "viaduct", "carriage"]
# Track-side overview matched to the station clock and bridge lamps in the reference.
const CLOUD_VIEW_POSITION := Vector3(60.599, 32.342, 51.155)
const CLOUD_VIEW_ROTATION := Vector3(-0.119317, 0.859507, 0.0)
const CLOUD_SPEED := 21.0
# West is negative X. The whole consist still fits on the modeled track here.
const WEST_APPROACH_X := -46.0
const ARRIVAL_CRUISE_TIME := 4.6
const ARRIVAL_BRAKING_TIME := 3.6

@onready var station: Node3D = $Station
@onready var train: Node3D = $Train
@onready var horizon: Node3D = $DistantScenery
@onready var framing: Camera3D = $FramingCamera
@onready var walker = $Walker

var hud: CanvasLayer
var world_env: Environment
var base_glow_bloom := 0.06
var native_cloud: MeshInstance3D
var bridge: Node3D
var reflection: FloorReflection
var stone_surfaces: Dictionary
var wheel_surfaces: Dictionary
var last_wheel_x := INF
var last_train_audio_x := 0.0
var last_travel_delta := 0.0
var reflecting := false
var soundscape: Node
var detail_pass := DetailPass.new()
var optics := preload("res://scripts/station_optics.gd").new()
var booking := preload("res://scripts/ticket_office.gd").new()
var atmosphere: Node
var metadata: Dictionary
var walkable: Dictionary
var boarding: BoardingMotion
var boarding_available := false
var doors_open := false
var train_in_motion := false
var active_view := 0
var opening_active := true
var entrance_active := false
var entrance_elapsed := 0.0
var entrance_train_started := false
var entrance_start_pos := Vector3.ZERO
var entrance_start_rot := Quaternion.IDENTITY
var entrance_start_fov := 45.75
var last_walk_mouse_mode := Input.MOUSE_MODE_VISIBLE
var notice_sequence := 0
var station_clock: StationClock
var web_budget: WebRenderBudget
var web_enter_callback: JavaScriptObject
var camera_tween: Tween
var last_hud_minute := -1

const ENTRANCE_DURATION := 3.65


func _ready() -> void:
	metadata = Visuals.read_json("res://assets/v048/v048.json")
	if metadata.is_empty():
		push_error("v048 scene metadata is missing")
		if OS.has_feature("web"):
			JavaScriptBridge.get_interface("window").stationOpeningFailed()
		return
	stone_surfaces = Visuals.prepare_model(station, 1)
	bridge = Visuals.group_structure(station)
	station_clock = StationClock.new()
	station_clock.configure(station)
	wheel_surfaces = Visuals.prepare_model(train, 2)
	Visuals.prepare_model(horizon, 4)
	var environment := Visuals.build_environment(self)
	world_env = environment
	base_glow_bloom = environment.glow_bloom
	if DisplayServer.get_name() != "headless":
		reflection = FloorReflection.new()
		reflection.name = "DeckReflection"
		add_child(reflection)
		reflection.configure(environment)
		for stone: ShaderMaterial in stone_surfaces.values():
			stone.set_shader_parameter("reflected_scene", reflection.get_texture())
	Visuals.build_lights(self, train, metadata["lights"])
	for source: Dictionary in metadata["lights"]:
		if String(source["name"]).begins_with("月台斜光"):
			var color := Visuals.vector(source["color"]).lerp(Vector3.ONE, 0.36)
			for stone: ShaderMaterial in stone_surfaces.values():
				stone.set_shader_parameter("raking_lamp_position", Visuals.vector(source["position"]))
				stone.set_shader_parameter("raking_lamp_color", color)
			break
	native_cloud = Visuals.add_cloud_volume(self)
	AmbientLife.install(self)
	atmosphere = TimeAtmosphere.new()
	atmosphere.name = "TimeAtmosphere"
	add_child(atmosphere)
	atmosphere.configure(self, environment, reflection)
	if OS.has_feature("web"):
		web_budget = WebRenderBudget.new()
		web_budget.configure(get_viewport(), native_cloud)
	walkable = Collision.build(self, station, train)
	boarding = BoardingMotion.new()
	boarding.name = "V048_BoardingMotion"
	train.add_child(boarding)
	var boarding_tracks := Visuals.read_json("res://assets/v048/boarding-v048.json")
	boarding_available = boarding.configure(train, boarding_tracks, metadata["doors"])
	_bind_movement_keys()
	soundscape = Soundscape.new()
	soundscape.name = "StationSoundscape"
	add_child(soundscape)
	if OS.has_feature("web"):
		soundscape.prepare()
	else:
		soundscape.activate()

	hud = StationHUD.new()
	hud.name = "StationHUD"
	add_child(hud)
	hud.enter_requested.connect(enter_station)
	hud.shot_requested.connect(select_view)
	hud.walk_requested.connect(begin_walk)
	hud.door_requested.connect(request_door)
	hud.train_requested.connect(run_train_cycle)
	hud.mute_requested.connect(toggle_mute)
	hud.ambience_requested.connect(toggle_ambience)
	hud.bgm_requested.connect(toggle_bgm)
	hud.time_mode_requested.connect(set_time_mode)
	_sync_audio_hud()
	_sync_hud_clock()
	hud.set_time_mode(atmosphere.current_mode)

	print("Loaded v048 station, railcars and distant scenery. Boarding animations ready: ", boarding_available)
	var args := OS.get_cmdline_user_args()
	detail_pass.install(self, not args.has("--original"))
	optics.install(self)
	booking.install(self)
	hud.purchase_requested.connect(booking.purchase)
	var time_arg := args.find("--time-mode")
	if time_arg >= 0 and time_arg + 1 < args.size():
		set_time_mode(TimeAtmosphere.parse_mode_name(args[time_arg + 1]), true, true)
	var capture_arg := args.find("--capture-dir")
	if capture_arg >= 0 and capture_arg + 1 < args.size():
		if args.has("--verify-lanterns"):
			_capture_lantern_regression(args[capture_arg + 1])
		else:
			_capture_views(args[capture_arg + 1], args.has("--capture-all-times"))
	elif DisplayServer.get_name() == "headless":
		enter_station()
	else:
		if OS.has_feature("web"):
			await _warmup_platform_pipeline()
		# Stage the approach before the live opening shot. Moving the whole
		# train on the first interactive frame made it disappear on click.
		train.position.x = WEST_APPROACH_X
		last_train_audio_x = WEST_APPROACH_X
		_pose_camera("viaduct")
		if OS.has_feature("web"):
			await RenderingServer.frame_post_draw
			web_enter_callback = JavaScriptBridge.create_callback(_enter_from_browser)
			JavaScriptBridge.get_interface("window").stationOpeningReady(web_enter_callback)
		print("Station opening ready")


## 在封面遮挡期间预渲染 2 帧月台与平面反射，提前完成 WebGL 2 着色器编译与资源上传。
func _warmup_platform_pipeline() -> void:
	_pose_camera("platform")
	if reflection:
		var enabled := reflection.follow(framing, true)
		reflecting = enabled
		for stone: ShaderMaterial in stone_surfaces.values():
			stone.set_shader_parameter("reflect_deck", reflecting)
	for _i in 2:
		await RenderingServer.frame_post_draw
	if reflection:
		reflecting = false
		for stone: ShaderMaterial in stone_surfaces.values():
			stone.set_shader_parameter("reflect_deck", false)


func _enter_from_browser(_arguments: Array) -> void:
	enter_station()


func enter_station() -> void:
	if not opening_active:
		return
	opening_active = false
	# 借由用户点击「进入车站」的手势上下文立刻激活 Web Audio 空间声景，并播放穿云过场气流声
	if is_instance_valid(soundscape):
		soundscape.activate()
		if DisplayServer.get_name() != "headless":
			soundscape.play_entrance_whoosh()
	# 无头模式直接跳过过场进入月台
	if DisplayServer.get_name() == "headless":
		hud.show_opening(false)
		select_view(0, true)
		_start_first_arrival()
		return
	# 开启梦幻云海穿越入站过渡动画（落定为月台全景观景视角，不直接锁入第一人称）
	entrance_active = true
	entrance_elapsed = 0.0
	entrance_train_started = false
	entrance_start_pos = framing.position
	entrance_start_rot = framing.quaternion
	entrance_start_fov = framing.fov
	framing.far = 1800.0
	# 过场远景不需要地面倒影，只在镜头接近月台时恢复。
	if reflecting:
		reflecting = false
		for stone: ShaderMaterial in stone_surfaces.values():
			stone.set_shader_parameter("reflect_deck", false)
	train_in_motion = true
	active_view = 0
	walker.walking = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	hud.begin_entrance_cinematic()


func _step_entrance_cinematic(delta: float) -> void:
	# 钳位单帧步长，避免偶发浏览器调度抖动造成镜头跳跃
	entrance_elapsed += minf(delta, 1.0 / 30.0)
	var raw_t := clampf(entrance_elapsed / ENTRANCE_DURATION, 0.0, 1.0)
	# 三次平滑 S 曲线，起飞轻盈、穿过拱顶流畅、落地月台舒缓定格
	var t := raw_t * raw_t * (3.0 - 2.0 * raw_t)
	var target := _camera_target("platform")
	var p0 := entrance_start_pos
	var p1 := Vector3(50.5, 14.2, 22.5)
	var p2 := Vector3(44.2, 14.6, 4.8)
	var p3: Vector3 = target["position"]
	var inv := 1.0 - t
	var pos := (inv * inv * inv) * p0 \
		+ (3.0 * inv * inv * t) * p1 \
		+ (3.0 * inv * t * t) * p2 \
		+ (t * t * t) * p3
	framing.position = pos

	# 前中段凝望桥拱与金色拱顶大厅，后半程无缝四元数过渡到月台精准构图朝向
	var look_focus := Vector3(17.5, 14.2, -1.2).lerp(Vector3(10.0, 12.6, -0.4), smoothstep(0.0, 0.85, t))
	var look_dir := (look_focus - pos).normalized()
	var look_quat := Basis.looking_at(look_dir, Vector3.UP).get_rotation_quaternion()
	var target_rot: Quaternion = target["rotation"]
	var rot_blend_start := smoothstep(0.0, 0.32, t)
	var rot_blend_end := smoothstep(0.46, 1.0, t)
	var mid_rot := entrance_start_rot.slerp(look_quat, rot_blend_start)
	framing.quaternion = mid_rot.slerp(target_rot, rot_blend_end).normalized()

	# 镜头只做起点与终点间的过渡，避免靠近云层时先放大再收回。
	var target_fov: float = target["fov"]
	framing.fov = lerpf(entrance_start_fov, target_fov, t)

	# 使用零管线开销的 2D 暖金梦境光纱模拟穿过云雾光幕（不在过场中改 Environment 避免管线抖动）
	var veil_pulse := sin(clampf((raw_t - 0.14) / 0.68, 0.0, 1.0) * PI)
	hud.set_dream_veil_alpha(veil_pulse * veil_pulse * 0.24)

	if raw_t >= 1.0:
		_finish_entrance_cinematic(false)


func _finish_entrance_cinematic(instant := false) -> void:
	if not entrance_active:
		return
	entrance_active = false
	_pose_camera("platform")
	_update_hud()
	hud.finish_entrance_cinematic(instant)
	if is_instance_valid(soundscape):
		soundscape.activate()
	if not entrance_train_started:
		entrance_train_started = true
		_arrive_from_west()


func _start_first_arrival() -> void:
	train_in_motion = true
	train.position.x = WEST_APPROACH_X
	await get_tree().create_timer(1.0).timeout
	await _arrive_from_west()


func _bind_movement_keys() -> void:
	var keys := {"walk_left": KEY_A, "walk_right": KEY_D, "walk_forward": KEY_W, "walk_back": KEY_S}
	for action in keys:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		var input := InputEventKey.new()
		input.physical_keycode = keys[action]
		InputMap.action_add_event(action, input)


func _sync_audio_hud() -> void:
	if hud and is_instance_valid(soundscape):
		hud.set_audio_state(soundscape.muted, soundscape.ambience_enabled, soundscape.bgm_enabled)


## 切换总声音静音状态并同步 HUD 声波控件。
func toggle_mute() -> void:
	if not is_instance_valid(soundscape):
		return
	var is_muted: bool = soundscape.toggle_mute()
	_sync_audio_hud()
	_notice("声音已静音" if is_muted else "已开启车站声景")


## 切换高空风声与环境音层。
func toggle_ambience() -> void:
	if not is_instance_valid(soundscape):
		return
	var enabled: bool = soundscape.toggle_ambience()
	_sync_audio_hud()
	_notice("已开启高空环境音" if enabled else "已关闭高空环境音")


## 切换车厢钢琴 / 八音盒氛围音乐。
func toggle_bgm() -> void:
	if not is_instance_valid(soundscape):
		return
	var enabled: bool = soundscape.toggle_bgm()
	_sync_audio_hud()
	_notice("已开启梦境 BGM" if enabled else "已关闭梦境 BGM")


## 切换天空时刻氛围（0=晴昼, 1=暮光, 2=蓝调星夜）。
func set_time_mode(mode: int, instant := false, silent := false) -> void:
	if not is_instance_valid(atmosphere):
		return
	var clamped := clampi(mode, TimeAtmosphere.MODE_DAY, TimeAtmosphere.MODE_NIGHT)
	atmosphere.set_mode(clamped, instant)
	if hud:
		hud.set_time_mode(clamped)
	if not silent:
		var descriptions := ["已切换至晴昼时刻", "已切换至黄金暮光", "已切换至蓝调星夜"]
		_notice(descriptions[clamped])


## 按顺序循环切换天空时刻（晴昼 → 暮光 → 星夜）。
func cycle_time_mode() -> void:
	if not is_instance_valid(atmosphere):
		return
	set_time_mode((atmosphere.current_mode + 1) % 3)


func _sync_hud_clock() -> void:
	var local := Time.get_time_dict_from_system()
	var minute_key := int(local.hour) * 60 + int(local.minute)
	if minute_key == last_hud_minute:
		return
	last_hud_minute = minute_key
	if hud:
		hud.update_clock_text("%02d:%02d" % [int(local.hour), int(local.minute)])


func select_view(index: int, instant := false) -> void:
	if index < 0 or index >= KEYS.size():
		return
	var previous_view := active_view
	var was_walking: bool = walker.walking
	active_view = index
	walker.walking = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	# Cut across the bulkhead so the camera never glides through the chair.
	if instant or was_walking or previous_view == index or index == 4 or previous_view == 4:
		_pose_camera(KEYS[index])
	else:
		_glide_to_camera(KEYS[index])
	if index == 1:
		framing.far = 1800.0
	_update_hud()


func _camera_target(key: String) -> Dictionary:
	if key == "cab":
		return {"position": train.position + CAB_EYE,
				"rotation": Basis.looking_at(CAB_TARGET - CAB_EYE).get_rotation_quaternion(),
				"fov": CAB_FOV, "near": .024, "far": 1800.}
	var pose: Dictionary = metadata["cameras"][key]
	var target_pos := Visuals.vector(pose["position"])
	var target_rot := Visuals.rotation_of(pose["rotation"])
	var target_fov := float(pose["fov"])
	var target_near := float(pose["near"])
	var target_far := float(pose["far"])
	if key == "overlook" and OS.has_feature("web"):
		target_pos = CLOUD_VIEW_POSITION
		target_rot = Quaternion.from_euler(CLOUD_VIEW_ROTATION)
	elif key == "carriage":
		# 车厢机位自动跟随当前列车位置，即使进站途中也能在车内随行观景
		target_pos.x += train.position.x
	return {
		"position": target_pos,
		"rotation": target_rot,
		"fov": target_fov,
		"near": target_near,
		"far": target_far,
	}


func _pose_camera(key: String) -> void:
	if camera_tween and camera_tween.is_valid():
		camera_tween.kill()
	var target := _camera_target(key)
	framing.position = target["position"]
	framing.quaternion = target["rotation"]
	framing.fov = target["fov"]
	framing.near = target["near"]
	framing.far = target["far"]
	framing.make_current()


func _glide_to_camera(key: String) -> void:
	if camera_tween and camera_tween.is_valid():
		camera_tween.kill()
	var target := _camera_target(key)
	framing.near = target["near"]
	framing.far = maxf(framing.far, target["far"])
	framing.make_current()
	camera_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	camera_tween.tween_property(framing, "position", target["position"], 0.78)
	camera_tween.tween_property(framing, "quaternion", target["rotation"], 0.78)
	camera_tween.tween_property(framing, "fov", target["fov"], 0.78)
	camera_tween.chain().tween_callback(func(): framing.far = target["far"])


func begin_walk() -> void:
	if opening_active or (active_view != 0 and active_view != 3):
		return
	if active_view == 3 and train_in_motion:
		_notice("列车停稳后可在车厢内步行探索")
		return
	if not walker.walking:
		_spawn_walker(active_view == 3)
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		walker.begin_mouse_capture()
	_update_hud()


func _spawn_walker(inside_carriage := false) -> void:
	var key := "carriage" if inside_carriage else "platform"
	var pose: Dictionary = metadata["cameras"][key]
	var place := Visuals.vector(pose["position"])
	if inside_carriage:
		place.x = minf(place.x, 16.015) + train.position.x
		place.y = Collision.TRAIN_FLOOR + 0.040
	else:
		place.y = Collision.PLATFORM_TOP + 0.040
	var direction := Visuals.rotation_of(pose["rotation"]) * Vector3.FORWARD
	if framing.current and active_view == (3 if inside_carriage else 0) and (not camera_tween or not camera_tween.is_valid()):
		direction = -framing.basis.z
	walker.enter(place, direction)


func _update_hud() -> void:
	last_walk_mouse_mode = Input.mouse_mode
	hud.set_display(active_view, walker.walking, last_walk_mouse_mode == Input.MOUSE_MODE_CAPTURED)


func _notice(content: String) -> void:
	notice_sequence += 1
	var serial := notice_sequence
	hud.show_message(content)
	await get_tree().create_timer(3.2).timeout
	if notice_sequence == serial:
		hud.show_message("")


func _set_doors(open: bool) -> void:
	if not boarding_available:
		return
	if boarding.is_playing():
		await boarding.animation_finished
	if open == doors_open:
		return
	doors_open = open
	if hud:
		hud.set_doors_open(doors_open)
	if not open:
		_set_boarding(false)
	if is_instance_valid(soundscape):
		soundscape.door_open = open
		soundscape.play_door_motion(open)
	boarding.play(BoardingMotion.DEPLOY if open else BoardingMotion.RETRACT)
	await boarding.animation_finished
	if doors_open:
		_set_boarding(true)


func _set_boarding(enabled: bool) -> void:
	for ramp: CollisionShape3D in walkable["ramps"]:
		ramp.set_deferred("disabled", not enabled)
	for guard: CollisionShape3D in walkable["guards"]:
		guard.set_deferred("disabled", enabled)


func request_door() -> void:
	if train_in_motion:
		_notice("列车进站停稳后可以开门")
		return
	if not boarding_available or boarding.is_playing():
		return
	if doors_open and walker.walking and Collision.on_boarding_steps(walker.position):
		_notice("请先离开登车踏梯")
		return
	var open := not doors_open
	_notice("车门开启，踏梯展开中" if open else "踏梯正在收起")
	await _set_doors(open)
	if not train_in_motion:
		_notice("踏梯已放下，可以登车" if open else "踏梯已收起，车门已关闭")


# Tweens advance after _process. Update the follow camera in the same callback
# to avoid one frame of motion between the eye and the instruments.
func _travel_to(x: float) -> void:
	train.position.x = x
	if active_view == 4:
		framing.position = train.position + CAB_EYE
	elif active_view == 3 and not walker.walking and (not camera_tween or not camera_tween.is_valid()):
		framing.position = train.position + Visuals.vector(metadata["cameras"]["carriage"]["position"])


func run_train_cycle() -> void:
	if train_in_motion:
		return
	if walker.walking and (walker.position.z >= 3.90 or Collision.on_boarding_steps(walker.position)):
		_notice("回到月台内侧后可运行列车演示")
		return
	train_in_motion = true
	await _set_doors(false)
	_notice("列车鸣笛，缓缓驶离月台")
	if is_instance_valid(soundscape):
		soundscape.play_departure_chime()
	await get_tree().create_timer(0.35).timeout
	var departure := create_tween()
	departure.tween_method(_travel_to, train.position.x, WEST_APPROACH_X, 6.8).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	departure.tween_interval(0.7)
	await departure.finished
	await _arrive_from_west()


func _arrive_from_west() -> void:
	_notice("列车正从西侧进站")
	if is_instance_valid(soundscape):
		soundscape.play_arrival_chime()
	# Match the speed at the transition from coasting to quadratic braking.
	var speed := absf(WEST_APPROACH_X) / (ARRIVAL_CRUISE_TIME + ARRIVAL_BRAKING_TIME * 0.5)
	var braking_start := -speed * ARRIVAL_BRAKING_TIME * 0.5
	var arrival := create_tween()
	arrival.tween_method(_travel_to, train.position.x, braking_start, ARRIVAL_CRUISE_TIME)
	arrival.tween_method(_travel_to, braking_start, 0.0, ARRIVAL_BRAKING_TIME).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	await arrival.finished
	if is_instance_valid(soundscape):
		soundscape.play_air_brake()
	_notice("列车已停稳，踏梯展开中" if boarding_available else "列车已停稳")
	await _set_doors(true)
	train_in_motion = false
	if boarding_available:
		_notice("踏梯已放下，可以登车")


func _process(delta: float) -> void:
	if web_budget:
		web_budget.tick(booking.visible or entrance_active)
	if not is_equal_approx(train.position.x, last_wheel_x):
		last_wheel_x = train.position.x
		for wheel_mat: ShaderMaterial in wheel_surfaces.values():
			wheel_mat.set_shader_parameter("train_travel_x", last_wheel_x)
	if station_clock and station_clock.update_from_system():
		_sync_hud_clock()
		var chime_event := station_clock.consume_chime_event()
		if not chime_event.is_empty() and not opening_active and is_instance_valid(soundscape):
			var is_half := chime_event == "half"
			soundscape.play_clock_chime(is_half)
			var local_now := Time.get_time_dict_from_system()
			_notice(("半点钟声 · %02d:%02d" if is_half else "正点钟声 · %02d:%02d") % [int(local_now.hour), int(local_now.minute)])
		if reflection:
			reflection.needs_refresh = true
	if station_clock:
		detail_pass.tick_clock(station_clock.last_seconds)
	if is_instance_valid(soundscape):
		if is_instance_valid(atmosphere):
			soundscape.set_atmosphere_weights(atmosphere.dusk_blend, atmosphere.night_blend)
		## Displacement is from the previous tween step, which used the previous delta.
		var dt_safe := maxf(last_travel_delta, .001)
		last_travel_delta = delta
		var displacement := train.position.x - last_train_audio_x
		var delta_x := absf(displacement)
		last_train_audio_x = train.position.x
		# 过滤瞬移复位帧，仅把连续平滑行驶速度与主相机方位送入铁轨低鸣空间调制
		var train_speed := (delta_x / dt_safe) if delta_x < 5.0 else 0.0
		detail_pass.stir_air(train.position.x, train_speed * signf(displacement) if train_in_motion else 0., delta)
		detail_pass.driving_instruments(train_speed if train_in_motion else 0.0, delta, atmosphere.night_blend + .46 * atmosphere.dusk_blend)
		soundscape.update_train_motion(train.position.x, train_speed, train_in_motion and train_speed > 0.08, delta, get_viewport().get_camera_3d())
		soundscape.update_spatial_mix(walker.walking, walker.global_position, active_view, delta)
		if hud:
			hud.set_sound_level(soundscape.get_visualizer_level())
	# Let the clouds move independently of a stationary bridge camera.
	if entrance_active:
		_step_entrance_cinematic(delta)
	elif active_view == 3 and not walker.walking and (not camera_tween or not camera_tween.is_valid()):
		# 停留在车厢机位时，实时跟随列车驶入或驶离月台
		var base_carriage := Visuals.vector(metadata["cameras"]["carriage"]["position"])
		framing.position = Vector3(base_carriage.x + train.position.x, base_carriage.y, base_carriage.z)
	if not opening_active and not entrance_active and active_view == 1 and get_window().has_focus() and not booking.visible:
		var planar := Input.get_vector("walk_left", "walk_right", "walk_forward", "walk_back")
		var vertical := float(Input.is_physical_key_pressed(KEY_E)) - float(Input.is_physical_key_pressed(KEY_Q))
		var movement := framing.basis * Vector3(planar.x, 0, planar.y) + Vector3.UP * vertical
		if not movement.is_zero_approx():
			_move_cloud_camera(movement.limit_length() * CLOUD_SPEED * delta)
	optics.tick(self, delta)
	var camera := get_viewport().get_camera_3d()
	if camera:
		var p := camera.global_position
		# All rays from inside this footprint to the bridge cross the deck.
		bridge.visible = not (p.y >= 10.52 and absf(p.x) < 59.5 and p.z > -5.0 and p.z < 6.1)
	if walker.walking and Input.mouse_mode != last_walk_mouse_mode:
		_update_hud()
	if reflection and (not entrance_active or entrance_elapsed >= ENTRANCE_DURATION - 0.45):
		var moving_scene := train_in_motion or boarding.is_playing()
		var enabled := reflection.follow(camera, moving_scene)
		if reflecting != enabled:
			reflecting = enabled
			for stone: ShaderMaterial in stone_surfaces.values():
				stone.set_shader_parameter("reflect_deck", reflecting)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and is_instance_valid(soundscape):
		soundscape.stop_all()


func _physics_process(_delta: float) -> void:
	optics.focus_at(self)
	if walker.walking and walker.position.y < 7.5:
		# A fall resets the interpolated camera at the spawn without recapturing the mouse.
		_spawn_walker()


func _input(event: InputEvent) -> void:
	# Web pointer lock keeps the absolute cursor over the last clicked HUD
	# button. Read relative movement before that Control can consume it.
	if not walker.walking or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED or booking.visible:
		return
	if event is InputEventMouseMotion:
		walker.look_around(event.screen_relative)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		if event.pressed and event.button_index == MOUSE_BUTTON_LEFT and booking.at_window(get_viewport().get_visible_rect().get_center()):
			booking.purchase()
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if opening_active:
		return
	if entrance_active:
		# 入站动画期间点击或按键可优雅跳过直达月台观景视角，绝不误入第一人称
		if (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT) \
				or (event is InputEventKey and event.pressed and not event.echo):
			_finish_entrance_cinematic(false)
			get_viewport().set_input_as_handled()
		return
	if booking.visible:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if booking.at_window(event.position):
			booking.purchase()
			get_viewport().set_input_as_handled()
			return
	if event is InputEventMouse and _camera_input(event):
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		# 仅在已进入步行探索且光标释放时，点击画面才重新捕获光标；默认观景态不再误触直接进入第一人称
		if walker.walking and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			begin_walk()
		return
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	match event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode:
		KEY_1, KEY_F1: select_view(0)
		KEY_2, KEY_F2: select_view(1)
		KEY_3, KEY_F3: select_view(2)
		KEY_4, KEY_F4: select_view(3)
		KEY_5: select_view(4)
		KEY_F: booking.purchase()
		KEY_TAB, KEY_W, KEY_A, KEY_S, KEY_D:
			if (active_view == 0 or active_view == 3) and (not walker.walking or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED):
				begin_walk()
		KEY_HOME:
			if not walker.walking:
				select_view(active_view, true)
		KEY_E:
			if active_view != 1:
				request_door()
		KEY_T: run_train_cycle()
		KEY_N: cycle_time_mode()
		KEY_F5: set_time_mode(TimeAtmosphere.MODE_DAY)
		KEY_F6: set_time_mode(TimeAtmosphere.MODE_DUSK)
		KEY_F7: set_time_mode(TimeAtmosphere.MODE_NIGHT)
		KEY_P:
			detail_pass.apply(self, not detail_pass.enabled)
			_notice("已开启细节精修" if detail_pass.enabled else "已关闭细节精修")
		KEY_M: toggle_mute()
		KEY_H: hud.toggle_interface()
		KEY_ESCAPE:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			if hud.interface_hidden:
				hud.toggle_interface()
			_update_hud()


func _camera_input(event: InputEventMouse) -> bool:
	if walker.walking:
		if event is InputEventMouseMotion and (Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or event.button_mask & MOUSE_BUTTON_MASK_LEFT):
			walker.look_around(event.screen_relative)
			return true
		return false
	if active_view == 4:
		return _cab_camera_input(event)
	if active_view == 1:
		return _cloud_camera_input(event)
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		_rotate_framing(event.screen_relative)
		return true
	return false


func _rotate_framing(motion: Vector2) -> void:
	var pitch := clampf(framing.rotation.x - motion.y * 0.0035, -1.55, 1.55)
	var yaw := wrapf(framing.rotation.y - motion.x * 0.0035, -PI, PI)
	framing.rotation = Vector3(pitch, yaw, 0)


func _cab_camera_input(event: InputEvent) -> bool:
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		var delta: Vector2 = event.screen_relative * (.003 * framing.fov / CAB_FOV)
		framing.rotation = Vector3(clampf(framing.rotation.x - delta.y, -1.54, .98),
				clampf(framing.rotation.y - delta.x, -3.02, -.12), 0.)
		return true
	if event is InputEventMouseButton and event.pressed:
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			var step := -1. if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.
			framing.fov = clampf(framing.fov + step * 5. * clampf(event.factor, .25, 3.), 24., 92.)
			return true
	return false


func _move_cloud_camera(offset: Vector3) -> void:
	# Keep the camera within the rendered sky and distant scenery.
	framing.position = (framing.position + offset).clamp(Vector3(-360, -24, -360), Vector3(360, 220, 360))


func _cloud_camera_input(event: InputEvent) -> bool:
	if event is InputEventMouseMotion:
		var motion: Vector2 = event.screen_relative
		if event.button_mask & MOUSE_BUTTON_MASK_RIGHT:
			_move_cloud_camera((framing.basis.x * -motion.x + framing.basis.y * motion.y) * 0.072)
			return true
		if event.button_mask & MOUSE_BUTTON_MASK_LEFT:
			_rotate_framing(motion)
			return true
	if event is InputEventMouseButton and event.pressed:
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			var sign := 1.0 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -1.0
			var factor := clampf(event.factor, 0.22, 4.0) if event.factor > 0.0 else 1.0
			_move_cloud_camera(-framing.basis.z * (sign * factor * 5.5))
			return true
	return false


func _capture_lantern_regression(directory: String) -> void:
	await get_tree().process_frame
	hud.hide()
	var omni_l1 := 0
	var omni_l2 := 0
	var omni_l16 := 0
	for n in find_children("*", "OmniLight3D", true, false):
		var ol := n as OmniLight3D
		if (ol.light_cull_mask & 1) != 0:
			omni_l1 += 1
		if (ol.light_cull_mask & 2) != 0:
			omni_l2 += 1
		if (ol.light_cull_mask & 16) != 0:
			omni_l16 += 1
	print("OmniLight3D budget -> layer1=", omni_l1, " layer2=", omni_l2, " layer16=", omni_l16)
	# 模拟用户截图视角：A 稍微退后斜看壁灯_03 与下方绣球花盆，B 走近看同一盏壁灯_03
	var poses := [
		["far", Vector3(32.8, 12.15, -0.65), Vector3(27.8, 11.75, -3.55)],
		["near", Vector3(30.4, 12.15, -1.65), Vector3(28.0, 11.85, -3.55)],
	]
	for m: int in [TimeAtmosphere.MODE_DAY, TimeAtmosphere.MODE_DUSK, TimeAtmosphere.MODE_NIGHT]:
		var prefix: String = TimeAtmosphere.MODE_KEYS[m]
		set_time_mode(m, true, true)
		for pose in poses:
			framing.position = pose[1]
			framing.look_at(pose[2], Vector3.UP)
			framing.fov = 52.0
			framing.make_current()
			for frame in 10:
				await RenderingServer.frame_post_draw
			var img := get_viewport().get_texture().get_image()
			img.save_png(directory.path_join("%s_lantern_%s.png" % [prefix, pose[0]]))
			print("Captured lantern check ", prefix, "_", pose[0])
	get_tree().quit()


func _capture_views(directory: String, capture_all_times := false) -> void:
	await get_tree().process_frame
	if capture_all_times:
		hud.hide()
		var modes := [TimeAtmosphere.MODE_DAY, TimeAtmosphere.MODE_DUSK, TimeAtmosphere.MODE_NIGHT]
		for m: int in modes:
			var prefix: String = TimeAtmosphere.MODE_KEYS[m]
			set_time_mode(m, true, true)
			for frame in 6:
				await RenderingServer.frame_post_draw
			for key in ["platform", "overlook", "viaduct"]:
				_pose_camera(key)
				for frame in 12:
					await RenderingServer.frame_post_draw
				var image := get_viewport().get_texture().get_image()
				image.save_png(directory.path_join("%s_%s.png" % [prefix, key]))
				print("Captured ", prefix, " view ", key, " at ", image.get_size())
		hud.show()
		hud.show_opening(false)
		set_time_mode(TimeAtmosphere.MODE_NIGHT, true, true)
		select_view(0, true)
		for frame in 6:
			await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(directory.path_join("night_platform_hud.png"))
		get_tree().quit()
		return
	_pose_camera("viaduct")
	for frame in 14:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(directory.path_join("opening.png"))
	hud.hide()
	for key in CAPTURE_KEYS:
		_pose_camera(key)
		for frame in 14:
			await RenderingServer.frame_post_draw
		var image := get_viewport().get_texture().get_image()
		image.save_png(directory.path_join(key + ".png"))
		print("Captured live v048 view ", key, " at ", image.get_size())
	hud.show()
	hud.show_opening(false)
	select_view(0, true)
	for frame in 4:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(directory.path_join("godot-preview.png"))
	get_tree().quit()

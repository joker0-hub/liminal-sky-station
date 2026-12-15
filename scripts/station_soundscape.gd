extends Node

## 天空车站声音叙事与空间声景管理器（丝绒柔和治愈版）。
## 负责多总线暖色温滤波与母带限幅、五机位/室内外声场过渡、三时段声景联动、
## 列车空间方位平移、入站穿云轻风过渡以及极克制的站台暖音风铃点缀。

const BUS_WIND := &"StationWind"
const BUS_CABIN := &"StationCabin"
const BUS_BGM := &"StationBgm"
const BUS_RAIL := &"StationRail"
const BUS_SFX := &"StationSfx"

const WIND_STREAM := preload("res://assets/audio/sky_wind_loop.ogg")
const CHIME_ARRIVAL := preload("res://assets/audio/chime_arrival.wav")
const CHIME_DEPARTURE := preload("res://assets/audio/chime_departure.wav")
const RAIL_RUMBLE := preload("res://assets/audio/rail_rumble_loop.wav")
const AIR_BRAKE := preload("res://assets/audio/air_brake.wav")
const DOOR_DEPLOY := preload("res://assets/audio/door_deploy.wav")
const DOOR_RETRACT := preload("res://assets/audio/door_retract.wav")
const CLOCK_HOUR := preload("res://assets/audio/clock_chime_hour.wav")
const CLOCK_HALF := preload("res://assets/audio/clock_chime_half.wav")
const CABIN_AMBIENCE := preload("res://assets/audio/cabin_ambience_loop.wav")
const CABIN_BGM := "res://assets/audio/cabin_bgm_loop.ogg"
const WEB_PIANO := "res://assets/audio/cabin_bgm_loop.bin"
const AMBIENT_WIND_CHIME := preload("res://assets/audio/ambient_wind_chime.wav")
const WHOOSH_ENTRANCE := preload("res://assets/audio/whoosh_entrance.wav")

# 全域暖色温低通上限：彻底避免高频风噪刺耳，保持丝绒般柔和空灵
const WIND_PLATFORM_CUTOFF := 640.0
const WIND_OPEN_SKY_CUTOFF := 920.0
const WIND_INDOOR_CUTOFF := 240.0
const BGM_INDOOR_CUTOFF := 12000.0
const BGM_PLATFORM_CUTOFF := 4000.0
const BGM_OPEN_SKY_CUTOFF := 2500.0
const SFX_WARM_CUTOFF := 2200.0
const SILENT_DB := -80.0

var fine_detail := false
var door_open := false
var door_mix := 0.0
var detail_mix := 0.0
var music_duck_db := 0.0
var mix_meter := 0.0
var hall: AudioEffectReverb
var wind_pan: AudioEffectPanner
var cab_mix := 0.0
var clock_pan: AudioEffectPanner
var door_pan: AudioEffectPanner
var event_bus := -1
var active := false
var muted := false
var ambience_enabled := true
var bgm_enabled := true

var interior_mix := 0.0
var target_interior := 0.0
var open_sky_mix := 0.0
var viaduct_mix := 0.0
var dusk_blend := 0.0
var night_blend := 0.0

var master_fade := 0.0
var train_rumble_gain := 0.0
var train_pan := 0.0
var event_pulse := 0.0
var gust_clock := 0.0
var micro_event_timer := 26.0

var wind_lowpass: AudioEffectLowPassFilter
var bgm_lowpass: AudioEffectLowPassFilter
var rail_lowpass: AudioEffectLowPassFilter
var rail_panner: AudioEffectPanner
var sfx_lowpass: AudioEffectLowPassFilter

var wind_player: AudioStreamPlayer
var cabin_ambience_player: AudioStreamPlayer
var bgm_player: AudioStreamPlayer
var web_piano: JavaScriptObject
var _mute_revision := 0
var rail_rumble_player: AudioStreamPlayer
var chime_player: AudioStreamPlayer
var departure_player: AudioStreamPlayer
var brake_player: AudioStreamPlayer
var door_player: AudioStreamPlayer
var clock_player: AudioStreamPlayer
var whoosh_player: AudioStreamPlayer
var micro_event_player: AudioStreamPlayer


## 初始化音频总线与母带保护并启动核心环境声层（仅在非无头/非截屏模式下激活）。
func prepare() -> void:
	if wind_player:
		return
	_setup_buses()
	_build_players()
	if web_piano:
		# Decode while the cover is still visible. Playback waits for Enter.
		web_piano.prepare(Marshalls.raw_to_base64(FileAccess.get_file_as_bytes(WEB_PIANO)))


func activate() -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.unlockStationAudio && window.unlockStationAudio()")
	if active:
		return
	if "--capture-dir" in OS.get_cmdline_user_args() or DisplayServer.get_name() == "headless":
		return
	active = true
	master_fade = 0.0 if muted else 1.0
	micro_event_timer = randf_range(24.0, 40.0)
	prepare()
	_start_loops()
	_sync_channel_mutes()
	update_spatial_mix(false, Vector3.ZERO, 0, 0.016)


func _setup_buses() -> void:
	# Master 总线挂载柔和限幅器，保证任何多事件叠加都平滑不削波
	var has_limiter := false
	for i in AudioServer.get_bus_effect_count(0):
		if AudioServer.get_bus_effect(0, i) is AudioEffectLimiter:
			has_limiter = true
			break
	if not has_limiter:
		var limiter := AudioEffectLimiter.new()
		limiter.ceiling_db = -1.5
		limiter.threshold_db = -4.0
		AudioServer.add_bus_effect(0, limiter)

	# 1. 高空丝绒风声总线（严格限制在中低频柔和区）
	var wind_idx := _ensure_bus(BUS_WIND)
	wind_lowpass = _ensure_lowpass(wind_idx, WIND_PLATFORM_CUTOFF, 0.16)

	# 2. 车厢温暖底噪总线
	_ensure_bus(BUS_CABIN)

	# 3. 真人原声钢琴 BGM 总线（随空间与时段微调温润包裹度）
	var bgm_idx := _ensure_bus(BUS_BGM)
	bgm_lowpass = _ensure_lowpass(bgm_idx, BGM_PLATFORM_CUTOFF, 0.15)

	# 4. 列车铁轨专属总线（空间左右声像平移 + 深沉低通）
	var rail_idx := _ensure_bus(BUS_RAIL)
	rail_lowpass = _ensure_lowpass(rail_idx, 680.0, 0.15)
	rail_panner = null
	for i in AudioServer.get_bus_effect_count(rail_idx):
		var eff := AudioServer.get_bus_effect(rail_idx, i)
		if eff is AudioEffectPanner:
			rail_panner = eff
			break
	if rail_panner == null:
		rail_panner = AudioEffectPanner.new()
		rail_panner.pan = 0.0
		AudioServer.add_bus_effect(rail_idx, rail_panner)

	# 5. 事件音效总线（全局暖色温低通保底，杜绝任何突兀尖锐高频）
	event_bus = _ensure_bus(BUS_SFX)
	sfx_lowpass = _ensure_lowpass(event_bus, SFX_WARM_CUTOFF, 0.15)
	for i in AudioServer.get_bus_effect_count(event_bus):
		var effect := AudioServer.get_bus_effect(event_bus, i)
		if effect is AudioEffectReverb:
			hall = effect
	if hall == null:
		hall = AudioEffectReverb.new()
		hall.predelay_msec = 31.0
		hall.predelay_feedback = 0.14
		hall.room_size = 0.62
		hall.damping = 0.72
		hall.hipass = 0.27
		hall.dry = 1.0
		hall.wet = 0.0
		AudioServer.add_bus_effect(event_bus, hall)
	for i in AudioServer.get_bus_effect_count(wind_idx):
		var effect := AudioServer.get_bus_effect(wind_idx, i)
		if effect is AudioEffectPanner:
			wind_pan = effect
	if wind_pan == null:
		wind_pan = AudioEffectPanner.new()
		AudioServer.add_bus_effect(wind_idx, wind_pan)


func _event_pan(bus: StringName) -> AudioEffectPanner:
	var index := _ensure_bus(bus)
	AudioServer.set_bus_send(index, BUS_SFX)
	for slot in AudioServer.get_bus_effect_count(index):
		var existing := AudioServer.get_bus_effect(index, slot)
		if existing is AudioEffectPanner:
			return existing
	var pan := AudioEffectPanner.new()
	AudioServer.add_bus_effect(index, pan)
	return pan


func _ensure_bus(bus_name: StringName) -> int:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx == -1:
		AudioServer.add_bus()
		idx = AudioServer.get_bus_count() - 1
		AudioServer.set_bus_name(idx, bus_name)
		AudioServer.set_bus_send(idx, &"Master")
	return idx


func _ensure_lowpass(bus_idx: int, cutoff: float, resonance: float) -> AudioEffectLowPassFilter:
	for i in AudioServer.get_bus_effect_count(bus_idx):
		var eff := AudioServer.get_bus_effect(bus_idx, i)
		if eff is AudioEffectLowPassFilter:
			return eff
	var lp := AudioEffectLowPassFilter.new()
	lp.cutoff_hz = cutoff
	lp.resonance = resonance
	AudioServer.add_bus_effect(bus_idx, lp)
	return lp


func _make_player(node_name: String, bus_name: StringName, stream: AudioStream = null, initial_db := SILENT_DB) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.name = node_name
	player.bus = bus_name
	# 保留环境音、车门与列车的空间滤波和混响。
	player.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
	player.volume_db = initial_db
	if stream != null:
		player.stream = stream
	add_child(player)
	return player


func _build_players() -> void:
	var wind_stream := WIND_STREAM.duplicate() as AudioStreamOggVorbis
	wind_stream.loop = true
	wind_player = _make_player("WindAmbience", BUS_WIND, wind_stream, -28.0)

	cabin_ambience_player = _make_player("CabinAmbience", BUS_CABIN, CABIN_AMBIENCE, SILENT_DB)

	bgm_player = _make_player("CabinBgm", BUS_BGM)
	if OS.has_feature("web") and FileAccess.file_exists(WEB_PIANO):
		web_piano = JavaScriptBridge.get_interface("liminalPiano")

	rail_rumble_player = _make_player("RailRumble", BUS_RAIL, RAIL_RUMBLE, SILENT_DB)
	chime_player = _make_player("ArrivalChime", BUS_SFX, CHIME_ARRIVAL, -16.5)
	departure_player = _make_player("DepartureChime", BUS_SFX, CHIME_DEPARTURE, -17.0)
	brake_player = _make_player("AirBrake", BUS_SFX, AIR_BRAKE, -17.5)
	clock_pan = _event_pan(&"StationClockTower")
	door_pan = _event_pan(&"StationDoor")
	door_player = _make_player("DoorMotion", &"StationDoor", DOOR_DEPLOY, -18.5)
	clock_player = _make_player("ClockTower", &"StationClockTower", CLOCK_HOUR, -16.5)
	whoosh_player = _make_player("EntranceWhoosh", BUS_SFX, WHOOSH_ENTRANCE, -19.5)
	micro_event_player = _make_player("AmbientMicroEvent", BUS_SFX, AMBIENT_WIND_CHIME, -27.5)


func _start_loops() -> void:
	wind_player.play()
	cabin_ambience_player.play()
	if web_piano:
		web_piano.start()
	else:
		_start_engine_piano()
	rail_rumble_player.play()


func _start_engine_piano() -> void:
	var music: AudioStreamOggVorbis
	if FileAccess.file_exists(WEB_PIANO):
		music = AudioStreamOggVorbis.load_from_buffer(FileAccess.get_file_as_bytes(WEB_PIANO))
	else:
		music = load(CABIN_BGM) as AudioStreamOggVorbis
	if music == null:
		push_error("Unable to decode the station piano")
		return
	music.loop = true
	bgm_player.stream = music
	bgm_player.play()


## 同步天空三时段权重（晴昼 / 暮光 / 蓝调星夜），平滑调节声场温暖度与静谧感。
func set_atmosphere_weights(dusk: float, night: float) -> void:
	dusk_blend = clampf(dusk, 0.0, 1.0)
	night_blend = clampf(night, 0.0, 1.0)


## 每帧依据听者所处空间（月台 / 云海 / 桥拱 / 车厢）、时段与静音开关平滑更新柔和混音。
func update_spatial_mix(walker_walking: bool, walker_pos: Vector3, active_view: int, delta: float) -> void:
	if not active:
		return
	var dt := minf(delta, 0.05)
	gust_clock += dt

	var target_open_sky := 0.0
	var target_viaduct := 0.0
	if walker_walking:
		# 站台在 z <= 3.50，踏梯过渡在 3.50 ~ 4.42，车厢内部在 z >= 4.42
		target_interior = clampf(inverse_lerp(3.50, 4.42, walker_pos.z), 0.0, 1.0)
	else:
		target_interior = 1.0 if active_view in [3, 4] else 0.0
		if active_view == 1:
			target_open_sky = 1.0
		elif active_view == 2:
			target_open_sky = 0.65
			target_viaduct = 1.0

	var mix_alpha := 1.0 - exp(-3.8 * dt)
	interior_mix = lerpf(interior_mix, target_interior, mix_alpha)
	open_sky_mix = lerpf(open_sky_mix, target_open_sky, mix_alpha)
	viaduct_mix = lerpf(viaduct_mix, target_viaduct, mix_alpha)

	detail_mix = lerpf(detail_mix, float(fine_detail), 1.0 - exp(-6.0 * dt))
	door_mix = lerpf(door_mix, float(door_open), 1.0 - exp(-2.4 * dt))
	cab_mix = lerpf(cab_mix, float(active_view == 4 and not walker_walking) * detail_mix, mix_alpha)
	# 开门时让走道带入月台风声。关门后收短厅堂尾音，保留原有钢琴录音的空间。
	var doorway := door_mix * interior_mix * detail_mix * (1. - .68 * cab_mix)
	var enclosure := interior_mix * (1.0 - 0.48 * door_mix * (1. - .68 * cab_mix))
	hall.wet = detail_mix * (lerpf(.145, .038, enclosure) * (1. - open_sky_mix * .84) + .135 * viaduct_mix)
	sfx_lowpass.cutoff_hz = SFX_WARM_CUTOFF + detail_mix * (550.0 - 1020.0 * enclosure - 360. * viaduct_mix - 240. * cab_mix)
	wind_pan.pan = detail_mix * sin(0.117 * gust_clock) * (0.09 + 0.10 * open_sky_mix) * (1.0 - enclosure)
	var target_master := 0.0 if muted else 1.0
	master_fade = lerpf(master_fade, target_master, 1.0 - exp(-6.5 * dt))
	event_pulse = maxf(0.0, event_pulse - dt * 0.45)

	# 极慢速丝绒呼吸起伏（让微风如潮汐般轻柔流动，无突兀风啸）
	var gust_wave := 0.60 * sin(gust_clock * 0.14) + 0.40 * sin(gust_clock * 0.27 + 1.3)
	var gust_gain_mod := 1.0 + 0.12 * gust_wave
	var gust_freq_mod := 1.0 + 0.10 * gust_wave

	# 三时段温润色彩（晴昼舒展清澈 / 暮光暖融松弛 / 星夜深沉私密）
	var time_wind_cutoff_scale := 1.0 - 0.14 * dusk_blend - 0.30 * night_blend
	var time_wind_gain_scale := 1.0 - 0.08 * dusk_blend - 0.20 * night_blend
	var time_bgm_gain_scale := 1.0 + 0.06 * dusk_blend + 0.10 * night_blend
	var time_bgm_cutoff_scale := 1.0 - 0.10 * dusk_blend - 0.22 * night_blend

	# 1. 高空丝绒微风：极克制柔和，绝不产生高频沙沙噪感
	if wind_lowpass:
		var outdoor_cutoff := lerpf(WIND_PLATFORM_CUTOFF, WIND_OPEN_SKY_CUTOFF, open_sky_mix)
		outdoor_cutoff *= time_wind_cutoff_scale * gust_freq_mod
		var log_cutoff := lerpf(log(maxf(outdoor_cutoff, 280.0)), log(WIND_INDOOR_CUTOFF + 180.0 * doorway), interior_mix)
		wind_lowpass.cutoff_hz = clampf(exp(log_cutoff), 200.0, 1050.0)

	var outdoor_wind_gain := lerpf(0.044, 0.064, open_sky_mix) * time_wind_gain_scale * gust_gain_mod
	var wind_gain := (lerpf(outdoor_wind_gain, 0.011 + 0.009 * doorway, interior_mix) if ambience_enabled else 0.0) * master_fade
	wind_player.volume_db = _gain_to_db(wind_gain)

	# 2. 车厢温暖木质底噪：踏入车厢后轻柔包裹
	var cabin_gain := (lerpf(0.0, 0.048, smoothstep(0.14, 0.94, interior_mix)) if ambience_enabled else 0.0) * master_fade
	cabin_ambience_player.volume_db = _gain_to_db(cabin_gain)

	# 3. 真人原声萨蒂钢琴 BGM：作为温柔的氛围主角，车厢内最饱满亲密、月台轻柔飘散
	if bgm_lowpass:
		var outdoor_bgm_cut := lerpf(BGM_PLATFORM_CUTOFF, BGM_OPEN_SKY_CUTOFF, open_sky_mix)
		var target_bgm_cut := lerpf(outdoor_bgm_cut, BGM_INDOOR_CUTOFF, smoothstep(0.1, 0.9, interior_mix))
		bgm_lowpass.cutoff_hz = clampf(target_bgm_cut * time_bgm_cutoff_scale, 1800.0, 12500.0)

	var outdoor_bgm_gain := lerpf(0.145, 0.105, open_sky_mix)
	var bgm_gain := (lerpf(outdoor_bgm_gain, 0.235, smoothstep(0.05, 0.95, interior_mix)) if bgm_enabled else 0.0) * time_bgm_gain_scale * master_fade
	# 由提示音实测峰值驱动让位，短起音、慢恢复。乐曲始终沿原时间线播放。
	var peak := _bus_peak(event_bus)
	var target_duck := detail_mix * maxf(2.9 * smoothstep(-54.0, -23.0, peak), 1.1 * smoothstep(0.01, 0.08, train_rumble_gain))
	var rate := 18.0 if target_duck > music_duck_db else 1.6
	music_duck_db = lerpf(music_duck_db, target_duck, 1.0 - exp(-rate * dt))
	var music_db := maxf(SILENT_DB, _gain_to_db(bgm_gain) - music_duck_db)
	var mix_peak := _bus_peak(0)
	if web_piano:
		var level := db_to_linear(music_db) if bgm_enabled and not muted else 0.0
		var sample_peak := float(web_piano.mix(level, bgm_lowpass.cutoff_hz))
		if sample_peak < 0.0:
			# Ogg decoding can be unavailable on older browsers. Keep one player only.
			web_piano = null
			_start_engine_piano()
		elif sample_peak > 0.0:
			mix_peak = maxf(mix_peak, linear_to_db(sample_peak))
	if not web_piano:
		bgm_player.volume_db = SILENT_DB if muted or not bgm_enabled else music_db
	var meter_target := smoothstep(-61.0, -14.0, mix_peak)
	mix_meter = lerpf(mix_meter, meter_target, 1.0 - exp(-dt * (22.0 if meter_target > mix_meter else 4.0)))

	# 4. 极克制的站台暖音风铃点缀（仅在室外静谧片刻轻拂一缕微光）
	_tick_micro_events(dt)


func _tick_micro_events(dt: float) -> void:
	if muted or not ambience_enabled:
		return
	if interior_mix > 0.55 or event_pulse > 0.35 or train_rumble_gain > 0.03:
		return
	if micro_event_player.playing:
		return

	micro_event_timer -= dt
	if micro_event_timer > 0.0:
		return

	micro_event_player.stream = AMBIENT_WIND_CHIME
	var base_db := lerpf(-27.0, -30.0, open_sky_mix) - 1.5 * night_blend
	micro_event_player.volume_db = base_db - interior_mix * 6.0
	micro_event_player.pitch_scale = randf_range(0.98, 1.02)
	micro_event_player.play()
	event_pulse = maxf(event_pulse, 0.16)
	micro_event_timer = randf_range(28.0, 48.0)


## 联动列车位置、速度与主相机方位，柔和调制深沉铁轨低鸣与左右声像。
func update_train_motion(train_x: float, speed_mps: float, moving: bool, delta: float, camera: Camera3D = null) -> void:
	if not active or not is_instance_valid(rail_rumble_player):
		return
	var dt := minf(delta, 0.05)
	var target_gain := 0.0
	var target_pan := 0.0

	if camera != null and is_instance_valid(camera) and camera.is_inside_tree():
		var ear := camera.global_position
		var right_axis := camera.global_basis.x
		var nearest := 15.70 if ear.x - train_x > 8.07 else .44
		var door_dir := ear.direction_to(Vector3(train_x + nearest, 12.33, 4.3))
		var tower_dir := ear.direction_to(Vector3(18.5, 15.85, 3.85))
		var pan_blend := 1. - exp(-6. * dt)
		clock_pan.pan = lerpf(clock_pan.pan, .47 * detail_mix * right_axis.dot(tower_dir), pan_blend)
		door_pan.pan = lerpf(door_pan.pan, .54 * detail_mix * right_axis.dot(door_dir), pan_blend)

	if moving and not muted and ambience_enabled:
		var proximity := clampf(1.0 - absf(train_x) / 56.0, 0.14, 1.0)
		# A passenger travels with the wheelsets, irrespective of platform distance.
		proximity = lerpf(proximity, 1., detail_mix * interior_mix)
		var speed_factor := clampf(speed_mps / 8.5, 0.0, 1.0)
		var space_scale := lerpf(1.0, 0.68, interior_mix) * lerpf(1.0, 1.18, viaduct_mix)
		target_gain = 0.085 * proximity * pow(speed_factor, 0.78) * space_scale
		rail_rumble_player.pitch_scale = lerpf(0.82, 1.02, speed_factor)

		if interior_mix < 0.85 and camera != null and is_instance_valid(camera) and camera.is_inside_tree():
			var train_world := Vector3(train_x, 12.2, 5.2)
			var to_train := train_world - camera.global_position
			var horiz := Vector3(to_train.x, 0.0, to_train.z)
			if horiz.length_squared() > 0.25:
				var right := camera.global_basis.x
				var right_horiz := Vector3(right.x, 0.0, right.z).normalized()
				var side := right_horiz.dot(horiz.normalized())
				target_pan = clampf(side * 0.58 * (1.0 - interior_mix), -0.58, 0.58)

	train_rumble_gain = lerpf(train_rumble_gain, target_gain, 1.0 - exp(-5.0 * dt))
	train_pan = lerpf(train_pan, target_pan, 1.0 - exp(-4.5 * dt))
	rail_rumble_player.volume_db = _gain_to_db(train_rumble_gain * master_fade)

	if rail_panner:
		rail_panner.pan = train_pan
	if rail_lowpass:
		var rail_cut := lerpf(620.0, 320.0, interior_mix) + 95. * cab_mix
		rail_lowpass.cutoff_hz = lerpf(rail_cut, 520.0, viaduct_mix * 0.5)


## 播放入站穿云过场的柔和暖云轻风。
func play_entrance_whoosh() -> void:
	if not active or muted or not ambience_enabled:
		return
	whoosh_player.volume_db = -19.5
	whoosh_player.pitch_scale = 1.0
	whoosh_player.play()
	event_pulse = maxf(event_pulse, 0.55)


## 播放温润毛毡钟琴进站提示。
func play_arrival_chime() -> void:
	if not active or muted:
		return
	chime_player.volume_db = lerpf(-16.5, -20.5, interior_mix) - open_sky_mix * 2.5
	chime_player.play()
	event_pulse = maxf(event_pulse, 0.72)


## 播放柔和发车二音与遥远云端暖笛。
func play_departure_chime() -> void:
	if not active or muted:
		return
	departure_player.volume_db = lerpf(-17.0, -20.5, interior_mix) - open_sky_mix * 2.0
	departure_player.pitch_scale = randf_range(0.99, 1.01)
	departure_player.play()
	event_pulse = maxf(event_pulse, 0.68)


## 播放柔和克制的气刹泄压叹息。
func play_air_brake() -> void:
	if not active or muted or not ambience_enabled:
		return
	brake_player.volume_db = lerpf(-17.5, -21.5, interior_mix) - open_sky_mix * 2.8
	brake_player.pitch_scale = randf_range(0.98, 1.02)
	brake_player.play()
	event_pulse = maxf(event_pulse, 0.58)


## 播放温润阻尼开关门与折梯展开/收起音效。
func play_door_motion(opening: bool) -> void:
	if not active or muted:
		return
	door_player.stream = DOOR_DEPLOY if opening else DOOR_RETRACT
	door_player.volume_db = lerpf(-18.5, -21.0, interior_mix) - open_sky_mix * 3.0
	door_player.pitch_scale = randf_range(0.99, 1.01)
	door_player.play()
	event_pulse = maxf(event_pulse, 0.50)


## 联动车站大挂钟播放浑厚悠远的远方高山钟塔鸣响。
func play_clock_chime(is_half: bool) -> void:
	if not active or muted:
		return
	clock_player.stream = CLOCK_HALF if is_half else CLOCK_HOUR
	clock_player.volume_db = lerpf(-16.5, -21.0, interior_mix) + open_sky_mix * 0.8
	clock_player.play()
	event_pulse = maxf(event_pulse, 0.76)


func toggle_mute() -> bool:
	muted = not muted
	_sync_channel_mutes()
	if not muted and OS.has_feature("web"):
		JavaScriptBridge.eval("window.unlockStationAudio && window.unlockStationAudio()")
	return muted


func toggle_ambience() -> bool:
	ambience_enabled = not ambience_enabled
	if ambience_enabled and muted:
		muted = false
	_sync_channel_mutes()
	if ambience_enabled and OS.has_feature("web"):
		JavaScriptBridge.eval("window.unlockStationAudio && window.unlockStationAudio()")
	return ambience_enabled


func toggle_bgm() -> bool:
	bgm_enabled = not bgm_enabled
	if bgm_enabled and muted:
		muted = false
	_sync_channel_mutes()
	if bgm_enabled and OS.has_feature("web"):
		JavaScriptBridge.eval("window.unlockStationAudio && window.unlockStationAudio()")
	return bgm_enabled


static func _bus_peak(index: int) -> float:
	return maxf(AudioServer.get_bus_peak_volume_left_db(index, 0), AudioServer.get_bus_peak_volume_right_db(index, 0))


func _sync_channel_mutes() -> void:
	if not active:
		return
	# 只控制本场景的五条总线。静音也能截住正在响的钟声与混响，不重启循环。
	for bus in [BUS_WIND, BUS_CABIN, BUS_RAIL, BUS_SFX]:
		AudioServer.set_bus_mute(AudioServer.get_bus_index(bus), muted or (bus != BUS_SFX and not ambience_enabled))
	_mute_revision += 1
	if muted or not bgm_enabled:
		# Let the player ramp down for two mix buffers before muting the bus.
		bgm_player.volume_db = SILENT_DB
		if web_piano:
			web_piano.mix(0.0, bgm_lowpass.cutoff_hz)
		_mute_piano_after_ramp(_mute_revision)
	else:
		AudioServer.set_bus_mute(AudioServer.get_bus_index(BUS_BGM), false)
	if muted or not ambience_enabled:
		for player in [brake_player, whoosh_player, micro_event_player]:
			player.stop()
	if muted:
		for player in [chime_player, departure_player, door_player, clock_player]:
			player.stop()


func _mute_piano_after_ramp(revision: int) -> void:
	await get_tree().create_timer(0.08).timeout
	if revision == _mute_revision and (muted or not bgm_enabled):
		AudioServer.set_bus_mute(AudioServer.get_bus_index(BUS_BGM), true)


## 为 HUD 动态声波柱提供平滑的音频活跃度（0.0 ~ 1.0）。
func get_visualizer_level() -> float:
	if not active or muted or (not ambience_enabled and not bgm_enabled):
		return 0.0
	if fine_detail:
		return mix_meter
	var base_level := 0.0
	if ambience_enabled:
		base_level += lerpf(0.32, 0.24, interior_mix) + open_sky_mix * 0.06
	if bgm_enabled:
		base_level += lerpf(0.28, 0.50, interior_mix)
	base_level += clampf(train_rumble_gain * 1.8, 0.0, 0.28)
	base_level += event_pulse * 0.26
	return clampf(base_level * master_fade, 0.0, 1.0)


func _exit_tree() -> void:
	stop_all()


func stop_all() -> void:
	if web_piano:
		web_piano.stop()
		web_piano = null
	for child in get_children():
		if child is AudioStreamPlayer:
			child.stop()


static func _gain_to_db(gain: float) -> float:
	if gain <= 0.00015:
		return SILENT_DB
	return linear_to_db(gain)

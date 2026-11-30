extends Node

## 天空车站声音叙事与空间声景管理器。
## 负责音频总线路由、站台/车厢空间低通滤波与混音过渡、列车/车门/报时事件音效。

const BUS_WIND := &"StationWind"
const BUS_CABIN := &"StationCabin"
const BUS_BGM := &"StationBgm"
const BUS_SFX := &"StationSfx"

const WIND_STREAM := preload("res://assets/reference/station-wind.mp3")
const CHIME_ARRIVAL := preload("res://assets/audio/chime_arrival.wav")
const RAIL_RUMBLE := preload("res://assets/audio/rail_rumble_loop.wav")
const AIR_BRAKE := preload("res://assets/audio/air_brake.wav")
const DOOR_DEPLOY := preload("res://assets/audio/door_deploy.wav")
const DOOR_RETRACT := preload("res://assets/audio/door_retract.wav")
const CLOCK_HOUR := preload("res://assets/audio/clock_chime_hour.wav")
const CLOCK_HALF := preload("res://assets/audio/clock_chime_half.wav")
const CABIN_AMBIENCE := preload("res://assets/audio/cabin_ambience_loop.wav")
const CABIN_BGM := preload("res://assets/audio/cabin_bgm_loop.wav")

# 户外风声默认滤去刺耳高频风噪，保持柔和空灵；进入车厢后进一步低通模拟隔窗微风
const WIND_OUTDOOR_CUTOFF := 2300.0
const WIND_INDOOR_CUTOFF := 420.0
const SILENT_DB := -80.0

var active := false
var muted := false
var ambience_enabled := true
var bgm_enabled := true

var interior_mix := 0.0
var target_interior := 0.0
var master_fade := 0.0
var train_rumble_gain := 0.0
var event_pulse := 0.0

var wind_lowpass: AudioEffectLowPassFilter
var wind_player: AudioStreamPlayer
var cabin_ambience_player: AudioStreamPlayer
var bgm_player: AudioStreamPlayer
var rail_rumble_player: AudioStreamPlayer
var chime_player: AudioStreamPlayer
var brake_player: AudioStreamPlayer
var door_player: AudioStreamPlayer
var clock_player: AudioStreamPlayer


## 初始化音频总线并启动核心环境声层（仅在非无头/非截屏模式下激活）。
func activate() -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.unlockStationAudio && window.unlockStationAudio()")
	if active:
		return
	if "--capture-dir" in OS.get_cmdline_user_args() or DisplayServer.get_name() == "headless":
		return
	active = true
	master_fade = 0.0 if muted else 1.0
	_setup_buses()
	_build_players()
	_start_loops()
	update_spatial_mix(false, Vector3.ZERO, 0, 0.016)


func _setup_buses() -> void:
	var wind_idx := _ensure_bus(BUS_WIND)
	wind_lowpass = null
	for i in AudioServer.get_bus_effect_count(wind_idx):
		var eff := AudioServer.get_bus_effect(wind_idx, i)
		if eff is AudioEffectLowPassFilter:
			wind_lowpass = eff
			break
	if wind_lowpass == null:
		wind_lowpass = AudioEffectLowPassFilter.new()
		wind_lowpass.cutoff_hz = WIND_OUTDOOR_CUTOFF
		wind_lowpass.resonance = 0.25
		AudioServer.add_bus_effect(wind_idx, wind_lowpass)

	_ensure_bus(BUS_CABIN)
	_ensure_bus(BUS_BGM)
	_ensure_bus(BUS_SFX)


func _ensure_bus(bus_name: StringName) -> int:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx == -1:
		AudioServer.add_bus()
		idx = AudioServer.get_bus_count() - 1
		AudioServer.set_bus_name(idx, bus_name)
		AudioServer.set_bus_send(idx, &"Master")
	return idx


func _make_player(node_name: String, bus_name: StringName, stream: AudioStream = null, initial_db := SILENT_DB) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.name = node_name
	player.bus = bus_name
	# 强制使用 Stream 播放管线，确保 Web AudioWorklet 完整支持 AudioEffectLowPassFilter 与 QOA 循环混音
	player.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
	player.volume_db = initial_db
	if stream != null:
		player.stream = stream
	add_child(player)
	return player


func _build_players() -> void:
	var wind_stream := WIND_STREAM.duplicate() as AudioStreamMP3
	wind_stream.loop = true
	wind_player = _make_player("WindAmbience", BUS_WIND, wind_stream, -26.0)
	cabin_ambience_player = _make_player("CabinAmbience", BUS_CABIN, CABIN_AMBIENCE, SILENT_DB)
	bgm_player = _make_player("CabinBgm", BUS_BGM, CABIN_BGM, -23.5)
	rail_rumble_player = _make_player("RailRumble", BUS_SFX, RAIL_RUMBLE, SILENT_DB)
	chime_player = _make_player("ArrivalChime", BUS_SFX, CHIME_ARRIVAL, -13.0)
	brake_player = _make_player("AirBrake", BUS_SFX, AIR_BRAKE, -9.5)
	door_player = _make_player("DoorMotion", BUS_SFX, DOOR_DEPLOY, -15.5)
	clock_player = _make_player("ClockTower", BUS_SFX, CLOCK_HOUR, -14.5)


func _start_loops() -> void:
	wind_player.play()
	cabin_ambience_player.play()
	bgm_player.play()
	rail_rumble_player.play()


## 每帧依据听者所处空间（站台 / 踏梯 / 车厢）与静音开关平滑更新声场混音。
func update_spatial_mix(walker_walking: bool, walker_pos: Vector3, active_view: int, delta: float) -> void:
	if not active:
		return
	var dt := minf(delta, 0.05)

	if walker_walking:
		# 站台在 z <= 3.50，踏梯过渡在 3.50 ~ 4.42，车厢内部在 z >= 4.42
		target_interior = clampf(inverse_lerp(3.50, 4.42, walker_pos.z), 0.0, 1.0)
	else:
		target_interior = 1.0 if active_view == 3 else 0.0

	var mix_alpha := 1.0 - exp(-4.8 * dt)
	interior_mix = lerpf(interior_mix, target_interior, mix_alpha)

	var target_master := 0.0 if muted else 1.0
	master_fade = lerpf(master_fade, target_master, 1.0 - exp(-7.5 * dt))
	event_pulse = maxf(0.0, event_pulse - dt * 0.55)

	# 1. 高空风声：克制轻柔不嘈杂，进入车厢后低通至 420Hz 并进一步压低
	if wind_lowpass:
		var log_cutoff := lerpf(log(WIND_OUTDOOR_CUTOFF), log(WIND_INDOOR_CUTOFF), interior_mix)
		wind_lowpass.cutoff_hz = exp(log_cutoff)
	var wind_gain := (lerpf(0.056, 0.016, interior_mix) if ambience_enabled else 0.0) * master_fade
	wind_player.volume_db = _gain_to_db(wind_gain)

	# 2. 车厢温暖底噪：仅在踏入车厢或切入车厢机位后轻柔浮现
	var cabin_gain := (lerpf(0.0, 0.064, smoothstep(0.15, 0.95, interior_mix)) if ambience_enabled else 0.0) * master_fade
	cabin_ambience_player.volume_db = _gain_to_db(cabin_gain)

	# 3. 梦境钢琴 / 八音盒氛围音乐：站台轻盈飘散，步入车厢后温和浮现
	var bgm_gain := (lerpf(0.068, 0.148, smoothstep(0.05, 0.95, interior_mix)) if bgm_enabled else 0.0) * master_fade
	bgm_player.volume_db = _gain_to_db(bgm_gain)


## 联动列车位置与速度，实时调制由远及近的铁轨低鸣音量与音高。
func update_train_motion(train_x: float, speed_mps: float, moving: bool, delta: float) -> void:
	if not active or not is_instance_valid(rail_rumble_player):
		return
	var dt := minf(delta, 0.05)
	var target_gain := 0.0
	if moving and not muted and ambience_enabled:
		var proximity := clampf(1.0 - absf(train_x) / 54.0, 0.14, 1.0)
		var speed_factor := clampf(speed_mps / 8.5, 0.0, 1.0)
		var space_scale := lerpf(1.0, 0.78, interior_mix)
		target_gain = 0.135 * proximity * pow(speed_factor, 0.75) * space_scale
		rail_rumble_player.pitch_scale = lerpf(0.76, 1.06, speed_factor)
	train_rumble_gain = lerpf(train_rumble_gain, target_gain, 1.0 - exp(-6.5 * dt))
	rail_rumble_player.volume_db = _gain_to_db(train_rumble_gain * master_fade)


## 播放列车进站前的三音阶站台钟琴。
func play_arrival_chime() -> void:
	if not active or muted:
		return
	chime_player.volume_db = lerpf(-13.0, -17.5, interior_mix)
	chime_player.play()
	event_pulse = maxf(event_pulse, 0.85)


## 播放列车停稳时的气刹泄压声。
func play_air_brake() -> void:
	if not active or muted or not ambience_enabled:
		return
	brake_player.volume_db = lerpf(-9.5, -14.0, interior_mix)
	brake_player.pitch_scale = randf_range(0.97, 1.03)
	brake_player.play()
	event_pulse = maxf(event_pulse, 0.78)


## 播放贴合机械动画节奏的开关门与折梯展开/收起音效。
func play_door_motion(opening: bool) -> void:
	if not active or muted:
		return
	door_player.stream = DOOR_DEPLOY if opening else DOOR_RETRACT
	door_player.volume_db = lerpf(-15.5, -18.5, interior_mix)
	door_player.pitch_scale = 1.0
	door_player.play()
	event_pulse = maxf(event_pulse, 0.65)


## 联动车站大挂钟播放整点或半点的远方钟塔鸣响。
func play_clock_chime(is_half: bool) -> void:
	if not active or muted:
		return
	clock_player.stream = CLOCK_HALF if is_half else CLOCK_HOUR
	clock_player.volume_db = lerpf(-14.5, -19.5, interior_mix)
	clock_player.play()
	event_pulse = maxf(event_pulse, 0.90)


func toggle_mute() -> bool:
	muted = not muted
	if not muted and OS.has_feature("web"):
		JavaScriptBridge.eval("window.unlockStationAudio && window.unlockStationAudio()")
	return muted


func toggle_ambience() -> bool:
	ambience_enabled = not ambience_enabled
	if ambience_enabled and muted:
		muted = false
	if ambience_enabled and OS.has_feature("web"):
		JavaScriptBridge.eval("window.unlockStationAudio && window.unlockStationAudio()")
	return ambience_enabled


func toggle_bgm() -> bool:
	bgm_enabled = not bgm_enabled
	if bgm_enabled and muted:
		muted = false
	if bgm_enabled and OS.has_feature("web"):
		JavaScriptBridge.eval("window.unlockStationAudio && window.unlockStationAudio()")
	return bgm_enabled


## 为 HUD 动态声波柱提供平滑的音频活跃度（0.0 ~ 1.0）。
func get_visualizer_level() -> float:
	if not active or muted or (not ambience_enabled and not bgm_enabled):
		return 0.0
	var base_level := 0.0
	if ambience_enabled:
		base_level += lerpf(0.38, 0.30, interior_mix)
	if bgm_enabled:
		base_level += lerpf(0.18, 0.44, interior_mix)
	base_level += clampf(train_rumble_gain * 1.4, 0.0, 0.35)
	base_level += event_pulse * 0.32
	return clampf(base_level * master_fade, 0.0, 1.0)


func stop_all() -> void:
	for child in get_children():
		if child is AudioStreamPlayer:
			child.stop()


static func _gain_to_db(gain: float) -> float:
	if gain <= 0.00015:
		return SILENT_DB
	return linear_to_db(gain)

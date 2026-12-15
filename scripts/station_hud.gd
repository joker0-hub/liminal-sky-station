extends CanvasLayer

## 天空车站轻盈鎏金电影风 HUD：负责顶部身份徽章、底部悬浮控制台、提示胶囊与进站转场幕布。

signal enter_requested
signal shot_requested(index: int)
signal walk_requested
signal door_requested
signal purchase_requested
signal train_requested
signal mute_requested
signal ambience_requested
signal bgm_requested
signal time_mode_requested(mode: int)


## 极简四柱动态声波绘制控件，致敬设定图右下角 SOUND ON / OFF 风格。
class SoundWaveIcon extends Control:
	const BAR_COUNT := 4
	const PHASE_OFFSETS := [0.0, 1.35, 2.7, 0.85]
	const SPEED_SCALES := [3.6, 5.1, 4.3, 3.9]
	const WEIGHTS := [0.68, 1.0, 0.84, 0.62]

	var level := 0.0
	var active_sound := true
	var bar_color := Color("#ffe5be")
	var muted_color := Color("#e9dfd066")
	var phase := 0.0
	var smoothed_level := 0.0

	func _init() -> void:
		custom_minimum_size = Vector2(18, 14)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(delta: float) -> void:
		if not is_visible_in_tree():
			return
		var dt := minf(delta, 0.05)
		phase += dt
		var target := level if active_sound else 0.0
		smoothed_level = lerpf(smoothed_level, target, 1.0 - exp(-10.0 * dt))
		queue_redraw()

	func _draw() -> void:
		var bar_w := 2.0
		var gap := 2.5
		var total_w := BAR_COUNT * bar_w + (BAR_COUNT - 1) * gap
		var start_x := (size.x - total_w) * 0.5
		var mid_y := size.y * 0.5
		var max_h := size.y - 2.0
		var col := bar_color if active_sound else muted_color
		for i in BAR_COUNT:
			var wave := 0.5 + 0.5 * sin(phase * SPEED_SCALES[i] + PHASE_OFFSETS[i])
			var ratio := lerpf(0.18, 0.28 + 0.72 * wave * WEIGHTS[i], smoothed_level)
			if not active_sound:
				ratio = 0.16
			var h := maxf(2.2, max_h * ratio)
			var rect := Rect2(start_x + i * (bar_w + gap), mid_y - h * 0.5, bar_w, h)
			draw_rect(rect, col, true)

const INK := Color("#fff6ea")
const GOLD := Color("#f0cb98")
const GOLD_BRIGHT := Color("#ffe5be")
const MUTED := Color("#e9dfd0c4")
const NAVY := Color("#122133")
const PANEL_BG := Color("#0b1727b8")
const PANEL_BG_SOFT := Color("#0b172782")
const PANEL_EDGE := Color("#e4c08c48")
const SELECTED_BG := Color("#f0cb9830")
const SELECTED_EDGE := Color("#f2cd9ecc")
const HOVER_BG := Color("#1e344db8")
const COMPASS := preload("res://assets/reference/compass.png")
const OPENING_LETTERING := preload("res://assets/fonts/liminal-opening-serif.ttf")
const INTERFACE_REGULAR := preload("res://assets/fonts/liminal-sans.otf")
const INTERFACE_BOLD := preload("res://assets/fonts/liminal-sans-bold.otf")
const VIEW_LABELS := ["月台", "云海", "桥拱", "车厢", "操控室"]
const VIEW_NAMES := ["PlatformView", "CloudView", "ViaductView", "CarriageView", "CabView"]
const TIME_LABELS := ["晴昼", "暮光", "星夜"]
const TIME_NAMES := ["DayTime", "DuskTime", "NightTime"]

var sans: Font
var bold: Font
var opening: Control
var interface_root: Control
var chrome: Control
var fade_curtain: ColorRect
var dream_veil: ColorRect
var letterbox_top: ColorRect
var letterbox_bottom: ColorRect
var cinematic_title: Label
var mode_label: Label
var clock_label: Label
var hint: Label
var toast: Label
var notice_panel: PanelContainer
var walk_button: Button
var reset_button: Button
var door_button: Button
var train_button: Button
var purchase_button: Button
var sound_dock: PanelContainer
var mute_button: Button
var sound_label: Label
var sound_wave: SoundWaveIcon
var ambience_button: Button
var bgm_button: Button
var toggle_button: Button
var shot_buttons: Array[Button] = []
var time_buttons: Array[Button] = []
var active_time_mode := 0
var interface_hidden := false
var muted := false
var ambience_enabled := true
var bgm_enabled := true
var doors_open := false
var active_index := 0
var notice_tween: Tween
var cinematic_tween: Tween


func _ready() -> void:
	_set_fonts()
	opening = _full_layer(self)
	interface_root = _full_layer(self)
	if not OS.has_feature("web"):
		_build_opening()
	_build_interface()
	_build_cinematic_overlay()
	_build_fade_curtain()
	interface_root.hide()


func _set_fonts() -> void:
	sans = INTERFACE_REGULAR.duplicate()
	sans.fallbacks = [preload("res://assets/fonts/booking.otf")]
	bold = INTERFACE_BOLD


func _build_cinematic_overlay() -> void:
	# 梦幻暖金光纱层（入站穿越云海时柔和呼吸）
	dream_veil = ColorRect.new()
	dream_veil.name = "DreamVeil"
	dream_veil.color = Color("#ffdfb5")
	dream_veil.modulate.a = 0.0
	dream_veil.visible = false
	dream_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dream_veil)
	dream_veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	# 电影宽银幕上下黑边
	letterbox_top = ColorRect.new()
	letterbox_top.name = "LetterboxTop"
	letterbox_top.color = Color("#060e1ae6")
	letterbox_top.visible = false
	letterbox_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(letterbox_top)
	letterbox_top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	letterbox_top.offset_top = -52
	letterbox_top.offset_bottom = 0

	letterbox_bottom = ColorRect.new()
	letterbox_bottom.name = "LetterboxBottom"
	letterbox_bottom.color = Color("#060e1ae6")
	letterbox_bottom.visible = false
	letterbox_bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(letterbox_bottom)
	letterbox_bottom.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	letterbox_bottom.offset_top = 0
	letterbox_bottom.offset_bottom = 52

	# 入站过渡期中央极简铭文
	cinematic_title = _label("L I M I N A L   S K Y   S T A T I O N   ·   P L A T F O R M   0 1", 13, GOLD_BRIGHT, bold, true)
	cinematic_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cinematic_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cinematic_title.modulate.a = 0.0
	cinematic_title.visible = false
	add_child(cinematic_title)
	cinematic_title.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	cinematic_title.offset_top = -94
	cinematic_title.offset_bottom = -56


## 开启入站梦幻过场覆盖层（宽银幕黑边 + 暖金梦境轻纱 + 极简铭文）。
func begin_entrance_cinematic() -> void:
	if cinematic_tween and cinematic_tween.is_valid():
		cinematic_tween.kill()
	opening.visible = false
	interface_root.visible = false
	letterbox_top.visible = true
	letterbox_bottom.visible = true
	letterbox_top.offset_top = -52
	letterbox_top.offset_bottom = 0
	letterbox_bottom.offset_top = 0
	letterbox_bottom.offset_bottom = 52
	dream_veil.visible = true
	dream_veil.modulate.a = 0.0
	cinematic_title.visible = true
	cinematic_title.modulate.a = 0.0

	cinematic_tween = create_tween().set_parallel(true)
	cinematic_tween.tween_property(letterbox_top, "offset_top", 0.0, 0.72).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	cinematic_tween.tween_property(letterbox_top, "offset_bottom", 44.0, 0.72).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	cinematic_tween.tween_property(letterbox_bottom, "offset_top", -44.0, 0.72).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	cinematic_tween.tween_property(letterbox_bottom, "offset_bottom", 0.0, 0.72).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	cinematic_tween.tween_property(cinematic_title, "modulate:a", 0.88, 0.95).set_delay(0.35).set_ease(Tween.EASE_OUT)


## 在过场动画中实时更新暖金梦境轻纱透明度（0.0 ~ 1.0）。
func set_dream_veil_alpha(alpha: float) -> void:
	if dream_veil:
		dream_veil.visible = alpha > 0.002
		dream_veil.modulate.a = clampf(alpha, 0.0, 0.35)


## 结束入站梦幻过场：收起电影黑边与光纱，柔和淡入常规控制界面。
func finish_entrance_cinematic(instant := false) -> void:
	if cinematic_tween and cinematic_tween.is_valid():
		cinematic_tween.kill()
	if instant:
		letterbox_top.visible = false
		letterbox_bottom.visible = false
		dream_veil.visible = false
		dream_veil.modulate.a = 0.0
		cinematic_title.visible = false
		interface_root.visible = true
		interface_root.modulate.a = 1.0
		return
	interface_root.visible = true
	interface_root.modulate.a = 0.0
	cinematic_tween = create_tween().set_parallel(true)
	cinematic_tween.tween_property(letterbox_top, "offset_top", -52.0, 0.68).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	cinematic_tween.tween_property(letterbox_top, "offset_bottom", 0.0, 0.68).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	cinematic_tween.tween_property(letterbox_bottom, "offset_top", 0.0, 0.68).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	cinematic_tween.tween_property(letterbox_bottom, "offset_bottom", 52.0, 0.68).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	cinematic_tween.tween_property(dream_veil, "modulate:a", 0.0, 0.55).set_ease(Tween.EASE_OUT)
	cinematic_tween.tween_property(cinematic_title, "modulate:a", 0.0, 0.45).set_ease(Tween.EASE_OUT)
	cinematic_tween.tween_property(interface_root, "modulate:a", 1.0, 0.72).set_delay(0.18).set_ease(Tween.EASE_OUT)
	cinematic_tween.chain().tween_callback(func():
		letterbox_top.visible = false
		letterbox_bottom.visible = false
		dream_veil.visible = false
		cinematic_title.visible = false
	)


func _build_fade_curtain() -> void:
	fade_curtain = ColorRect.new()
	fade_curtain.name = "TransitionCurtain"
	fade_curtain.color = Color("#091322")
	fade_curtain.modulate.a = 0.0
	fade_curtain.visible = false
	fade_curtain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(fade_curtain)
	fade_curtain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


## 播放柔和的进站淡入幕布，衔接开场封面与月台实时画面。
func play_fade_in(duration := 0.85) -> void:
	fade_curtain.visible = true
	fade_curtain.modulate.a = 0.78
	var tween := create_tween()
	tween.tween_property(fade_curtain, "modulate:a", 0.0, duration).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_callback(func(): fade_curtain.visible = false)


func _build_opening() -> void:
	# 桌面端开场柔和暮蓝渐变暗角，抑制云海过曝并突出左下主标题
	var scrim_tex := GradientTexture2D.new()
	scrim_tex.width = 64
	scrim_tex.height = 64
	scrim_tex.fill = GradientTexture2D.FILL_LINEAR
	scrim_tex.fill_from = Vector2(0.5, 0.0)
	scrim_tex.fill_to = Vector2(0.5, 1.0)
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.22, 0.68, 1.0])
	grad.colors = PackedColorArray([
		Color(0.035, 0.078, 0.149, 0.16),
		Color(0.035, 0.078, 0.149, 0.0),
		Color(0.035, 0.078, 0.149, 0.0),
		Color(0.035, 0.078, 0.149, 0.36),
	])
	scrim_tex.gradient = grad
	var scrim := TextureRect.new()
	scrim.name = "OpeningScrim"
	scrim.texture = scrim_tex
	scrim.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	scrim.stretch_mode = TextureRect.STRETCH_SCALE
	scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	opening.add_child(scrim)
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var copy := VBoxContainer.new()
	copy.mouse_filter = Control.MOUSE_FILTER_IGNORE
	copy.grow_vertical = Control.GROW_DIRECTION_BEGIN
	copy.add_theme_constant_override("separation", 11)
	opening.add_child(copy)
	copy.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	copy.offset_left = 88
	copy.offset_right = 460
	copy.offset_top = -246
	copy.offset_bottom = -82
	var brand := HBoxContainer.new()
	brand.mouse_filter = Control.MOUSE_FILTER_IGNORE
	brand.add_theme_constant_override("separation", 8)
	copy.add_child(brand)
	brand.add_child(_emblem(22))
	var caption := _label("L I M I N A L   S K Y   S T A T I O N", 12, GOLD, OPENING_LETTERING, true)
	caption.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	brand.add_child(caption)
	copy.add_child(_label("天空车站", 62, INK, OPENING_LETTERING, true))
	var enter := _button("进入车站  ↗", 14)
	enter.name = "EnterStation"
	enter.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	enter.custom_minimum_size = Vector2(142, 42)
	enter.focus_mode = Control.FOCUS_ALL
	enter.add_theme_font_override("font", OPENING_LETTERING)
	_style_pill_button(enter, true)
	var focus := _panel(Color.TRANSPARENT, Color("#fff0cc"), 21)
	focus.draw_center = false
	focus.set_expand_margin_all(3.0)
	enter.add_theme_stylebox_override("focus", focus)
	enter.pressed.connect(func(): enter_requested.emit())
	copy.add_child(enter)
	enter.grab_focus()


func _build_interface() -> void:
	var typography := Theme.new()
	typography.default_font = sans
	typography.default_font_size = 14
	interface_root.theme = typography
	chrome = _full_layer(interface_root)

	# 左上角轻盈身份与实时车站时钟徽章
	var identity := PanelContainer.new()
	identity.mouse_filter = Control.MOUSE_FILTER_IGNORE
	identity.position = Vector2(24, 20)
	identity.add_theme_stylebox_override("panel", _panel(PANEL_BG, PANEL_EDGE, 18, Vector2(14, 6)))
	chrome.add_child(identity)
	var header := HBoxContainer.new()
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_theme_constant_override("separation", 9)
	identity.add_child(header)
	header.add_child(_emblem(20))
	header.add_child(_label("L I M I N A L", 13, INK, bold))
	header.add_child(_divider(13))
	mode_label = _label("月台", 13, GOLD, bold)
	header.add_child(mode_label)
	header.add_child(_divider(13))
	clock_label = _label("--:--", 13, MUTED, sans)
	header.add_child(clock_label)

	# 底部居中悬浮控制台与提示区
	var footer := VBoxContainer.new()
	footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	footer.alignment = BoxContainer.ALIGNMENT_END
	footer.grow_vertical = Control.GROW_DIRECTION_BEGIN
	footer.add_theme_constant_override("separation", 8)
	chrome.add_child(footer)
	footer.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	footer.offset_top = -138
	footer.offset_bottom = -18

	notice_panel = PanelContainer.new()
	notice_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	notice_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	notice_panel.add_theme_stylebox_override("panel", _panel(PANEL_BG, SELECTED_EDGE, 16, Vector2(16, 6)))
	footer.add_child(notice_panel)
	notice_panel.hide()
	toast = _label("", 13, GOLD_BRIGHT, bold)
	toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	notice_panel.add_child(toast)

	var dock := PanelContainer.new()
	dock.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	dock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dock.add_theme_stylebox_override("panel", _panel(PANEL_BG, PANEL_EDGE, 22, Vector2(8, 5)))
	footer.add_child(dock)

	var bar := HBoxContainer.new()
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_theme_constant_override("separation", 4)
	dock.add_child(bar)

	for index in VIEW_LABELS.size():
		var button := _button(VIEW_LABELS[index], 13)
		button.name = VIEW_NAMES[index]
		button.pressed.connect(func(): shot_requested.emit(index))
		bar.add_child(button)
		shot_buttons.append(button)

	bar.add_child(_divider(16))

	walk_button = _button("步行", 13)
	walk_button.tooltip_text = "进入第一人称漫步（Tab）"
	walk_button.pressed.connect(func(): walk_requested.emit())
	bar.add_child(walk_button)

	reset_button = _button("复位", 13)
	reset_button.tooltip_text = "回到起始机位（Home）"
	reset_button.pressed.connect(func(): shot_requested.emit(active_index))
	bar.add_child(reset_button)

	door_button = _button("开门", 13)
	door_button.tooltip_text = "开关站台侧车门与登车踏梯（E）"
	door_button.pressed.connect(func(): door_requested.emit())
	bar.add_child(door_button)

	train_button = _button("进站", 13)
	train_button.tooltip_text = "重播列车从西侧驶入月台（T）"
	train_button.pressed.connect(func(): train_requested.emit())
	bar.add_child(train_button)

	purchase_button = _button("购票", 13)
	purchase_button.name = "BookTicket"
	purchase_button.add_theme_font_override("font",preload("res://assets/fonts/booking.otf"))
	purchase_button.tooltip_text = "东端售票处  ·  F"
	purchase_button.pressed.connect(func(): purchase_requested.emit())
	_style_pill_button(purchase_button,true,true)
	bar.add_child(purchase_button)

	bar.add_child(_divider(16))

	for mode_idx in TIME_LABELS.size():
		var t_btn := _button(TIME_LABELS[mode_idx], 13)
		t_btn.name = TIME_NAMES[mode_idx]
		t_btn.custom_minimum_size = Vector2(54, 30)
		t_btn.tooltip_text = "切换天空时刻：%s（N 循环切换）" % TIME_LABELS[mode_idx]
		t_btn.pressed.connect(func(): time_mode_requested.emit(mode_idx))
		bar.add_child(t_btn)
		time_buttons.append(t_btn)
	set_time_mode(0)

	hint = _label("", 12, MUTED, sans, true)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	footer.add_child(hint)

	# 右上角轻盈操作栏（动态声波声音控制组与界面显隐）
	var top_actions := HBoxContainer.new()
	top_actions.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_actions.alignment = BoxContainer.ALIGNMENT_END
	top_actions.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	top_actions.add_theme_constant_override("separation", 8)
	interface_root.add_child(top_actions)
	top_actions.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	top_actions.offset_left = -396
	top_actions.offset_right = -24
	top_actions.offset_top = 20
	top_actions.offset_bottom = 56

	sound_dock = PanelContainer.new()
	sound_dock.name = "SoundControlDock"
	sound_dock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sound_dock.add_theme_stylebox_override("panel", _panel(PANEL_BG, PANEL_EDGE, 18, Vector2(6, 3)))
	top_actions.add_child(sound_dock)

	var sound_row := HBoxContainer.new()
	sound_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sound_row.alignment = BoxContainer.ALIGNMENT_CENTER
	sound_row.add_theme_constant_override("separation", 4)
	sound_dock.add_child(sound_row)

	mute_button = Button.new()
	mute_button.name = "ToggleSound"
	mute_button.focus_mode = Control.FOCUS_NONE
	mute_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	mute_button.custom_minimum_size = Vector2(114, 28)
	mute_button.tooltip_text = "一键静音或开启车站声景（M）"
	mute_button.pressed.connect(func(): mute_requested.emit())
	sound_row.add_child(mute_button)

	var mute_inner := HBoxContainer.new()
	mute_inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mute_inner.alignment = BoxContainer.ALIGNMENT_CENTER
	mute_inner.add_theme_constant_override("separation", 7)
	mute_button.add_child(mute_inner)
	mute_inner.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	sound_label = _label("SOUND ON", 11, GOLD_BRIGHT, bold)
	sound_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	mute_inner.add_child(sound_label)

	sound_wave = SoundWaveIcon.new()
	mute_inner.add_child(sound_wave)

	sound_row.add_child(_divider(14))

	ambience_button = _button("环境音", 12)
	ambience_button.name = "ToggleAmbience"
	ambience_button.custom_minimum_size = Vector2(56, 26)
	ambience_button.tooltip_text = "开关高空风声与车厢底声"
	ambience_button.pressed.connect(func(): ambience_requested.emit())
	sound_row.add_child(ambience_button)

	bgm_button = _button("BGM", 12)
	bgm_button.name = "ToggleBgm"
	bgm_button.custom_minimum_size = Vector2(52, 26)
	bgm_button.tooltip_text = "开关车厢梦境 BGM"
	bgm_button.pressed.connect(func(): bgm_requested.emit())
	sound_row.add_child(bgm_button)

	toggle_button = _button("隐藏界面", 12)
	toggle_button.name = "ToggleInterface"
	toggle_button.custom_minimum_size = Vector2(86, 34)
	toggle_button.tooltip_text = "隐藏或显示界面（H）"
	toggle_button.pressed.connect(toggle_interface)
	top_actions.add_child(toggle_button)
	_style_top_buttons()


func show_opening(show_intro: bool) -> void:
	opening.visible = show_intro
	interface_root.visible = not show_intro


func toggle_interface() -> void:
	interface_hidden = not interface_hidden
	chrome.visible = not interface_hidden
	if sound_dock:
		sound_dock.visible = not interface_hidden
	toggle_button.text = "显示界面" if interface_hidden else "隐藏界面"
	_style_top_buttons()


## 更新左上角车站实时时钟文本。
func update_clock_text(time_text: String) -> void:
	if clock_label:
		clock_label.text = time_text


## 同步总静音、环境音与氛围乐状态显示。
func set_audio_state(is_muted: bool, is_ambience_on: bool, is_bgm_on: bool) -> void:
	muted = is_muted
	ambience_enabled = is_ambience_on
	bgm_enabled = is_bgm_on
	var any_active := not muted and (ambience_enabled or bgm_enabled)
	if sound_label:
		sound_label.text = "SOUND ON" if any_active else "SOUND OFF"
		sound_label.label_settings.font_color = GOLD_BRIGHT if any_active else MUTED
	if sound_wave:
		sound_wave.active_sound = any_active
	_style_top_buttons()


## 兼容旧接口：同步总静音状态显示。
func set_muted(is_muted: bool) -> void:
	set_audio_state(is_muted, ambience_enabled, bgm_enabled)


## 更新 HUD 动态声波柱的实时音频活跃度（0.0 ~ 1.0）。
func set_sound_level(level: float) -> void:
	if sound_wave:
		sound_wave.level = clampf(level, 0.0, 1.0)


## 同步车门状态显示。
func set_doors_open(is_open: bool) -> void:
	doors_open = is_open
	if door_button:
		door_button.text = "关门" if doors_open else "开门"
		_style_pill_button(door_button, doors_open, true)


## 同步天空时刻切换按钮的选中状态（0=晴昼, 1=暮光, 2=星夜）。
func set_time_mode(mode: int) -> void:
	active_time_mode = clampi(mode, 0, TIME_LABELS.size() - 1)
	for slot in time_buttons.size():
		_style_pill_button(time_buttons[slot], slot == active_time_mode, true)


func set_display(index: int, walking: bool, captured: bool) -> void:
	active_index = index
	var cloud_view := index == 1
	var can_walk := index == 0 or index == 3
	var view_name: String = "自由探索" if walking else (String(VIEW_LABELS[index]) if index >= 0 and index < VIEW_LABELS.size() else "月台")
	mode_label.text = view_name
	if cloud_view:
		hint.text = "左键环视  ·  右键平移  ·  滚轮进退  ·  WASD 移动  ·  Q / E 升降  ·  N 时刻"
	elif index == 2:
		hint.text = "左键环视  ·  Home 复位  ·  1-5 机位  ·  F 购票  ·  T 进站  ·  N 时刻  ·  H 隐藏界面"
	elif index == 4:
		hint.text = "左键环视  ·  滚轮远近  ·  Home 复位  ·  T 进站  ·  N 时刻  ·  H 隐藏界面"
	elif captured:
		hint.text = "WASD 步行  ·  鼠标环视  ·  E 开关车门  ·  N 切换时刻  ·  Esc 释放光标"
	else:
		hint.text = "左键环视  ·  Home 复位  ·  1-5 机位  ·  Tab 步行  ·  F 购票  ·  E 车门  ·  N 时刻  ·  H 隐藏界面"
	for slot in shot_buttons.size():
		_style_pill_button(shot_buttons[slot], slot == index, true)
	walk_button.visible = can_walk
	reset_button.visible = cloud_view or index == 4
	_style_pill_button(walk_button, walking, true)
	_style_pill_button(reset_button, false, true)
	_style_pill_button(door_button, doors_open, true)
	_style_pill_button(train_button, false, true)


func show_message(message: String) -> void:
	if notice_tween and notice_tween.is_valid():
		notice_tween.kill()
	if message.is_empty():
		if not notice_panel.visible:
			return
		notice_tween = create_tween()
		notice_tween.tween_property(notice_panel, "modulate:a", 0.0, 0.30).set_ease(Tween.EASE_OUT)
		notice_tween.tween_callback(func(): notice_panel.hide())
		return
	toast.text = message
	notice_panel.modulate.a = 0.0
	notice_panel.show()
	notice_tween = create_tween()
	notice_tween.tween_property(notice_panel, "modulate:a", 1.0, 0.24).set_ease(Tween.EASE_OUT)


func _style_top_buttons() -> void:
	var any_active := not muted and (ambience_enabled or bgm_enabled)
	if mute_button:
		_style_pill_button(mute_button, any_active, true, false)
	if ambience_button:
		_style_pill_button(ambience_button, not muted and ambience_enabled, true, false)
	if bgm_button:
		_style_pill_button(bgm_button, not muted and bgm_enabled, true, false)
	if toggle_button:
		var subtle := interface_hidden
		var bg := PANEL_BG_SOFT if subtle else PANEL_BG
		var edge := Color("#e4c08c28") if subtle else PANEL_EDGE
		var text_col := Color("#fff6ea88") if subtle else INK
		toggle_button.add_theme_stylebox_override("normal", _panel(bg, edge, 16, Vector2(12, 4)))
		toggle_button.add_theme_stylebox_override("hover", _panel(HOVER_BG, SELECTED_EDGE, 16, Vector2(12, 4)))
		toggle_button.add_theme_stylebox_override("pressed", _panel(SELECTED_BG, GOLD, 16, Vector2(12, 4)))
		toggle_button.add_theme_color_override("font_color", text_col)
		toggle_button.add_theme_color_override("font_hover_color", INK)
		toggle_button.add_theme_color_override("font_focus_color", INK)
		toggle_button.add_theme_color_override("font_pressed_color", GOLD_BRIGHT)


func _full_layer(parent: Node) -> Control:
	var layer := Control.new()
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(layer)
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return layer


func _divider(height: float) -> ColorRect:
	var rule := ColorRect.new()
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rule.color = Color("#e4c08c38")
	rule.custom_minimum_size = Vector2(1, height)
	rule.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return rule


func _emblem(side: int) -> TextureRect:
	var emblem := TextureRect.new()
	emblem.texture = COMPASS
	emblem.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	emblem.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	emblem.custom_minimum_size = Vector2(side, side)
	emblem.size = emblem.custom_minimum_size
	emblem.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	emblem.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return emblem


func _label(text: String, point_size: int, color: Color, letterform: Font, shadow := false) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := LabelSettings.new()
	style.font = letterform
	style.font_size = point_size
	style.font_color = color
	if shadow:
		style.shadow_color = Color("#060e19c4")
		style.shadow_size = 6
		style.shadow_offset = Vector2(0, 1)
	label.label_settings = style
	return label


func _panel(bg: Color, outline: Color, radius := 16, padding := Vector2(12, 5)) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = outline
	style.set_border_width_all(1)
	style.set_corner_radius_all(radius)
	style.content_margin_left = padding.x
	style.content_margin_right = padding.x
	style.content_margin_top = padding.y
	style.content_margin_bottom = padding.y
	return style


func _button(text: String, font_size := 13) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.custom_minimum_size = Vector2(58, 30)
	button.add_theme_font_override("font", bold)
	button.add_theme_font_size_override("font_size", font_size)
	_style_pill_button(button, false)
	return button


func _style_pill_button(button: Button, selected: bool, embedded := false, floating := false) -> void:
	var normal_bg := SELECTED_BG if selected else (Color.TRANSPARENT if embedded else PANEL_BG)
	var normal_edge := SELECTED_EDGE if selected else (Color.TRANSPARENT if embedded else PANEL_EDGE)
	if floating and not selected:
		normal_bg = PANEL_BG_SOFT
		normal_edge = Color("#e4c08c30")
	button.add_theme_stylebox_override("normal", _panel(normal_bg, normal_edge, 16, Vector2(12, 4)))
	button.add_theme_stylebox_override("hover", _panel(Color("#f0cb9844") if selected else HOVER_BG, SELECTED_EDGE, 16, Vector2(12, 4)))
	button.add_theme_stylebox_override("pressed", _panel(Color("#f0cb985c"), GOLD_BRIGHT, 16, Vector2(12, 4)))
	var text_color := GOLD_BRIGHT if selected else (MUTED if floating else INK)
	button.add_theme_color_override("font_color", text_color)
	button.add_theme_color_override("font_hover_color", GOLD_BRIGHT if selected else INK)
	button.add_theme_color_override("font_focus_color", text_color)
	button.add_theme_color_override("font_pressed_color", GOLD_BRIGHT)

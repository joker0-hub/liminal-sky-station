extends Node

## 天空车站三时段氛围控制器：管理「晴昼 / 暮光 / 蓝调星夜」之间的着色器、灯光、自发光与后处理平滑插值。

const MODE_DAY := 0
const MODE_DUSK := 1
const MODE_NIGHT := 2
const MODE_LABELS := ["晴昼", "暮光", "星夜"]
const MODE_KEYS := ["day", "dusk", "night"]

const SUN_DAY_DIR := Vector3(-0.69, 0.45, -0.56)
const SUN_DUSK_DIR := Vector3(-0.74, 0.165, -0.65)
const MOON_NIGHT_DIR := Vector3(-0.818, 0.242, 0.522)

var current_mode := MODE_DAY
var dusk_blend := 0.0
var night_blend := 0.0
var _transition_tween: Tween

var _world_env: Environment
var _reflection: Node
var _is_forward := true
var _env_base: Dictionary = {}

var _blend_materials: Array[ShaderMaterial] = []
var _bulb_materials: Array[Dictionary] = []
var _emissive_materials: Array[Dictionary] = []
var _light_records: Array[Dictionary] = []
var _night_hall_lights: Array[OmniLight3D] = []
var _reflection_probes: Array[ReflectionProbe] = []
var _birds_node: Node3D
var fine_light := false


func set_fine_light(value: bool) -> void:
	fine_light = value
	_apply_lights()
	_apply_environment()


## 采集场景中所有受时刻影响的材质、灯光、环境与反射探针，记录晴昼原始快照。
func configure(root: Node3D, environment: Environment, reflection: Node) -> void:
	_world_env = environment
	_reflection = reflection
	_is_forward = RenderingServer.get_current_rendering_method() == "forward_plus"

	_capture_environment_base()
	_collect_materials(root)
	_collect_lights(root)
	_collect_probes(root)
	_install_night_hall_glow(root)
	_birds_node = root.find_child("SkyGlidingBirds", true, false) as Node3D

	apply_weights(0.0, 0.0, true)


## 按模式索引切换时刻（0=晴昼, 1=暮光, 2=蓝调星夜），支持丝滑渐变或瞬间切换。
func set_mode(mode: int, instant := false) -> void:
	var clamped := clampi(mode, MODE_DAY, MODE_NIGHT)
	current_mode = clamped
	var target_dusk := 1.0 if clamped == MODE_DUSK else 0.0
	var target_night := 1.0 if clamped == MODE_NIGHT else 0.0

	if _transition_tween and _transition_tween.is_valid():
		_transition_tween.kill()

	if instant:
		apply_weights(target_dusk, target_night, true)
		return

	var start_dusk := dusk_blend
	var start_night := night_blend
	_transition_tween = create_tween()
	_transition_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_transition_tween.tween_method(
		func(t: float) -> void:
			apply_weights(lerpf(start_dusk, target_dusk, t), lerpf(start_night, target_night, t), false),
		0.0, 1.0, 1.35
	)
	_transition_tween.tween_callback(func() -> void:
		_refresh_probes()
	)


## 按英文键名解析时刻模式（供命令行截屏参数或快捷键使用）。
static func parse_mode_name(raw: String) -> int:
	match raw.strip_edges().to_lower():
		"dusk", "sunset", "golden":
			return MODE_DUSK
		"night", "starry", "blue", "blue_hour":
			return MODE_NIGHT
		_:
			return MODE_DAY


## 实时应用暮光与蓝调星夜混合权重（d=0, n=0 时完全恢复晴昼原始快照）。
func apply_weights(d: float, n: float, refresh_probes_now := false) -> void:
	dusk_blend = clampf(d, 0.0, 1.0)
	night_blend = clampf(n, 0.0, 1.0)

	for mat: ShaderMaterial in _blend_materials:
		if is_instance_valid(mat):
			mat.set_shader_parameter("dusk_blend", dusk_blend)
			mat.set_shader_parameter("night_blend", night_blend)

	for rec: Dictionary in _bulb_materials:
		var mat: ShaderMaterial = rec["mat"]
		if is_instance_valid(mat):
			var base_rad: float = rec["radiance"]
			var is_cabin: bool = rec["cabin"]
			var dusk_mul := 1.32 if is_cabin else 1.48
			var night_mul := 2.25 if is_cabin else 2.85
			var mul := 1.0 + (dusk_mul - 1.0) * dusk_blend + (night_mul - 1.0) * night_blend
			mat.set_shader_parameter("radiance", base_rad * mul)

	for rec: Dictionary in _emissive_materials:
		var mat: BaseMaterial3D = rec["mat"]
		if not is_instance_valid(mat):
			continue
		var base_energy: float = rec["energy"]
		var base_col: Color = rec["color"]
		var kind: String = rec["kind"]
		match kind:
			"cabin_wall":
				# 车厢内壁暖米漆板：星夜下增强琥珀暖光，透过车窗形成璀璨暖窗带
				var target_e := base_energy * (1.0 + dusk_blend * 1.45) + night_blend * 1.28
				var target_c := base_col.lerp(Color("#ffb056"), dusk_blend * 0.45).lerp(Color("#ff9d3b"), night_blend * 0.72)
				mat.emission_energy_multiplier = target_e
				mat.emission = target_c
			"fixture_lamp":
				# 站台路灯罩与桥拱圆形标志灯：星夜点亮温暖鎏金光晕（Compatibility 端偏暖金防泛白）
				var mul := 1.0 + dusk_blend * 0.70 + night_blend * (2.55 if _is_forward else 2.25)
				mat.emission_energy_multiplier = base_energy * mul
				var warm_tint := Color("#ffaa48") if _is_forward else Color("#ff9836")
				mat.emission = base_col.lerp(warm_tint, night_blend * (0.45 if _is_forward else 0.78))
			"train_headlamp":
				var mul := 1.0 + dusk_blend * 0.65 + night_blend * 2.40
				mat.emission_energy_multiplier = base_energy * mul
			"sign_gold":
				var mul := 1.0 + dusk_blend * 0.85 + night_blend * 2.65
				mat.emission_energy_multiplier = base_energy * mul
				mat.emission = base_col.lerp(Color("#ffbe62"), night_blend * 0.55)

	_apply_lights()
	_apply_environment()
	if is_instance_valid(_birds_node):
		_birds_node.visible = night_blend < 0.82
	if is_instance_valid(_reflection) and _reflection.has_method("get_texture"):
		_reflection.set("needs_refresh", true)
	if refresh_probes_now:
		_refresh_probes()


func _capture_environment_base() -> void:
	if _world_env == null:
		return
	_env_base = {
		"ambient_color": _world_env.ambient_light_color,
		"ambient_energy": _world_env.ambient_light_energy,
		"exposure": _world_env.tonemap_exposure,
		"agx_contrast": _world_env.tonemap_agx_contrast,
		"contrast": _world_env.adjustment_contrast,
		"saturation": _world_env.adjustment_saturation,
		"glow_bloom": _world_env.glow_bloom,
		"glow_intensity": _world_env.glow_intensity,
		"glow_strength": _world_env.glow_strength,
		"glow_hdr_threshold": _world_env.glow_hdr_threshold,
	}


func _collect_materials(root: Node3D) -> void:
	var seen_shader: Dictionary = {}
	var seen_base: Dictionary = {}

	if _world_env and _world_env.sky and _world_env.sky.sky_material is ShaderMaterial:
		var sky_mat := _world_env.sky.sky_material as ShaderMaterial
		seen_shader[sky_mat.get_instance_id()] = true
		_blend_materials.append(sky_mat)

	for node in root.find_children("*", "", true, false):
		if node is FogVolume and node.material is ShaderMaterial:
			_register_shader_material(node.material as ShaderMaterial, seen_shader)
		elif node is MultiMeshInstance3D and node.multimesh and node.multimesh.mesh:
			var mm_mesh: Mesh = node.multimesh.mesh
			for s in mm_mesh.get_surface_count():
				var m := mm_mesh.surface_get_material(s)
				if m is ShaderMaterial:
					_register_shader_material(m as ShaderMaterial, seen_shader)
		elif node is MeshInstance3D:
			var mesh_inst := node as MeshInstance3D
			if mesh_inst.material_override != null:
				_inspect_material(mesh_inst.material_override, seen_shader, seen_base, mesh_inst)
			for i in mesh_inst.get_surface_override_material_count():
				var mat := mesh_inst.get_active_material(i)
				if mat != null:
					_inspect_material(mat, seen_shader, seen_base, mesh_inst)


func _inspect_material(mat: Material, seen_shader: Dictionary, seen_base: Dictionary, owner_mesh: MeshInstance3D) -> void:
	if mat is ShaderMaterial:
		var sm := mat as ShaderMaterial
		_register_shader_material(sm, seen_shader)
		if sm.shader and sm.shader.resource_path.ends_with("v048_lantern_bulb.gdshader"):
			var id := sm.get_instance_id()
			if not seen_base.has(id):
				seen_base[id] = true
				var is_cabin := _is_under_train(owner_mesh)
				var base_rad := float(sm.get_shader_parameter("radiance"))
				if base_rad <= 0.0:
					base_rad = 2.28 if is_cabin else 3.05
				_bulb_materials.append({"mat": sm, "radiance": base_rad, "cabin": is_cabin})
	elif mat is BaseMaterial3D:
		var bm := mat as BaseMaterial3D
		var id := bm.get_instance_id()
		if seen_base.has(id):
			return
		var title := bm.resource_name
		var kind := ""
		if title == "定稿｜车厢 · 暖米漆板":
			kind = "cabin_wall"
		elif title.begins_with("定稿｜站台灯具") or title.begins_with("定稿｜前照灯"):
			kind = "fixture_lamp"
		elif title.begins_with("精修｜前照灯") or title.begins_with("精修｜车顶灯"):
			kind = "train_headlamp"
		elif title.begins_with("定稿｜铭牌刻字"):
			kind = "sign_gold"
		if not kind.is_empty():
			seen_base[id] = true
			_emissive_materials.append({
				"mat": bm,
				"kind": kind,
				"energy": bm.emission_energy_multiplier,
				"color": bm.emission,
			})


func _register_shader_material(sm: ShaderMaterial, seen_shader: Dictionary) -> void:
	if sm == null or sm.shader == null:
		return
	var id := sm.get_instance_id()
	if seen_shader.has(id):
		return
	var code := sm.shader.code
	if code.contains("dusk_blend") or code.contains("v048_clear_glass.gdshaderinc"):
		seen_shader[id] = true
		_blend_materials.append(sm)


func _collect_lights(root: Node3D) -> void:
	for node in root.find_children("*", "Light3D", true, false):
		var light := node as Light3D
		var title := String(light.name)
		var kind := _classify_light(light, title)
		var rec := {
			"light": light,
			"kind": kind,
			"energy": light.light_energy,
			"color": light.light_color,
			"basis": light.basis,
			"specular": light.light_specular,
			"volumetric": light.light_volumetric_fog_energy,
			"fade_enabled": light.distance_fade_enabled,
			"fade_begin": light.distance_fade_begin,
			"fade_length": light.distance_fade_length,
		}
		if light is OmniLight3D:
			rec["range"] = (light as OmniLight3D).omni_range
			rec["atten"] = (light as OmniLight3D).omni_attenuation
		elif light is AreaLight3D:
			rec["range"] = (light as AreaLight3D).area_range
			rec["atten"] = (light as AreaLight3D).area_attenuation
		_light_records.append(rec)


func _classify_light(light: Light3D, title: String) -> String:
	if light is DirectionalLight3D:
		if title.begins_with("北侧"):
			return "primary_sun"
		if title == "LavenderSkyFill":
			return "sky_fill"
		if title == "PeachCloudBounce":
			return "cloud_bounce"
		return "train_sun"
	if title.begins_with("壁灯_") or title.contains("侧壁灯"):
		return "cabin_lantern" if _is_under_train(light) else "station_lantern"
	if title.begins_with("路灯发光"):
		return "street_lamp"
	if title.begins_with("站房穹顶暖反射"):
		return "hall_warm_fill"
	if title.begins_with("大钟柔光"):
		return "clock_light"
	if title.begins_with("车内顶棚") or title.begins_with("司机室"):
		return "cabin_interior"
	if title.begins_with("过窗斜光") or title.begins_with("月台斜光"):
		return "sun_shaft_fill"
	return "exterior_bounce"


func _is_under_train(node: Node) -> bool:
	var cursor := node
	while cursor != null:
		if cursor.name == &"Train":
			return true
		cursor = cursor.get_parent()
	return false


func _collect_probes(root: Node3D) -> void:
	for node in root.find_children("*", "ReflectionProbe", true, false):
		var probe := node as ReflectionProbe
		_reflection_probes.append(probe)


## 在蓝调星夜下激活的琉璃穹顶暖金核心泛光（晴昼能量严格为 0，零破坏原版）。
func _install_night_hall_glow(root: Node3D) -> void:
	var holder := Node3D.new()
	holder.name = "V048_NightHallWarmth"
	root.add_child(holder)
	# 沿主玻璃拱顶大厅与站台走廊均匀放置 3 盏柔和无阴影暖金点光，复刻参考图「暖金琉璃灯塔」包裹感
	var positions := [
		Vector3(26.5, 14.3, -1.0),
		Vector3(11.0, 15.6, -0.8),
		Vector3(-6.0, 14.3, -1.0),
	]
	for i in positions.size():
		var lamp := OmniLight3D.new()
		lamp.name = "NightHallWarmth_%02d" % (i + 1)
		lamp.position = positions[i]
		lamp.light_color = Color("#ffb05e")
		lamp.light_energy = 0.0
		# 压低镜面反射高光，彻底避免在湿青石板中央产生突兀的圆形点光源高光斑
		lamp.light_specular = 0.03
		lamp.light_volumetric_fog_energy = 0.0
		lamp.omni_range = 24.0
		lamp.omni_attenuation = 1.25
		lamp.shadow_enabled = false
		# 仅照亮站台大厅与列车（layer 1 | 2 | 16 = 19），Compatibility 下与 4 盏壁灯合计严格 7 盏 ≤ 8
		lamp.light_cull_mask = 19 if _is_forward else 17
		lamp.visible = false
		holder.add_child(lamp)
		_night_hall_lights.append(lamp)


func _apply_lights() -> void:
	var d := dusk_blend
	var n := night_blend
	var day_w := clampf(1.0 - d - n, 0.0, 1.0)

	for rec: Dictionary in _light_records:
		var light: Light3D = rec["light"]
		if not is_instance_valid(light):
			continue
		var base_e: float = rec["energy"]
		var base_c: Color = rec["color"]
		var kind: String = rec["kind"]

		match kind:
			"primary_sun":
				# 白天让直射光偏暖白，冷色天光填入阴影。黄昏和星夜仍沿用原色。
				var dir := (SUN_DAY_DIR.normalized() * day_w
					+ SUN_DUSK_DIR.normalized() * d
					+ MOON_NIGHT_DIR.normalized() * n).normalized()
				if d > 0.001 or n > 0.001:
					light.basis = Basis.looking_at(-dir, Vector3.UP)
				else:
					light.basis = rec["basis"]
				var daylight := Color("#ffe1b9") if _is_forward else Color("#ffdaa9")
				var col := (daylight if fine_light else base_c).lerp(Color("#ffb475"), d).lerp(Color("#6b97e8"), n)
				var e_mul := (1.09 if fine_light else 1.0) * day_w + 1.025 * d + 0.133 * n
				light.light_color = col
				light.light_energy = base_e * e_mul
				light.light_specular = float(rec["specular"]) * ((.68 if fine_light else 1.0) * day_w + d + 0.16 * n)
				light.light_volumetric_fog_energy = float(rec["volumetric"]) * (1.0 * day_w + 1.17 * d + 0.05 * n)

			"sky_fill":
				var col := base_c.lerp(Color("#b991cd"), d).lerp(Color("#2d53a8"), n)
				light.light_color = col
				light.light_energy = base_e * (1.0 * day_w + 0.84 * d + 0.26 * n)

			"cloud_bounce":
				var col := base_c.lerp(Color("#fba775"), d).lerp(Color("#32529a"), n)
				light.light_color = col
				light.light_energy = base_e * (1.0 * day_w + 1.08 * d + 0.12 * n)

			"train_sun":
				var col := base_c.lerp(Color("#ff924e"), d).lerp(Color("#4c74c2"), n)
				light.light_color = col
				light.light_energy = base_e * (1.0 * day_w + 0.80 * d + 0.055 * n)
				light.light_specular = float(rec["specular"]) * (1.0 * day_w + 0.9 * d + 0.12 * n)

			"sun_shaft_fill":
				var col := base_c.lerp(Color("#ff8a42"), d).lerp(Color("#4f74ba"), n)
				light.light_color = col
				light.light_energy = base_e * (1.0 * day_w + 1.10 * d + 0.06 * n)

			"exterior_bounce":
				var col := base_c.lerp(Color("#df8474"), d).lerp(Color("#3b5da6"), n)
				light.light_color = col
				light.light_energy = base_e * (1.0 * day_w + 0.72 * d + 0.14 * n)

			"station_lantern":
				# 站台复古壁灯：全时段常亮（已禁用距离淡出，且 Compatibility 下主大厅严格 7 灯永不闪灭）
				var col := base_c.lerp(Color("#ffb45e"), d).lerp(Color("#ffa544"), n)
				var night_lantern_mul := 4.40 if _is_forward else 5.20
				light.light_color = col
				light.light_energy = base_e * (1.0 * day_w + 1.80 * d + night_lantern_mul * n)
				if light is OmniLight3D:
					var omni := light as OmniLight3D
					omni.omni_range = lerpf(float(rec["range"]), 9.2 if _is_forward else 9.8, maxf(d * 0.45, n))
					omni.omni_attenuation = lerpf(float(rec["atten"]), 1.15, n)

			"street_lamp":
				# 站台东西端露天路灯：星夜显著提亮，使全景视角站台两翼熠熠生辉
				var col := base_c.lerp(Color("#ffb058"), d).lerp(Color("#ffa242"), n)
				light.light_color = col
				light.light_energy = base_e * (1.0 * day_w + 1.95 * d + (5.60 if _is_forward else 5.20) * n)
				if light is OmniLight3D:
					var omni := light as OmniLight3D
					var target_range := 12.5 if _is_forward else 19.0
					omni.omni_range = lerpf(float(rec["range"]), target_range, maxf(d * 0.40, n))
					omni.omni_attenuation = lerpf(float(rec["atten"]), 1.18, n)

			"hall_warm_fill":
				# 沿玻璃拱顶排布的 7 盏大厅暖灯：星夜大幅增强（Web/Compatibility 端由 Area 转为 Omni，额外补偿能量使暖光一致）
				var col := base_c.lerp(Color("#ffa44c"), d).lerp(Color("#ff9234"), n)
				var hall_night_mul := 5.10 if _is_forward else 8.80
				light.light_color = col
				light.light_energy = base_e * (1.0 * day_w + 1.65 * d + hall_night_mul * n)
				light.light_specular = float(rec["specular"]) * (1.0 * day_w + 0.8 * d + 0.22 * n)
				if light is AreaLight3D:
					var area := light as AreaLight3D
					area.area_range = float(rec["range"]) * (1.0 + d * 0.15 + n * 0.46)
					area.area_attenuation = lerpf(float(rec["atten"]), 1.28, n)
				elif light is OmniLight3D:
					var omni := light as OmniLight3D
					omni.omni_range = float(rec["range"]) * (1.0 + d * 0.15 + n * 0.55)

			"clock_light":
				var col := base_c.lerp(Color("#ffb464"), d).lerp(Color("#ffad4e"), n)
				light.light_color = col
				light.light_energy = base_e * (1.0 * day_w + 1.40 * d + 2.85 * n)

			"cabin_lantern":
				var col := base_c.lerp(Color("#ffb866"), d).lerp(Color("#ffa84a"), n)
				light.light_color = col
				light.light_energy = base_e * (1.0 * day_w + 1.45 * d + 2.65 * n)

			"cabin_interior":
				var driver := fine_light and String(light.name).begins_with("司机室")
				var col := base_c.lerp(Color("#ffb668"), d).lerp(Color("#ffa446"), n)
				if driver:
					# Let the instrument lamps and jade reading light define the desk at night.
					col = base_c.lerp(Color("#ffd99d"), d).lerp(Color("#ffbf80"), n)
					base_e *= 1. - .31 * d - .66 * n
				light.light_energy = base_e * (1.0 * day_w + 1.55 * d + (3.20 if _is_forward else 2.85) * n)
				light.light_color = col

	# 穹顶大厅暖金核心泛光（Forward+ 晴昼为 0 保持原版；Compatibility 晴昼以极轻柔暖补替代原 7 盏穹顶灯，星夜饱满）
	var hall_glow_e := (0.0 if _is_forward else 0.46) * day_w + (1.15 if _is_forward else 1.85) * d + (4.15 if _is_forward else 6.35) * n
	var hall_glow_col := Color("#ffd4a2").lerp(Color("#ffaa52"), d).lerp(Color("#ffb05e"), n)
	for i in _night_hall_lights.size():
		var lamp := _night_hall_lights[i]
		if is_instance_valid(lamp):
			var center_boost := 1.25 if i == 1 else 0.92
			lamp.light_color = hall_glow_col
			lamp.light_energy = hall_glow_e * center_boost
			lamp.visible = lamp.light_energy > 0.02


func _apply_environment() -> void:
	if _world_env == null or _env_base.is_empty():
		return
	var d := dusk_blend
	var n := night_blend
	var day_w := clampf(1.0 - d - n, 0.0, 1.0)

	var base_amb_col: Color = _env_base["ambient_color"]
	var dusk_amb_col := Color("#825a8c")
	var night_amb_col := Color("#1a3573")
	if fine_light:
		dusk_amb_col = Color("#ae95af")
		night_amb_col = Color("#5576a3")
	var amb_col := base_amb_col.lerp(dusk_amb_col, d).lerp(night_amb_col, n)

	var base_amb_e: float = _env_base["ambient_energy"]
	var amb_e := base_amb_e * ((1.18 if fine_light else 1.0) * day_w + 0.88 * d + 0.35 * n)

	_world_env.ambient_light_color = amb_col
	_world_env.ambient_light_energy = amb_e

	var base_exp: float = _env_base["exposure"]
	_world_env.tonemap_exposure = base_exp * ((1.24 if fine_light else 1.0) * day_w + 1.02 * d + 1.03 * n)

	var base_sat: float = _env_base["saturation"]
	_world_env.adjustment_saturation = base_sat + d * .009 + n * .018

	var base_con: float = _env_base["contrast"]
	_world_env.adjustment_contrast = base_con + d * .004 + n * .017
	var haze := Color("#c2d8f2").lerp(Color("#e5aec0"),d).lerp(Color("#6689c8"),n)
	_world_env.fog_light_color = haze
	_world_env.fog_light_energy = .90*day_w+.71*d+.235*n
	_world_env.fog_density = .29*day_w+.296*d+.32*n

	# 星夜与暮光下温和释放电影级 Bloom，让壁灯、穹顶暖光、车窗与桥拱圆灯呈现细腻光晕
	var base_bloom: float = _env_base["glow_bloom"]
	var target_dusk_bloom := 0.06 if _is_forward else 0.09
	var target_night_bloom := 0.13 if _is_forward else 0.15
	if fine_light:
		target_night_bloom *= .77
	_world_env.glow_bloom = base_bloom * day_w + target_dusk_bloom * d + target_night_bloom * n

	var base_glow_i: float = _env_base["glow_intensity"]
	_world_env.glow_intensity = base_glow_i * day_w + (base_glow_i + 0.14) * d + (base_glow_i + 0.18) * n

	var base_glow_s: float = _env_base["glow_strength"]
	_world_env.glow_strength = base_glow_s * day_w + (base_glow_s + 0.14) * d + (base_glow_s + 0.19) * n

	var base_hdr_th: float = _env_base["glow_hdr_threshold"]
	var target_night_th := 0.96 if _is_forward else 0.88
	_world_env.glow_hdr_threshold = base_hdr_th * day_w + lerpf(base_hdr_th, 1.18, 0.7) * d + target_night_th * n

	# 同步平面反射子视口环境参数，保证湿青石板实时倒影与当前时刻严丝合缝
	if is_instance_valid(_reflection) and _reflection.get("reflection_camera") != null:
		var refl_cam: Camera3D = _reflection.get("reflection_camera")
		if is_instance_valid(refl_cam) and refl_cam.environment != null:
			refl_cam.environment.ambient_light_color = amb_col
			refl_cam.environment.ambient_light_energy = amb_e
			refl_cam.environment.fog_light_color = haze
			refl_cam.environment.fog_density = _world_env.fog_density
			refl_cam.environment.fog_light_energy = _world_env.fog_light_energy


func _refresh_probes() -> void:
	for probe: ReflectionProbe in _reflection_probes:
		if is_instance_valid(probe):
			probe.intensity = lerpf(0.49, 0.34, night_blend)
			probe.update_mode = ReflectionProbe.UPDATE_ONCE

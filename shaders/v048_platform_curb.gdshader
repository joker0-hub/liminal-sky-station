shader_type spatial;
render_mode cull_disabled;

#include "v048_finish_details.gdshaderinc"

// 铁轨与黄色盲道之间的蓝灰精切花岗缘石与临轨压边着色器：
// 呈现清晰的切石拼缝、微亮倒角边缘、逐块天然石材色差、矿物颗粒与轻微润泽高光。
uniform bool is_trim = false;
uniform vec3 sun_from = vec3(-0.69, 0.45, -0.56);
uniform float dusk_blend = 0.0;
uniform float night_blend = 0.0;

varying vec3 world_position;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 pos = world_position;
	vec3 world_normal = normalize(mat3(INV_VIEW_MATRIX) * NORMAL);
	float top_mask = smoothstep(0.55, 0.92, world_normal.y);

	// 1. 切石分块网格：
	//    - 临轨窄压边条（z ≈ 3.82~3.89）：0.60m 精致条石模数
	//    - 临轨宽缘石带（z ≈ 3.89~4.93）：1.20m 大切石模数，在 z=4.39 处双排半错缝拼接
	float row_split = 4.395;
	float row_id = is_trim ? 0.0 : step(row_split, pos.z);
	float tile_len = is_trim ? 0.60 : 1.20;
	float stagger = (row_id > 0.5) ? (tile_len * 0.5) : 0.0;
	float u_coord = (pos.x + stagger) / tile_len;
	float tile_id = floor(u_coord);
	float u_frac = fract(u_coord);

	// 抗锯齿拼缝距离计算（fwidth 自适应平滑，远看无闪烁）
	float dist_x = min(u_frac, 1.0 - u_frac) * tile_len;
	float fw_x = max(fwidth(pos.x) * 1.15, 0.0022);
	float joint_w = is_trim ? 0.0045 : 0.0068;
	float joint_x = 1.0 - smoothstep(joint_w, joint_w + fw_x, dist_x);

	// 纵向双排切石拼缝（z = 4.395）与紧贴黄盲道/道砟的边界收口缝
	float dist_z_mid = abs(pos.z - row_split);
	float fw_z = max(fwidth(pos.z) * 1.15, 0.0022);
	float joint_z_mid = is_trim ? 0.0 : (1.0 - smoothstep(0.0062, 0.0062 + fw_z, dist_z_mid));
	float dist_z_inner = abs(pos.z - 3.892);
	float joint_z_inner = is_trim ? 0.0 : (1.0 - smoothstep(0.007, 0.007 + fw_z, dist_z_inner));
	float joint_mask = clamp(max(joint_x, max(joint_z_mid, joint_z_inner)), 0.0, 1.0) * top_mask;

	// 切石缝两侧的微亮磨光倒角带（Bevel）
	float bevel_x = smoothstep(joint_w, joint_w + 0.011, dist_x) * (1.0 - smoothstep(joint_w + 0.011, joint_w + 0.042, dist_x));
	float bevel_z = is_trim ? 0.0 : (smoothstep(0.0062, 0.018, dist_z_mid) * (1.0 - smoothstep(0.018, 0.048, dist_z_mid)));
	// 紧临轨道外檐与黄盲道外缘的天然磨损亮棱
	float outer_lip = is_trim
		? smoothstep(3.872, 3.889, pos.z)
		: (smoothstep(4.865, 4.928, pos.z) + (1.0 - smoothstep(3.892, 3.935, pos.z)) * 0.55);
	float bevel_mask = clamp(max(max(bevel_x, bevel_z), outer_lip * 0.72), 0.0, 1.0) * top_mask;

	// 2. 逐块独立天然石材色差 + 矿物纹理与云母晶粒
	float block_seed = finish_hash(vec3(tile_id * 1.37 + row_id * 19.3, row_id * 7.1 + (is_trim ? 3.0 : 0.0), 11.7));
	float block_warm = finish_hash(vec3(tile_id * 2.91 + 5.1, row_id * 13.7, 3.3));
	// 每块石头局部偏置的矿物纹，使相邻石块纹理自然断开、绝不穿缝连贯
	vec3 stone_coord = pos + vec3(block_seed * 17.3, 0.0, block_warm * 11.9);
	float patina = finish_patina(stone_coord * vec3(2.8, 3.0, 3.4));
	float grain = filtered_finish_noise(stone_coord * 48.0);
	float fine_speck = filtered_finish_noise(stone_coord * 130.0);
	float vein = (1.0 - smoothstep(0.015, 0.055, abs(patina - 0.54))) * smoothstep(0.45, 0.72, grain);
	float mica = smoothstep(0.76, 0.94, fine_speck) * smoothstep(0.42, 0.70, patina);

	// 对标《风格与材质图鉴》蓝灰花岗缘石色板（与青石月台和赭黄盲道形成高级冷暖呼应）
	vec3 stone_deep = vec3(0.165, 0.228, 0.325);
	vec3 stone_mid = vec3(0.248, 0.322, 0.428);
	vec3 stone_light = vec3(0.325, 0.398, 0.495);
	vec3 base = mix(stone_deep, stone_mid, 0.35 + 0.55 * block_seed);
	base = mix(base, stone_light, smoothstep(0.40, 0.88, patina) * 0.42);
	// 轻微冷暖偏移与石脉
	base *= mix(vec3(0.95, 0.98, 1.04), vec3(1.05, 1.01, 0.96), block_warm);
	base *= 0.88 + 0.22 * (grain - 0.5) + 0.15 * vein;
	base += vec3(0.09, 0.11, 0.14) * mica;
	if (is_trim) {
		// 紧挨黄盲道的小压边石略微清亮坚致，做精致收边分隔
		base *= vec3(1.08, 1.10, 1.12);
	}

	// 3. 边界接触暗影、风化与微湿润光泽分布
	// 临近道砟一侧（z > 4.65）叠加克制的铁锈尘微暗与防滑磨砂感，临近盲道处留极细接触影
	float track_weathering = is_trim ? 0.0 : smoothstep(4.62, 4.94, pos.z);
	float blind_contact = is_trim ? (1.0 - smoothstep(3.824, 3.845, pos.z)) * 0.24 : (1.0 - smoothstep(3.888, 3.920, pos.z)) * 0.18;
	base = mix(base, base * vec3(0.78, 0.76, 0.75), track_weathering * 0.42);
	base *= (1.0 - blind_contact);

	// 倒角微亮与深灰砂浆填缝
	vec3 mortar_color = vec3(0.072, 0.094, 0.132);
	base = mix(base, base * vec3(1.16, 1.17, 1.18), bevel_mask * 0.55);
	base = mix(base, mortar_color, joint_mask * 0.88);

	// 局部微润泽斑块（呼应月台薄水膜但更偏防滑石材的半哑润泽）
	float damp = smoothstep(0.46, 0.78, finish_patina(pos * vec3(0.55, 1.0, 1.15))) * (1.0 - track_weathering * 0.65) * (1.0 - joint_mask);
	base *= mix(1.0, 0.89, damp);

	// 4. 粗糙度、轻微清漆、倒角暖斜光与真实石缝凹槽法线
	float roughness = clamp(0.58 - 0.14 * damp - 0.08 * bevel_mask + 0.12 * (grain - 0.5) + 0.28 * joint_mask, 0.30, 0.92);
	vec3 view_world = mat3(INV_VIEW_MATRIX) * normalize(VIEW);
	vec3 reflected_ray = reflect(-view_world, world_normal);
	float sun_lobe = pow(max(0.0, dot(reflected_ray, normalize(sun_from))), mix(18.0, 42.0, damp));
	float grazing = pow(1.0 - clamp(dot(world_normal, view_world), 0.0, 1.0), 3.0);

	ALBEDO = base;
	ROUGHNESS = roughness;
	METALLIC = 0.0;
	SPECULAR = mix(0.32, 0.48, damp + bevel_mask * 0.35);
	CLEARCOAT = 0.28 * damp * top_mask;
	CLEARCOAT_ROUGHNESS = mix(0.28, 0.16, damp);
	// 极克制的掠射暖金微光，随时刻调整（星夜下关闭白昼阳光斜光，保留清冷月光边缘）
	vec3 lobe_tint = mix(vec3(0.95, 0.68, 0.40), vec3(1.22, 0.60, 0.28), dusk_blend);
	vec3 grazing_tint = mix(vec3(0.16, 0.24, 0.38), vec3(0.28, 0.18, 0.26), dusk_blend);
	grazing_tint = mix(grazing_tint, vec3(0.06, 0.12, 0.24), night_blend);
	EMISSION = lobe_tint * sun_lobe * (0.08 + 0.22 * damp + 0.12 * bevel_mask) * top_mask * (1.0 - night_blend)
		+ grazing_tint * grazing * (0.04 + 0.08 * damp) * top_mask;

	// 综合石缝凹槽 + 天然岩石颗粒微凹凸法线
	float relief_h = (grain * 0.55 + patina * 0.45) * 0.0014 - joint_mask * 0.0085 + bevel_mask * 0.0016;
	NORMAL = finish_relief(VERTEX, normalize(NORMAL), relief_h);
}

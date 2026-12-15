shader_type sky;

#include "compat_color.gdshaderinc"

uniform sampler2D world_map : filter_linear_mipmap, repeat_enable;
uniform float sky_energy = 1.0;
uniform vec3 sun_from;
uniform bool dusk = false;
uniform float dusk_blend = 0.0;
uniform float night_blend = 0.0;
uniform float sidereal_seconds = 0.;

// 轻量 3D 方向哈希，用于无极点拉伸的星空与银河程序化生成
float sky_hash31(vec3 p) {
	p = fract(p * vec3(443.8975, 397.2973, 491.1871));
	p += dot(p, p.yzx + 19.19);
	return fract((p.x + p.y) * p.z);
}

vec3 sky_hash33(vec3 p) {
	p = fract(p * vec3(443.8975, 397.2973, 491.1871));
	p += dot(p, p.yxz + 19.19);
	return fract((p.xxy + p.yxx) * p.zyx);
}

float sky_noise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float n000 = sky_hash31(i + vec3(0.0, 0.0, 0.0));
	float n100 = sky_hash31(i + vec3(1.0, 0.0, 0.0));
	float n010 = sky_hash31(i + vec3(0.0, 1.0, 0.0));
	float n110 = sky_hash31(i + vec3(1.0, 1.0, 0.0));
	float n001 = sky_hash31(i + vec3(0.0, 0.0, 1.0));
	float n101 = sky_hash31(i + vec3(1.0, 0.0, 1.0));
	float n011 = sky_hash31(i + vec3(0.0, 1.0, 1.0));
	float n111 = sky_hash31(i + vec3(1.0, 1.0, 1.0));
	float nx00 = mix(n000, n100, f.x);
	float nx10 = mix(n010, n110, f.x);
	float nx01 = mix(n001, n101, f.x);
	float nx11 = mix(n011, n111, f.x);
	return mix(mix(nx00, nx10, f.y), mix(nx01, nx11, f.y), f.z);
}

// 无晶格 C∞ 光滑 3D Gyroid 连续噪声，用于破碎星云团簇与星际暗尘裂隙（各向同性不拉丝）
float sky_gyroid(vec3 p) {
	return dot(sin(p), cos(p.yzx));
}

float sky_fbm(vec3 p) {
	const mat3 rot = mat3(
		vec3(0.80, 0.60, 0.00),
		vec3(-0.48, 0.64, 0.60),
		vec3(0.36, -0.48, 0.80)
	);
	float v = 0.0;
	float a = 0.50;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	const int OCTAVES = 4;
#else
	const int OCTAVES = 5;
#endif
	for (int i = 0; i < OCTAVES; i++) {
		v += a * (0.5 + 0.34 * sky_gyroid(p));
		p = rot * p * 2.12 + vec3(2.7, 4.1, 1.9);
		a *= 0.50;
	}
	return clamp(v, 0.0, 1.0);
}

// 球面均匀网格星场（避免经纬极点拉丝），输出锐利针尖星点、自然星色与轻微闪烁
vec3 star_layer(vec3 dir, float scale, float threshold, float size_sharpness, float time_speed) {
	vec3 scaled = dir * scale;
	vec3 cell = floor(scaled);
	vec3 local = fract(scaled) - 0.5;
	vec3 rnd = sky_hash33(cell);
	if (rnd.x < threshold) {
		return vec3(0.0);
	}
	vec3 jitter = (rnd - 0.5) * 0.72;
	float dist = length(local - jitter);
	float core = exp(-dist * dist * size_sharpness);
	float halo = exp(-dist * (size_sharpness * 0.14)) * 0.14;
	float mag = smoothstep(threshold, 1.0, rnd.x);
	mag = pow(mag, 1.55);
	float twinkle = 0.91 + 0.09 * sin(sidereal_seconds * (time_speed + rnd.y * 1.8) + rnd.z * 62.8318);
	// 星体色温：冰蓝白、纯银白与少量淡暖金星
	vec3 tint = mix(vec3(0.74, 0.88, 1.05), vec3(1.02, 0.94, 0.84), smoothstep(0.62, 0.96, rnd.y));
	return tint * (core + halo) * mag * twinkle;
}

// 银河专属高密度钻石微星尘层（极锐利颗粒感，赋予银河亿万星点质感而非平滑云雾）
vec3 milky_dust_stars(vec3 dir, float scale, float threshold, float sharpness) {
	vec3 scaled = dir * scale;
	vec3 cell = floor(scaled);
	vec3 local = fract(scaled) - 0.5;
	vec3 rnd = sky_hash33(cell + vec3(19.3, 7.1, 31.7));
	if (rnd.x < threshold) {
		return vec3(0.0);
	}
	vec3 jitter = (rnd - 0.5) * 0.78;
	float d2 = dot(local - jitter, local - jitter);
	float spark = exp(-d2 * sharpness);
	float mag = smoothstep(threshold, 1.0, rnd.x);
	mag = pow(mag, 1.45);
	vec3 tint = mix(vec3(0.70, 0.86, 1.10), vec3(1.04, 0.98, 0.92), rnd.y);
	return tint * spark * mag;
}

// One short trail at a time, following a great circle in the sky.
// With an irregular offset in each 90 s slot it can slip past unnoticed.
vec3 meteor(vec3 ray,float seconds) {
	float slot = floor(seconds/90.);
	vec3 seed = sky_hash33(vec3(slot+5.4,12.8,17.9));
	float age = mod(seconds,90.) - (slot<.5 ? 14. : 8.+53.*seed.y);
	float duration = 1.14+.53*seed.z;
	if (age<=0. || age>=duration || ray.y<.10) return vec3(0.);
	float a = slot<.5 ? .314 : seed.x*TAU;
	float e = slot<.5 ? .494 : .39+.51*seed.y;
	vec3 center = vec3(cos(a)*cos(e),sin(e),sin(a)*cos(e));
	vec3 tangent = vec3(-sin(a),0.,cos(a));
	vec3 down = cross(center,tangent);
	vec3 along = normalize(tangent + down*(.25+.52*seed.z));
	float t = age/duration;
	float lateral = dot(ray,cross(center,along));
	float trail = (t-.5)*.41 - atan(dot(ray,along),dot(ray,center));
	float pulse = smoothstep(0.,.14,t)*(1.-smoothstep(.58,1.,t));
	float kernel = exp(-abs(lateral)*1340.) * exp(-max(trail,0.)*26.) * smoothstep(-.002,0.,trail);
	float head = exp(-length(vec2(lateral,trail))*395.);
	return vec3(.84,.923,1.06)*pulse*(2.85*kernel+1.67*head);
}

void sky() {
	vec3 ray = normalize(EYEDIR);
	vec2 sky_uv = vec2(0.5 + atan(ray.x, -ray.z) / TAU, 0.5 - asin(clamp(ray.y, -1.0, 1.0)) / PI);
	vec3 raw_map = textureLod(world_map, sky_uv, 0.0).rgb;
	vec3 balance = mix(vec3(0.94, 1.02, 1.09), vec3(0.65, 0.88, 1.08), smoothstep(-0.08, 0.30, ray.y));
	vec3 day_color = raw_map * balance * sky_energy;
	day_color += vec3(.14,.208,.266)*exp(-abs(ray.y+.018)*4.45);
	float alignment = dot(ray, sun_from);
	// 柔和化太阳轮廓，并叠加密集日冕与宽幅桃金暮霞大气散射，消除硬白点感
	float disc = smoothstep(0.999935, 0.999985, alignment);
	float inner_corona = exp2((alignment - 1.0) * 620.0);
	float wide_glow = exp2((alignment - 1.0) * 42.0);
	float horizon_warmth = smoothstep(-0.12, 0.28, ray.y) * (1.0 - smoothstep(0.16, 0.62, ray.y)) * smoothstep(0.15, 0.95, alignment);
	if (dusk) {
		// 克制太阳硬白点与日冕曝光，让桥拱仰视天空清澈柔和不刺眼
		day_color += vec3(1.0, 0.84, 0.62) * (0.85 * disc);
		day_color += vec3(1.0, 0.70, 0.44) * (0.14 * inner_corona + 0.10 * wide_glow);
		day_color += vec3(1.0, 0.60, 0.40) * (0.09 * horizon_warmth);
	} else {
		day_color += vec3(1.0, 0.82, 0.58) * (6.2 * disc);
		day_color += vec3(1.0, 0.70, 0.44) * (0.22 * inner_corona + 0.08 * wide_glow);
	}

	vec3 final_color = day_color;

	// ===== 黄金暮光时刻（Golden Dusk）=====
	if (dusk_blend > 0.001) {
		vec3 sunset_dir = normalize(vec3(-.74,.165,-.65));
		float sun_align = dot(ray, sunset_dir);
		float elev = clamp(ray.y, -0.25, 1.0);
		float map_luma = clamp(dot(raw_map, vec3(0.2126, 0.7152, 0.0722)), 0.0, 2.0);

		// 清透层次：天顶深邃暮蓝紫 -> 中空浪漫玫瑰紫 -> 地平明艳鎏金琥珀橘霞
		vec3 zenith_dusk = vec3(0.032, 0.068, 0.235);
		vec3 upper_dusk = vec3(0.115, 0.105, 0.305);
		vec3 mid_dusk = vec3(0.36, 0.165, 0.285);
		vec3 horizon_cool = vec3(0.68, 0.28, 0.28);
		vec3 horizon_warm = vec3(1.32, 0.50, 0.16);

		float sun_side = smoothstep(-0.32, 0.86, sun_align);
		vec3 horizon_dusk = mix(horizon_cool, horizon_warm, sun_side);
		vec3 grad = mix(horizon_dusk, mid_dusk, smoothstep(-0.03, 0.18, elev));
		grad = mix(grad, upper_dusk, smoothstep(0.14, 0.40, elev));
		grad = mix(grad, zenith_dusk, smoothstep(0.34, 0.76, elev));
		// 地平线以下柔和映出紫金暮霭
		grad = mix(vec3(0.22, 0.12, 0.22), grad, smoothstep(-0.24, 0.02, elev));

		// 保留原天空图的柔云明暗层次，增强晚霞通透感避免发灰
		vec3 dusk_color = grad * mix(0.84, 1.24, smoothstep(0.08, 1.15, map_luma)) * sky_energy;
		float low_band = smoothstep(-0.08, 0.11, elev) * (1.0 - smoothstep(0.10, 0.42, elev));
		float sunset_glow = exp2((sun_align - 1.0) * 12.0);
		float sunset_core = exp2((sun_align - 1.0) * 150.0);
		float sunset_disc = smoothstep(0.99965, 0.99993, sun_align);

		dusk_color += vec3(1.18, 0.42, 0.14) * (low_band * (0.24 + 0.62 * sun_side));
		dusk_color += vec3(1.26, 0.58, 0.20) * (0.56 * sunset_glow + 0.62 * sunset_core);
		dusk_color += vec3(1.42, 0.90, 0.48) * (1.55 * sunset_disc);

		// 暮色高空最先浮现的寥寥初星
		float early_star_mask = smoothstep(0.22, 0.62, elev) * (1.0 - 0.75 * sun_side);
		dusk_color += star_layer(ray, 92.0, 0.962, 110.0, 1.0) * early_star_mask * 0.65;

		final_color = mix(final_color, dusk_color, dusk_blend);
	}

	// ===== 蓝调星夜时刻（Blue Hour Starry Night）=====
	if (night_blend > 0.001) {
		float elev = clamp(ray.y, -0.35, 1.0);
		// 深邃纯净的午夜蓝黑与宝石蓝苍穹（压深天顶以凸显璀璨银河与满天针尖星海）
		vec3 nadir_night = vec3(0.004, 0.012, 0.042);
		vec3 horizon_night = vec3(0.018, 0.056, 0.155);
		vec3 mid_night = vec3(0.005, 0.022, 0.088);
		vec3 zenith_night = vec3(0.002, 0.007, 0.034);

		vec3 night_color = mix(nadir_night, horizon_night, smoothstep(-0.24, 0.01, elev));
		night_color = mix(night_color, mid_night, smoothstep(0.005, 0.20, elev));
		night_color = mix(night_color, zenith_night, smoothstep(0.16, 0.62, elev));

		// 地平线保留极清透的蓝调暮霭微光
		float blue_hour_rim = exp(-abs(elev - 0.005) * 13.5);
		night_color += vec3(0.015, 0.048, 0.118) * blue_hour_rim;

		float sky_above = smoothstep(-0.03, 0.09, elev);

		// 挺拔斜立的摄影级银河主干（同步精准覆盖全景云海、网页云海、桥拱与月台拱顶天穹）
		// A single slow sidereal rotation carries the stars, dark lanes and nebula together.
		float sidereal = mod(sidereal_seconds,3600.)*TAU/3600.;
		float c = cos(sidereal);
		float s = sin(sidereal);
		vec3 stellar = vec3(c*ray.x-s*ray.z,ray.y,s*ray.x+c*ray.z);
		vec3 gal_normal = normalize(vec3(-0.48, 0.34, 0.808));
		float gal_lat = dot(stellar, gal_normal);
		// 轻度弯曲银河脊线，使其形态更有机自然
		float ridge_bend = (sky_fbm(stellar * 3.4 + vec3(1.7, 0.9, 2.5)) - 0.5) * 0.085;
		float lat = gal_lat + ridge_bend;

		// 收束紧凑的银河轮廓：外星晕 -> 璀璨主干 -> 高亮银心
		float outer_band = exp(-lat * lat * 15.0);
		float main_band = exp(-lat * lat * 44.0);
		float core_band = exp(-lat * lat * 135.0);

		// 各向同性高频破碎星团（强化细碎团簇反差，彻底消除“平滑白雾”观感）
		float clump_coarse = sky_fbm(stellar * 8.5 + vec3(3.1, 1.4, 5.2));
		float clump_fine = sky_fbm(stellar * 23.0 - vec3(6.2, 2.8, 1.9));
		float clump_micro = sky_fbm(stellar * 54.0 + vec3(9.4, 4.7, 3.3));
		float star_clouds = smoothstep(0.30, 0.80, clump_coarse * 0.42 + clump_fine * 0.36 + clump_micro * 0.22);
		star_clouds = pow(star_clouds, 1.35);

		// 劈开银心的曲折星际暗尘裂谷与细密暗丝络（Dark Rift）
		float rift_noise = sky_fbm(stellar * 12.5 + vec3(5.8, 3.3, 8.1));
		float rift_detail = sky_fbm(stellar * 31.0 - vec3(1.5, 7.2, 4.4));
		float rift_offset = (lat + (rift_noise - 0.5) * 0.11) * 13.5;
		float rift_center = exp(-rift_offset * rift_offset);
		float dark_rift = rift_center * smoothstep(0.24, 0.66, rift_noise * 0.55 + rift_detail * 0.45);
		// 次级暗尘孔洞，让星团边缘呈碎裂绒毛感
		float dust_web = smoothstep(0.46, 0.78, sky_fbm(stellar * 28.0 + vec3(2.1, 8.7, 1.3))) * main_band * 0.52;
		float total_dust = clamp(dark_rift * 0.88 + dust_web, 0.0, 0.92);

		// 柔和的低空银心增亮（避免被 Bloom 冲成实心白雾球，保留每颗星团颗粒）
		float core_offset = (elev - 0.18) * 2.8;
		float core_lift = 0.86 + 0.32 * exp(-core_offset * core_offset);

		// 清透克制的深蓝-冰银星云辉光底色 + 暗尘丝络压暗
		float nebula_mask = (outer_band * 0.26 + main_band * 0.64 + core_band * 0.76) * star_clouds * core_lift;
		float visible_nebula = nebula_mask * (1.0 - total_dust);
		vec3 nebula_outer = vec3(0.065, 0.165, 0.43);
		vec3 nebula_mid = vec3(0.26, 0.45, 0.82);
		vec3 nebula_core = vec3(0.58, 0.74, 0.98);
		vec3 gal_glow = mix(nebula_outer, nebula_mid, smoothstep(0.14, 0.58, main_band * star_clouds));
		gal_glow = mix(gal_glow, nebula_core, smoothstep(0.26, 0.84, core_band * clump_fine));
		night_color *= (1.0 - dark_rift * main_band * 0.65 * sky_above);
		night_color += gal_glow * visible_nebula * sky_above * 0.53;

		// 银河主角：五层超高密度钻石微星尘瀑布（在星团亮区爆发、在暗尘裂隙隐没，真正如定调图般璀璨！）
		float dust_star_mask = (outer_band * 0.42 + main_band * 1.45 + core_band * 2.05)
			* mix(0.32, 1.55, star_clouds) * (1.0 - total_dust * 0.86) * sky_above;
		if (outer_band > 0.025) {
			vec3 gal_sparks = vec3(0.0);
			gal_sparks += milky_dust_stars(stellar, 145.0, 0.82, 155.0) * 1.65;
			gal_sparks += milky_dust_stars(stellar, 245.0, 0.76, 150.0) * 1.45;
			gal_sparks += milky_dust_stars(stellar, 380.0, 0.70, 140.0) * 1.25;
			gal_sparks += milky_dust_stars(stellar, 540.0, 0.66, 130.0) * 1.05 * (0.35 + 0.65 * main_band);
			gal_sparks += milky_dust_stars(stellar, 740.0, 0.64, 120.0) * 0.85 * core_band;
			night_color += gal_sparks * dust_star_mask * core_lift * .71;
		}

		// 全天满天精细璀璨繁星（针尖锐利、大小错落，衬托深蓝夜空与银河）
		vec3 stars = vec3(0.0);
		stars += star_layer(stellar, 64.0, 0.930, 175.0, 1.4) * 2.25;
		stars += star_layer(stellar, 122.0, 0.888, 195.0, 1.9) * 1.45;
		stars += star_layer(stellar, 215.0, 0.845, 205.0, 2.3) * (0.68 + 1.55 * main_band);
		night_color += stars * smoothstep(-0.01, 0.12, elev)*.87;
		if (!AT_CUBEMAP_PASS) night_color += meteor(ray,sidereal_seconds);

		// 纤细清冷的银白新月（精准落在月台左侧云海高空，尺寸精致克制）
		vec3 moon_dir = normalize(vec3(-0.818, 0.248, 0.520));
		vec3 moon_right = normalize(cross(vec3(0.0, 1.0, 0.0), moon_dir));
		vec3 moon_up = cross(moon_dir, moon_right);
		float moon_dot = dot(ray, moon_dir);

		// 柔美清冷的银蓝月晕
		float moon_wide_halo = exp2((moon_dot - 1.0) * 18.0);
		float moon_inner_halo = exp2((moon_dot - 1.0) * 190.0);
		night_color += vec3(0.055, 0.135, 0.285) * (0.30 * moon_wide_halo);
		night_color += vec3(0.24, 0.42, 0.72) * (0.42 * moon_inner_halo);

		if (moon_dot > 0.997) {
			vec2 m_uv = vec2(dot(ray, moon_right), dot(ray, moon_up));
			float moon_radius = 0.0225;
			float d_body = length(m_uv);
			float body_mask = 1.0 - smoothstep(moon_radius - 0.0012, moon_radius + 0.0012, d_body);
			// 更纤细清雅的弯月轮廓
			vec2 cut_center = vec2(-0.0074, 0.0068);
			float d_cut = length(m_uv - cut_center);
			float crescent = body_mask * smoothstep(moon_radius * 0.95 - 0.0016, moon_radius * 0.95 + 0.0016, d_cut);
			float earthshine = body_mask * (1.0 - crescent) * 0.035;
			float lunar_detail = 0.93 + 0.07 * sky_noise3(vec3(m_uv * 110.0, 2.0));
			night_color += vec3(0.92, 0.97, 1.08) * (2.05 * crescent * lunar_detail);
			night_color += vec3(0.14, 0.26, 0.46) * earthshine;
		}

		final_color = mix(final_color, night_color * sky_energy, night_blend);
	}

	COLOR = final_color;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	COLOR = linear_to_display(COLOR);
#endif
}


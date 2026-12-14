shader_type spatial;

#include "v048_finish_details.gdshaderinc"
#include "v048_microfinish.gdshaderinc"
#include "compat_color.gdshaderinc"
#include "passing_light.gdshaderinc"

uniform sampler2D platform_bounce : filter_linear_mipmap_anisotropic, repeat_disable;

uniform sampler2D stone_color : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D stone_surface : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D stone_light : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D reflected_scene : filter_linear, repeat_disable;
uniform bool reflect_deck = false;
uniform vec3 raking_lamp_position;
uniform vec3 raking_lamp_color;
uniform float dusk_blend = 0.0;
uniform float night_blend = 0.0;
varying vec3 stone_world_position;

void vertex() {
	stone_world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec3 deck_reflection(vec2 screen_uv, vec2 ripples, float blur) {
	vec2 pixel = 1.0 / vec2(textureSize(reflected_scene, 0));
	vec2 uv = vec2(1.0 - screen_uv.x, screen_uv.y) + ripples;
	vec2 offset = pixel * blur;
	vec3 center = texture(reflected_scene, uv).rgb;
	vec3 adjacent = texture(reflected_scene, uv + offset * vec2(1.0, 1.0)).rgb;
	adjacent += texture(reflected_scene, uv + offset * vec2(-1.0, 1.0)).rgb;
	adjacent += texture(reflected_scene, uv + offset * vec2(1.0, -1.0)).rgb;
	adjacent += texture(reflected_scene, uv - offset).rgb;
	return center * 0.30 + adjacent * 0.175;
}

void fragment() {
	vec3 stone = texture(stone_color, UV).rgb;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	stone = display_to_linear(stone);
#endif
	vec3 incident = max(texture(stone_light, UV).rgb, vec3(0.0));
	vec3 surface = texture(stone_surface, UV).rgb;
	vec3 position = stone_world_position;
	// World-space survey is independent of import batching, tangents and tile UVs.
	vec2 survey = (position.xz + vec2(59.85,5.173)) / vec2(119.7,9.057);
	vec4 lighting = texture(platform_bounce,survey);
	float contact = mix(1., smoothstep(.015,1.,lighting.a), .84);
	float eclipse = passing_shadow(position,TIME)*(1.-night_blend);
	if (fine_detail) {
		// Cycles indirect diffuse only. Real-time sunlight supplies the direct component.
		vec3 bounce = lighting.rgb*lighting.rgb*.25;
		incident = incident*.19 + bounce*1.06;
		surface.g *= .42+.38*smoothstep(.54,.93,surface.g);
	}
	// Match the 140 by 10 slab grid. Leave the separate safety strip unaffected.
	float seam = 0.0;
	float rim = 0.0;
	float slab_value = 0.0;
	if (fine_detail && position.z < 3.388) {
		vec2 size = vec2(0.855, 0.8561);
		vec2 uv = (position.xz - vec2(-59.85, -5.173)) / size;
		vec2 joint = abs(fract(uv + 0.5) - 0.5) * size;
		float dist = min(joint.x, joint.y);
		vec2 noise = texture(finish_atlas, position.xz * 0.18).gb - 0.5;
		float close = 1.0 - smoothstep(6.0, 24.0, length(CAMERA_POSITION_WORLD - position));
		float worn = dist + 0.004 * noise.g;
		seam = (1.0 - smoothstep(0.006, 0.022, worn)) * close;
		rim = (smoothstep(0.005, 0.010, worn) - smoothstep(0.010, 0.016, worn)) * close;
		slab_value = finish_hash(vec3(floor(uv), 4.8)) - 0.5;
		float moisture = clamp(surface.g * (0.80 + 0.20 * slab_value + 0.45 * noise.r) + 0.28 * noise.g, 0.0, 1.0);
		surface.g = moisture * (1.0 - 0.65 * seam);
		surface.b = clamp(surface.b + 0.044 * (1.0 - moisture) + 0.03 * noise.r, 0.09, 0.48);
		stone *= 1.0 + 0.06 * slab_value + 0.046 * noise.g;
	}
	vec3 normal_world = normalize(mat3(INV_VIEW_MATRIX) * NORMAL);
	vec3 reflected_ray = reflect(normalize(position - CAMERA_POSITION_WORLD), normal_world);
	vec3 to_light = raking_lamp_position - position;
	float raking = max(0.0, dot(reflected_ray, normalize(to_light)));
	float lamp_falloff = min(1.0, 121.0 / max(1.0, dot(to_light, to_light)));
	float angle = clamp(dot(normal_world, mat3(INV_VIEW_MATRIX) * normalize(VIEW)), 0.0, 1.0);
	float grazing = pow(1.0 - angle, 2.8);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	float grain = filtered_finish_noise(position * 68.0);
	float clusters = finish_patina(position * vec3(16.0, 18.0, 12.0));
	float mineral = mix(clusters, grain, 0.36) - 0.5;
	float quartz = smoothstep(0.59, 0.84, grain) * smoothstep(0.43, 0.64, clusters);
	float vein = (1.0 - smoothstep(0.012, 0.047, abs(clusters - 0.58)))
		* smoothstep(0.50, 0.71, grain);
	float detail = 1.0 + mineral * 0.56 + 0.16 * quartz + 0.14 * vein;
	// 与 Forward+ 保持完全一致的 stone_surface 湿度分布，确保网页版湿润区边界与本地 Godot 严格一致
	float wet = smoothstep(0.0, 0.72, surface.g);
	float coat_roughness = clamp(surface.b, 0.08, 0.45);
	vec3 stone_albedo_tint = mix(vec3(0.52, 0.56, 0.70), vec3(0.58, 0.55, 0.65), dusk_blend);
	stone_albedo_tint = mix(stone_albedo_tint, vec3(0.64, 0.63, 0.70), night_blend);
	ALBEDO = stone * stone_albedo_tint * detail * mix(1.0, 0.90, wet);
	ROUGHNESS = clamp(surface.r + 0.10 * mineral - 0.06 * wet, 0.24, 0.72);
	CLEARCOAT = surface.g * 0.55;
	CLEARCOAT_ROUGHNESS = max(coat_roughness, 0.14);
	SPECULAR = 0.36;
	vec3 incident_tint = vec3(0.48, 0.52, 0.69);
	incident_tint = mix(incident_tint, vec3(0.72, 0.40, 0.35), dusk_blend);
	incident_tint = mix(incident_tint, vec3(0.042, 0.088, 0.195), night_blend);
	float base_ambient_scale = mix(1.0, 0.28, night_blend);
	vec3 glow = (incident * incident_tint + stone * (0.030 * base_ambient_scale)) * detail * mix(1.0, 0.92, wet);
	NORMAL = finish_relief(VERTEX, normalize(NORMAL), 0.00088 * (grain + 0.34 * clusters) * mix(1.0, 0.45, wet));
	float lobe = exp2((raking - 1.0) * mix(42.0, 76.0, wet)) * lamp_falloff;
	vec3 raking_tint = mix(vec3(1.0, 0.74, 0.46), vec3(1.25, 0.64, 0.30), dusk_blend);
	glow += raking_lamp_color * raking_tint * lobe * mix(0.039, 0.22, wet) * (1.0 - night_blend);
	// Compatibility / WebGL 2 单网格最多 8 盏动态点光，用解析方式精确补齐 4 盏站台壁灯与穹顶走廊暖光，与 Forward+ 严格对齐
	if (dusk_blend > 0.001 || night_blend > 0.001) {
		float warm_factor = dusk_blend * 0.24 + night_blend * 1.0;
		vec3 lantern_pos[4] = vec3[4](
			vec3(-8.50, 12.20, -3.25),
			vec3(4.70, 12.20, -3.36),
			vec3(28.36, 12.20, -3.36),
			vec3(34.00, 12.17, -3.36)
		);
		vec3 lantern_diff = vec3(0.0);
		vec3 lantern_spec = vec3(0.0);
		for (int li = 0; li < 4; li++) {
			vec3 delta = lantern_pos[li] - position;
			float d2 = dot(delta, delta);
			vec3 ldir = delta * inversesqrt(max(d2, 0.01));
			float ndl = max(0.0, dot(normal_world, ldir));
			float att = 1.0 / (1.0 + d2 * 0.085);
			lantern_diff += vec3(1.0, 0.58, 0.22) * (att * ndl * 0.62);
			float spec_dot = max(0.0, dot(reflected_ray, ldir));
			lantern_spec += vec3(1.0, 0.68, 0.30) * (pow(spec_dot, mix(22.0, 68.0, wet)) * att * mix(0.08, 0.42, wet));
		}
		// 沿玻璃拱顶大厅走廊的柔和暖金穹顶漫射光带 + 左侧列车暖窗溢出光
		float hall_x = smoothstep(-22.0, -8.0, position.x) * (1.0 - smoothstep(34.0, 44.0, position.x));
		float hall_z = exp(-pow((position.z + 1.05) * 0.28, 2.0));
		vec3 hall_warm = vec3(1.0, 0.56, 0.20) * (hall_x * hall_z * 0.26);
		float train_x = smoothstep(-13.0, -8.0, position.x) * (1.0 - smoothstep(15.5, 19.5, position.x));
		float train_z = exp(-pow((position.z - 3.95) * 0.36, 2.0));
		vec3 train_warm = vec3(1.0, 0.62, 0.24) * (train_x * train_z * 0.34);
		glow += (stone * detail * (lantern_diff + hall_warm + train_warm) + lantern_spec) * warm_factor;
	}
	if (reflect_deck) {
		// 对齐 Forward+ 的薄水菲涅耳曲线与微风涟漪幅度，克制净石薄水质感
		float fresnel_boost = mix(1.0, 1.46, night_blend) * mix(1.0, 1.15, dusk_blend);
		float fresnel = mix(0.015 + 0.090 * grazing, 0.048 + 0.36 * grazing, wet) * fresnel_boost;
		vec3 ripple_a = position * vec3(9.5, 4.0, 18.0) + vec3(TIME * 0.32, 0.0, TIME * 0.19);
		vec3 ripple_b = position * vec3(14.0, 4.0, 11.0) + vec3(-TIME * 0.20, 0.0, TIME * 0.26);
		vec2 ripples = vec2(
			filtered_finish_noise(ripple_a) * 0.65 + filtered_finish_noise(ripple_b) * 0.35,
			filtered_finish_noise(ripple_a + vec3(5.3, 2.1, 9.0)) * 0.65 + filtered_finish_noise(ripple_b + vec3(3.7, 1.4, 6.2)) * 0.35
		) - 0.5;
		vec3 reflected = display_to_linear(deck_reflection(SCREEN_UV,
			ripples * vec2(0.0048, 0.0085) * wet, 1.65 + surface.b * 5.4));
		// 突出倒影中的暖灯与列车窗光（星夜下与 Forward+ 保持同样鲜明的鎏金暖光倒影）
		float window_light = smoothstep(0.14, 0.64, reflected.r);
		float warm_dominance = smoothstep(0.02, 0.26, reflected.r - reflected.b);
		vec3 warm_boost = mix(vec3(1.38, 1.10, 0.84), vec3(1.92, 1.38, 0.82), night_blend * warm_dominance);
		reflected *= mix(vec3(1.0), warm_boost, max(window_light * 0.72, warm_dominance * night_blend));
		glow += reflected * fresnel * (.24 + .17*wet) * smoothstep(0.76, 0.98, normal_world.y);
	}
	float albedo_scale = mix(0.72, 0.78, dusk_blend);
	albedo_scale = mix(albedo_scale, 0.94, night_blend);
	ALBEDO = linear_to_display(ALBEDO * albedo_scale);
	vec3 stone_floor_lift = mix(vec3(0.030, 0.044, 0.062), vec3(0.036, 0.026, 0.034), dusk_blend);
	stone_floor_lift = mix(stone_floor_lift, vec3(0.006, 0.013, 0.028), night_blend);
	glow = linear_to_display(glow + stone * stone_floor_lift);
#else
	float grain = filtered_finish_noise(position * 66.0);
	float clusters = finish_patina(position * 18.0);
	float mineral = 0.65 * clusters + 0.35 * grain - 0.5;
	float detail = 1.0 + mineral * 0.49;
	ALBEDO = stone * vec3(0.55, 0.55, 0.68) * detail;
	ROUGHNESS = clamp(surface.r + 0.10 * mineral, 0.26, 0.72);
	CLEARCOAT = surface.g;
	CLEARCOAT_ROUGHNESS = surface.b;
	SPECULAR = 0.36;
	NORMAL = finish_relief(VERTEX, normalize(NORMAL), 0.001275 * (grain + 0.28 * clusters));
	vec3 incident_tint = vec3(0.59, 0.57, 0.68);
	incident_tint = mix(incident_tint, vec3(0.76, 0.43, 0.36), dusk_blend);
	incident_tint = mix(incident_tint, vec3(0.055, 0.115, 0.245), night_blend);
	vec3 floor_lift = mix(vec3(0.036), vec3(0.028, 0.022, 0.026), dusk_blend);
	floor_lift = mix(floor_lift, vec3(0.007, 0.015, 0.032), night_blend);
	vec3 glow = (incident * incident_tint + stone * floor_lift) * detail;
	float lobe = exp2((raking - 1.0) * 36.0) * lamp_falloff;
	vec3 raking_tint = mix(vec3(1.0), vec3(1.25, 0.72, 0.42), dusk_blend);
	glow += raking_lamp_color * raking_tint * lobe * 0.20 * smoothstep(0.79, 0.98, raking) * (1.0 - night_blend);
	if (reflect_deck) {
		float wet = smoothstep(0.0, 0.72, surface.g);
		float fresnel_boost = mix(1.0, 1.68, night_blend) * mix(1.0, 1.15, dusk_blend);
		float fresnel = mix(0.014 + 0.087 * grazing, 0.042 + 0.32 * grazing, wet) * fresnel_boost;
		vec3 ripple_coords = position * vec3(9.5, 4.0, 18.0) + vec3(TIME * 0.32, 0.0, TIME * 0.19);
		vec2 ripples = (vec2(filtered_finish_noise(ripple_coords),
			filtered_finish_noise(ripple_coords + vec3(5.3, 2.1, 9.0))) - 0.5) * vec2(0.0045, 0.008) * wet;
		vec3 reflected = deck_reflection(SCREEN_UV, ripples, 1.75 + surface.b * 5.2);
		if (night_blend > 0.001) {
			float warm_sig = smoothstep(0.02, 0.32, reflected.r - reflected.b);
			reflected *= mix(vec3(1.0), vec3(1.85, 1.36, 0.82), warm_sig * night_blend);
		}
		glow += reflected * fresnel * (.24 + .17*wet);
	}
#endif
	if (fine_detail) {
		// Pores show through a thin film, but water fills their relief first.
		float pores = texture(finish_atlas, position.xz * 1.34).b - 0.5;
		float dry = 1.0 - smoothstep(0.08, 0.86, surface.g);
		ALBEDO *= 1.0 + pores * (0.18 + 0.15 * dry);
		ROUGHNESS = clamp(ROUGHNESS - pores * 0.16 * dry, 0.19, 0.78);
		ALBEDO *= (1.0 - 0.18*seam + 0.045*rim) * contact * shade_from_cloud(eclipse);
		CLEARCOAT *= .27*contact;
		CLEARCOAT_ROUGHNESS = max(.31,CLEARCOAT_ROUGHNESS);
		SPECULAR = .235;
		ROUGHNESS = clamp(ROUGHNESS+.125,.43,.89);
		AO = .35+.65*contact;
		AO_LIGHT_AFFECT = .36;
		glow *= contact*(1.-.33*eclipse);
		glow *= (0.94 + 0.06 * surface.g) * (1.0 - 0.15 * seam + 0.055 * rim);
		NORMAL = finish_relief(VERTEX, normalize(NORMAL), pores * dry * 0.00048 - seam * 0.0014);
	}
	EMISSION = glow;
}

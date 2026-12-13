#include "compat_color.gdshaderinc"

uniform sampler2D sky_radiance : filter_linear_mipmap, repeat_enable;
uniform float face_reflectance = 0.032;
uniform float grazing_reflectance = 0.24;
uniform float reflection_roughness = 1.35;
uniform bool authored_station_glass = false;
uniform bool fine_detail = false;
uniform bool canopy_glass = false;
uniform bool web_glazing = false;
uniform float dusk_blend = 0.0;
uniform float night_blend = 0.0;

float glass_fresnel(float facing, float index_of_refraction) {
	float transmitted = sqrt(1.0 - (1.0 - facing * facing) / (index_of_refraction * index_of_refraction));
	float perpendicular = (facing - index_of_refraction * transmitted) / (facing + index_of_refraction * transmitted);
	float parallel = (index_of_refraction * facing - transmitted) / (index_of_refraction * facing + transmitted);
	return 0.5 * (perpendicular * perpendicular + parallel * parallel);
}

// Original solid panes share normals with the thin edges. Recover the face
// and the two perpendicular barrel profiles in station coordinates.
vec3 pane_normal(vec3 p, vec3 face) {
	vec3 corrected = face;
	if (canopy_glass && p.x > -14.01 && p.x < 37.51) {
		bool west = p.x < -3.0;
		bool east = p.x > 34.0;
		float rise = west ? 1.05 : (east ? 1.35 : 2.65);
		float sill = west ? 12.65 : (east ? 12.92 : 13.25);
		vec3 barrel = vec3(0.0, (p.y - sill) / (rise * rise), (p.z + 0.875) / 12.96);
		bool clock_hall = p.x > 12.385 && p.x < 24.615;
		if (clock_hall) {
			barrel = vec3(p.x - 18.5, p.y - 13.28, 0.0);
		}
		if (dot(barrel, barrel) > 0.0001) {
			vec3 curve = normalize(barrel);
			float alignment = dot(face, curve);
			corrected = mix(face, sign(alignment)*curve, smoothstep(0.94, 0.992, abs(alignment)));
		}
	}
	// Minute waviness in rolled glass, resolved only on nearby panes.
	float ripple = sin(p.y * 12.8 + p.x * 4.6 + sin(p.z * 5.7));
	float curl = sin(p.z * 8.3 - p.y * 2.6 + p.x * 4.8);
	return normalize(corrected + vec3(ripple, curl, ripple * curl) * 0.0026);
}

void fragment() {
	vec3 normal = normalize(NORMAL);
	vec3 world_pos = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (authored_station_glass && fine_detail) {
		// Differentiate before adding the camera translation to preserve precision on thin panes.
		vec3 geo = mat3(INV_VIEW_MATRIX) * cross(dFdx(VERTEX), dFdy(VERTEX));
		if (dot(geo,geo) > 1e-18) {
			vec3 corrected = pane_normal(world_pos, normalize(geo));
			normal = normalize(mat3(VIEW_MATRIX) * corrected);
		}
	}
	vec3 eye = normalize(VIEW);
	float facing = clamp(abs(dot(normal, eye)), 0.0, 1.0);
	float grazing = pow(1.0 - facing, 5.0);
	vec3 ray = mat3(INV_VIEW_MATRIX) * reflect(-eye, normal);
	vec2 uv = vec2(0.5 + atan(ray.x, -ray.z) / TAU, 0.5 - asin(clamp(ray.y, -1.0, 1.0)) / PI);
	vec3 reflection = min(textureLod(sky_radiance, uv, reflection_roughness).rgb, vec3(1.4));
	// 按时刻调整玻璃采样的天空环境反射色彩与亮度
	vec3 env_tint = vec3(1.0);
	env_tint = mix(env_tint, vec3(1.18, 0.72, 0.62), dusk_blend);
	env_tint = mix(env_tint, vec3(0.09, 0.19, 0.42), night_blend);
	reflection *= env_tint;
	// 相机离车站较远（云海全景/桥拱视角）时增强琉璃穹顶暖金泛光，站内仰望时保持高透以清晰观看银河繁星
	float exterior_view = smoothstep(14.0, 34.0, distance(CAMERA_POSITION_WORLD, vec3(14.0, 14.0, -0.5)));

	if (authored_station_glass) {
		float sheen = pow(max(0.0, dot(ray, normalize(vec3(-0.69, 0.45, -0.56)))), 15.0) * (1.0 - night_blend);
		vec3 sheen_tint = mix(vec3(0.26, 0.23, 0.17), vec3(0.55, 0.30, 0.14), dusk_blend);
		vec3 reflected_sky = reflection * vec3(0.80, 0.96, 1.09);
		// 星夜下站内暖灯在玻璃拱顶内侧形成的琉璃琥珀透光晕染（主拱顶大厅更璀璨温暖）
		float hall_span = smoothstep(-28.0, -14.0, world_pos.x) * (1.0 - smoothstep(32.0, 44.0, world_pos.x));
		float dome_height = 1.0 - smoothstep(11.5, 22.0, world_pos.y) * 0.44;
		float warm_glaze_mask = (night_blend * 1.0 + dusk_blend * 0.30) * hall_span * dome_height;
		float warm_glaze_power = mix(0.22, 1.18, exterior_view) * (canopy_glass ? 1.15 : 0.88);
		vec3 warm_glaze = vec3(1.55, 0.84, 0.26) * warm_glaze_mask * warm_glaze_power * (0.58 + 0.42 * (1.0 - facing));

		if (web_glazing) {
			vec3 base_blue = mix(vec3(0.12, 0.26, 0.44), vec3(0.16, 0.12, 0.20), dusk_blend);
			base_blue = mix(base_blue, vec3(0.025, 0.055, 0.13), night_blend);
			ALBEDO = reflected_sky * vec3(0.82, 1.02, 1.18) + base_blue
				+ vec3(0.35, 0.28, 0.18) * sheen * (1.0 + 0.65 * dusk_blend) + warm_glaze;
			float falloff = 1.0 - facing;
			ALPHA = (canopy_glass ? 0.105 : 0.088) + 0.27 * falloff * falloff + 0.065 * sheen
				+ warm_glaze_mask * mix(0.03, 0.20, exterior_view);
		} else {
			float fresnel = glass_fresnel(facing, 1.45);
			ALBEDO = reflected_sky + sheen_tint * sheen + warm_glaze;
			ALPHA = canopy_glass ? 0.060 + 0.18 * pow(1.0 - facing, 2.9) + 0.040 * sheen
				: min(0.25, 0.046 + 0.34 * fresnel + 0.047 * sheen);
			ALPHA = min(0.42, ALPHA + warm_glaze_mask * mix(0.03, 0.22, exterior_view));
		}
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		ALBEDO = linear_to_display(ALBEDO);
#endif
	} else {
		ALBEDO = reflection * vec3(0.86, 0.96, 1.06);
		ALPHA = face_reflectance + grazing_reflectance * grazing;
	}
}

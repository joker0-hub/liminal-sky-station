shader_type spatial;
render_mode world_vertex_coords;

#include "v048_finish_details.gdshaderinc"

// 轨道玄武岩道砟碎石着色器：强调灰蓝清脆岩石棱面、石缝暗部与矿物颗粒质感。
uniform bool fine_detail = false;
uniform bool fine_bed = false;
uniform vec3 sun_from = vec3(-0.69, 0.45, -0.56);

varying vec3 rock_position;
varying vec3 rock_custom;

float mineral_hash(vec3 cell) {
	return fract(sin(dot(cell, vec3(17.31, 47.97, 73.43))) * 43758.55);
}

void vertex() {
	if (fine_bed) {
		VERTEX.y = 10.514 + (VERTEX.y - 10.514) * 0.34;
	}
	if (fine_detail && !fine_bed) {
		// Keep loose rock below the sleeper top, easing into the exposed bed.
		float dx = abs(mod(VERTEX.x + 59.47, 0.54) - 0.27);
		float over_wood = (1.0 - smoothstep(0.119, 0.160, dx)) * (1.0 - smoothstep(0.583, 0.62, abs(VERTEX.z - 5.605)));
		VERTEX.y -= max(0.0, VERTEX.y - 10.566) * over_wood;
	}
	rock_position = VERTEX;
	rock_custom = fine_bed ? vec3(0.24, 0.65, 0.42) : INSTANCE_CUSTOM.rgb;
}

void fragment() {
	vec3 world_normal = normalize(mat3(INV_VIEW_MATRIX) * NORMAL);
	float stone_var = rock_custom.r;
	float rough_var = rock_custom.g;
	float height_ao = rock_custom.b;

	// 抗锯齿多尺度矿物肌理与岩石晶粒
	float patina = finish_patina(rock_position * 26.0);
	float fine_grain = filtered_finish_noise(rock_position * 145.0);
	float quartz = smoothstep(0.76, 0.94, fine_grain) * smoothstep(0.45, 0.75, patina);

	if (fine_bed) {
		// 底层道砟基床：补足细碎石砾暗缝与颗粒层次，避免露底处显得平坦发灰
		float gravel_cells = finish_patina(rock_position * 19.0);
		float crevice = smoothstep(0.22, 0.68, gravel_cells);
		vec3 bed_dark = vec3(0.058, 0.072, 0.102);
		vec3 bed_mid = vec3(0.165, 0.205, 0.275);
		vec3 bed_color = mix(bed_dark, bed_mid, crevice) * (0.86 + 0.28 * fine_grain);
		ALBEDO = bed_color;
		ROUGHNESS = mix(0.92, 0.78, crevice);
		SPECULAR = 0.22;
		NORMAL = finish_relief(VERTEX, normalize(NORMAL), (gravel_cells * 0.7 + fine_grain * 0.3) * 0.0042);
	} else {
		// 上层立体碎石：深玄武岩 → 灰蓝花岗岩 → 浅青灰石 → 少量暖灰石英砾
		vec3 basalt_dark = vec3(0.115, 0.145, 0.205);
		vec3 slate_mid = vec3(0.235, 0.292, 0.388);
		vec3 granite_light = vec3(0.365, 0.425, 0.515);
		vec3 warm_gravel = vec3(0.370, 0.345, 0.320);

		vec3 rock_col = mix(basalt_dark, slate_mid, smoothstep(0.0, 0.62, stone_var));
		rock_col = mix(rock_col, granite_light, smoothstep(0.58, 0.94, stone_var) * 0.78);
		rock_col = mix(rock_col, warm_gravel, smoothstep(0.84, 1.0, stone_var) * 0.62);

		// 结合断口法线与高度形成清晰的碎石棱面立体感与石缝伪 AO
		float sky_facet = clamp(world_normal.y * 0.55 + 0.45, 0.0, 1.0);
		float sun_facet = max(0.0, dot(world_normal, normalize(sun_from)));
		float vert_ao = smoothstep(10.495, 10.578, rock_position.y);
		float ao = mix(0.46, 1.08, vert_ao * 0.68 + height_ao * 0.32);

		vec3 mineral = rock_col * (0.80 + 0.30 * patina + 0.16 * (fine_grain - 0.5));
		// 朝天断口叠加冷蓝天光提亮，迎阳棱面叠加极克制的暖金微光
		mineral *= mix(vec3(0.86, 0.91, 1.02), vec3(1.10, 1.14, 1.22), sky_facet);
		mineral += vec3(0.16, 0.11, 0.06) * pow(sun_facet, 2.2) * vert_ao;
		mineral += vec3(0.12, 0.13, 0.16) * quartz;

		if (fine_detail) {
			float approach = abs(mod(rock_position.x + 59.47, 0.54) - 0.27);
			float shade = 1.0 - smoothstep(0.123, 0.198, approach);
			float rail = abs(abs(rock_position.z - 5.57) - 0.40);
			ao *= (1.0 - 0.37 * shade) * (0.75 + 0.25 * smoothstep(0.04, 0.16, rail));
		}
		ALBEDO = mineral * ao;
		ROUGHNESS = clamp(0.68 + 0.22 * rough_var - 0.12 * quartz - 0.08 * sky_facet, 0.48, 0.94);
		SPECULAR = mix(0.26, 0.42, sky_facet);
		NORMAL = finish_relief(VERTEX, normalize(NORMAL), (patina * 0.55 + fine_grain * 0.45) * 0.0022);
	}
}

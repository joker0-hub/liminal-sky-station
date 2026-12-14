shader_type spatial;

#include "v048_finish_details.gdshaderinc"
#include "v048_microfinish.gdshaderinc"

#include "passing_light.gdshaderinc"
uniform float dusk_blend = 0.;
uniform float night_blend = 0.;
varying vec3 platform_position;
uniform bool wooden_slats = false;
varying vec3 local_normal;

uniform sampler2D original_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float saturation = 1.0;
uniform float roughness_base;
uniform float grain_scale;
uniform float grain_height;
uniform float metalness;
uniform float coat_weight;

instance uniform vec3 generated_origin = vec3(0.0);
instance uniform vec3 generated_size = vec3(1.0);
varying vec3 generated_position;

void vertex() {
	local_normal = NORMAL;
	platform_position = (MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	generated_position = (VERTEX - generated_origin) / max(generated_size, vec3(0.0001));
}

void fragment() {
	vec3 color = texture(original_albedo, UV, -0.20).rgb;
	float peak = max(color.r, max(color.g, color.b));
	float grain = finish_patina(generated_position * grain_scale);
	ALBEDO = max(vec3(0.0), peak - (peak - color) * saturation);
	ROUGHNESS = roughness_base + 0.18 * grain;
	METALLIC = metalness;
	CLEARCOAT = coat_weight;
	CLEARCOAT_ROUGHNESS = 0.25;
	float relief = grain * grain_height;
	if (fine_detail) {
		// Preserve the baked edge wear. Warm brown areas carry grain, blue iron stays smooth.
		float brown = smoothstep(0.025, 0.23, color.r - color.b);
		vec3 scale = wooden_slats ? vec3(1.8, 3.5, 2.7) : vec3(2.25, 4.1, 1.45);
		vec4 height = finish_project(generated_position * scale, local_normal);
		float relief_map = wooden_slats ? height.r : height.g;
		float figure = relief_map * brown;
		// Keep variations broad on boards and leather. Wear is concentrated at
		// handles and ends, where passengers actually touch the original prop.
		vec3 pos = clamp(generated_position, vec3(0.0), vec3(1.0));
		float side = smoothstep(.37,.463,abs(pos.x-.5));
		float height_band = smoothstep(.51,.60,pos.y)*(1.0-smoothstep(.67,.77,pos.y));
		float handle = smoothstep(.88,.962,pos.y)*(1.0-smoothstep(.16,.27,abs(pos.x-.5)));
		float use_mask = wooden_slats ? max(height_band*side, .35*smoothstep(.72,.92,pos.z)) : handle;
		float haze = texture(finish_atlas, pos.xy*vec2(.73,1.25)+pos.z*.15).b - .5;
		vec3 light_wash = vec3(1.0) + vec3(.17,.11,.09)*haze;
		ALBEDO *= mix(vec3(1.0),light_wash,brown);
		ALBEDO *= shade_from_cloud(passing_shadow(platform_position,TIME)*(1.-night_blend));
		ALBEDO *= mix(.68,1.,smoothstep(10.512,10.648,platform_position.y));
		ALBEDO *= 1.0 + .11*use_mask*brown;
		ALBEDO *= 1.0 + figure * (wooden_slats ? 0.48 : 0.31);
		ROUGHNESS = clamp(ROUGHNESS - figure * 0.36 - use_mask*.075 - (1.0 - brown) * 0.08, 0.21, 0.82);
		METALLIC = mix(METALLIC, 0.55, smoothstep(0.01, 0.09, color.b - color.r));
		CLEARCOAT += brown * (wooden_slats ? 0.15 : 0.035);
		relief = relief * 0.42 + figure * (wooden_slats ? 0.00055 : 0.00034);
	}
	NORMAL = finish_relief(VERTEX, normalize(NORMAL), relief);
}

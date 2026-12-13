shader_type spatial;
#include "compat_color.gdshaderinc"
#include "v048_finish_details.gdshaderinc"

uniform int surface_type = 0;
uniform vec3 pigment = vec3(1.0);
uniform sampler2D tile : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grain_map : filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 station_pos;

void vertex() {
	station_pos = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
}

void fragment() {
	vec3 geometric = normalize(NORMAL);
	vec3 world = normalize(mat3(INV_VIEW_MATRIX) * geometric);
	vec3 p = station_pos;
	float fleck = texture(grain_map,p.xz*3.35).b - 0.5;
	float broad = texture(grain_map,p.xz*.402).b - 0.5;
	if (surface_type == 0) {
		// Retain the authored ochre and pick out the 8 mm tactile studs by height.
		vec3 clay = texture(tile,UV).rgb;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		clay = display_to_linear(clay);
#endif
		float stud = smoothstep(10.5225,10.5303,p.y);
		float joint = 1.0 - smoothstep(0.004,0.012,abs(mod(p.x+59.55+0.5*119.10/126.0,119.10/126.0)-0.5*119.10/126.0));
		float slope = 1.0 - clamp(world.y,0.0,1.0);
		float traffic = smoothstep(0.08,0.225,abs(p.z-3.6065));
		float scuff = (0.65 * stud + 0.26 * traffic) * (0.82 + broad * 0.44);
		vec3 base = clay * pigment * (1.0 + 0.19 * broad + 0.27 * fleck - 0.26 * slope - 0.12 * joint);
		ALBEDO = mix(base, vec3(.84,.55,.18), clamp(scuff*.37,0.0,1.0));
		ROUGHNESS = clamp(.69 + fleck*.19 - scuff*.36,.38,.84);
		NORMAL = finish_relief(VERTEX,geometric,fleck*.00053);
	} else {
		// Rolled steel with long brushing and a polished wheel-contact strip.
		float stripe = abs(abs(p.z-5.57)-.40);
		float rubbed = (1.0-smoothstep(.016,.037,stripe)) * smoothstep(.67,.96,world.y);
		float grain = texture(grain_map, vec2(p.x*.48,(p.z+p.y*.65)*10.0)).r - .5;
		float oxide = smoothstep(.43,.74,filtered_finish_noise(p*vec3(3.0,13.0,21.0)));
		float low = 1.0 - smoothstep(10.616,10.702,p.y);
		vec3 steel = pigment * (1.0 + .25 * grain + .19 * broad);
		steel = mix(steel,vec3(.145,.063,.034), oxide * (.12+low*.30));
		ALBEDO = mix(steel,vec3(.344,.364,.39)*(1.0+grain*.29),rubbed*.67);
		ROUGHNESS = clamp(.39 + low*.12 + oxide*.07 - rubbed*.22 + grain*.16,.18,.64);
		METALLIC = mix(.72,.92,rubbed);
		NORMAL = finish_relief(VERTEX,geometric,grain*.00018+fleck*low*.00030);
	}
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	ALBEDO = linear_to_display(ALBEDO);
#endif
}

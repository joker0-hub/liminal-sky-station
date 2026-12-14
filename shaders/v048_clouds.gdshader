shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never, depth_test_disabled, fog_disabled, shadows_disabled;

#include "cloud_palette.gdshaderinc"
#include "passing_light.gdshaderinc"
#include "volume_rays.gdshaderinc"
#include "compat_color.gdshaderinc"

uniform sampler3D billow_field : filter_linear, repeat_enable;
uniform bool fine_detail = false;
uniform sampler3D cloud_field : filter_linear, repeat_disable;
uniform sampler2D depth_buffer : hint_depth_texture, filter_nearest;
uniform vec3 cloud_min;
uniform vec3 cloud_max;
uniform float authored_density_max = 1.2;
uniform float extinction = 1.31;
uniform float brightness = 1.0;
uniform int march_steps = 124;
uniform bool dusk = false;
uniform float dusk_blend = 0.0;
uniform float night_blend = 0.0;
varying vec3 box_world_position;

vec3 dusk_cloud_color(float tone) {
	const vec3 shade = vec3(0.055, 0.062, 0.205);
	const vec3 violet = vec3(0.165, 0.105, 0.285);
	const vec3 rose = vec3(0.520, 0.205, 0.275);
	const vec3 coral = vec3(0.980, 0.390, 0.195);
	const vec3 amber = vec3(1.260, 0.680, 0.255);
	const vec3 gold = vec3(1.380, 0.940, 0.500);
	vec3 c = mix(shade, violet, smoothstep(0.00, 0.26, tone));
	c = mix(c, rose, smoothstep(0.20, 0.46, tone));
	c = mix(c, coral, smoothstep(0.40, 0.66, tone));
	c = mix(c, amber, smoothstep(0.58, 0.84, tone));
	return mix(c, gold, smoothstep(0.78, 1.00, tone));
}

vec3 night_cloud_color(float tone) {
	// 蓝调星夜月光云海：压深深海靛蓝暗部 -> 薰衣草蓝中调 -> 清冷银蓝亮边，大幅凸显车站暖金对比
	const vec3 deep_indigo = vec3(0.010, 0.022, 0.068);
	const vec3 midnight = vec3(0.024, 0.048, 0.118);
	const vec3 lavender_blue = vec3(0.052, 0.088, 0.182);
	const vec3 silver_blue = vec3(0.112, 0.175, 0.300);
	const vec3 moon_rim = vec3(0.195, 0.290, 0.440);
	vec3 c = mix(deep_indigo, midnight, smoothstep(0.00, 0.28, tone));
	c = mix(c, lavender_blue, smoothstep(0.24, 0.54, tone));
	c = mix(c, silver_blue, smoothstep(0.48, 0.80, tone));
	return mix(c, moon_rim, smoothstep(0.74, 1.00, tone));
}

void vertex() {
	box_world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 origin = CAMERA_POSITION_WORLD;
	vec3 ray = normalize(box_world_position - origin);
	vec2 interval = volume_span(origin, ray, cloud_min, cloud_max);
	float start = interval.x;
	if (interval.y <= start) discard;
	float end = min(interval.y, opaque_distance(depth_buffer, SCREEN_UV, INV_PROJECTION_MATRIX) - 0.05);
	if (end <= start) discard;

	// Samples start close together and spread gradually. The location of each
	// sample is independent of where the ray hits a pier or exits the volume.
	float steps = float(march_steps);
	float near_stride = 16. / steps;
	float growth = exp2(6.6 / steps);
	float stride = near_stride;
	float distance_along_ray = start;
	vec3 inverse_span = 1. / (cloud_max-cloud_min);
	vec3 sun = normalize(mix(vec3(-.69,.45,-.56),vec3(-.74,.165,-.65),dusk_blend));
	sun = normalize(mix(sun,vec3(-.818,.242,.522),night_blend));
	// Very slow lateral advection. No rocking of the entire cloud volume.
	vec3 drift = vec3(-11.,0.,5.)*(TIME/3600.);
	vec3 breeze = vec3(-19.,1.,27.)*(TIME/3600.);
	float transmittance = 1.;
	float radiance = 0.;
	float fog_share = 0.;
	float air_share = 0.;
	float shade_share = 0.;
	float jitter = fract(52.9829189*fract(dot(FRAGCOORD.xy,vec2(.06711056,.00583715))));
	for (int i=0;i<march_steps;i++) {
		if (distance_along_ray >= end || transmittance < .008) break;
		float step_size = min(stride,end-distance_along_ray);
		float travel = distance_along_ray + step_size*(.5+(jitter-.5)*.29);
		vec3 wp = origin + travel*ray;
		vec3 uvw = (wp-cloud_min)*inverse_span;
		float edge = smoothstep(.0,.09,min(min(uvw.x,1.-uvw.x),min(uvw.z,1.-uvw.z)));
		float crown = edge*smoothstep(.27,.64,uvw.y)*(1.-smoothstep(.88,1.,uvw.y));
		vec2 folds = vec2(0.);
		float veil = 0.;
		if (fine_detail && crown > .001) {
			vec3 st = wp/vec3(29.,25.,34.)+drift;
			vec2 large = textureLod(billow_field,st,0.).rg-.5;
			vec2 small = textureLod(billow_field,st*2.41+breeze,0.).rg-.5;
			folds = (large+.46*small)*crown;
			uvw += crown*vec3(.007*large.x,-.077*large.x-.027*small.x,.008*large.y);
			// Wisps occupy the individual spaces between piers. Their altitude
			// and thickness come from a 3D field instead of a luminous ribbon.
			if (wp.y > -.8 && abs(wp.z)<24. && abs(wp.x)<75.) {
				vec2 stream = textureLod(billow_field,wp/vec3(34.,15.,29.)+breeze,0.).rg;
				float beneath = (1.-smoothstep(5.,22.,abs(wp.z-1.))) * (1.-smoothstep(54.,75.,abs(wp.x)));
				float level = wp.y - (1.6 + stream.r*1.8 + .65*small.x);
				veil = .032*beneath*exp2(-.674*level*level)*smoothstep(.40,.81,stream.r+.19*small.x);
				veil *= smoothstep(-.8,.27,wp.y)*(1.-smoothstep(5.1,7.32,wp.y));
			}
		}
		vec2 data = textureLod(cloud_field,uvw,0.).rg;
		float density = max(0.,data.r*(1.+.34*folds.x));
		if (density+veil > .00006) {
			float optical = (density+veil)*authored_density_max*extinction*step_size;
			float weight = transmittance*(1.-exp(-optical));
			float shelter = textureLod(cloud_field,uvw+sun*inverse_span*2.8,0.).r;
			float sky = smoothstep(-3.6,6.45,wp.y);
			float lighting = mix(.37+.25*sky,data.g,smoothstep(.001,.098,density));
			lighting = .09+.729*lighting+.133*sky-.227*shelter+.189*folds.y+.085*folds.x;
			if (fine_detail && density>.012 && crown>.025) {
				vec2 grain = textureLod(billow_field,wp/vec3(9.,11.,12.)+breeze,0.).rg-.5;
				lighting += (.069*grain.r+.058*grain.g)*crown;
			}
			float shadow = passing_shadow(wp,TIME)*(1.-night_blend);
			float mist = veil/(density+veil);
			// Scatter and absorb at the sample, before summing along the ray.
			// An averaged world position can cross voids and paint false rings.
			radiance += weight*clamp(mix(lighting,.474+.079*sky,mist)-.058*shadow,0.,1.);
			fog_share += weight*mist;
			air_share += weight*(1.-exp(-travel*.007));
			shade_share += weight*shadow;
			transmittance -= weight;
		}
		distance_along_ray += step_size;
		stride *= growth;
	}
	float alpha = 1.-transmittance;
	if (alpha<.002) discard;
	float tone = clamp(radiance/alpha,0.,1.);
	vec3 color = cloud_color(tone)*brightness*(1.13+.10*tone);
	color = mix(color,vec3(.635,.756,.948),.17);
	vec3 sunset = mix(dusk_cloud_color(tone),vec3(.73,.398,.386),.21);
	color = mix(color,sunset*brightness*1.065,dusk_blend);
	color = mix(color,night_cloud_color(tone)*brightness*1.096,night_blend);
	vec3 air = mix(vec3(.71,.802,.991),vec3(.838,.525,.478),dusk_blend);
	air = mix(air,vec3(.068,.114,.218),night_blend);
	color = mix(color,air,(.325*air_share+.31*fog_share)/alpha);
	color *= mix(vec3(1.),vec3(.925,.956,1.),shade_share/alpha);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	color = linear_to_display(color);
#endif
	ALBEDO = color;
	ALPHA = alpha;
}

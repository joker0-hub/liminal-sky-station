shader_type spatial;
#include "compat_color.gdshaderinc"
#include "passing_light.gdshaderinc"
varying vec3 place;
uniform sampler2D finish_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D veneer : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D varnish : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D iron_scuffs : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float lamplight = 0.0;
uniform bool cafe = false;
varying vec3 local;
varying vec3 face;

void vertex() {
	local = VERTEX;
	place = (MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	face = NORMAL;
}

void fragment() {
	vec3 n = abs(face);
	vec2 st = n.y > max(n.x,n.z) ? local.xz : (n.x > n.z ? local.zy : local.xy);
	vec4 fibre = texture(finish_map,st*vec2(1.15,2.24)) - .5;
	vec3 pigment = COLOR.rgb;
	float rough = UV.y;
	float metal = UV.x;
	if (abs(metal-.011)<.002) {
		float ring = fibre.r + .4*(texture(finish_map,st*vec2(.55,.81)).r-.5);
		vec2 cut = (n.y > .62 ? st.yx : st)*.94 + vec2(.37,.18);
		vec3 timber = texture(veneer,cut).rgb;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		timber = display_to_linear(timber);
#endif
		float figure = clamp(dot(timber,vec3(.45,.45,.1))/.031,.39,1.93);
		pigment *= (.54+.48*figure)*(1.+ring*.25);
		rough = rough*.63+.118+.49*(texture(varnish,cut).r-.23)-ring*.091;
	} else if (abs(metal-.031)<.002) {
		pigment *= 1. + fibre.a*.31;
		rough += .14*fibre.a;
	} else {
		pigment *= 1. + fibre.b*.16;
		rough += .09*fibre.b;
		if (metal>.20) {
			float abrasion = texture(iron_scuffs,st*.91).r-.285;
			rough += .66*abrasion;
			pigment *= 1.+.50*abrasion;
		}
	}
	if (cafe && local.y>.731 && local.y<.733 && n.y>.9) {
		float well = length(local.xz-vec2(.092,.064));
		pigment *= mix(.36,1.,smoothstep(.063,.112,well));
	}
	// Undersides of the cast collars, return of the window, recess of the desk.
	if (cafe) {
		float socket = min(abs(local.y-.17),min(abs(local.y-.56),abs(local.y-.658)));
		pigment *= .73+.27*smoothstep(.0,.036,socket);
	} else if (local.y > 1.018 && local.y < 2.16 && abs(local.x) < .9) {
		float reveal = smoothstep(.10,.69,local.z);
		pigment *= mix(vec3(.76,.79,.83),vec3(1.),reveal);
		float pocket = min(.903-abs(local.x),local.z+.552);
		pigment *= mix(.62,1.,smoothstep(.0,.076,pocket));
		if (local.y<1.021 && n.y>.8) {
			float lamp = length(local.xz-vec2(-.287,.147))-.09;
			float base = abs(local.x-.286)-.089;
			float press = max(base,abs(local.z-.323)-.102);
			float pad = max(abs(local.x)-.166,abs(local.z-.277)-.118);
			float bell = length(local.xz-vec2(.39,.775))-.059;
			pigment *= mix(.33,1.,smoothstep(-.008,.041,min(min(lamp,press),min(pad,bell))));
		}
	}
	ALBEDO = pigment*shade_from_cloud(passing_shadow(place,TIME)*(1.-lamplight));
	METALLIC = metal;
	ROUGHNESS = clamp(rough,.22,.84);
	SPECULAR = .32;
	if (abs(metal-.065)<.001) {
		float reed = .96+.04*cos(local.x*470.);
		float frame = smoothstep(.0,.067,.144-abs(abs(local.x)-.671));
		ALBEDO *= reed;
		EMISSION = pigment*vec3(1.,.79,.48)*(.29+.39*lamplight)*reed*(.64+.36*frame);
	}
	if (UV.y<.1) {
		float level = UV.y<.05 ? 1.28 : .62;
		EMISSION = pigment*level*(1.+.29*lamplight);
	}
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	ALBEDO = linear_to_display(ALBEDO);
	EMISSION = linear_to_display(EMISSION);
#endif
}

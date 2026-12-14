shader_type spatial;
render_mode cull_disabled;
#include "compat_color.gdshaderinc"
#include "v048_platform_wind.gdshaderinc"
uniform sampler2D artwork : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D finish_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float lamplight = 0.;
uniform bool newspaper = false;

void vertex() {
	if (newspaper) {
		// The centre crease stays on the seat. The free corner curls into a gust,
		// shortening its horizontal reach as it rises. Each leaf trails the next.
		vec3 origin = MODEL_MATRIX[3].xyz;
		vec2 wind = platform_air(origin);
		vec2 uv = (UV*2048.-vec2(1008.,10.))/vec2(710.,936.);
		float layer = (VERTEX.x-(uv.x-.5)*.312)/.005;
		float f = TIME*3.65 + origin.x*.33 - uv.y*3.6 - uv.x*2.1 - layer*.28;
		float gust = smoothstep(.02,.52,length(wind)) * (.60+.4*sin(TIME*1.72+origin.x));
		float curl = .023+.053*gust+.012*sin(f)+.005*sin(2.48*f);
		float corner = uv.x*uv.x*(1.22-.56*uv.y);
		float lift = curl*corner + (.012+.008*sin(f+1.4))*(1.-uv.x);
		float side = uv.y*2.-1.;
		float ripple = .004*sin(2.1*f+uv.y*14.)*side*side;
		VERTEX.y += (side*side+.14*uv.x)*lift + .005*layer*uv.x + ripple;
		VERTEX.z -= side*side*side*lift*lift*3.5;
		NORMAL = normalize(NORMAL-vec3(uv.x*side*side*curl*6.,0.,side*lift*10.));
	}
}

void fragment() {
	vec3 paint = texture(artwork,UV).rgb;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	paint = display_to_linear(paint);
#endif
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
		paint = mix(paint,vec3(.77,.61,.4),.58);
	}
	float mottling = texture(finish_map,UV*vec2(3.,4.)).b-.5;
	if (newspaper) {
		vec2 st = (UV*2048.-vec2(1008.,10.))/vec2(710.,936.);
		vec2 edge = min(st,1.-st);
		float wear = 1.-smoothstep(.0,.068,min(edge.x,edge.y)+mottling*.033);
		float mark = 1.-smoothstep(.001,.006,abs(length((st-vec2(.132,.824))*vec2(1.,1.32))-.135));
		paint *= 1. - vec3(.16,.26,.39)*(wear+.5*mark)*(1.+mottling);
	}
	bool coffee = UV.x>.85 && UV.y<.15;
	bool opal = UV.y>.80 && UV.y<.916 && UV.x<.64;
	ALBEDO = paint * (1.+mottling*(newspaper ? .19 : .076));
	ROUGHNESS = coffee ? .19 : (opal ? .34 : .76);
	SPECULAR = coffee ? .43 : .12;
	EMISSION = paint*vec3(1.,.85,.63)*(opal ? 1.16+.46*lamplight : .045+.09*lamplight);
	bool signboard = UV.y>.92 || (UV.y>.811 && UV.x>.65) ||
		(UV.y>.355 && UV.y<.58 && UV.x>.32 && UV.x<.48);
	if (signboard || (UV.x>.848 && UV.y>.15)) {
		EMISSION += paint*vec3(1.,.84,.57)*(.17+.16*lamplight);
	}
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	ALBEDO = linear_to_display(ALBEDO);
	EMISSION = linear_to_display(EMISSION);
#endif
}

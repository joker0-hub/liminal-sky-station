shader_type spatial;
#include "compat_color.gdshaderinc"

uniform sampler2D finish_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float lamplight = 0.0;
varying vec3 pos;
varying vec3 norm;

void vertex() {
	pos = VERTEX;
	norm = NORMAL;
}

void fragment() {
	vec3 n = abs(norm);
	vec2 st = n.y > max(n.x,n.z) ? pos.zx : (n.x > n.z ? pos.zy : pos.xy);
	vec3 grain = texture(finish_map, st * vec2(1.26,2.58)).rgb - 0.50;
	vec3 base = COLOR.rgb;
	float rough = UV.y;
	float metal = UV.x;
	float shade = 1.0;
	// Tiny nonmetallic values are finish IDs assigned by build_cab.py.
	bool wood = abs(metal-.011)<.002 || (abs(metal-.041)<.0007 && abs(rough-.47)<.01);
	if (wood) {
		float fibre = grain.r + .48 * (texture(finish_map,st*vec2(.6,.92)).r-.5);
		base *= vec3(1.1,1.035,1.05) * (1.0+fibre*.78);
		rough -= .14*fibre;
		if (metal>.039) {
			vec2 desk = abs(pos.zx-vec2(0.,.096));
			float housing = max(desk.x-.43,desk.y-.120);
			float bank = max(abs(pos.z)-.313,abs(pos.x+.115)-.075);
			float valve = length(pos.zx-vec2(-.523,-.070))-.111;
			float gate = max(abs(pos.z-.533)-.08,abs(pos.x+.044)-.14);
			float chart = max(abs(pos.z+.772)-.134,abs(pos.x+.082)-.094);
			float clip = max(abs(pos.z-.760)-.12,abs(pos.x+.061)-.153);
			float lamp = length(pos.zx-vec2(-.796,.117))-.070;
			float edge = min(min(valve,gate), min(bank,housing));
			edge = min(edge, min(lamp, min(chart,clip)));
			shade *= mix(.29,1.,smoothstep(-.015,.046,edge));
			shade *= mix(.70,1.,smoothstep(-.04,.16,edge));
		}
	} else if (abs(metal-.021)<.002) {
		float hide = texture(finish_map,st*4.2).g-.5;
		base *= 1.0 + .46*hide + .25*grain.g;
		rough = rough - .22*hide;
	} else {
		base *= 1.+grain.b*.18;
		rough += grain.r*.12 + grain.b*.05;
	}
	// Soft bounce inside the footwell, warm local pool under the green shade.
	float pool = (1.0-smoothstep(.04,.31,length(pos-vec3(.002,.04,-.772)))) * n.y;
	shade *= mix(.56,1.,smoothstep(-.44,.04,pos.y));
	ALBEDO = base * shade;
	ROUGHNESS = clamp(rough,.29,.88);
	METALLIC = metal;
	SPECULAR = .32;
	EMISSION = base * vec3(1.0,.73,.35) * pool * (.19+.78*lamplight);
	if (UV.y<.10) {
		EMISSION += base * (UV.y<.05 ? 1.25 : .56) * (1.+.60*lamplight);
	}
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	ALBEDO = linear_to_display(ALBEDO);
	EMISSION = linear_to_display(EMISSION);
#endif
}

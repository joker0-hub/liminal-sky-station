shader_type spatial;
#include "compat_color.gdshaderinc"

uniform sampler2D artwork : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float lamplight = 0.0;
varying vec3 p;
void vertex() {
	p = VERTEX;
}
void fragment() {
	vec3 paint = texture(artwork,UV).rgb;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	paint = display_to_linear(paint);
#endif
	if (UV.y < .25) {
		// Opaque enamel, crystal highlights and a shaded lip in one pass.
		vec2 xy = fract(UV*4.)*2.-1.;
		float rr = dot(xy,xy);
		float gloss = pow(max(.0, dot(normalize(vec3(.34,-.80,.52)),
				normalize(vec3(xy,1.1)+.16*VIEW))), 12.);
		float rim = smoothstep(.65,1.,rr);
		paint *= (1.-.49*rim) * (1.-.14*xy.y);
		ALBEDO = paint * (.75-.41*lamplight);
		EMISSION = paint * vec3(1.,.84,.58)*(.21+.53*lamplight) + vec3(.065,.104,.13)*gloss;
		ROUGHNESS = .43;
		SPECULAR = .09;
	} else {
		float pool = 1.0 - smoothstep(.01,.29,length(p-vec3(.0,.04,-.772)));
		ALBEDO = paint*vec3(.94,.95,.98);
		EMISSION = paint*vec3(1.,.69,.32)*(.055+pool*(.19+.78*lamplight));
		SPECULAR = .14;
		ROUGHNESS = .63;
	}
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	ALBEDO = linear_to_display(ALBEDO);
	EMISSION = linear_to_display(EMISSION);
#endif
}

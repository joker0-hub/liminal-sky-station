shader_type canvas_item;
render_mode unshaded, blend_disabled;

// WebGL MSAA resolves geometry coverage but not subpixel highlights.
// Filter local outliers along an edge, leaving flat areas and UI alone.
uniform sampler2D scene_color : hint_screen_texture, repeat_disable, filter_linear;
const vec3 LUMA = vec3(.299, .587, .114);

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 p = SCREEN_PIXEL_SIZE;
	vec3 center = textureLod(scene_color, uv, 0.).rgb;
	vec3 w = textureLod(scene_color, uv - vec2(p.x, 0.), 0.).rgb;
	vec3 e = textureLod(scene_color, uv + vec2(p.x, 0.), 0.).rgb;
	vec3 n = textureLod(scene_color, uv - vec2(0., p.y), 0.).rgb;
	vec3 s = textureLod(scene_color, uv + vec2(0., p.y), 0.).rgb;
	float y = dot(center, LUMA);
	vec4 l = vec4(dot(w, LUMA), dot(e, LUMA), dot(n, LUMA), dot(s, LUMA));
	float high = max(y, max(max(l.x, l.y), max(l.z, l.w)));
	float low = min(y, min(min(l.x, l.y), min(l.z, l.w)));
	float contrast = high - low;
	vec2 curvature = abs(vec2(l.x + l.y, l.z + l.w) - 2. * y);
	vec2 along = curvature.yx + vec2(.012);
	along /= along.x + along.y;
	vec3 adjacent = .5 * ((w + e) * along.x + (n + s) * along.y);
	float isolated = abs(y - dot(l, vec4(.25))) / max(contrast, .01);
	float blend = smoothstep(.04, .16, contrast) * smoothstep(.13, .65, isolated);
	COLOR = vec4(mix(center, adjacent, blend * .63), 1.);
}

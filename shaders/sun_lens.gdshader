shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, depth_test_disabled, cull_disabled, fog_disabled, shadows_disabled;

uniform sampler2D depth_buffer : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec3 sun_from;
uniform float dusk_blend = 0.;
uniform float night_blend = 0.;
uniform float passing = 0.;
uniform float strength = 1.;
varying vec3 screen_sun;
varying float visibility;

void vertex() {
	POSITION = vec4(VERTEX.xy,1.,1.);
	vec3 local_sun = mat3(VIEW_MATRIX)*sun_from;
	vec4 clip = PROJECTION_MATRIX*vec4(local_sun,0.);
	// Godot applies a per-renderer Y flip in the projection matrix.
	screen_sun = vec3(clip.xy / max(.001,clip.w)*.5+.5,clip.w);
	visibility = 1.-night_blend;
}

float aperture(vec2 uv) {
	float z = textureLod(depth_buffer,uv,0.).r;
	return 1.-smoothstep(.00001,.00013,z);
}

void fragment() {
	vec2 sun = screen_sun.xy;
	vec2 edge = min(sun,1.-sun);
	float within = smoothstep(.0,.11,min(edge.x,edge.y));
	if (within<.001 || screen_sun.z<.01 || visibility<.01) discard;
	vec2 aspect = vec2(VIEWPORT_SIZE.x/VIEWPORT_SIZE.y,1.);
	vec2 axis = (sun-.5)*aspect;
	vec2 uv = (SCREEN_UV-.5)*aspect;
	vec2 delta = axis-uv;
	float radius = length(delta);
	float mask = aperture(sun)*.2;
	for (int i=0;i<8;i++) {
		float t = float(i)*.785398;
		mask += .10*aperture(sun+.005*vec2(cos(t),sin(t))/aspect);
	}
	float level = strength*within*visibility*(1.-.65*passing);
	vec3 tint = mix(vec3(1.,.845,.598),vec3(1.,.605,.32),dusk_blend);
	// Only a soft source. No reflected discs in the lower half of the image.
	float corona = .097*exp(-radius*11.)+.211*exp(-radius*47.);
	float shafts = 0.;
	if (radius<.46 && radius>.005) {
		// Integrate visibility along the line to the light, never through a
		// near object. This also works where volumetric fog isn't available.
		float jitter = fract(dot(floor(FRAGCOORD.xy),vec2(.754877666,.56984029)));
		for (int i=0;i<12;i++) {
			float t = (float(i)+jitter)/12.;
			shafts += aperture(mix(SCREEN_UV,sun,t*.94));
		}
		shafts *= .0031*smoothstep(.005,.046,radius)*(1.-smoothstep(.11,.46,radius));
		float depth = textureLod(depth_buffer,SCREEN_UV,0.).r;
		shafts *= 1.-smoothstep(.009,.037,depth);
	}
	ALBEDO = tint*(corona*mask + shafts)*level;
	ALPHA = 1.;
}

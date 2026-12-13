// Linear height data, not base colour. R wood, G hide, B mineral, A woven twill.
uniform sampler2D finish_atlas : filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool fine_detail = false;

// Project in local space. Surfaces stay attached when the train rolls or a prop is rotated.
vec4 finish_project(vec3 p, vec3 n) {
	vec3 w = n * n;
	w *= w;
	w /= max(dot(w, vec3(1.0)), 0.0001);
	return texture(finish_atlas, p.zy).rgba * w.x
		+ texture(finish_atlas, p.xz).rgba * w.y
		+ texture(finish_atlas, p.xy).rgba * w.z - vec4(0.5);
}

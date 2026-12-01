// The x-ray skeleton as the impact frame sees it (ImpactMasks): plain, unlit, bright where a bone
// faces you and dark at its edges, so the ink can outline each bone.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

void fragment() {
	ALBEDO = vec3(abs(dot(normalize(NORMAL), normalize(VIEW))));
}

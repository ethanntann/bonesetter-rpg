// X-ray muscle and tendon across a stuck joint: a red, fibrous muscle belly tapering into a pale
// tendon (UV.y 0 = the body end, 1 = where the tendon inserts; UV2.x = how much of it is belly).
// Fibres run along it; under strain they heat toward orange with a pulse running down them, and
// when it's handled too roughly it flickers white. Seen through the flesh and bones (x-ray).
shader_type spatial;
render_mode unshaded, blend_mix, depth_test_disabled, depth_draw_never, cull_back;

uniform float alpha = 0.0;                       // already includes how far into x-ray
uniform float heat = 0.0;                        // 0..1 strain
uniform float rough = 0.0;                       // 0..1 handled too roughly
uniform vec3 muscle_color : source_color = vec3(0.62, 0.1, 0.09);
uniform vec3 fibre_color : source_color = vec3(0.95, 0.32, 0.22);
uniform vec3 tendon_color : source_color = vec3(0.93, 0.88, 0.8);
uniform vec3 hot_color : source_color = vec3(1.0, 0.62, 0.22);

varying float belly;

void vertex() {
	belly = UV2.x;
}

float hash(float x) {
	return fract(sin(x * 91.7) * 43758.5453);
}

void fragment() {
	float u = UV.x * 16.0;                       // fibre lanes around it
	float lane = floor(u);
	float wob = sin(UV.y * 9.0 + hash(lane) * 6.28) * 0.18;
	float fibre = 1.0 - smoothstep(0.0, 0.32, abs(fract(u + wob) - 0.5) * 2.0 - 0.5);
	float rim = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 1.6);
	// strain: a pulse runs from the muscle toward the tendon, faster the harder it's pulled
	float pulse = 0.5 + 0.5 * sin(UV.y * 18.0 - TIME * (4.0 + 14.0 * heat));
	vec3 muscle = mix(muscle_color * 0.75, fibre_color, fibre * 0.7);
	muscle = mix(muscle, hot_color, heat * (0.45 + 0.35 * pulse * fibre));
	vec3 tendon = mix(tendon_color * 0.8, tendon_color, fibre);
	tendon = mix(tendon, hot_color, heat * 0.3);
	vec3 c = mix(tendon, muscle, belly);
	c += rim * mix(vec3(0.25, 0.08, 0.06), hot_color * 0.6, heat);
	c = mix(c, vec3(1.0), rough * (0.5 + 0.5 * sin(TIME * 40.0)));
	ALBEDO = c;
	// see-through in the middle, denser at the edges, so it reads as a rounded body
	ALPHA = alpha * clamp(0.7 + 0.3 * rim + 0.1 * fibre, 0.0, 1.0);
}

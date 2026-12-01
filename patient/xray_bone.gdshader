// X-ray bones: pale, softly glowing bone that fades in with the x-ray, glows gold around the joint
// being cracked, and shows red fracture lines spreading from where a bone breaks.
shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_back, specular_disabled;

uniform float strength = 0.0;                    // how far into x-ray (0 hidden .. 1)
uniform vec3 bone_color : source_color = vec3(0.93, 0.89, 0.78);
uniform vec3 hot_color : source_color = vec3(1.0, 0.72, 0.22);
uniform vec3 hot_point;                          // the joint being cracked (world)
uniform float hot_radius = 0.0;                  // 0 = none
uniform vec3 crack_color : source_color = vec3(1.0, 0.1, 0.05);
uniform vec3 crack_point;                        // where a bone broke (world)
uniform float crack_radius = 0.0;                // how far the fracture lines have spread
uniform float crack_amount = 0.0;                // 0 = no fracture

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float hash(vec3 p) {
	return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453);
}

// smooth value noise
float noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

// thin jagged lines: where two noise layers cross the middle
float cracks(vec3 p) {
	float n = noise(p * 28.0) * 0.75 + noise(p * 90.0) * 0.25;
	return 1.0 - smoothstep(0.02, 0.07, abs(n - 0.5));
}

void fragment() {
	float hot = 0.0;
	if (hot_radius > 0.0) {
		hot = 1.0 - smoothstep(hot_radius * 0.3, hot_radius, distance(world_pos, hot_point));
	}
	// a little rim light so the bone's shape reads against the dark
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	vec3 albedo = mix(bone_color, hot_color, hot);
	vec3 emit = mix(bone_color * (0.25 + 0.5 * rim), hot_color * 2.0, hot);
	if (crack_amount > 0.0 && crack_radius > 0.0) {
		float d = distance(world_pos, crack_point);
		float near = 1.0 - smoothstep(crack_radius * 0.6, crack_radius, d);
		float line = cracks(world_pos) * near * crack_amount;
		float bruise = (1.0 - smoothstep(0.0, crack_radius, d)) * crack_amount * 0.45;
		albedo = mix(albedo, crack_color * 0.5, max(line, bruise));
		emit = mix(emit, crack_color * 3.0, line) + crack_color * bruise * 0.6;
	}
	ALBEDO = albedo;
	EMISSION = emit;
	ROUGHNESS = 0.7;
	ALPHA = strength;
}

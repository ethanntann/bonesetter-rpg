// The title page: a sheet of the same paper as your case notes (scroll_paper.gdshader): its colour,
// long fibres and soft blotches, darkening toward the edges like an old sheet, with a band of shadow
// top and bottom where it would curl onto its rods.
shader_type canvas_item;

uniform vec3 paper : source_color = vec3(0.90, 0.84, 0.70);
uniform float grain = 0.045;              // how much the paper's own grain shows
uniform float edge = 0.38;               // how much darker the edges are
uniform float curl = 0.06;               // the curl's shadow, top and bottom (share of the height)
uniform vec2 aspect = vec2(16.0, 9.0);

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	vec2 p = UV * aspect;
	float fibres = noise(vec2(p.x * 2.5, p.y * 12.0)) * 0.6 + noise(vec2(p.x * 6.0, p.y * 24.0)) * 0.4;
	float blotch = noise(p * 0.9) * 0.6 + noise(p * 2.3) * 0.4;
	vec3 c = paper * (1.0 - grain * (fibres - 0.5) * 2.0) * (1.0 - grain * 1.4 * (blotch - 0.5));
	vec2 d = abs(UV - 0.5) * 2.0;
	float vignette = smoothstep(0.55, 1.15, length(d * vec2(0.9, 1.0)));
	c *= 1.0 - edge * vignette;
	float rolled = smoothstep(curl, 0.0, UV.y) + smoothstep(1.0 - curl, 1.0, UV.y);
	c *= 1.0 - 0.45 * rolled;
	COLOR = vec4(c, 1.0);
}

// The night through the moon window (MoonWindow): a gradient, a moon with its glow, and stars, drawn by
// the direction you look through the glass, as if endlessly far away. There is nothing behind it, so
// however near the window you stand, or from whatever side you look, it has no edges to find.
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;

uniform vec3 high : source_color = vec3(0.039, 0.070, 0.188);     // the sky up high...
uniform vec3 low : source_color = vec3(0.185, 0.250, 0.455);      // ...and down low
uniform vec2 from_to = vec2(0.36, -0.22);                         // how high you look (sine) where it's all one, and all the other
uniform vec3 moon_way = vec3(0.1, 0.17, -1.0);
uniform float moon_size = 0.065;                                  // its radius (radians)
uniform vec3 moon_color : source_color = vec3(0.96, 0.94, 0.86);
uniform vec3 moon_seas : source_color = vec3(0.70, 0.69, 0.66);
uniform vec3 glow_color : source_color = vec3(0.56, 0.66, 0.95);
uniform float star_cells = 26.0;                                  // stars' spacing (cells per radian)
uniform float bright = 1.0;

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

float clouds(vec2 p) {
	return 0.55 * noise(p) + 0.3 * noise(p * 2.1 + 7.0) + 0.15 * noise(p * 4.3 + 19.0);
}

void fragment() {
	vec3 look = normalize((INV_VIEW_MATRIX * vec4(VERTEX, 0.0)).xyz);
	vec3 c = mix(low, high, smoothstep(from_to.y, from_to.x, look.y));

	// stars: one in some of the cells of a grid over the sky, each its own size and brightness, twinkling a little
	float climb = asin(clamp(look.y, -1.0, 1.0));
	vec2 at = vec2(atan(look.x, -look.z) * cos(climb), climb) * star_cells;   // (narrowing overhead, or they'd stretch there)
	vec2 cell = floor(at);
	float pick = hash(cell + 3.7);
	if (pick > 0.45) {
		vec2 in_cell = vec2(0.2) + 0.6 * vec2(hash(cell + 11.3), hash(cell + 27.9));
		float size = mix(0.035, 0.085, pow(hash(cell + 5.1), 4.0));
		float px = max(fwidth(at.x), fwidth(at.y));
		float d = length(fract(at) - in_cell);
		float star = 1.0 - smoothstep(0.0, max(size, px * 1.3), d);
		float twinkle = 0.85 + 0.15 * sin(TIME * (0.6 + 1.8 * pick) + pick * 60.0);
		c += star * twinkle * mix(0.25, 1.0, hash(cell + 41.0)) * vec3(0.85, 0.9, 1.0) * smoothstep(-0.08, 0.1, look.y);
	}

	// the moon, over them
	vec3 m = normalize(moon_way);
	vec3 side = normalize(cross(vec3(0.0, 1.0, 0.0), m));
	vec3 up = cross(m, side);
	vec2 face = vec2(dot(look, side), dot(look, up)) / moon_size;
	float ahead = step(0.0, dot(look, m));
	float r = length(face);
	float soft = max(fwidth(r), 0.015);
	float disc = ahead * (1.0 - smoothstep(1.0 - soft, 1.0 + soft * 0.5, r));
	vec3 moon = mix(moon_color, moon_seas, smoothstep(0.42, 0.74, clouds(face * 1.7 + 41.0)) * 0.7);
	moon *= 1.0 - 0.16 * r * r;
	c += ahead * glow_color * (0.30 * exp(-max(r - 1.0, 0.0) * 1.3) + 0.12 * exp(-max(r - 1.0, 0.0) * 0.45));
	c = mix(c, moon, disc);
	ALBEDO = c * bright;
}

// An anime impact frame: for an instant the whole picture turns to ink (light areas white, dark areas
// black, a hard threshold, no greys; it can flip inverted, white on black); the patient turns flat ink
// with their skeleton showing through (masks from ImpactMasks). ScreenEffects plays a few of these
// frames in a row. On top of the ink, any of these (each on or off). They all play out while the ink
// holds (fx_t, seconds since the hit, out of fx_len) and are gone before it fades:
//   bolt      a bolt of lightning strikes down behind the patient through the hit, forking; it grows
//             down from the top (reach) and each frame re-jags it (seed)
//   shock     a shockwave: two rings race out over the table's plane from the hit, bending the
//             picture as they pass, each with a thin bright rim
//   lines     speed lines: fine hairlines rushing in toward the hit from the edges, re-drawn each frame
// (A thrust's flesh ripple is the skin's own: PatientLooks.ripple, skin_ripple.gdshader.)
shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float amount = 0.0;         // 0 the picture as it is .. 1 all ink
uniform float invert = 0.0;         // 0 black ink on white .. 1 white on black
uniform vec2 center = vec2(0.5);    // where it hit (0..1 across the screen): the bolt passes through it
uniform float threshold = 0.42;     // brighter than this turns white
uniform float bolt = 0.0;           // how strong the bolt shows (0 none .. 1 full)
uniform float reach = 1.0;          // how far down the screen the bolt has come (0 top .. 1 bottom)
uniform float seed = 0.0;           // a new shape of bolt each frame
uniform float aspect = 1.777;       // the screen's width / height (so the bolt keeps its width)
uniform float width = 0.006;        // the bolt's core half-width (of the screen's height)
uniform sampler2D body_mask : filter_linear;   // where the patient's body is (alpha), from ImpactMasks
uniform sampler2D bone_mask : filter_linear;   // their skeleton (alpha; red: bright facing you, dark at the edges)
uniform float masks = 0.0;          // 1 when those are drawn (else no body, no skeleton)
uniform float fx_t = 0.0;           // seconds since the hit (real time)
uniform float fx_len = 0.25;        // how long the ink holds before it starts to fade back to the picture (seconds): the effects play out within that, and are gone before the colour comes back
uniform float shock = 0.0;          // which effects are on (0 / 1): see the top
uniform float lines = 0.0;


float hash(float n) {
	n = fract((n + seed * 17.31) * 0.1031);
	n *= n + 33.33;
	n *= n + n;
	return fract(n);
}

// straight segments between random points (the kinks of lightning): its value and slope at x
vec2 kinks(float x) {
	float i = floor(x);
	float a = hash(i);
	float b = hash(i + 1.0);
	return vec2(mix(a, b, fract(x)) * 2.0 - 1.0, (b - a) * 2.0);
}

// a few sizes of kink on top of each other: the offset at a height and its slope there
vec2 jag(float y, float s) {
	vec2 a = kinks(y * 5.0 + s);
	vec2 b = kinks(y * 13.0 + s + 31.0);
	vec2 c = kinks(y * 34.0 + s + 57.0);
	return vec2(a.x * 0.07 + b.x * 0.03 + c.x * 0.01, a.y * 0.35 + b.y * 0.39 + c.y * 0.34);
}

// how near a point is to a line, given how far across it is and the line's slope there: 1 on .. 0 off
float stroke(float dx, float slope, float w) {
	float d = abs(dx) / sqrt(1.0 + slope * slope);
	return 1.0 - smoothstep(w, w * 1.5, d);
}

// a smooth curve that starts fast and eases to a stop: 0 at 0, 1 at 1
float ease_out(float x) {
	x = clamp(x, 0.0, 1.0);
	return 1.0 - (1.0 - x) * (1.0 - x) * (1.0 - x);
}

void fragment() {
	vec2 asp = vec2(aspect, 1.0);
	vec2 rel = (SCREEN_UV - center) * asp;              // from the hit, in screen heights
	vec2 out_dir = normalize(rel + vec2(1e-5)) / asp;   // ...and the way out from it, in screen UV
	vec2 uv = SCREEN_UV;

	float k = fx_t / fx_len;                            // how far through the impact (0..1)
	float alive = 1.0 - smoothstep(0.85, 1.0, k);       // everything is gone before the ink starts to fade

	// shockwave: two rings over the table's plane (squashed tall), bending the picture where they pass
	float plane_r = length(rel * vec2(1.0, 1.7));
	float rim = 0.0;
	for (int i = 0; i < 2; i++) {
		float tt = k - float(i) * 0.18;
		float life = clamp(tt / 0.8, 0.0, 1.0);
		float on = shock * alive * step(0.0, tt) * (1.0 - life * 0.6) * (i == 0 ? 1.0 : 0.55);
		float d = (plane_r - ease_out(life) * 0.95) / 0.05;
		uv += out_dir * on * 0.03 * d * exp(-d * d);             // a lens: pushed out ahead, pulled in behind
		rim += on * exp(-pow((plane_r - ease_out(life) * 0.95) / 0.004, 2.0));
	}

	vec3 c = texture(screen_tex, uv).rgb;
	float light = dot(c, vec3(0.299, 0.587, 0.114));
	float ink = smoothstep(threshold - 0.03, threshold + 0.03, light);     // 1 white, 0 black
	float v = mix(ink, 1.0 - ink, invert);

	vec2 p = vec2(SCREEN_UV.x * aspect, SCREEN_UV.y);
	float shown = step(p.y, reach);                                         // (only down to its tip)
	float tip = 1.0 + 1.5 * (1.0 - smoothstep(0.0, 0.08, reach - p.y));     // (thicker at the tip, still striking)
	// the main bolt runs top to bottom through the hit
	vec2 j = jag(p.y, 0.0);
	float x = center.x * aspect + j.x - jag(center.y, 0.0).x;
	float core = stroke(p.x - x, j.y, width * tip) * shown;
	// forks: a few thinner bolts that leave the main one and run down to one side, thinning out
	for (int i = 0; i < 3; i++) {
		float fi = float(i);
		float y0 = 0.15 + 0.6 * hash(fi * 3.1 + 11.0);
		float len = 0.12 + 0.18 * hash(fi * 5.7 + 13.0);
		float lean = (hash(fi * 2.3 + 17.0) < 0.5 ? -1.0 : 1.0) * (0.5 + 0.6 * hash(fi + 19.0));
		float along = (p.y - y0) / len;
		float on = step(0.0, along) * step(along, 1.0) * shown;
		vec2 fj = jag(p.y, 40.0 + fi * 9.0);
		float from = center.x * aspect + jag(y0, 0.0).x - jag(center.y, 0.0).x;
		float bx = from + lean * (p.y - y0) + (fj.x - jag(y0, 40.0 + fi * 9.0).x) * 0.5;
		core = max(core, stroke(p.x - bx, lean + fj.y * 0.5, width * 0.6 * (1.0 - along * 0.8)) * on);
	}
	// the bolt flips the ink under it (white across black, black across white), and passes behind the body
	float body = masks * smoothstep(0.3, 0.7, texture(body_mask, SCREEN_UV).a);
	v = mix(v, 1.0 - v, core * bolt * (1.0 - body));
	// the body goes flat, the other colour from the frame (white on a dark frame, black on an inverted
	// one), and its skeleton shows through it in the frame's colour, each bone outlined at its edges
	vec4 bm = texture(bone_mask, SCREEN_UV);
	float bone = masks * smoothstep(0.3, 0.7, bm.a) * smoothstep(0.22, 0.34, bm.r);
	float flat_body = 1.0 - invert;
	v = mix(v, flat_body, body);
	v = mix(v, 1.0 - flat_body, bone);
	// without the patient to draw: a white burst where it hits, once the bolt has got there
	float r = length((SCREEN_UV - center) * vec2(aspect, 1.0));
	v = max(v, (1.0 - smoothstep(0.0, 0.06, r)) * step(center.y, reach) * bolt * (1.0 - masks));
	vec3 col = mix(c, vec3(v), amount);

	// the shockwave's rims
	col = mix(col, vec3(1.0, 0.96, 0.88), clamp(rim * 0.85, 0.0, 1.0));

	// speed lines: hairlines rushing in from the edges toward the hit, new ones every frame
	if (lines > 0.0) {
		float count = 420.0;
		float ang = (atan(rel.y, rel.x) / TAU + 0.5) * count;
		float id = floor(ang);
		float flick = floor(k * 8.0);                           // (new lines several times over the impact)
		float h = hash(id * 1.7 + flick * 13.1);
		float there = step(h, 0.5);
		float at = 0.2 + 0.6 * hash(id * 3.3 + flick * 7.7);          // where in its slice the line runs
		float px = abs(fract(ang) - at) * (TAU / count) * length(rel) / SCREEN_PIXEL_SIZE.y;   // off the line, in pixels
		float r0 = 0.14 + 0.16 * hash(id * 5.1 + flick * 3.9);         // how near the hit it reaches
		float line = there * (1.0 - smoothstep(0.25, 0.9, px)) * smoothstep(r0, r0 + 0.1, length(rel));
		float life = lines * alive;
		col = mix(col, hash(id + 0.5) < 0.25 ? vec3(0.06) : vec3(1.0), line * life * 0.9);
	}
	COLOR = vec4(col, 1.0);
}

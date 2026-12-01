// The paper of your case notes (CaseScroll): flat as far as it's unrolled (`open`, along +x from the
// slips), and beyond that wound onto the rod in a spiral sitting on its face. The innermost turn lies
// on the rod (`core`) and each turn outside it is a paper's thickness bigger (`tighten`), so the roll
// is fat when shut and thin when open, and the sheet always leaves it at a tangent. The sheet is
// longer than the page: the spare stays wound, so the rod is never bare. The writing (a viewport's
// picture) is inked onto the page's front.
shader_type spatial;
render_mode cull_disabled;

uniform float open = 0.4;                // how much of its length is unrolled (metres)
uniform float total = 0.53;              // the sheet's whole length (metres): the page and the spare
uniform float core = 0.0115;             // the rod's radius: the innermost turn (metres)
uniform float tighten = 0.012;           // the roll's radius grows this much per metre wound on (metres)
uniform vec3 paper : source_color = vec3(0.90, 0.84, 0.70);
uniform sampler2D writing : source_color, filter_linear_mipmap;
uniform float glow = 0.3;                // how much it shows without light on it (you read it in a dim room)
uniform float grain = 0.07;              // how much the paper's own grain shows (0 none): long fibres, soft blotches

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// smooth noise, 0..1
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

// handmade paper: fibres lying mostly along its length, a few of them darker, and slow blotches of
// thicker and thinner pulp (-1 darker .. 1 lighter)
float paper_grain(vec2 uv) {
	float fibres = noise(uv * vec2(14.0, 260.0)) * 0.6 + noise(uv * vec2(40.0, 520.0) + 7.0) * 0.4;
	float blotch = noise(uv * vec2(5.0, 3.5) + 3.0);
	float fleck = smoothstep(0.86, 0.97, noise(uv * vec2(55.0, 230.0) + 19.0));
	return (fibres - 0.5) * 1.2 + (blotch - 0.5) * 1.0 - fleck * 1.4;
}

void vertex() {
	float wound = VERTEX.x - open;                   // how far into the roll this point is
	if (wound > 0.0) {
		float wound_on = max(total - open, 0.0001);  // how much is wound on in all
		float rim = core + tighten * wound_on;       // the roll's radius where the sheet leaves it
		float r = core + tighten * clamp(wound_on - wound, 0.0, wound_on);
		float a = log(rim / r) / tighten;            // how far round: each bit of length turns it by length / radius
		VERTEX.x = open + r * sin(a);
		VERTEX.z = rim - r * cos(a);
		NORMAL = vec3(-sin(a), 0.0, cos(a));         // (its face turns in toward the middle of the roll)
	}
}

void fragment() {
	vec3 c = paper * (1.0 + grain * paper_grain(UV));
	if (FRONT_FACING) {
		if (UV.x <= 1.0) {                           // (the page: the spare beyond it is bare)
			vec4 ink = texture(writing, UV);
			c = mix(c, ink.rgb, ink.a);
		}
	} else {
		c *= 0.86;
	}
	ALBEDO = c;
	ROUGHNESS = 0.95;
	EMISSION = c * glow;
}

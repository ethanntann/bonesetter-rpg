// Skin ripple: drawn over the patient's skin as an extra pass (one per skin material, so it wears that
// skin's own colour). A wave of flesh runs out over the body from a point: the skin under the crest is
// drawn again, pushed out along its own surface, so the swelling stands proud of the body and moves
// over it. Away from the crest nothing is drawn (the skin below shows as it is). Off when height is 0.
// The flesh is lifted straight up, the same at the same place whichever face it belongs to: the model's
// faces are flat-shaded, each with its own corners, and pushing each along its own normal tore them apart.
// The crest's leading side catches the light, its trailing side falls into shade (from above, as
// you lean over them, that shade is most of what shows).
shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_back;

uniform vec3 center;                     // where it started (world)
uniform float radius = 0.0;              // how far out the crest has run (metres)
uniform float width = 0.09;              // the crest's half-width (metres)
uniform float height = 0.0;              // how far the crest stands out (metres; 0: off)
uniform vec4 albedo : source_color = vec4(1.0);          // the skin's own colour...
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform float use_tex = 0.0;             // ...and its texture, if it has one (1)

varying float crest;
varying float ahead;                     // which side of the crest: + ahead of it, - behind

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float d = (distance(w, center) - radius) / width;
	crest = height > 0.0 ? exp(-d * d) : 0.0;
	ahead = clamp(d, -1.0, 1.0);
	VERTEX += (inverse(MODEL_MATRIX) * vec4(0.0, crest * height, 0.0, 0.0)).xyz;   // (straight up, in the model's own units)
}

void fragment() {
	if (crest < 0.04) {
		discard;
	}
	vec4 c = albedo * mix(vec4(1.0), texture(albedo_tex, UV), use_tex);
	ALBEDO = c.rgb * (1.0 + 0.2 * crest * max(ahead, 0.0) - 0.5 * crest * max(-ahead, 0.0));   // (seen from above a lift hardly shows: the shade behind the crest is what reads)
	ALPHA = c.a;
}

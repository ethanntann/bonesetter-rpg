// Skin flush: drawn over the patient's skin as an extra pass. Each stuck joint you've found shows an
// inflamed patch on its pressure point: a soft, warm swelling (smooth: a mottled one read as a
// checkerboard that swam with the view). Pressed, the skin there reddens: a
// blush spreading out from the patch, and pressed hard a band wrapping the whole joint.
// Blanch: where a limb runs into its stop the skin goes pale for a moment, then the colour returns.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back;

const int SPOTS = 5;
uniform vec4 origins[SPOTS];      // xyz: the pressure point the flush grows out of (world), w: the inflamed patch's radius
uniform vec4 seg_a[SPOTS];        // xyz: one end of the joint's stretch of bone (world), w: limb radius
uniform vec4 seg_b[SPOTS];        // xyz: the other end, w: how far the flush spreads over the skin
uniform float strengths[SPOTS];   // 0 = off .. 1 = full flush
uniform float swells[SPOTS];      // 0 = no inflamed patch .. 1 = angry
uniform vec3 facings[SPOTS];      // which way the skin at the pressure point faces (world): only skin facing
                                  // roughly that way shows the patch, so a limb lying over it stays clean
const int PARTS = 16;
uniform vec4 part_a[PARTS];       // the body's capsules: xyz one end (world), w radius...
uniform vec3 part_b[PARTS];       // ...and the other end
uniform int part_count = 0;
uniform int own_mask[SPOTS];      // the joint's own capsules (bit i: part i; 0: any skin). Each bit of skin belongs
                                  // to the capsule it's on (the nearest surface), and only the joint's own
                                  // show its patch and flush: not another limb lying across it, however close
uniform vec3 flush_color : source_color = vec3(0.9, 0.04, 0.03);
uniform vec3 swell_color : source_color = vec3(0.88, 0.2, 0.15);
uniform vec3 blanch_color : source_color = vec3(1.0, 0.97, 0.92);
uniform vec3 blanch_point;        // where (world)
uniform float blanch_radius = 0.0;
uniform float blanch_amount = 0.0; // 0 = none .. 1

varying vec3 world_pos;
varying vec3 world_normal;

// which capsule this skin is on: the one whose surface is nearest (-1 if none are given)
int body_part(vec3 p) {
	int best = -1;
	float best_d = 1e9;
	for (int i = 0; i < part_count; i++) {
		vec3 a = part_a[i].xyz;
		vec3 ab = part_b[i] - a;
		float t = clamp(dot(p - a, ab) / max(dot(ab, ab), 0.000001), 0.0, 1.0);
		float d = distance(p, a + ab * t) - part_a[i].w;
		if (d < best_d) {
			best_d = d;
			best = i;
		}
	}
	return best;
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float a = 0.0;
	float sw = 0.0;
	int part = body_part(world_pos);
	for (int i = 0; i < SPOTS; i++) {
		float s = strengths[i];
		float mine = (own_mask[i] == 0 || part < 0 || (own_mask[i] & (1 << part)) != 0) ? 1.0 : 0.0;   // its own skin only
		if (mine <= 0.0) {
			continue;
		}
		// the inflamed patch: soft-edged, a little uneven
		float r = max(origins[i].w, 0.001);
		float d0 = distance(world_pos, origins[i].xyz);
		float own = smoothstep(-0.15, 0.35, dot(normalize(world_normal), facings[i])) * mine;   // its own skin, facing out
		sw = max(sw, swells[i] * (1.0 - smoothstep(r * 0.2, r, d0)) * own);   // smooth, soft-edged
		if (s <= 0.0) {
			continue;
		}
		vec3 a = seg_a[i].xyz;
		vec3 ab = seg_b[i].xyz - a;
		float t = clamp(dot(world_pos - a, ab) / max(dot(ab, ab), 0.000001), 0.0, 1.0);
		// how far into the skin around the bone: 0 at the limb's surface
		float skin = max(distance(world_pos, a + ab * t) - seg_a[i].w, 0.0);
		float spread = max(seg_b[i].w, 0.001);
		// fuller near the joint end, fading toward the far end; only when pressed hard
		float band = (1.0 - smoothstep(spread * 0.3, spread, skin)) * (1.0 - 0.6 * t) * smoothstep(0.45, 1.0, s);
		// the blush around the mark, spreading out from it as the pressure builds
		float reach = 0.025 + 0.11 * s;
		float blush = (1.0 - smoothstep(reach * 0.35, reach, distance(world_pos, origins[i].xyz))) * own;
		float fall = max(blush, band * mine);
		a = max(a, s * fall);
	}
	float b = 0.0;
	if (blanch_amount > 0.0 && blanch_radius > 0.0) {
		b = blanch_amount * (1.0 - smoothstep(blanch_radius * 0.25, blanch_radius, distance(world_pos, blanch_point)));
	}
	float flush = clamp(a * 0.9, 0.0, 0.85);
	float swell = clamp(sw * 0.85, 0.0, 0.8);
	float pale = clamp(b * 0.8, 0.0, 0.8);
	vec3 red = mix(swell_color, flush_color, flush / max(flush + swell, 0.0001));
	float redness = max(flush, swell);
	ALBEDO = mix(red, blanch_color, pale / max(redness + pale, 0.0001));
	ALPHA = max(redness, pale);
}

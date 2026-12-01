class_name PatientGenerator
## Makes a new random patient for every visit: a name, a temperament, how much they tell you
## (every patient at least names the part of the body that hurts),
## 1 to 5 injuries, and how hard their body is to work with. `difficulty` 0..1 drives the numbers;
## it is random each visit and creeps up slowly the more patients you treat.

const FAMILY := ["Lin", "Gao", "Wu", "Zhao", "Chen", "Liu", "Sun", "Zhou", "Xu", "He", "Ma", "Song", "Han", "Feng", "Cao", "Yang", "Qin", "Bai"]
const ROLES := ["palace maid", "archive scribe", "imperial guard", "court musician", "tea master", "steward",
	"general", "silk weaver", "calligrapher", "stable master", "cook", "gardener", "minister of rites", "lantern keeper"]
## how much they tell you -> moods that fit
const MOODS := {
	"specific": ["Calm and chatty", "Talkative, knows exactly what hurts", "Patient and precise"],
	"region": ["Nervous. Tenses at any sudden move", "Anxious, unsure where it starts", "Restless and fidgety",
		"Stoic. Says only where it hurts", "Proud. Won't say much", "Quiet and guarded"],
}
const SIZE_RANGE := Vector2(0.85, 1.2)    # smallest and largest build
const DISLOCATIONS_FROM := 0.3            # patients this difficult or more may come in with a shoulder out
const MIN_INJURIES := 1
const MAX_INJURIES := 5
## what they look like: skin tones, and the colours of what they wear (dyed cloth of the court)
const SKIN_TONES := ["#f1d3b3", "#e8c19a", "#e3b98f", "#d9a97c", "#c68e62", "#a8734f"]
const TOPS := ["#34406b", "#3e7a63", "#b8892f", "#8c3b32", "#5d6b7a", "#c9b99a", "#6e4a7a", "#a85a3c", "#2f5a5f"]
const BOTTOMS := ["#3a3330", "#5a4636", "#2c3340", "#6b665e", "#40302a", "#2a2f2a"]
## roles only one kind of body comes in as (the rest: either)
const WOMEN_ONLY := ["palace maid", "silk weaver"]
const MEN_ONLY := ["imperial guard", "general"]
const ALL_JOINTS := ["arm1", "arm-1", "leg1", "leg-1", "neck", "twist", "bend", "arch", "pelvis", "knee1", "knee-1",
	"wrist1", "wrist-1", "ankle1", "ankle-1"]


## visit: how many patients you've treated before this one
static func make(visit: int) -> PatientProfile:
	var d := clampf(randf() * 0.7 + visit * 0.04, 0.0, 1.0)
	var talk := _talk(d)
	var size := randf_range(SIZE_RANGE.x, SIZE_RANGE.y)
	var role: String = ROLES.pick_random()
	var body: String = "woman" if role in WOMEN_ONLY else "man" if role in MEN_ONLY else ["woman", "man"].pick_random()
	return PatientProfile.new({
		"name": "%s, %s" % [FAMILY.pick_random(), role],
		"body": body,
		"look": random_look(),
		"mood": MOODS[talk].pick_random() + _build_words(size),
		"size": size,
		"count": randi_range(MIN_INJURIES, MAX_INJURIES),
		"pool": ALL_JOINTS,
		"cracks": Vector2i(2 if d < 0.75 else 3, 2 if d < 0.4 else 3),   # cracks each injury takes (min, max)
		"two_way": lerpf(0.0, 0.45, d),
		"threshold": lerpf(0.28, 0.44, d) * size,
		"need": 1,
		"lets_go": d < 0.8,
		"reflexes": ["breath", "pull"] if d < 0.3 else ["breath", "pull", "spasm"],
		"beat": lerpf(1.0, 0.72, d),
		"beats": 3 if d < 0.6 else 4,
		"tug_time": lerpf(2.4, 2.2, d),              # (with PullReflex.TAP_PULL: about five taps a second wins the
		"tug_drain": lerpf(0.4, 0.55, d),            # easiest, six and a half the hardest: PullReflex.taps_needed)
		"dislocation": 0.0 if d < DISLOCATIONS_FROM else lerpf(0.12, 0.3, inverse_lerp(DISLOCATIONS_FROM, 1.0, d)),
		"frail": lerpf(0.8, 1.25, d) / size,         # (harder patients and slighter builds overstretch sooner)
		"harm_limit": maxi(2, (4 if d < 0.4 else 3) - (1 if size < 0.9 else 0)),
		"hard": lerpf(0.9, 0.8, d) * sqrt(minf(size, 1.0)),
		"band": lerpf(0.3, 0.15, d),
		"rough": lerpf(1500.0, 900.0, d),
		"calm": lerpf(1400.0, 800.0, d),
		"tense": lerpf(0.0005, 0.0011, d),
		"shift": lerpf(0.0, 0.55, d),
		"talk": talk,
	})


## colours for someone: a skin tone, a top and a bottom
static func random_look() -> Dictionary:
	return {"skin": Color(SKIN_TONES.pick_random()), "top": Color(TOPS.pick_random()), "bottom": Color(BOTTOMS.pick_random())}


## how their build reads in the mood line
static func _build_words(size: float) -> String:
	if size < 0.92:
		return " · small and slight"
	if size > 1.1:
		return " · big and heavy"
	return ""


## easier patients tend to say exactly what's wrong; harder ones only where it hurts
static func _talk(d: float) -> String:
	return "specific" if randf() < 0.7 - 0.6 * d else "region"

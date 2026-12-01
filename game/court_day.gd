class_name CourtDay
extends RefCounted
## The game: one day at court. Five patients, made by hand, in order, each bringing something new:
## the first is for practice (Bo: the master teaches you the whole of the work on him, Tutorial),
## the last is the Emperor himself.
##   Win: the Emperor walks out loose. Your rank is the whole day's merit (RANKS).
##   Lose: the Emperor dies on your table (executed), or DISMISSED_AT patients die before he comes
##   (dismissed from court).
## It only keeps the day's score and says who's next; Treatment brings them in and shows the cards.

const DISMISSED_AT := 2                  # this many deaths before the Emperor and you're sent away
## the day's rank by its total merit: [at least, title]
const RANKS := [[1100, "Imperial physician"], [700, "Court bonesetter"], [300, "Apprentice"], [-1000000, "Back to the herb garden"]]

## the day, in order. Each: who they are, which joints are stuck and how many shifts each takes,
## the reflexes their body uses, how much they tell you, how many hurts a joint can take, how hard a
## stuck spot is to make give (threshold), what else is special about them, and how they look (body,
## and look: [skin, top, bottom] colours)
const DAY := [
	{"name": "Bo, stable boy", "mood": "Willing, if nervous", "joints": ["arm-1"], "cracks": Vector2i(2, 2),
		"reflexes": ["breath"], "talk": "specific", "harm_limit": 6, "threshold": 0.26, "frail": 0.5,
		"gentle": true, "tutorial": true, "body": "man", "look": ["#d9a97c", "#6b5a45", "#3a3330"]},   # for practice: the master's lessons (Tutorial)
	{"name": "Gao, imperial guard", "mood": "Patient and precise · big and heavy", "joints": ["leg1", "knee-1"],
		"cracks": Vector2i(2, 2), "reflexes": ["breath", "pull"], "talk": "specific", "harm_limit": 3,
		"threshold": 0.32, "size": 1.12, "body": "man", "look": ["#c68e62", "#8c3b32", "#2c2a2a"]},   # a hip and a knee, and the tug of war
	{"name": "Lin, archive scribe", "mood": "Talkative, knows exactly what hurts", "joints": ["arch", "bend"],
		"cracks": Vector2i(2, 2), "reflexes": ["breath"], "talk": "specific", "harm_limit": 3,
		"threshold": 0.3, "face_down": true, "body": "woman", "look": ["#e8c19a", "#5d6b7a", "#3a3330"]},   # face down: the back, put right with a thrust
	{"name": "Qin, minister of rites", "mood": "Proud. Won't say much", "joints": ["neck", "wrist-1"],
		"cracks": Vector2i(2, 3), "reflexes": ["breath", "pull", "spasm"], "talk": "region", "harm_limit": 3,
		"threshold": 0.36, "shift": 0.6, "body": "man", "look": ["#d9a97c", "#5b3a6e", "#2a2530"]},   # says only roughly where; the spasm; the tightness moves on
	{"name": "Qiu, the Emperor", "mood": "Impatient. Not to be kept waiting", "joints": ["arm-1", "knee1", "neck"],
		"cracks": Vector2i(2, 3), "reflexes": ["breath", "pull", "spasm"], "talk": "specific", "harm_limit": 2,
		"threshold": 0.4, "dislocated": true, "emperor": true, "body": "man", "look": ["#e3b98f", "#e2b23a", "#7a5a1a"]},   # a shoulder out of its socket, and two hurts kill: in imperial yellow
]

var active := false                      # a day is being played (off: endless random patients, or a demo)
var at := 0                              # which of the day's patients is on the table
var merit := 0                           # the day's merit so far
var deaths := 0
var results: Array = []                  # [name, walked out, merit] for each patient seen today


func begin() -> void:
	active = true
	at = 0
	merit = 0
	deaths = 0
	results.clear()


func count() -> int:
	return DAY.size()


## past the practice patient without the lessons (from the day's first card): he counts as seen, for nothing
func skip_lessons() -> void:
	if DAY[at].get("tutorial", false):
		results.append([DAY[at].name, true, 0])
		at += 1


## the patient on the table now
func spec() -> Dictionary:
	return DAY[at]


## the patient on the table now, made to order
func profile() -> PatientProfile:
	return make(DAY[at])


## a patient made to a DAY entry
static func make(d: Dictionary) -> PatientProfile:
	var p := PatientGenerator.make(0)
	p.display_name = d.name
	p.mood = d.mood
	p.pool.assign(d.joints)
	p.problem_count = (d.joints as Array).size()
	p.cracks = d.cracks
	p.two_way_chance = 0.0
	p.shift_chance = d.get("shift", 0.0)
	p.talk = d.talk
	p.need_reflexes = 1
	p.reflex_kinds.assign(d.reflexes)
	p.lets_go = not d.get("gentle", false)                # (a gentle patient always shows you a reflex)
	p.harm_limit = d.harm_limit
	p.threshold = d.threshold
	p.frail = d.get("frail", 1.0)
	p.size = d.get("size", 1.0)
	p.dislocation_chance = 1.0 if d.get("dislocated", false) else 0.0
	p.emperor = d.get("emperor", false)
	p.body = d.get("body", "")
	var look: Array = d.get("look", [])
	if look.size() == 3:
		p.look = {"skin": Color(look[0]), "top": Color(look[1]), "bottom": Color(look[2])}
	return p


## the patient on the table has gone (walked out loose, or died) with this much merit: what comes
## next. "next" (the next patient), "won", "executed" (the Emperor died) or "dismissed"
func done_visit(walked_out: bool, visit_merit: int) -> String:
	results.append([DAY[at].name, walked_out, visit_merit])
	merit += visit_merit
	if not walked_out:
		deaths += 1
	if DAY[at].get("emperor", false):
		active = false
		return "won" if walked_out else "executed"
	if deaths >= DISMISSED_AT:
		active = false
		return "dismissed"
	at += 1
	return "next"


## the day's rank for this much merit
static func rank(day_merit: int) -> String:
	for r: Array in RANKS:
		if day_merit >= int(r[0]):
			return r[1]
	return RANKS[-1][1]

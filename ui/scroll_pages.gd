class_name ScrollPages
extends Control
## What is written on your case notes (CaseScroll draws this onto the paper): five pages, one shown
## at a time.
##   The body       the to-do list (the parts with something stuck, crossed off as they come free)
##                  beside a hand-drawn figure, front and back, with a mark on each joint: a ring cut
##                  into one arc per shift it needs, inked in as you do them, and a red slash through
##                  it for each time you've hurt it; a tick once it's free
##   The patient    who they are, what they said was wrong, and the clues they've given since
##   The reckoning  where this visit's merit has come from
##   The ledger     everyone you've seen, how it ended and their merit
##   The method     how each thing is done, to look up when you've forgotten (METHOD): the game
##                  writes nothing on the screen about what to do next, so this is where it is
## The five marks at the top right are tabs: tab_at() says which is at a point, show_page() turns there.
## The game hands it plain facts (set_patient, set_case, note, log_visit); it only draws.

const SIZE := Vector2(1024, 730)                     # the page (pixels: the paper's shape)
const PAGES := ["The body", "The patient", "The reckoning", "The ledger", "The method", "Harder cases"]
const NUMERALS := ["一", "二", "三", "四", "五", "六"]       # the page marks, top right
## the last two pages: what the master teaches on the day's first patient (Tutorial), in the same order
## and words: [heading, what to do], in two columns of three. The method: the work on a joint, start
## to finish. Harder cases: the rest of his lessons, and what hurts
const METHOD := [
	["1 · Pin", "Right-click just above the joint: the upper chest for a shoulder, the hips for a hip, the thigh for a knee."],
	["2 · Take hold", "Hold left-click on the limb. Move slowly: rush it and they tense."],
	["3 · Range", "Find where it stops. A red bar short of the white bracket: stuck. Cyan: the other side's reach."],
	["4 · Pressure", "At the stop, hold Space. Keep it in the gold."],
	["5 · Reflexes", "Exhale Encore: tap Space on each dot. Tug of War: mash Space. Relax: let go, keep still, flick."],
	["6 · Shift", "When it opens, flick. Some joints take more than one try."],
]
const HARDER := [
	["Turning over", "Hold a shoulder or hip, press R or Q. The back is done face down."],
	["The thrust", "Stack both hands on the spot, hold Space, flick as they breathe out."],
	["Out of socket", "Pull to the stop with Space and line the needle up on the gold mark. Keep it there."],
	["Neck and waist", "Turned, not lifted. Pin the shoulders for the neck."],
	["What hurts", "Forcing past the bracket, pressing into the red, rushing. Too many strikes kill."],
	["On your own", "Most only say where it hurts. Feel both sides."],
]
const METHOD_LEFT := 3                               # entries in the left column
const METHOD_GAP := 44.0                             # between the two columns
const METHOD_SIZE := 25                              # the words' size
const MARGIN := 56.0
const INK := Color("#2a1a12")
const FAINT := Color("#6a4a32")
const RULE := Color("#8a6e48")
const RED := Color("#a8261c")
const GREEN := Color("#1f6a52")
const TAB := Vector2(38, 46)                         # a page mark's box: you click it to turn there
const MAX_NOTES := 4                                 # the latest clues kept
const MAX_LEDGER := 7                                # the latest patients shown
# where each joint is on the figure: [which figure ("front" / "back"), the point in ScrollFigure's box].
# Facing them, their left (keys ending 1) is on your right
const SPOTS := {
	"neck": ["front", Vector2(150, 102)],
	"arm1": ["front", Vector2(222, 140)], "arm-1": ["front", Vector2(78, 140)],
	"elbow1": ["front", Vector2(238, 222)], "elbow-1": ["front", Vector2(62, 222)],
	"leg1": ["front", Vector2(176, 332)], "leg-1": ["front", Vector2(124, 332)],
	"knee1": ["front", Vector2(181, 470)], "knee-1": ["front", Vector2(119, 470)],
	"wrist1": ["front", Vector2(250, 292)], "wrist-1": ["front", Vector2(50, 292)],
	"ankle1": ["front", Vector2(180, 584)], "ankle-1": ["front", Vector2(120, 584)],
	"twist": ["back", Vector2(150, 246)], "bend": ["back", Vector2(150, 298)], "arch": ["back", Vector2(150, 186)], "pelvis": ["back", Vector2(150, 338)],
}
const FIGURE_AT := {"front": Vector2(400, 104), "back": Vector2(700, 104)}   # each figure's top left on the page...
const FIGURE_SCALE := 0.9                            # ...and its size
const WANDER := 1.1                                  # how far a brush stroke strays from its line (pixels)
const RING := 21.0                                   # a joint mark's radius (in the figure's box)

signal changed                                       ## what's written has changed

var page := 0

var _name := ""
var _mood := ""
var _said := ""
var _notes: Array[String] = []
var _joints: Array = []                              # [{key, label, state, total, done, hurts}]
var _tally := {}                                     # {score, cracks, pains, flinches}
var _ledger: Array = []                              # [[name, walked out, merit]]
var _serif: Font
var _marks: Font


func _ready() -> void:
	size = SIZE
	var f := FontVariation.new()
	f.base_font = UiKit.SERIF
	f.fallbacks = [UiKit.cjk()]
	_serif = f
	_marks = UiKit.BRUSH


## a page mark's box on the page (top right, one per page)
func tab_rect(i: int) -> Rect2:
	return Rect2(Vector2(SIZE.x - MARGIN - (TAB.x + 6.0) * (NUMERALS.size() - i) + 6.0, 40), TAB)


## which page's mark is at a point on the page (-1 if none)
func tab_at(at: Vector2) -> int:
	for i in NUMERALS.size():
		if tab_rect(i).grow(6.0).has_point(at):
			return i
	return -1


## show a page
func show_page(n: int) -> void:
	page = clampi(n, 0, PAGES.size() - 1)
	_changed()


## what's written has changed: draw it again, and say so (CaseScroll has the paper redrawn)
func _changed() -> void:
	queue_redraw()
	changed.emit()




## who is on the table and what they said was wrong (a new patient: their clues start again)
func set_patient(display_name: String, mood: String, complaint: String) -> void:
	_name = display_name
	_mood = mood
	_said = complaint
	_notes.clear()
	_changed()


## a clue they gave: the latest few are kept, none twice
func note(text: String) -> void:
	if text in _notes:
		return
	_notes.append(text)
	if _notes.size() > MAX_NOTES:
		_notes.pop_front()
	_changed()


## the joints with something to show, each {key (GameData's), label (the part, as the to-do list
## says it), state ("free", "found": felt, "said": they told you which, "unknown": not known where,
## "hurt": not stuck, only hurt), total and done (shifts), hurts}, and the visit's tally so far
## {score, cracks, pains, flinches}
func set_case(joints: Array, tally: Dictionary) -> void:
	_joints = joints
	_tally = tally
	_changed()


## a visit ended: this patient, whether they walked out, and their merit
func log_visit(display_name: String, walked_out: bool, merit: int) -> void:
	_ledger.append([display_name, walked_out, merit])
	_changed()


## everything written on the pages about this visit and the ledger, as plain text (not the method: that never changes)
func text() -> String:
	var out: Array[String] = [_name, _mood, _said]
	out.append_array(_notes)
	for j: Dictionary in _joints:
		out.append("%s: %s, shifts %d of %d, hurt %d" % [j.label, j.state, j.done, j.total, j.hurts])
	out.append("Merit %d" % int(_tally.get("score", 0)))
	for v: Array in _ledger:
		out.append("%s: %s, %d" % [v[0], "walked out" if v[1] else "died", v[2]])
	return "\n".join(out)


# ---------------- drawing ----------------

func _draw() -> void:
	_header()
	match page:
		0:
			_body_page()
		1:
			_patient_page()
		2:
			_reckoning_page()
		3:
			_ledger_page()
		4:
			_method_page(METHOD)
		_:
			_method_page(HARDER)


func _write(at: Vector2, words: String, px: int, color := INK, font: Font = null, width := -1.0) -> void:
	draw_string(font if font else _serif, at, words, HORIZONTAL_ALIGNMENT_LEFT, width, px, color)


func _write_right(right: float, y: float, words: String, px: int, color := INK, font: Font = null) -> void:
	var f := font if font else _serif
	draw_string(f, Vector2(right - f.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x, y), words, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)


## the page's name, the page marks (this one in red) and a rule under them
func _header() -> void:
	_write(Vector2(MARGIN, 74), (PAGES[page] as String).to_upper(), 24, INK, UiKit.DISPLAY)
	for i in NUMERALS.size():
		var box := tab_rect(i)
		draw_rect(box, RED if i == page else Color(RULE, 0.6), false, 2.5 if i == page else 1.5)
		_write(box.position + Vector2(5, 33), NUMERALS[i], 28, RED if i == page else RULE, _marks)
	draw_line(Vector2(MARGIN, 90), Vector2(SIZE.x - MARGIN, 90), INK, 2.0)


# ---- the body

func _body_page() -> void:
	for which: String in FIGURE_AT:
		_figure(which)
		_write(FIGURE_AT[which] + Vector2(ScrollFigure.SIZE.x * FIGURE_SCALE / 2.0 - 22.0, 600), which, 18, FAINT)
	_write(Vector2(MARGIN, 128), "To do", 18, FAINT)
	var y := 178.0
	for entry: Array in _todo():
		var label: String = entry[0]
		var free: bool = entry[1]
		var color := FAINT if free else INK
		_write(Vector2(MARGIN, y), label, 30, color)
		var wide := _serif.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 30).x
		if free:
			draw_line(Vector2(MARGIN - 4, y - 10), Vector2(MARGIN + wide + 4, y - 10), color, 2.0)
		elif entry[2] != null:                           # a thread from the name to its mark on the figure
			_thread(Vector2(MARGIN + wide + 10, y - 10), entry[2])
		y += 58.0
	for j: Dictionary in _joints:
		var at: Variant = _spot(j.key)
		if at != null and j.state != "unknown":
			_mark(at, j)


## the to-do list: [label, free, where its mark is (null if it has none)], one per part of the body
func _todo() -> Array:
	var out: Array = []
	var index := {}
	for j: Dictionary in _joints:
		if j.state == "hurt":
			continue
		var at: Variant = _spot(j.key) if j.state != "unknown" else null
		if not index.has(j.label):
			index[j.label] = out.size()
			out.append([j.label, true, null])
		var e: Array = out[index[j.label]]
		e[1] = e[1] and j.state == "free"
		if e[2] == null and at != null and j.state != "free":
			e[2] = at
	return out


## where a joint is on the page (null if the figure has no place for it)
func _spot(key: String) -> Variant:
	if not SPOTS.has(key):
		return null
	return FIGURE_AT[SPOTS[key][0]] + (SPOTS[key][1] as Vector2) * FIGURE_SCALE


func _figure(which: String) -> void:
	var at: Vector2 = FIGURE_AT[which]
	for line: PackedVector2Array in ScrollFigure.MAIN:
		draw_polyline(_placed(line, at), INK, 4.0, true)
	for line: PackedVector2Array in ScrollFigure.PASS:
		draw_polyline(_placed(line, at), Color(INK, 0.5), 1.5, true)
	for line: PackedVector2Array in (ScrollFigure.FRONT if which == "front" else ScrollFigure.BACK):
		draw_polyline(_placed(line, at), Color(INK, 0.75), 2.0, true)
	if which == "back":
		var spine := _placed(ScrollFigure.SPINE, at)
		for i in range(0, spine.size() - 1, 2):
			draw_line(spine[i], spine[i + 1], Color(INK, 0.75), 2.0, true)


static func _placed(line: PackedVector2Array, at: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in line:
		out.append(at + p * FIGURE_SCALE)
	return out


## a joint's mark, drawn as a brush would: free, a tick; else a ring in one arc per shift (inked in as
## they're done: all thin and broken if you only know of it by their word, faint if it isn't stuck at
## all), with a red slash through it for each hurt
func _mark(at: Vector2, j: Dictionary) -> void:
	var r := RING * FIGURE_SCALE
	var hand := float((j.key as String).hash() % 97)     # (each joint's marks wobble their own way, the same every time)
	var slashes_at := at
	if j.state == "free":                            # (its hurts stand beside the tick, not across it)
		slashes_at = at + Vector2(r + 14.0, 0)
	else:
		var arcs := maxi(1, int(j.total)) if j.state == "found" else 8
		var gap := 0.4 if arcs > 1 else 0.0
		for i in arcs:
			var a0 := -PI / 2.0 + TAU * i / arcs + gap / 2.0
			var a1 := -PI / 2.0 + TAU * (i + 1) / arcs - gap / 2.0
			var inked: bool = j.state == "found" and i < int(j.done)
			var color := INK if inked else Color(INK, 0.3 if j.state == "hurt" else 0.75)
			_stroke(_arc_points(at, r, a0, a1), color, 6.5 if inked else 2.2, hand + i * 3.1)
	var reach := r + 9.0 if j.state != "free" else r * 0.7
	for h in int(j.hurts):
		var x := slashes_at.x + (h - (int(j.hurts) - 1) / 2.0) * 9.0
		var top := Vector2(x + 7, slashes_at.y - reach)
		var foot := Vector2(x - 7, slashes_at.y + reach)
		var belly := (top + foot) / 2.0 + Vector2(3.0 * sin(hand + h * 2.0), 0)   # (a slash is never quite straight)
		_stroke(PackedVector2Array([top, top.lerp(belly, 0.6), belly, belly.lerp(foot, 0.5), foot]), RED, 4.5, hand + h * 5.3)
	if j.state == "free":                            # the tick, bold
		_stroke(PackedVector2Array([at + Vector2(-13, -1), at + Vector2(-3, 10), at + Vector2(15, -13)]), GREEN, 6.0, hand)


## points round part of a ring (a0 to a1, radians)
static func _arc_points(at: Vector2, r: float, a0: float, a1: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var steps := maxi(3, int(absf(a1 - a0) / 0.3))
	for i in steps + 1:
		out.append(at + Vector2.from_angle(lerpf(a0, a1, float(i) / steps)) * r)
	return out


## one stroke of a brush along some points: the line wanders a little off them, starts full and thins
## toward its end, and a fainter second pass runs beside it (the figure is drawn the same way)
func _stroke(points: PackedVector2Array, color: Color, width: float, hand: float) -> void:
	var main := PackedVector2Array()
	var second := PackedVector2Array()
	for i in points.size():
		var a := hand + i * 1.9
		main.append(points[i] + Vector2(sin(a), cos(a * 1.3)) * WANDER)
		second.append(points[i] + Vector2(cos(a * 0.7 + 1.0), sin(a * 1.1 + 2.0)) * WANDER * 2.0)
	for i in main.size() - 1:
		var along := float(i) / maxf(1.0, main.size() - 2.0)
		draw_line(main[i], main[i + 1], color, width * lerpf(1.1, 0.6, along), true)
		draw_circle(main[i], width * lerpf(1.1, 0.6, along) / 2.0, color)       # (round joins: a brush has no corners)
	draw_polyline(second, Color(color, color.a * 0.4), maxf(1.0, width * 0.3), true)


## a faint curved thread from a to-do name to its mark
func _thread(from: Vector2, to: Vector2) -> void:
	var c1 := from + Vector2(90, 0)
	var c2 := to - Vector2(110, 0)
	var end := to - Vector2(RING * FIGURE_SCALE + 8.0, 0)
	var last := from
	for i in range(1, 25):
		var t := i / 24.0
		var p := from.bezier_interpolate(c1, c2, end, t)
		if i % 2 == 0:
			draw_line(last, p, Color(FAINT, 0.7), 1.5, true)
		last = p


# ---- the patient

func _patient_page() -> void:
	var parts := _name.split(", ", true, 1)
	_write(Vector2(MARGIN, 190), parts[0], 64)
	var trade := (parts[1] if parts.size() > 1 else "").capitalize()
	_write(Vector2(MARGIN, 236), "  ·  ".join([trade, _mood].filter(func(s: String) -> bool: return s != "")), 24, FAINT, null, SIZE.x - MARGIN * 2.0 - 120.0)
	var seal := Rect2(SIZE.x - MARGIN - 96, 124, 96, 96)
	draw_rect(seal, RED, false, 4.0)
	_write(seal.position + Vector2(8, 64), "正骨", 40, RED, _marks)
	var y := 320.0
	if _said != "":
		_write(Vector2(MARGIN, y), _said, 30, INK, null, SIZE.x - MARGIN * 2.0)
		y += 62.0
	for n in _notes:
		_write(Vector2(MARGIN, y), n, 28, FAINT, null, SIZE.x - MARGIN * 2.0)
		y += 54.0


# ---- the reckoning

func _reckoning_page() -> void:
	var score := int(_tally.get("score", 0))
	var pains := int(_tally.get("pains", 0))
	var flinches := int(_tally.get("flinches", 0))
	var earned := score + pains * GameData.HURT_COST + flinches * GameData.FLINCH_COST + int(_tally.get("fines", 0))     # (what shifts, clean shifts and reflexes brought)
	var rows := [["Shifts and reflexes", int(_tally.get("cracks", 0)), "diamond", earned, INK],
		["Hurts", pains, "dot", -pains * GameData.HURT_COST, RED], ["Flinches", flinches, "dot", -flinches * GameData.FLINCH_COST, RED]]
	var fines := int(_tally.get("fines", 0))
	if fines > 0:                                # (only when there are any)
		rows.append(["Wandering hands", int(fines / float(Modesty.COST)), "dot", -fines, RED])
	var y := 180.0
	for row: Array in rows:
		var color: Color = row[4] if int(row[1]) > 0 else FAINT
		_write(Vector2(MARGIN, y), row[0], 30, color)
		for i in mini(int(row[1]), 12):
			var c := Vector2(430.0 + i * 30.0, y - 11.0)
			if row[2] == "diamond":
				draw_colored_polygon(PackedVector2Array([c + Vector2(0, -11), c + Vector2(10, 0), c + Vector2(0, 11), c + Vector2(-10, 0)]), color)
			else:
				draw_circle(c, 9.0, color)
		_write_right(SIZE.x - MARGIN, y, ("+%d" % int(row[3])) if int(row[3]) > 0 else str(int(row[3])), 30, color)
		y += 68.0
	draw_line(Vector2(MARGIN, 560), Vector2(SIZE.x - MARGIN, 560), INK, 2.0)
	_write(Vector2(MARGIN, 630), "MERIT", 28, INK, UiKit.DISPLAY)
	_write_right(SIZE.x - MARGIN, 640, str(score), 68, RED if score < 0 else INK, UiKit.DISPLAY)


# ---- the ledger

func _ledger_page() -> void:
	var rows: Array = _ledger.slice(maxi(0, _ledger.size() - MAX_LEDGER))
	if _name != "":
		rows.append([_name, null, int(_tally.get("score", 0))])              # (who is on the table now)
	var y := 170.0
	for v: Array in rows:
		var parts := (v[0] as String).split(", ", true, 1)
		_write(Vector2(MARGIN, y), parts[0], 28)
		_write(Vector2(MARGIN + 190, y), parts[1] if parts.size() > 1 else "", 28, FAINT, null, 360.0)
		var how := "on the table" if v[1] == null else ("walked out" if v[1] else "died")
		_write(Vector2(MARGIN + 570, y), how, 28, INK if v[1] == null else (GREEN if v[1] else RED))
		_write_right(SIZE.x - MARGIN, y, str(int(v[2])), 28)
		draw_line(Vector2(MARGIN, y + 16), Vector2(SIZE.x - MARGIN, y + 16), Color(RULE, 0.5), 1.0)
		y += 58.0
	var out := _ledger.filter(func(v: Array) -> bool: return v[1]).size()
	_write(Vector2(MARGIN, SIZE.y - 44), "%d seen  ·  %d walked out  ·  %d died" % [_ledger.size(), out, _ledger.size() - out], 20, FAINT)


# ---- the method

func _method_page(entries: Array) -> void:
	var wide := (SIZE.x - MARGIN * 2.0 - METHOD_GAP) / 2.0
	var x := MARGIN
	var y := 126.0
	for i in entries.size():
		if i == METHOD_LEFT:                         # the second column
			x += wide + METHOD_GAP
			y = 126.0
		_write(Vector2(x, y), (entries[i][0] as String).to_upper(), 22, RED, UiKit.DISPLAY)
		y += 32.0
		draw_multiline_string(_serif, Vector2(x, y), entries[i][1], HORIZONTAL_ALIGNMENT_LEFT, wide, METHOD_SIZE, -1, INK)
		y += _serif.get_multiline_string_size(entries[i][1], HORIZONTAL_ALIGNMENT_LEFT, wide, METHOD_SIZE).y + 22.0
	draw_line(Vector2(MARGIN + wide + METHOD_GAP / 2.0, 112), Vector2(MARGIN + wide + METHOD_GAP / 2.0, SIZE.y - 40), Color(RULE, 0.5), 1.0)

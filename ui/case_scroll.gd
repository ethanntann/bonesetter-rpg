class_name CaseScroll
extends Node3D
## Your case notes, as a scroll you take out and unroll in front of you (the notes key) while the
## game goes on. It has five pages (ScrollPages draws them): the body with the to-do list, the
## patient, the reckoning of this visit's merit, the ledger of everyone you've seen, and the method (how each thing is done); while it's
## out the mouse is free: click a page's mark (top right of the paper) to turn there, or turn() to the
## next or the one before.
##
## The model (assets/models/scroll.glb, built by art/make_scroll.py) is a bundle of bamboo slips, a
## sheet of paper fixed to them and the rod it winds onto. Taking it out: it comes up from your side
## rolled, then the rod runs out along the paper as it unrolls (scroll_paper.gdshader does the
## winding); putting it away is the same backwards. The writing is a small viewport's picture, inked
## onto the paper. Your empty hands hold it: the left the slips, the right the rod (FpBody.free_hands).
## While it's out you read: you stand still and don't look about (Player.reading), your view closes
## in on it (zoom(), which the game hands to its camera), and `opened` tells the game (your hands
## leave the patient).
## Lives under the game camera (GameUI puts it there).

const MODEL := preload("res://assets/models/scroll.glb")
const PAPER_SHADER := preload("res://ui/scroll_paper.gdshader")
const UP_AT := Vector3(-0.145, -0.005, -0.4)           # held up, square in front of you: where the slips' edge of the paper is, from your eyes
const DOWN_AT := Vector3(-0.36, -0.72, -0.28)        # put away: at your side, below your view
const TILT := 0.0                                    # leant back toward your eyes, like a page you read (radians)
const LIFT_TIME := 0.35                              # seconds to bring it up...
const UNROLL_TIME := 0.55                            # ...and to unroll it
const SHUT := 0.02                                   # how much paper shows when it's rolled up (metres)
const PAGE_LENGTH := 0.4                             # the page: how much of the sheet unrolls (metres; the rest stays wound: art/make_scroll.py)
const CORE := 0.0115                                 # the rod's radius: the roll's innermost turn (metres)
const TIGHTEN := 0.012                               # the roll's radius grows this much per metre of paper wound on
const TURN_TIME := 0.9                               # turning a page: it rolls shut and open again, in this long...
const TURN_SHUT := 1.0                               # ...this far shut at the most (of its length: 1 is right up to the slips)
const ZOOM := 0.8                                    # reading it, your view narrows to this much of its angle: it fills the window
const LEFT_HOLD := Vector3(-0.07, -0.07, 0.0)        # where your left hand holds the slips (model space)...
const RIGHT_HOLD_DOWN := -0.165                      # ...and how far down the rod your right hand is

signal opened                                        ## you've started to take it out

var _paper: MeshInstance3D
var _roller: Node3D
var _paper_mat: ShaderMaterial
var _length := 0.53                                  # the sheet's whole length, the page and the spare (from the model)
var _page: SubViewport
var _pages: ScrollPages                              # what's written on it
var _turn := -1.0                                    # a page being turned: 0..1 through it (-1: none)...
var _turn_page := 0                                  # ...to which page, and whether the page has changed yet
var _mouse_was := Input.MOUSE_MODE_CAPTURED          # the mouse, before you took it out (it's free while you read)
var _turned := false
var _up := false
var _lift := 0.0                                     # 0 put away .. 1 held up
var _open := 0.0                                     # 0 rolled up .. 1 unrolled


func _ready() -> void:
	var model := MODEL.instantiate()
	add_child(model)
	_paper = model.find_child("Paper", true, false)
	_roller = model.find_child("Roller", true, false)
	_length = _paper.get_aabb().size.x
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		(mi as MeshInstance3D).lod_bias = 128.0      # (always the full mesh: a simplified flat sheet has no cuts left to roll up)
	_page = SubViewport.new()
	_page.size = Vector2i(ScrollPages.SIZE)
	_page.transparent_bg = true
	_page.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_page)
	_pages = ScrollPages.new()
	_pages.changed.connect(func(): _page.render_target_update_mode = SubViewport.UPDATE_ONCE)   # (drawn again only when it changes)
	_page.add_child(_pages)
	_paper_mat = ShaderMaterial.new()
	_paper_mat.shader = PAPER_SHADER
	_paper_mat.set_shader_parameter("writing", _page.get_texture())
	_paper_mat.set_shader_parameter("total", _length)
	_paper_mat.set_shader_parameter("core", CORE)
	_paper_mat.set_shader_parameter("tighten", TIGHTEN)
	_paper.material_override = _paper_mat
	_place()


func toggle() -> void:
	_up = not _up
	if _up:
		_mouse_was = Input.mouse_mode
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE      # (to click its page marks)
		opened.emit()
	else:
		Input.mouse_mode = _mouse_was


func put_away() -> void:
	if _up:
		Input.mouse_mode = _mouse_was                # (the mouse goes back to how it was)
	_up = false


func is_up() -> bool:
	return _up


## how far your view closes in on it right now: 1 (as it is) .. ZOOM (reading). The game's camera
## (Cinematics.view_scale) does the closing in: two things setting the view angle fight over it
func zoom() -> float:
	return lerpf(1.0, ZOOM, smoothstep(0.0, 1.0, _lift))


## who is on the table and what they said was wrong (a new patient: their clues start again)
func set_patient(display_name: String, mood: String, complaint: String) -> void:
	_pages.set_patient(display_name, mood, complaint)


## the joints with something to show and the visit's tally so far (ScrollPages.set_case)
func set_case(joints: Array, tally: Dictionary) -> void:
	_pages.set_case(joints, tally)


## something worth writing down (a clue they gave)
func note(text: String) -> void:
	_pages.note(text)


## a visit ended: this patient, whether they walked out, and their merit (for the ledger)
func log_visit(display_name: String, walked_out: bool, merit: int) -> void:
	_pages.log_visit(display_name, walked_out, merit)


## turn to the next page (dir 1) or the one before (-1), while it's out
func turn(dir: int) -> void:
	turn_to(wrapi(_pages.page + dir, 0, ScrollPages.PAGES.size()))


## turn to a page (0 the body .. 3 the ledger), while it's out
func turn_to(n: int) -> void:
	if _open < 1.0 or _turn >= 0.0 or n == _pages.page:
		return
	_turn = 0.0
	_turn_page = n
	_turned = false


## you clicked at a point of the screen while reading: on a page's mark, it turns there. True if it did
func click(screen: Vector2) -> bool:
	var cam := get_parent() as Camera3D
	if cam == null or _open < 1.0:
		return false
	# where on the paper you clicked: the paper is flat when open, so it's where your line of sight crosses it
	var paper := _paper.global_transform
	var hit: Variant = Plane(paper.basis.z.normalized(), paper.origin).intersects_ray(cam.project_ray_origin(screen), cam.project_ray_normal(screen))
	if hit == null:
		return false
	var at := paper.affine_inverse() * (hit as Vector3)
	var tall := _paper.get_aabb().size.y
	var tab := _pages.tab_at(Vector2(at.x / PAGE_LENGTH, 0.5 - at.y / tall) * ScrollPages.SIZE)
	if tab < 0:
		return false
	turn_to(tab)
	return true


## the page it's open at (0 the body, 1 the patient, 2 the reckoning, 3 the ledger)
func page() -> int:
	return _pages.page


## what is written on it (as plain text)
func text() -> String:
	return _pages.text()


## up: it comes out, then unrolls; away: it rolls up, then goes down
func _process(dt: float) -> void:
	if _up:
		_lift = minf(1.0, _lift + dt / LIFT_TIME)
		if _lift >= 1.0:
			_open = minf(1.0, _open + dt / UNROLL_TIME)
	else:
		_open = maxf(0.0, _open - dt / UNROLL_TIME)
		if _open <= 0.0:
			_lift = maxf(0.0, _lift - dt / LIFT_TIME)
	if _turn >= 0.0:                                 # a page turning: the new one is there once it's furthest shut
		_turn += dt / TURN_TIME
		if _turn >= 0.5 and not _turned:
			_turned = true
			_pages.show_page(_turn_page)
		if _turn >= 1.0:
			_turn = -1.0
	_place()
	_hold()


func _place() -> void:
	var e := smoothstep(0.0, 1.0, _lift)
	position = DOWN_AT.lerp(UP_AT, e)
	rotation = Vector3(TILT * e, 0, 0)
	visible = _lift > 0.01
	var shown := smoothstep(0.0, 1.0, _open)
	if _turn >= 0.0:
		shown *= 1.0 - TURN_SHUT * smoothstep(0.0, 1.0, sin(PI * clampf(_turn, 0.0, 1.0)))
	var unrolled := lerpf(SHUT, PAGE_LENGTH, shown)
	_paper_mat.set_shader_parameter("open", unrolled)
	_roller.position = Vector3(unrolled, 0.0, CORE + TIGHTEN * (_length - unrolled))   # (the rod, in the middle of the roll: fatter the more is wound on)


## your empty hands take it: the left the slips, the right the rod
func _hold() -> void:
	var body := get_tree().get_first_node_in_group(FpBody.GROUP) as FpBody
	if body == null:
		return
	var player := body.get_parent() as Player
	if player:
		player.reading = _up or _lift > 0.0          # (you stand and look still until it's away)
	if not visible:
		body.free_hands = {}
		return
	body.free_hands = {
		"Left": _paper.global_transform * LEFT_HOLD,
		"Right": _roller.global_transform * Vector3(0.0, RIGHT_HOLD_DOWN, 0.0),
	}

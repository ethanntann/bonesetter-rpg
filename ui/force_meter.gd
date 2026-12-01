class_name ForceMeter
extends Control
## How hard you're pressing (Space), as a disc over the joint you're treating (its sore spot: where
## the force goes, not where your hand holds the limb) while you press it into its stop. It fills
## from the middle out toward the rim and bumps with each tap.
##   The gold band is where the joint gives: from the gold circle (further out with a poor pin, a
##   tense patient or a tight spot) to where the red band starts (too rough).
##   The fill is white while you're short of the band, gold inside it, red once too rough.
## The disc isn't drawn to scale: the gold band always gets a good share of it (BAND_SHARE at least),
## so the gap between "enough" and "too rough" is easy to read even when it's really a sliver; it
## still shows narrower when the real band narrows (a poor pin, a tense patient), down to that share.
## If your pin is too poor for any pressure to count (the band is gone), the disc is crossed out in a
## pulsing orange: pressing does nothing until you fix the pin. (The patient tells you where to hold
## them: Treatment._complaints.)
## On a dislocated joint (Reduction) the rim also carries a needle: a gold mark at the top is the
## line the bone must sit on, and a white needle shows how far to the side of it the limb is. They
## meet (and the needle turns gold) when it's lined up. Once the muscles let go the line moves, so
## the needle drifts off the mark and you follow it; an arc under the disc fills as the swing home goes.
## It never says anything in words. Two wordless signals: shake() (that did nothing: not yet) jolts
## it side to side; flinch() (the joint tensed back up) clenches it smaller with a ring flashing off
## it, white, or red when it locked up tighter. A flinch while it's hidden (in a reflex) plays as it
## comes back, if that's soon.

const RADIUS := 46.0                     # pixels: the rim (full pressure)
const RED_SHARE := 0.18                  # how much of the radius the red band takes
const BAND_SHARE := Vector2(0.24, 0.46)  # ...and the gold band: at least, at most (the rest is the white middle)
const BAND_SHOWN := 1.6                  # the gold band is drawn this many times its real width, within those
const WIDTH := 2.5                       # the rim's and the gold circle's line
const POINTS := 48
const BACK := Color(0.05, 0.02, 0.02, 0.55)      # a dark disc behind it all, so it reads on pale skin
const TRACK := Color(0, 0, 0, 0.8)
const SHORT := Color(1.0, 1.0, 1.0)              # not enough yet: white
const GIVING := Color(1.0, 0.76, 0.2)            # in the band: gold (the game's own yellow, a little deeper so it stands apart from the white)
const ROUGH := Color(1.0, 0.22, 0.12)            # too rough: red
const BAD_PIN := Color(1.0, 0.58, 0.12)          # your pin can't hold it: orange
const FILL_ALPHA := 0.9
const BAND_ALPHA := 0.3                  # the gold band's own tint (where to aim), before you fill it
const HOME_ARC := 0.9                    # the swing-home arc under the disc spans this far each way (radians)
const NEEDLE_SWING := 1.2                # the needle swings this far round the rim at most (radians each way)
const SHAKE_PX := 9.0                    # shake(): side to side this far (pixels)...
const SHAKE_RATE := 70.0                 # ...this fast (radians per second)...
const SHAKE_TIME := 0.3                  # ...dying away in this long (seconds)
const FLINCH_TIME := 0.5                 # flinch(): over in this long (seconds)...
const CLENCH := 0.22                     # ...the disc shrinks this share at once and eases back...
const RING_OUT := 16.0                   # ...as a ring flashes off it this far (pixels)
const FLINCH_WAITS := 1.2                # a flinch while hidden plays when it shows again within this long (seconds)
const PULSE := 9.0                       # the bad-pin warning's pulse (radians per second)

var _press := 0.0                        # 0..1
var _need := 0.0                         # where it starts to give (above 1: your pin can't hold enough)
var _rough := 1.0                        # where it gets too rough
var _line: Variant = null                # a dislocation: how far off the line it is (-1..1; null = no needle)
var _lined := false                      # ...it's lined up
var _eased := false                      # ...the muscles have let go: swing it home, the needle on the mark
var _home := 0.0                         # ...how far along that swing is (0..1)
var _shake := 0.0                        # shake(): 1 at once, dying away
var _flinch := 0.0                       # flinch(): 1 at once, dying away
var _flinch_red := false                 # ...it locked up tighter
var _flinch_waits := 0.0                 # a flinch asked for while hidden: seconds it still waits to play
var _bump := 0.0                         # a tap's little kick (fading)
var _t := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


## data: {press, need, rough} ({} hides it); around: the screen point it's drawn at (the joint's sore spot)
func show_data(data: Dictionary, around: Vector2) -> void:
	visible = not data.is_empty()
	if not visible:
		return
	if float(data.press) > _press + 0.02:
		_bump = 1.0
	_press = data.press
	_need = data.need
	_rough = data.rough
	if _flinch_waits > 0.0:                          # (it tensed back up while the meter was hidden: show it now)
		_flinch_waits = 0.0
		_flinch = 1.0
	_line = data.get("line")
	_lined = data.get("lined", false)
	_eased = data.get("eased", false)
	_home = data.get("home", 0.0)
	position = around
	queue_redraw()


## that did nothing (a flick too soon, Space with nothing to press): it jolts side to side
func shake() -> void:
	_shake = 1.0
	queue_redraw()


## the joint tensed back up (red: it locked up tighter): it clenches, and a ring flashes off it
func flinch(red: bool) -> void:
	_flinch_red = red
	if visible:
		_flinch = 1.0
		queue_redraw()
	else:
		_flinch_waits = FLINCH_WAITS


func _process(dt: float) -> void:
	_t += dt
	_flinch_waits = maxf(0.0, _flinch_waits - dt)
	if _bump > 0.0 or _shake > 0.0 or _flinch > 0.0 or (visible and _pin_too_poor()):
		_bump = maxf(0.0, _bump - dt * 6.0)
		_shake = maxf(0.0, _shake - dt / SHAKE_TIME)
		_flinch = maxf(0.0, _flinch - dt / FLINCH_TIME)
		queue_redraw()


## there's no pressure at which it gives without being too rough: the pin has to be fixed first
func _pin_too_poor() -> bool:
	return _need >= minf(_rough, 1.0)


func _draw() -> void:
	draw_set_transform(Vector2(sin(_t * SHAKE_RATE) * SHAKE_PX * _shake * _shake, 0.0))
	var r := RADIUS * (1.0 + 0.08 * _bump) * (1.0 - CLENCH * _flinch * _flinch)
	draw_circle(Vector2.ZERO, r, BACK)
	_draw_disc(r)
	if _flinch > 0.0:                                # a ring flashing off it: white, or red when it locked up tighter
		var ring := ROUGH if _flinch_red else SHORT
		if _flinch_red:
			draw_circle(Vector2.ZERO, r, Color(ROUGH, 0.5 * _flinch))
		draw_arc(Vector2.ZERO, r + 4.0 + RING_OUT * (1.0 - _flinch), 0.0, TAU, POINTS, Color(ring, _flinch), 2.0 + 4.0 * _flinch, true)


func _draw_disc(r: float) -> void:
	if _pin_too_poor():
		var pulse := 0.5 + 0.5 * sin(_t * PULSE)
		if UiKit.edges:
			draw_arc(Vector2.ZERO, r, 0.0, TAU, POINTS, Color(0, 0, 0, 0.6), WIDTH + 7.0, true)    # (a dark edge, so it reads on pale skin)
		draw_arc(Vector2.ZERO, r, 0.0, TAU, POINTS, Color(BAD_PIN, 0.6 + 0.4 * pulse), WIDTH + 2.0 + 3.0 * pulse, true)
		for way in [1.0, -1.0]:                      # a cross through it: no
			draw_line(Vector2(-r * 0.45, -r * 0.45 * way), Vector2(r * 0.45, r * 0.45 * way), Color(BAD_PIN, 0.6 + 0.4 * pulse), 4.0, true)
		return
	var need_r := r * _shown(_need)
	var rough_r := r * _shown(_rough)
	_band(need_r, rough_r, Color(GIVING, BAND_ALPHA))
	_band(rough_r, r, Color(ROUGH, 0.45))
	var color := SHORT
	if _press >= _rough:
		color = ROUGH
	elif _press >= _need:
		color = GIVING
	if _press > 0.005:
		draw_circle(Vector2.ZERO, r * _shown(_press), Color(color.lerp(Color.WHITE, 0.4 * _bump), FILL_ALPHA))
	draw_arc(Vector2.ZERO, need_r, 0.0, TAU, POINTS, GIVING, WIDTH, true)
	draw_arc(Vector2.ZERO, rough_r, 0.0, TAU, POINTS, ROUGH, WIDTH, true)
	if UiKit.edges:
		draw_arc(Vector2.ZERO, r, 0.0, TAU, POINTS, TRACK, WIDTH, true)
	if _line != null:
		_draw_needle(r)


## a dislocation's line (the gold mark at the top) and where the limb is against it (the needle)
func _draw_needle(r: float) -> void:
	var top := -PI / 2.0
	var at: float = top + float(_line) * NEEDLE_SWING
	draw_line(Vector2.from_angle(top) * (r - 7.0), Vector2.from_angle(top) * (r + 11.0), GIVING, 5.0, true)
	var tip := Vector2.from_angle(at)
	var color := GIVING if _lined else SHORT
	if UiKit.edges:
		draw_line(tip * (r - 4.0), tip * (r + 15.0), Color(0, 0, 0, 0.9), 6.0, true)
	draw_line(tip * (r - 3.0), tip * (r + 14.0), color, 3.0, true)
	if _eased:                                       # the swing home: an arc under the disc fills as it goes
		draw_arc(Vector2.ZERO, r + 9.0, PI / 2.0 - HOME_ARC, PI / 2.0 + HOME_ARC, POINTS, TRACK if UiKit.edges else BACK, 5.0, true)
		if _home > 0.0:
			draw_arc(Vector2.ZERO, r + 9.0, PI / 2.0 + HOME_ARC - 2.0 * HOME_ARC * _home, PI / 2.0 + HOME_ARC, POINTS, GIVING, 5.0, true)


## where a pressure is drawn, as a share of the radius: the white middle up to where it gives, then
## the gold band (given room: BAND_SHARE), then the red band out to the rim
func _shown(amount: float) -> float:
	var rough := clampf(_rough, 0.01, 1.0)
	var need := clampf(_need, 0.0, rough)
	var band := clampf((rough - need) * BAND_SHOWN, BAND_SHARE.x, BAND_SHARE.y)
	var middle := 1.0 - RED_SHARE - band
	if amount <= need:
		return middle * (amount / maxf(need, 0.001))
	if amount <= rough:
		return middle + band * (amount - need) / maxf(rough - need, 0.001)
	return 1.0 - RED_SHARE + RED_SHARE * clampf((amount - rough) / maxf(1.0 - rough, 0.001), 0.0, 1.0)


## a ring-shaped band between two radii
func _band(inner: float, outer: float, color: Color) -> void:
	if outer - inner > 0.5:
		draw_arc(Vector2.ZERO, (inner + outer) / 2.0, 0.0, TAU, POINTS, color, outer - inner, true)

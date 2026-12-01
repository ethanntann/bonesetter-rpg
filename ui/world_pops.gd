class_name WorldPops
extends Control
## Floating words that act like damage numbers: each pops in large and snaps down to size, lands a
## little scattered, then drifts up and away and fades. Never over another: an older word moves up out
## of a newer one's way. Over a point in the world ("Pinned", "SHIFT!", "Clean +15"), or
## mid-screen when given no point.

const LIFE := 3.4                        # seconds each word lasts...
const BEAT_LIFE := 1.1                   # ...or a beat's grade, one of a run (a breath's PERFECT): gone before the next pile up
const SCATTER := Vector2(34, 10)         # how far from its spot a word can land (pixels, either way)
const RISE := 70.0                       # how far it drifts up over its life (pixels; mostly early)
const DRIFT := 18.0                      # and sideways, away from the middle
const TALL := 0.72                       # how much of a word's height counts as it (its font leaves room above and below)
const MAKE_WAY := 14.0                   # how quickly an older word moves up out of the way (per second)
const POP := 0.16                        # seconds to snap from big to its size
const POP_SCALE := 1.6                   # how big it starts

var _to_screen: Callable                 # world point -> screen point
var font: Font = UiKit.DISPLAY
var _pops: Array = []                    # {l (GlowText), at (Vector3 or null), dy, t, off (Vector2)}


func _init(to_screen: Callable) -> void:
	_to_screen = to_screen
	UiKit.full_rect(self)


func pop(text: String, style := "gold", at: Variant = null, dy := -60.0, big := false, on_beat := false) -> void:
	var color: Color = UiKit.STYLE_COLORS.get(style, UiKit.GOLD)
	var l := GlowText.new(40 if big else 22, text, font)
	l.set_colors(color.lerp(Color.WHITE, 0.45), color)
	l.pivot_offset = l.size / 2.0
	l.modulate.a = 0.0                   # (unseen until _process places it: added late in a frame, it flashed at the corner)
	add_child(l)
	var off := Vector2(randf_range(-SCATTER.x, SCATTER.x), randf_range(-SCATTER.y, SCATTER.y))
	_pops.append({"l": l, "at": at, "dy": dy, "t": 0.0, "off": off, "up": 0.0, "life": BEAT_LIFE if on_beat else LIFE})


func _process(dt: float) -> void:
	var vs := get_viewport().get_visible_rect().size
	var taken: Array[Rect2] = []                     # where the newer words are
	var all := _pops.duplicate()
	all.reverse()
	for p in all:
		p.t += dt
		var l: GlowText = p.l
		var s: Vector2 = vs / 2.0 if p.at == null else _to_screen.call(p.at)
		var u: float = p.t / float(p.life)
		var rise := RISE * (1.0 - pow(1.0 - u, 2.0))             # fast at first, slowing
		var off: Vector2 = p.off
		var drift := signf(off.x) * DRIFT * u
		l.position = s + off + Vector2(-l.size.x / 2.0 + drift, p.dy - rise)
		var rect := Rect2(l.position + Vector2(0, l.size.y * (1.0 - TALL) / 2.0), Vector2(l.size.x, l.size.y * TALL))
		var up := 0.0
		for other in taken:                          # (from the newest up)
			var here := Rect2(rect.position - Vector2(0, up), rect.size)
			if here.intersects(other):
				up += here.end.y - other.position.y
		p.up = maxf(up, 0.0) if p.t < 0.05 else lerpf(p.up, up, 1.0 - exp(-MAKE_WAY * dt))
		l.position.y -= p.up
		rect.position.y -= up
		taken.append(rect)
		var k := clampf(p.t / POP, 0.0, 1.0)
		l.scale = Vector2.ONE * lerpf(POP_SCALE, 1.0, 1.0 - pow(1.0 - k, 3.0))   # the punch: big, snapping down
		l.modulate.a = clampf(p.t / 0.05, 0, 1) * clampf((1.0 - u) / 0.35, 0, 1)
		if p.t > float(p.life):
			l.queue_free()
			_pops.erase(p)

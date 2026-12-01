class_name HandFlick
extends RefCounted
## The gripping hand's flick on a shift: it snaps out the way you slashed, fast, then eases back onto
## the grip. Runs in game time, so in the shift's slow motion you see it happen. Both games' hands
## add offset() to where the first-person arm reaches (FpBody, through recoil_offset()).

const OUT := 0.07                        # seconds (game time) to snap out...
const BACK := 0.35                       # ...and to ease back
const REACH := 0.16                      # how far it snaps at full power (m)

var _dir := Vector3.ZERO                 # the way (world, scaled by power)
var _t := -1.0                           # seconds since it started (-1: not flicking)


## a flick the way `dir` goes (world; its length is the power, 1 for a shift)
func start(dir: Vector3) -> void:
	_dir = dir
	_t = 0.0


func update(dt: float) -> void:
	if _t >= 0.0:
		_t += dt
		if _t > OUT + BACK:
			_t = -1.0


## where the hand is pushed right now (world offset)
func offset() -> Vector3:
	if _t < 0.0:
		return Vector3.ZERO
	var k := 1.0 - pow(1.0 - _t / OUT, 3.0) if _t < OUT else 1.0 - smoothstep(0.0, 1.0, (_t - OUT) / BACK)
	return _dir * REACH * k


## a slash on screen (pixels' direction, y down) as a way in the world, from the camera
static func world_dir(cam: Camera3D, screen_dir: Vector2) -> Vector3:
	return (cam.global_basis.x * screen_dir.x - cam.global_basis.y * screen_dir.y).normalized()

class_name LimbSpeed
extends RefCounted
## How fast the limb you hold is moving (metres per second, where you hold it): what makes the
## patient tense when you rush. Measured on the limb itself, not on your mouse, so it is the same
## for every mouse and you can see it: a limb whipped about tenses them, one moved gently doesn't.
## `speed` is the recent peak, fading (a quick jerk still counts a moment later).

const CALM_AT := 1400.0                  # a patient of ordinary nerves has this profile calm_speed
const SMOOTH := 14.0                     # the reading settles this fast (per second: tick-to-tick jitter isn't speed)
const FADE := 6.0                        # the peak fades this fast (per second)

var speed := 0.0

var _now := 0.0                          # the smoothed speed right now
var _last: Variant = null                # where the grip was last time (null: not holding)


## call every tick with where your grip is on the limb (null when you hold nothing, or when the limb
## is moving for another reason: a reflex, a shift flinging it)
func update(grip: Variant, dt: float) -> void:
	speed *= exp(-dt * FADE)
	if grip == null or dt <= 0.0:
		_last = null
		_now = 0.0
		return
	if _last != null:
		var v := ((grip as Vector3) - (_last as Vector3)).length() / dt
		_now = lerpf(_now, v, 1.0 - exp(-dt * SMOOTH))
		speed = maxf(speed, _now)
	_last = grip


func reset() -> void:
	speed = 0.0
	_now = 0.0
	_last = null


## the limb speed this patient takes calmly (m/s): `ordinary` for one of ordinary nerves (each game
## has its own: how fast a limb can move differs), scaled by their profile's calm_speed
static func calm_limit(calm_speed: float, ordinary: float) -> float:
	return ordinary * calm_speed / CALM_AT

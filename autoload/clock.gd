extends Node
## The game's clock: time as the game has lived it, in real seconds (slow motion doesn't slow it).
## Everything that waits a while by the clock (a roll's gap, a shift's grace, a flick's timing, an
## impact's frames) reads this, not the clock on the wall. Played normally the two are the same; run
## faster than real time (the tests: --fixed-fps), this one keeps pace with the game, so what waits
## still waits its share of frames. It runs on while the game is paused, as a wall clock would.
## (Autoload: Clock.)

var _usec := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = -1000                     # (before anything reads it this frame)


func _process(dt: float) -> void:
	_usec += dt / maxf(Engine.time_scale, 0.0001) * 1000000.0


## microseconds since the game started
func usec() -> int:
	return int(_usec)


## milliseconds since the game started
func msec() -> int:
	return int(_usec / 1000.0)

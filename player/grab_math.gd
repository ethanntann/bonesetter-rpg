class_name GrabMath
## The maths that turns mouse movement into joint movement for a held limb.


## damped least squares: given each joint axis's screen motion per radian (`cols`: [joint, axis,
## screen velocity (Vector2), weight]) and how far the mouse moved (m, pixels), how far to turn each
## axis so the grip follows the mouse. `damping` keeps it calm near poses where it can't follow.
static func solve(cols: Array, m: Vector2, follow: float, damping := 400.0) -> Array[float]:
	var a00 := damping
	var a01 := 0.0
	var a11 := damping
	for c in cols:
		var col: Vector2 = c[2]
		var w: float = c[3]
		a00 += w * col.x * col.x
		a01 += w * col.x * col.y
		a11 += w * col.y * col.y
	var det := a00 * a11 - a01 * a01
	var y := Vector2((a11 * m.x - a01 * m.y) / det, (a00 * m.y - a01 * m.x) / det)
	var out: Array[float] = []
	for c in cols:
		out.append(follow * float(c[3]) * (c[2] as Vector2).dot(y))
	return out


## is this axis already at the end of its range in the direction it's asked to turn?
static func at_limit(j: Joint, axis: int, step: float) -> bool:
	return (step > 0.0 and j.a[axis] >= j.lim[axis].y - 0.02) or (step < 0.0 and j.a[axis] <= j.lim[axis].x + 0.02)

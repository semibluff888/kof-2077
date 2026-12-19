extends RefCounted

const S3 := 1.0 / 6.0
const S5 := 1.0 / 120.0
const S7 := 1.0 / 5040.0
const S9 := 1.0 / 362880.0
const S11 := 1.0 / 39916800.0
const S13 := 1.0 / 6227020800.0

## base^n for a whole n >= 0, by squaring.
static func pow_int(base: float, n: int) -> float:
	assert(n >= 0, "DetMath.pow_int takes n >= 0")
	var result := 1.0
	var factor := base
	while n > 0:
		if n & 1:
			result *= factor
		factor *= factor
		n >>= 1
	return result

## base^exponent for base >= 0 and an exponent that is a whole number of quarters: the
## knockout's slow motion steps friction a quarter tick at a time, and 1.25 shapes the
## knockout's flight.
static func pow_quarters(base: float, exponent: float) -> float:
	if exponent == 1.0:
		return base
	var quarters := roundi(exponent * 4.0)
	assert(quarters >= 0 and quarters * 0.25 == exponent, "DetMath.pow_quarters takes whole quarters")
	var result := pow_int(base, quarters >> 2)
	match quarters & 3:
		1:
			result *= sqrt(sqrt(base))
		2:
			result *= sqrt(base)
		3:
			result *= sqrt(base) * sqrt(sqrt(base))
	return result

## lerpf(from, to, weight), as the engine writes it.
static func mix(from: float, to: float, weight: float) -> float:
	return from + (to - from) * weight

## move_toward(from, to, delta), as the engine writes it.
static func toward(from: float, to: float, delta: float) -> float:
	var gap := to - from
	if absf(gap) <= delta:
		return to
	return from + (0.0 if gap == 0 else (-1.0 if gap < 0 else 1.0)) * delta

## Vector2.lerp(): the engine's lerp on each component in single precision, as a Vector2 holds
## its components (each step rounded to 32 bits, which f32() does).
static func mix2(from: Vector2, to: Vector2, weight: float) -> Vector2:
	var w := f32(weight)
	return Vector2(from.x + f32(f32(to.x - from.x) * w), from.y + f32(f32(to.y - from.y) * w))

## A number rounded to single precision (32-bit float), as a Vector2 component stores it.
static func f32(value: float) -> float:
	return Vector2(value, 0.0).x

## sin(PI * t) for t in 0..1 (clamped), by its series to the 13th power on the rising half:
## within 1e-9 of sin(), and exactly 0 at both ends.
static func sin_pi(t: float) -> float:
	var u := clampf(t, 0.0, 1.0)
	if u > 0.5:
		u = 1.0 - u
	var x := u * PI
	var x2 := x * x
	return x * (1.0 - x2 * (S3 - x2 * (S5 - x2 * (S7 - x2 * (S9 - x2 * (S11 - x2 * S13))))))

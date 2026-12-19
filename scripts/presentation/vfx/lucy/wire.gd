extends RefCounted
## Geometry of Lucy's monowire (pure functions; LucyVfx.wire() draws it). The wire runs from
## her fingertips (`from`, the tracked hand, vfx/hand_track.gd) to its head (`to`):
## - whipped out, a single bend runs along it toward the head (`kink` 0..1 where it is, `bend`
##   how far it stands off the line, signed, local units) and dies down as the wire goes taut;
## - slack, its middle droops (`sag`, down);
## - reeled in, it winds into loops round its own line (`coil` their radius, `turns`, `spin`
##   their phase).
## Both ends stay where they are given; only the stretch between them moves.

## Points along the wire, hand first.
static func points(from: Vector2, to: Vector2, count: int = 24, bend: float = 0.0, kink: float = 0.5, sag: float = 0.0,
		coil: float = 0.0, turns: float = 2.0, spin: float = 0.0) -> PackedVector2Array:
	var result := PackedVector2Array()
	var along := to - from
	var length := along.length()
	var direction := along / maxf(length, 0.001)
	var normal := Vector2(-direction.y, direction.x)
	for n in range(count):
		var s := float(n) / float(count - 1)
		var p := from + along * s
		var ends := sin(PI * s)
		if absf(bend) > 0.001:
			var k := (s - kink) / 0.24
			p += normal * bend * exp(-k * k) * ends
		if absf(sag) > 0.001:
			p.y += sag * ends
		if coil > 0.001:
			var a := TAU * turns * s + spin
			p += (normal * sin(a) + direction * (cos(a) - 1.0) * 0.5) * coil * pow(ends, 0.6)
		result.append(p)
	return result

## Length of a poly-line.
static func length_of(line: PackedVector2Array) -> float:
	var total := 0.0
	for n in range(1, line.size()):
		total += line[n].distance_to(line[n - 1])
	return total

## Point at `u` (0..1 of its length) along a poly-line.
static func along(line: PackedVector2Array, u: float) -> Vector2:
	if line.size() < 2:
		return line[0] if line.size() == 1 else Vector2.ZERO
	var goal := length_of(line) * clampf(u, 0.0, 1.0)
	var walked := 0.0
	for n in range(1, line.size()):
		var step := line[n].distance_to(line[n - 1])
		if walked + step >= goal and step > 0.0:
			return line[n - 1].lerp(line[n], (goal - walked) / step)
		walked += step
	return line[line.size() - 1]

## The part of a poly-line between `from` and `to` (0..1 of its length).
static func part(line: PackedVector2Array, from: float, to: float, count: int = 12) -> PackedVector2Array:
	var result := PackedVector2Array()
	for n in range(count):
		result.append(along(line, lerpf(from, to, float(n) / (count - 1))))
	return result

## Ease out (fast start, gentle arrival), for a head flying out or a wire reeled in.
static func ease_out(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	return 1.0 - (1.0 - x) * (1.0 - x) * (1.0 - x)

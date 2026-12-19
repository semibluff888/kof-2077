extends "res://scripts/presentation/vfx/technique_base.gd"
## One of Yor's rebuilt techniques. YorVfx calls these hooks; the shared ones are in
## technique_base.gd.
const Kit = preload("res://scripts/presentation/vfx/yor/kit.gd")
## Frames the gold start-up light of a special lasts (her specials come out fast).
const ACTIVATION := 5.0
const LEAD := 0.75
const HOLD := 1.0
const FADE := 7.0
const KICK_LEAD := 2.0
const KICK_FADE := 9.0
## How far a main thrust's needle flashes past the drawn stiletto's tip, and a lighter
## second one's (local units).
const THRUST_EXTEND := 14.0
const SECOND_EXTEND := 6.0

## A curved stroke along `keys` (start, control, end), fighter-local.
static func cut(keys: Array, thickness: float) -> Paths.Sweep:
	return Paths.Sweep.new(keys[0], keys[1], keys[2], thickness)

## How far a stroke landing on frame `start` is drawn out at move time `t` (0..1).
static func cut_head(t: float, start: float, lead: float = LEAD) -> float:
	return clampf((t - start + lead) / lead, 0.0, 1.0)

## How far its tail has eroded (0..1; 1 is gone).
static func cut_tail(t: float, start: float, hold: float = HOLD, fade: float = FADE) -> float:
	return clampf((t - start - hold) / fade, 0.0, 1.0)

## Her blows land on the opponent's chest.
func chest_height() -> float:
	return 38.0

func thrust_head(move: Resource, tail: Vector2, tip: Vector2, extend: float = THRUST_EXTEND) -> Vector2:
	var direction: Vector2 = (tip - tail).normalized()
	var head: Vector2 = tip + direction * extend
	var front: float = box_front(move, 1.0)
	if head.x > front and direction.x > 0.01:
		head -= direction * ((head.x - front) / direction.x)
	return head

## A crimson ribbon wound once round her as she turns (回旋踢, the dive's turn in the air,
## the super's turn): an ellipse round `centre` seen from the side (`radius`, `squash`),
## from the front over the far side and back round the near side, revealed to `head` and
## eroding behind `tail`, fainter and slimmer where it passes behind her.
func wind(canvas: Node2D, layer: int, centre: Vector2, radius: float, squash: float, thick: float, head: float, tail: float, awake: bool, variant: int) -> void:
	if head <= 0.0 or tail >= 1.0:
		return
	var path := Paths.Arc.new(centre, 0.0, -TAU, radius, radius, thick)
	path.squash = squash
	var from := clampf(tail, 0.0, head)
	var strength: float = vfx.trail_strength(tail)
	var points := PackedVector2Array()
	var widths := PackedFloat32Array()
	var tint := PackedColorArray()
	var count := 36
	for n in range(count):
		var s := n / (count - 1.0)
		var u := lerpf(from, head, s)
		var near := 0.5 + 0.5 * sin(lerpf(path.a0, path.a1, u))
		points.append(path.point(u, 0.0))
		widths.append(thick * vfx.taper(s) * lerpf(0.55, 1.0, near))
		tint.append(Color(1, 1, 1, strength * lerpf(0.35, 1.0, near) * smoothstep(0.0, 0.2, s)))
	vfx.stroke(canvas, layer, points, widths, tint, awake, variant, "kick", false)

## The gold start-up light (a short 0..1 envelope over the first frames).
func activation_strength(t: float) -> float:
	if t >= ACTIVATION:
		return 0.0
	return smoothstep(0.0, 1.0, t + 1.0) * (1.0 - smoothstep(ACTIVATION * 0.4, ACTIVATION, t))

## Glints flung off the start-up, on its first tick.
func emit_activation(f: RefCounted, tick: int, awake: bool, centre: Vector2 = Vector2(0.0, -40.0)) -> void:
	if tick != 0:
		return
	var seed: int = f.attack_instance * 211 + f.slot * 7919
	vfx.glint_burst(vfx.world(f, centre), 10, Vector2(0.0, -0.3), 50.0, 150.0, seed, awake)

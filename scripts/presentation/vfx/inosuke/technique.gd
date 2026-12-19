extends "res://scripts/presentation/vfx/technique_base.gd"
## One of Inosuke's rebuilt techniques. InosukeVfx calls these hooks; the shared ones are
## in technique_base.gd.
const Kit = preload("res://scripts/presentation/vfx/inosuke/kit.gd")
## Frames the pale start-up light of a special lasts (the reference's is short:
## his specials come out at once).
const ACTIVATION := 5.0
## A blade arc is drawn out over the LEAD frames before its hit frame, so it is
## whole when the blow lands (hitstop holds it there); it starts eroding from its
## tail HOLD frames later and is gone FADE frames after that.
const LEAD := 2.0
const HOLD := 1.0
const FADE := 9.0

## A blade cut along `keys` (start, control, end), fighter-local.
static func cut(keys: Array, thickness: float) -> Paths.Sweep:
	return Paths.Sweep.new(keys[0], keys[1], keys[2], thickness)

## How far a cut landing on frame `start` is drawn out at move time `t` (0..1).
static func cut_head(t: float, start: float, lead: float = LEAD) -> float:
	return clampf((t - start + lead) / lead, 0.0, 1.0)

## How far its tail has eroded (0..1; 1 is gone).
static func cut_tail(t: float, start: float, hold: float = HOLD, fade: float = FADE) -> float:
	return clampf((t - start - hold) / fade, 0.0, 1.0)

## His blows burst a little lower on the opponent than the others'.
func chest_height() -> float:
	return 34.0

## The pale start-up light (a short 0..1 envelope over the first frames).
func activation_strength(t: float) -> float:
	if t >= ACTIVATION:
		return 0.0
	return smoothstep(0.0, 1.0, t + 1.0) * (1.0 - smoothstep(ACTIVATION * 0.4, ACTIVATION, t))

## Glints flung off the start-up, on its first tick.
func emit_activation(f: RefCounted, tick: int, awake: bool, centre: Vector2 = Vector2(0.0, -32.0)) -> void:
	if tick != 0:
		return
	var seed: int = f.attack_instance * 211 + f.slot * 7919
	vfx.glint_burst(vfx.world(f, centre), 12, Vector2(0.0, -0.3), 60.0, 170.0, seed, awake)

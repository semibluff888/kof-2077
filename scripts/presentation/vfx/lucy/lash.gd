extends "res://scripts/presentation/vfx/lucy/technique.gd"
## The wire normals (5A 2A jA flick it, 5C 2C jC cut with it): the monowire leaves the
## fingertips of the drawn hand. A flick whips it straight out to the front of the hit box,
## taut on the hit, then reels it back in. A cut sends its head along a curve through the
## box (a big arc in front at chest height for 5C, low along the floor for 2C, from overhead
## diagonally down for jC) with the wire trailing from her hand and a thin iridescent cut left
## behind the head; then the wire is reeled in.

## Heads of the cuts (start, control, end), fighter-local, stretched to the front of the hit box.
const SWEEPS := {
	"stand_heavy": [Vector2(20, -80), Vector2(76, -70), Vector2(66, -24)],
	"crouch_heavy": [Vector2(24, -34), Vector2(70, -26), Vector2(70, -3)],
	"air_heavy": [Vector2(14, -92), Vector2(70, -74), Vector2(68, 2)],
}
## Where along a cut the head is on the hit frame, and the frames it takes over the whole curve.
const HIT_U := 0.7
const SWEEP_FRAMES := 3.5
const CUT_THICK := 4.5

func sweep(move: Resource) -> Paths.Sweep:
	return cut(reaching(move, SWEEPS[move.clip_id()], 0.92), CUT_THICK)

## How far along its cut the head is at move time `t`.
func sweep_u(t: float, start: float) -> float:
	return clampf((t - start) / SWEEP_FRAMES + HIT_U, 0.0, 1.0)

func emit(f: RefCounted, actor: Node2D, tick: int) -> void:
	var move: Resource = f.move
	if tick != move.startup:
		return
	var seed: int = f.attack_instance * 149 + f.slot * 7919
	var head: Vector2
	if SWEEPS.has(move.clip_id()):
		head = sweep(move).point(HIT_U, 0.0)
	else:
		head = reach_point(move, hand(f, actor, tick))
	vfx.mote_burst(vfx.world(f, head), 3 if heavy(move) else 2, vfx.world_dir(f, Vector2(1.0, 0.0)), 40.0, 110.0, seed, actor.form_active())

func draw(canvas: Node2D, layer: int, f: RefCounted, actor: Node2D) -> void:
	var move: Resource = f.move
	var awake: bool = actor.form_active()
	var t := clock(f)
	var start := float(move.startup)
	var pose := hand(f, actor)
	var from: Vector2 = pose[1] if pose.size() == 2 else Vector2(14, -56)
	if not SWEEPS.has(move.clip_id()):
		lash(canvas, layer, from, reach_point(move, pose), t, start, awake, f.attack_instance)
		return
	var path := sweep(move)
	var begin := start - HIT_U * SWEEP_FRAMES
	if t < begin:
		return
	# The cut the head leaves, then the wire from her hand to the head.
	vfx.arc_stroke(canvas, layer, path, sweep_u(t, start), cut_tail(t, start + 1.0), 1.0, awake, f.attack_instance, 1.0, "wire")
	var finish := start + (1.0 - HIT_U) * SWEEP_FRAMES
	var back := clampf((t - finish - 1.0) / BACK, 0.0, 1.0)
	if back >= 1.0:
		return
	var head: Vector2 = path.point(sweep_u(t, start), 0.0)
	if back > 0.0:
		head = head.lerp(from, Wire.ease_out(back))
	var length := from.distance_to(head)
	var line := Wire.points(from, head, 26, -length * 0.1 * (1.0 - clampf((t - begin) / SWEEP_FRAMES, 0.0, 1.0)), 0.6, length * 0.1 * sin(PI * back),
		2.0 * sin(PI * back), 2.5, float(f.attack_instance))
	vfx.wire(canvas, layer, line, 1.0 - smoothstep(0.7, 1.0, back), awake, f.attack_instance, -1.0, 1.0 - back)

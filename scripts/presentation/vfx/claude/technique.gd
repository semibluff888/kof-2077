extends "res://scripts/presentation/vfx/technique_base.gd"
## One of Claude's techniques. ClaudeVfx calls these hooks; the shared ones are in
## technique_base.gd. Her hand never holds anything: the quill flies ahead of it and draws the
## stroke, so a technique also says where the quill is (`quill`).
const Kit = preload("res://scripts/presentation/vfx/claude/kit.gd")
## A stroke is drawn out over the LEAD frames before its hit frame, whole on it (hitstop holds
## it there), and erodes from its tail HOLD frames later, gone FADE frames after that.
const LEAD := 2.0
const HOLD := 1.0
const FADE := 7.0
const KICK_LEAD := 2.0
const KICK_FADE := 9.0

## Where the quill's nib is while this technique leads it: {"at" (fighter-local), "angle",
## "rate" (how fast it gets there)}, or {} to leave it at her fingertips.
func quill(_f: RefCounted, _actor: Node2D) -> Dictionary:
	return {}

## Shapes for a page of this technique in flight, in world units round it (unmirrored).
func draw_shot(_canvas: Node2D, _layer: int, _shot: Dictionary, _track: Dictionary, _awakened: bool) -> void:
	pass

## A curved stroke along `keys` (start, control, end), fighter-local.
static func cut(keys: Array, thickness: float) -> Paths.Sweep:
	return Paths.Sweep.new(keys[0], keys[1], keys[2], thickness)

## How far a stroke landing on frame `start` is drawn out at move time `t` (0..1).
static func cut_head(t: float, start: float, lead: float = LEAD) -> float:
	return clampf((t - start + lead) / lead, 0.0, 1.0)

## How far its tail has eroded (0..1; 1 is gone).
static func cut_tail(t: float, start: float, hold: float = HOLD, fade: float = FADE) -> float:
	return clampf((t - start - hold) / fade, 0.0, 1.0)

## The quill at the head of `path`, `head` of the way along it, leaning into its travel.
static func at_head(path: RefCounted, head: float, rate: float = 60.0) -> Dictionary:
	var along: Vector2 = path.point(minf(1.0, head + 0.05), 0.0) - path.point(maxf(0.0, head - 0.05), 0.0)
	return {"at": path.point(head, 0.0), "angle": clampf(along.y * 0.03, -0.6, 0.8), "rate": rate}

## Her fingertips, fighter-local, on the drawing shown, or on the one shown at move tick `tick`
## (particles must not depend on how often the view is drawn).
func fingers(f: RefCounted, actor: Node2D, tick: int = -1) -> Vector2:
	var clip: String = actor.clip
	var index: int = actor.frame_index
	if tick >= 0 and f.move != null:
		clip = f.move.clip_id()
		index = actor.move_clip_frame(tick, clip) if actor.fighter != null and actor.fighter.move == f.move else 0
	var at: Vector2 = vfx.hand(actor, clip, index)
	return Vector2(10, -60) if at == Vector2.INF else at

## Gold dust off her fingertips on a special's first tick; the floor stays as it is.
func emit_activation(f: RefCounted, actor: Node2D, tick: int) -> void:
	if tick == 0:
		vfx.mote_burst(vfx.world(f, fingers(f, actor, 0)), 7, Vector2(0.0, -0.5), 20.0, 80.0, f.attack_instance * 211 + f.slot * 7919, 0.9)

## A super's charge through its freeze, strength `k`: a ring of writing opens on the floor under
## her, gold dust is drawn in to the nib, and light gathers there.
func charge(canvas: Node2D, layer: int, f: RefCounted, actor: Node2D, k: float, awake: bool, seed: int, reach: float) -> void:
	if k <= 0.01:
		return
	var tip := fingers(f, actor)
	match layer:
		Kit.FLOOR, Kit.SIGIL:
			vfx.set_base(canvas, vfx.world_transform(Vector2(f.x, vfx.combat.FLOOR_Y)))
			vfx.floor_ring(canvas, layer, Vector2.ZERO, lerpf(12.0, reach, 1.0 - pow(1.0 - k, 2.0)), minf(1.0, k * 1.6), k * 1.2, awake)
			vfx.set_base(canvas, vfx.frame_transform(f.x, f.y, f.facing))
		Kit.GLOW:
			vfx.light(canvas, tip, 18.0, Color(Kit.tone(awake), 0.4 * k))
		Kit.LIGHT:
			for n in range(14):
				var phase := fposmod(k * 2.2 + vfx.rand(seed, n), 1.0)
				var from := tip + Vector2.from_angle(vfx.rand(seed, n + 20) * TAU) * lerpf(26.0, 50.0, vfx.rand(seed, n + 40))
				vfx.light(canvas, from.lerp(tip, phase * phase), 1.5, Color(Kit.GOLD, 0.95 * k * (1.0 - phase * 0.5)))
			vfx.glint(canvas, layer, tip, 20.0 + 14.0 * k, 0.55 * k, 1, 0.0)

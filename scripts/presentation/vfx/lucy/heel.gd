extends "res://scripts/presentation/vfx/lucy/technique.gd"
## 新月踵 (6B, overhead): over the top of her front flip the heel rises high (motes off it), then
## comes down in front of her as a silver crescent from overhead to the front of the hit box,
## the shape the move is named for, with a thin iridescent edge along its inside.

const HEEL := [Vector2(-2, -90), Vector2(46, -80), Vector2(50, -26)]
## The heel at the top of the flip (drawing 4), for its motes.
const TOP := Vector2(5, -82)
const THICK := 8.0
const EDGE := 0.4

func path(move: Resource) -> Paths.Sweep:
	return cut(reaching(move, HEEL, 0.92), THICK)

func emit(f: RefCounted, actor: Node2D, tick: int) -> void:
	var move: Resource = f.move
	var awake: bool = actor.form_active()
	var seed: int = f.attack_instance * 163 + f.slot * 7919
	if tick == move.startup - 3:
		vfx.mote_burst(vfx.world(f, TOP), 5, Vector2(0.0, -0.8), 30.0, 90.0, seed, awake)
	if tick == move.startup:
		vfx.spark_burst(vfx.world(f, path(move).point(0.85, 0.0)), 6, vfx.world_dir(f, Vector2(0.4, 1.0)), 60.0, 150.0, seed + 1, awake)

func contact(event: Dictionary, move: Resource, attacker: RefCounted, awakened: bool) -> void:
	vfx.strike(event, attacker, 0.9, awakened)

func draw(canvas: Node2D, layer: int, f: RefCounted, actor: Node2D) -> void:
	var move: Resource = f.move
	var awake: bool = actor.form_active()
	var t := clock(f)
	var start := float(move.startup)
	var head := cut_head(t, start, KICK_LEAD + 1.0)
	var tail := cut_tail(t, start, 1.0, KICK_FADE + 2.0)
	if head <= 0.0 or tail >= 1.0:
		return
	var crescent := path(move)
	vfx.arc_stroke(canvas, layer, crescent, head, tail, 1.0, awake, f.attack_instance)
	# The iridescent edge just inside the crescent.
	var inner := cut(reaching(move, [HEEL[0] + Vector2(4, 6), HEEL[1] + Vector2(-4, 6), HEEL[2] + Vector2(-4, 0)], 0.88), THICK * EDGE)
	vfx.arc_stroke(canvas, layer, inner, head, minf(1.0, tail + 0.05), 0.9, awake, f.attack_instance, 1.0, "wire")

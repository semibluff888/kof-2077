extends "res://scripts/presentation/vfx/yor/technique.gd"
## 荆棘·伏刺 (3C): she drops low and slides in with a long thrust along the floor. A long gold
## needle runs from where the slide began to a point just past the front of the hit box, so
## it leads her body; dust trails off her feet while she slides and glints spark off the point.

## The stiletto's height on the hit frames (low_stab frames 3-4: the blade level at -23, tip at
## (39, -23)), the needle's width, and how far past the front of the hit box its point runs.
const HEIGHT := -23.0
const THICK := 10.0
const AHEAD := 6.0
## Frames before the hit frame when the needle starts to run out ahead of her.
const RUN := 3.0

## The needle's point at move time `t`, fighter-local.
func head(f: RefCounted, t: float) -> Vector2:
	var move: Resource = f.move
	var out := clampf((t - float(move.startup) + RUN) / RUN, 0.0, 1.0)
	return Vector2(lerpf(30.0, move.box.end.x / vfx.body_scale() + AHEAD, out), HEIGHT)

func emit(f: RefCounted, actor: Node2D, tick: int) -> void:
	var move: Resource = f.move
	mark_origin(f, tick, move.startup - int(RUN))
	var seed: int = f.attack_instance * 191 + f.slot * 7919 + tick * 13
	if f.grounded and tick < move.startup + move.active and tick % 2 == 0:
		vfx.dust_burst(vfx.world(f, Vector2(-6.0, 0.0)), 2, vfx.world_dir(f, Vector2(-0.8, 0.0)), seed, 0.7)
	if tick == move.startup:
		vfx.glint_burst(vfx.world(f, head(f, float(tick))), 5, vfx.world_dir(f, Vector2(1.0, 0.0)), 40.0, 140.0, seed + 1, actor.form_active())

func draw(canvas: Node2D, layer: int, f: RefCounted, actor: Node2D) -> void:
	var move: Resource = f.move
	var t := clock(f)
	var start := float(move.startup)
	if t < start - RUN:
		return
	var gone := cut_tail(t, start + float(move.active) - 1.0, 0.0, 6.0)
	if gone >= 1.0:
		return
	var point := head(f, t)
	var from: Vector2 = origin_local(f, HEIGHT)
	from.x = minf(from.x, point.x - 60.0)
	vfx.needle(canvas, layer, from.lerp(point, gone * 0.9), point, THICK * lerpf(1.0, 0.6, gone), vfx.trail_strength(gone), actor.form_active(), f.attack_instance, 20)

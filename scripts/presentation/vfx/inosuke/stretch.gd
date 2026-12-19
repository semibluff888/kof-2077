extends "res://scripts/presentation/vfx/inosuke/technique.gd"
## 玖之牙 伸·蜿蜒切 (3C): his arms stretch out of their joints and both blades cut
## low along the floor far past his hands. A long jagged arc skims the ground, its head
## already past the front of the hit box when the blow lands, a shorter one under it for
## the second blade, kicking up a line of dust.

## The two cuts, fighter-local (stretch_slash frames 3-4: both blades level at the
## shins, his hands at x 25-45): the main cut, stretched to just past the front of the hit
## box, and a thinner, shorter one under it a frame later (not a mirror of the first).
const CUTS := [[[Vector2(-4, -24), Vector2(52, -27), Vector2(104, -8)], 14.0, 0.0, 0], [[Vector2(18, -10), Vector2(54, -7), Vector2(84, -4)], 6.0, 1.0, 2]]
## How far past the hit box the heads run.
const LEAD_SHARE := 1.04

func path(move: Resource, index: int) -> Paths.Sweep:
	var spec: Array = CUTS[index]
	return cut(reaching(move, spec[0], LEAD_SHARE) if index == 0 else spec[0], float(spec[1]))

## The head of the long cut at move time `t`, fighter-local times the drawing scale
## (tests: it runs ahead of the hit box while the blow is out).
func head(f: RefCounted, t: float) -> Vector2:
	var move: Resource = f.move
	return path(move, 0).point(cut_head(t, float(move.startup)), 0.0) * vfx.body_scale()

func emit(f: RefCounted, actor: Node2D, tick: int) -> void:
	var move: Resource = f.move
	if tick != move.startup:
		return
	var seed: int = f.attack_instance * 113 + f.slot * 7919
	var reach: float = box_front(move, LEAD_SHARE)
	for n in range(5):
		var x: float = lerpf(18.0, reach, (n + 0.5) / 5.0)
		if f.grounded:
			vfx.dust_burst(vfx.world(f, Vector2(x, 0.0)), 2, vfx.world_dir(f, Vector2(0.6, 0.0)), seed + n, 0.8)
		vfx.glint_burst(vfx.world(f, Vector2(x, -10.0)), 2, vfx.world_dir(f, Vector2(0.8, -0.3)), 40.0, 110.0, seed + 20 + n, actor.form_active())

func draw(canvas: Node2D, layer: int, f: RefCounted, actor: Node2D) -> void:
	var move: Resource = f.move
	var awake: bool = actor.form_active()
	var t := clock(f)
	for index in range(CUTS.size()):
		var start: float = float(move.startup) + float(CUTS[index][2])
		var head_at := cut_head(t, start)
		var tail := cut_tail(t, start, 2.0, 9.0)
		if head_at > 0.0 and tail < 1.0:
			vfx.fang(canvas, layer, path(move, index), head_at, tail, 1.0, awake, int(CUTS[index][3]) + f.attack_instance)

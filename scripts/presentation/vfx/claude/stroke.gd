extends "res://scripts/presentation/vfx/claude/technique.gd"
## Her brush strokes: the A and C normals, 五·七·五 (5AA, 5AAC) and 划重点 (6B). The quill runs
## ahead of her hand and draws one stroke of ink out to what the blow reaches: wet at its head,
## dry hairs at its tail, a few loose hairs beside it on the heavy ones, drops thrown off where
## it lands.

## Centrelines per strike, fighter-local: [start, control, end, thickness], fitted to the hand
## on the drawings (the start near the hand drawn back, the end past the hand thrown out).
const STROKES := {
	"5A": [[Vector2(8, -64), Vector2(50, -70), Vector2(50, -32), 7.5]],
	"5AA": [[Vector2(10, -24), Vector2(58, -26), Vector2(58, -68), 7.5]],
	"5AAC": [[Vector2(-4, -60), Vector2(92, -76), Vector2(76, -22), 10.0], [Vector2(18, -14), Vector2(98, -10), Vector2(74, -80), 11.0]],
	"5C": [[Vector2(4, -80), Vector2(92, -80), Vector2(62, -16), 11.0]],
	"2A": [[Vector2(16, -34), Vector2(50, -36), Vector2(48, -6), 6.5]],
	"2C": [[Vector2(-4, -26), Vector2(34, 8), Vector2(70, -24), 9.5]],
	"jA": [[Vector2(12, -64), Vector2(60, -56), Vector2(44, -4), 7.5]],
	"jC": [[Vector2(12, -84), Vector2(90, -68), Vector2(52, 4), 11.0]],
	"6B": [[Vector2(2, -92), Vector2(76, -104), Vector2(58, -3), 13.0]],
}
## Loose hairs beside a heavy stroke: offset, width against the stroke's, how far they lag.
const HAIRS := [[1.05, 0.2, 0.05], [-0.95, 0.16, 0.12]]

func paths(f: RefCounted, move: Resource) -> Array:
	var result: Array = []
	for keys: Array in STROKES[vfx.key(move)]:
		result.append(cut(reaching(move, keys.slice(0, 3), 0.92), keys[3]))
	return result

## Which strike the move is on, for the quill: the last one that has begun to be drawn.
func _index(move: Resource, t: float) -> int:
	var at := 0
	var list := starts(move)
	for n in range(list.size()):
		if t >= float(list[n]) - LEAD - 1.0:
			at = n
	return at

func quill(f: RefCounted, _actor: Node2D) -> Dictionary:
	var t := clock(f)
	var n := _index(f.move, t)
	var start := float(starts(f.move)[n])
	if t < start - LEAD - 1.0 or t > start + 3.0:
		return {}
	return at_head(paths(f, f.move)[n], cut_head(t, start), 70.0)

func emit(f: RefCounted, actor: Node2D, tick: int) -> void:
	var move: Resource = f.move
	var hits := starts(move)
	if not tick in hits:
		return
	var n := hits.find(tick)
	var path: RefCounted = paths(f, move)[n]
	var seed: int = f.attack_instance * 149 + f.slot * 7919 + n * 17
	var along: Vector2 = path.point(1.0, 0.0) - path.point(0.85, 0.0)
	vfx.drop_burst(vfx.world(f, path.point(0.96, 0.0)), 7 if heavy(move) or vfx.key(move) == "6B" else 3, vfx.world_dir(f, along.normalized()), 50.0, 150.0, seed, actor.form_active())
	if vfx.key(move) == "6B" and f.grounded:
		vfx.dust_burst(vfx.world(f, Vector2(58.0, 0.0)), 6, Vector2.ZERO, seed + 3, 0.9)

func draw(canvas: Node2D, layer: int, f: RefCounted, actor: Node2D) -> void:
	var move: Resource = f.move
	var t := clock(f)
	var hits := starts(move)
	var list := paths(f, move)
	var broad: bool = float(list[0].thick) > 8.0
	for n in range(hits.size()):
		var head := cut_head(t, float(hits[n]))
		var tail := cut_tail(t, float(hits[n]), HOLD, FADE + (2.0 if broad else 0.0))
		if head <= 0.0 or tail >= 1.0:
			continue
		var path: RefCounted = list[n]
		vfx.arc_stroke(canvas, layer, path, head, tail, 1.0, actor.form_active(), f.attack_instance + n, 1.0, "ink")
		if broad and layer == Kit.FRONT:
			for hair: Array in HAIRS:
				vfx.hair(canvas, path, clampf(head - float(hair[2]), 0.0, 1.0), minf(1.0, tail * 1.15), float(path.thick) * float(hair[0]) * 0.62, float(path.thick) * float(hair[1]), actor.form_active(), f.attack_instance + n)

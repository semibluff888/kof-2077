extends "res://scripts/presentation/vfx/inosuke/technique.gd"
## 肆之牙 切细 (5A > A > C). The second blow is one jagged arc cutting down across
## his front. The last stage cuts three times (hit frames 8, 10, 12); each cut throws
## a fan of thin pointed strokes out from his hands like an opening wing (the
## reference's fine-cutting fan), turned a different way each time, with orange sparks among
## them; the third adds a level thrust with a lighter second one under it.

## 5AA: the blade comes down from overhead in front of him to low (slice_2 frames 1-3).
const SECOND := [Vector2(2, -62), Vector2(46, -56), Vector2(50, -12)]
## Where the fan of strokes opens from (his hands on slice_3), its turn per cut, spread,
## and stroke lengths, fighter-local.
const ROOT := Vector2(6, -34)
const TURNS := [-0.18, 0.16, -0.02]
const SPREAD := 0.85
const STROKES := 4
## The third cut's level thrusts (slice_3 frame 5: both blades out at the chest): a main
## thrust and a thinner, shorter one under it, [keys, thickness, delay].
const THRUSTS := [[[Vector2(-2, -38), Vector2(40, -42), Vector2(78, -32)], 12.0, 0.0], [[Vector2(10, -24), Vector2(40, -20), Vector2(64, -26)], 6.0, 0.8]]

func strokes(f: RefCounted, move: Resource, segment: int) -> Array:
	var result: Array = []
	var seed: int = f.attack_instance * 53 + segment * 11
	var reach: float = box_front(move, 0.95) - ROOT.x
	for n in range(STROKES):
		var a: float = float(TURNS[segment % TURNS.size()]) + SPREAD * (float(n) / (STROKES - 1) - 0.5) + (vfx.rand(seed, n) - 0.5) * 0.2
		var direction := Vector2.from_angle(a)
		var length: float = reach * lerpf(0.75, 1.0, vfx.rand(seed, n + 10))
		var curl: float = (0.22 if n % 2 == 0 else -0.22) * (1.0 if segment % 2 == 0 else -1.0)
		var keys: Array = [ROOT + direction * 8.0, ROOT + direction.rotated(curl) * length * 0.55, ROOT + direction * length]
		result.append([cut(keys, lerpf(6.0, 8.0, vfx.rand(seed, n + 20))), n * 0.35])
	if segment == 2:
		for thrust: Array in THRUSTS:
			result.append([cut(thrust[0], float(thrust[1])), float(thrust[2])])
	return result

func emit(f: RefCounted, actor: Node2D, tick: int) -> void:
	var move: Resource = f.move
	if move.clip_id() != "slice_3":
		if tick == move.startup:
			var sweep := cut(reaching(move, SECOND, 0.92), 12.0)
			vfx.glint_burst(vfx.world(f, sweep.point(0.75, 0.0)), 5, vfx.world_dir(f, Vector2(0.5, 0.6)), 50.0, 140.0, f.attack_instance * 71 + f.slot * 7919,
				actor.form_active())
		return
	var list := starts(move)
	for index in range(list.size()):
		if tick != int(list[index]):
			continue
		var seed: int = f.attack_instance * 307 + index * 41 + f.slot * 7919
		var middle: Vector2 = ROOT + Vector2(box_front(move, 0.95) - ROOT.x, 0.0) * 0.6
		vfx.spark_burst(vfx.world(f, middle), 7, vfx.world_dir(f, Vector2(0.8, -0.3)), 80.0, 200.0, seed)
		vfx.glint_burst(vfx.world(f, middle), 4, vfx.world_dir(f, Vector2(0.6, 0.0)), 40.0, 120.0, seed + 1, actor.form_active())

func draw(canvas: Node2D, layer: int, f: RefCounted, actor: Node2D) -> void:
	var move: Resource = f.move
	var awake: bool = actor.form_active()
	var t := clock(f)
	if move.clip_id() != "slice_3":
		var start := float(move.startup)
		vfx.fang(canvas, layer, cut(reaching(move, SECOND, 0.92), 12.0), cut_head(t, start), cut_tail(t, start), 1.0, awake, f.attack_instance)
		return
	var list := starts(move)
	for index in range(list.size()):
		var start: float = float(list[index])
		if t < start - LEAD or t > start + 12.0:
			continue
		var group := strokes(f, move, index)
		for n in range(group.size()):
			var at: float = start + float(group[n][1])
			var head := cut_head(t, at, 1.5)
			var tail := cut_tail(t, at, 0.5, 7.0)
			if head > 0.0 and tail < 1.0:
				vfx.fang(canvas, layer, group[n][0], head, tail, 1.0, awake, index * 5 + n)

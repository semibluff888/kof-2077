extends "res://scripts/presentation/vfx/inosuke/technique.gd"
## Sword normals (5A 2A jA 5C 2C jC): jagged cyan blade arcs painted with black ink
## along their outer edge and tail, cyan glints thrown off their edges as they land. 5A
## and jA cut with one blade; 2A, 5C, 2C and jC add a lighter cut for the second blade.

const CUTS := {
	"stand_light": [[[Vector2(-6, -12), Vector2(34, -4), Vector2(46, -36)], 11.0, 0.0, 0]],
	"crouch_light": [[[Vector2(-4, -26), Vector2(26, -26), Vector2(48, -17)], 9.0, 0.0, 1], [[Vector2(14, -8), Vector2(34, -4), Vector2(46, -12)], 4.5, 1.5, 2]],
	"air_light": [[[Vector2(2, -50), Vector2(40, -52), Vector2(50, -26)], 10.0, 0.0, 3]],
	"stand_heavy": [[[Vector2(-8, -64), Vector2(48, -62), Vector2(62, -18)], 16.0, 0.0, 0], [[Vector2(10, -12), Vector2(44, -14), Vector2(58, -40)], 8.0, 1.5, 1]],
	"crouch_heavy": [[[Vector2(-26, -36), Vector2(34, -36), Vector2(66, -6)], 14.0, 0.0, 2], [[Vector2(8, -4), Vector2(40, -2), Vector2(60, -20)], 7.0, 1.5, 3]],
	"air_heavy": [[[Vector2(-10, -66), Vector2(54, -64), Vector2(46, 4)], 16.0, 0.0, 0], [[Vector2(14, -50), Vector2(46, -40), Vector2(44, -6)], 7.0, 1.5, 2]],
}

func cuts(move: Resource) -> Array:
	return CUTS.get(move.clip_id(), CUTS.stand_light)

## The path of cut `index` of `move`: the main cut reaches the front of its hit box, the
## lighter second cut keeps its own, shorter reach.
func path(move: Resource, index: int) -> Paths.Sweep:
	var spec: Array = cuts(move)[index]
	return cut(reaching(move, spec[0], 0.92) if index == 0 else spec[0], float(spec[1]))

func emit(f: RefCounted, actor: Node2D, tick: int) -> void:
	var move: Resource = f.move
	var awake: bool = actor.form_active()
	var list: Array = cuts(move)
	for index in range(list.size()):
		if tick != move.startup + int(float(list[index][2])):
			continue
		var seed: int = f.attack_instance * 167 + f.slot * 7919 + index * 37
		var sweep := path(move, index)
		# Glints flung off the edge as the cut lands.
		for n in range(8 if move.kind == "heavy" else 5):
			var u: float = 0.4 + 0.6 * vfx.rand(seed, n)
			var along: Vector2 = sweep.point(minf(u + 0.02, 1.0), 0.0) - sweep.point(maxf(u - 0.02, 0.0), 0.0)
			var velocity: Vector2 = along.normalized() * lerpf(60.0, 160.0, vfx.rand(seed, n + 20)) + Vector2(0.0, -lerpf(10.0, 50.0, vfx.rand(seed, n + 40)))
			vfx.glints.spawn(vfx.world(f, sweep.point(u, 0.0)), vfx.world_dir(f, velocity), lerpf(0.16, 0.3, vfx.rand(seed, n + 60)), lerpf(1.2, 2.2, vfx.rand(seed, n + 80)),
				0, Kit.WHITE.lerp(Kit.tone(awake), 0.5), 120.0, 2.0, 0.0, 0.0, 0.6)

func draw(canvas: Node2D, layer: int, f: RefCounted, actor: Node2D) -> void:
	var move: Resource = f.move
	var awake: bool = actor.form_active()
	var t := clock(f)
	var list: Array = cuts(move)
	for index in range(list.size()):
		var start: float = float(move.startup) + float(list[index][2])
		var head := cut_head(t, start)
		var tail := cut_tail(t, start)
		if head <= 0.0 or tail >= 1.0:
			continue
		vfx.fang(canvas, layer, path(move, index), head, tail, 1.0, awake, int(list[index][3]) + f.attack_instance)

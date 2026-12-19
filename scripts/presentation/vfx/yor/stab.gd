extends "res://scripts/presentation/vfx/yor/technique.gd"
## Stiletto normals (5A 2A jA 5C 2C jC): thin gold-white needles of light along the thrust,
## a white-hot point just past the stiletto's tip; glints spark off the point as the blow
## lands. 5A, 2A and jA thrust one stiletto; 5C, 2C and jC thrust both, the second a lighter,
## shorter needle half a beat later at its own angle, never a mirror of the first.

const STABS := {
	"stand_light": [[Vector2(22, -52), Vector2(43, -54), 6.0, 0.0, THRUST_EXTEND]],
	"stand_heavy": [[Vector2(16, -51), Vector2(35, -52), 7.5, 0.0, THRUST_EXTEND], [Vector2(20, -45), Vector2(36, -47), 4.5, 1.5, SECOND_EXTEND]],
	"crouch_light": [[Vector2(14, -28), Vector2(28, -28), 5.5, 0.0, THRUST_EXTEND]],
	"crouch_heavy": [[Vector2(10, -28), Vector2(27, -34), 7.5, 0.0, THRUST_EXTEND], [Vector2(12, -24), Vector2(25, -27), 4.5, 1.5, SECOND_EXTEND]],
	"air_light": [[Vector2(16, -43), Vector2(29, -27), 6.0, 0.0, THRUST_EXTEND]],
	"air_heavy": [[Vector2(8, -34), Vector2(24, -16), 7.5, 0.0, THRUST_EXTEND], [Vector2(4, -30), Vector2(20, -20), 4.5, 1.5, SECOND_EXTEND]],
}

func stabs(move: Resource) -> Array:
	return STABS.get(move.clip_id(), STABS.stand_light)

## Thrust `index` of `move`: [tail, head, width] fighter-local.
func thrust(move: Resource, index: int) -> Array:
	var spec: Array = stabs(move)[index]
	return [spec[0], thrust_head(move, spec[0], spec[1], float(spec[4])), float(spec[2])]

func emit(f: RefCounted, actor: Node2D, tick: int) -> void:
	var move: Resource = f.move
	var awake: bool = actor.form_active()
	var list: Array = stabs(move)
	for index in range(list.size()):
		if tick != move.startup + int(float(list[index][3])):
			continue
		var seed: int = f.attack_instance * 167 + f.slot * 7919 + index * 37
		var line := thrust(move, index)
		var direction: Vector2 = (Vector2(line[1]) - Vector2(line[0])).normalized()
		vfx.glint_burst(vfx.world(f, line[1]), 5 if move.kind == "heavy" else 3, vfx.world_dir(f, direction), 40.0, 130.0, seed, awake)

func draw(canvas: Node2D, layer: int, f: RefCounted, actor: Node2D) -> void:
	var move: Resource = f.move
	var awake: bool = actor.form_active()
	var t := clock(f)
	var list: Array = stabs(move)
	for index in range(list.size()):
		var start: float = float(move.startup) + float(list[index][3])
		var out := cut_head(t, start)
		var gone := cut_tail(t, start)
		if out <= 0.0 or gone >= 1.0:
			continue
		var line := thrust(move, index)
		var tail: Vector2 = line[0]
		var head: Vector2 = tail.lerp(line[1], lerpf(0.35, 1.0, out))
		vfx.needle(canvas, layer, tail.lerp(head, gone * 0.85), head, float(line[2]) * lerpf(1.0, 0.6, gone), vfx.trail_strength(gone), awake, index + f.attack_instance)

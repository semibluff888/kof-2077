extends "res://scripts/presentation/vfx/inosuke/technique.gd"

const CENTRE := Vector2(0, -32)
## Where the cuts land when the opponent is not in reach, and how far it may be.
const TARGET := Vector2(56, -34)
const REACH := 130.0
## Size of the crosses round the target; the last one's.
const X_SIZE := 30.0
const FINAL_SIZE := 52.0
const BACK := -14.0

func target(f: RefCounted) -> Vector2:
	return target_local(f, TARGET, REACH)

## The cuts of blow `segment`: [path, frames after the blow, thickness scale, variant].
func blows(f: RefCounted, move: Resource, segment: int) -> Array:
	var c := target(f)
	var last: bool = segment == move.hit_count() - 1
	if segment % 2 == 1 and not last:
		return [[cut([Vector2(0, -30), c + Vector2(-10, -10), c + Vector2(34, -6)], 12.0), 0.0, 1.0, 0], [cut([Vector2(10, -20), c + Vector2(-6, 8), c + Vector2(20, 6)], 6.0), 1.0, 1.0, 2]]
	var s: float = FINAL_SIZE if last else X_SIZE
	var thick: float = 24.0 if last else 16.0
	# A main diagonal cut and a shorter, thinner rising one across its lower half: an
	# uneven cross, never a mirrored X.
	return [[cut([c + Vector2(-0.9, -0.8) * s, c + Vector2(0.3, -0.8) * s, c + Vector2(0.85, 0.6) * s], thick), 0.0, 1.0, 1],
		[cut([c + Vector2(-0.4, 0.6) * s, c + Vector2(0.35, 0.55) * s, c + Vector2(0.7, -0.35) * s], thick * 0.55), 1.0, 1.0, 3]]

func emit(f: RefCounted, actor: Node2D, tick: int) -> void:
	var move: Resource = f.move
	var awake: bool = actor.form_active()
	mark_origin(f, tick, move.startup)
	var seed: int = f.attack_instance * 701 + f.slot * 7919 + tick * 29
	if tick == 0:
		vfx.glint_burst(vfx.world(f, CENTRE), 16, Vector2.ZERO, 60.0, 180.0, seed, awake)
	var list := starts(move)
	for index in range(list.size()):
		if tick != int(list[index]):
			continue
		var at: Vector2 = vfx.world(f, target(f))
		vfx.spark_burst(at, 8, vfx.world_dir(f, Vector2(0.6, -0.4)), 90.0, 220.0, seed + index)

func contact(event: Dictionary, move: Resource, attacker: RefCounted, awakened: bool) -> void:
	var last: bool = int(event.get("segment", 0)) == move.hit_count() - 1
	vfx.strike(event, attacker, 1.4 if last else 0.9, awakened, last)
	if last and event.type == "hit":
		vfx.spark_burst(event.position, 14, Vector2(float(attacker.facing) * 0.6, -0.5), 120.0, 280.0, attacker.attack_instance * 89 + 11)

func draw(canvas: Node2D, layer: int, f: RefCounted, actor: Node2D) -> void:
	var move: Resource = f.move
	var awake: bool = actor.form_active()
	var t := clock(f)
	var age := charge_age(f)
	var held := float(move.freeze_frames + move.startup)
	if age < held + 2.0:
		# The charge: a pale light gathering round him through the freeze.
		var k := smoothstep(0.0, 6.0, age) * (1.0 - smoothstep(held - 2.0, held + 2.0, age))
		vfx.activation(canvas, layer, f, actor, k, awake, CENTRE)
	var since := t - float(move.startup)
	if since >= -1.0 and since < float(move.active) + 8.0:
		var origin := origin_local(f, 0.0)
		var fade := 1.0 - smoothstep(float(move.active), float(move.active) + 8.0, since)
		vfx.speed_lines(canvas, layer, Vector2(minf(origin.x, BACK - 40.0), -26.0), Vector2(BACK, -26.0), 16.0, fade * clampf((since + 1.0) / 2.0, 0.0, 1.0),
			f.attack_instance, awake)
	var list := starts(move)
	for index in range(list.size()):
		var start: float = float(list[index])
		if t < start - LEAD or t > start + 14.0:
			continue
		for spec: Array in blows(f, move, index):
			var at: float = start + float(spec[1])
			var head := cut_head(t, at)
			var tail := cut_tail(t, at, 1.5 if index == list.size() - 1 else 1.0, 10.0)
			if head > 0.0 and tail < 1.0:
				vfx.fang(canvas, layer, spec[0], head, tail, 1.0, awake, int(spec[3]) + index)

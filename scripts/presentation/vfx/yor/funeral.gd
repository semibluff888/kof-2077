extends "res://scripts/presentation/vfx/yor/technique.gd"
## 荆棘公主·葬送之舞 (MAX, 236236A+C). Through the super freeze thorn vines climb out of the
## floor behind her and a crimson rose of light opens behind her. The rising kick that opens
## it (funeral_dance frame 4) draws a crescent up in front of her; then she passes back and
## forth through the opponent hanging in the air (combat's rush, DuelMove.rush_turns), and
## every pass leaves a gold thread of light across the opponent with petals scattering off
## it, so the threads cross into a net. For the last she leaps (frames 11-12, drawn in the
## air) and drives her heel down: a big crescent comes down through the opponent; the floor
## breaks where they are slammed, thorns burst out of it and behind the fighters a huge
## crimson rose of light bursts open, its petals flying.

const CENTRE := Vector2(0, -40)
const TARGET := Vector2(50, -40)
const REACH := 170.0
## The opening up-kick (frame 4, the foot up at about (17, -78)): an arc round her hips from
## low in front up to overhead.
const UP_CENTRE := Vector2(4, -40)
const UP_SPAN := Vector2(0.6, -1.45)
const UP_RADIUS := 40.0
const UP_THICK := 10.0
## The threads the passes leave, round the opponent's chest (world-sized): half their length
## and their height at the start and the end of each pass, by pass.
const THREAD := 70.0
const THREADS := [Vector2(-10, 12), Vector2(12, -14), Vector2(-16, 6), Vector2(8, -8)]
## Seconds a thread lasts: it shoots across, holds, then thins away.
const THREAD_LIFE := 0.9
const HEEL := [Vector2(14, -118), Vector2(46, -102), Vector2(46, -34)]
const HEEL_THICK := 13.0
## The vines behind her through the freeze: [floor point, control, tip] fighter-local, widths.
const VINES := [[Vector2(-14, 0), Vector2(-40, -40), Vector2(-26, -96)], [Vector2(-28, 0), Vector2(-70, -30), Vector2(-62, -78)],
	[Vector2(-4, 0), Vector2(-10, -50), Vector2(-40, -112)]]
const VINE_THICK := 10.0
## The rose behind her through the freeze (local centre, size), and the big one of the finish
## behind the fighters (world units; the first capture's 240 washed the screen red).
const SHADOW_ROSE := Vector2(-26, -58)
const SHADOW_SIZE := 110.0
const FINAL_BLOOM := 130.0
const FINAL_LIFE := 0.7
## The thorns bursting out of the floor at the finish (seconds), and the crater.
const THORNS := 1.1
const CRATER := 1.6
## Ticks after the last blow when she lands.
const LAND := 3

func target(f: RefCounted) -> Vector2:
	return target_local(f, TARGET, REACH)

func up_kick() -> Paths.Arc:
	return Paths.Arc.new(UP_CENTRE, UP_SPAN.x, UP_SPAN.y, UP_RADIUS, UP_RADIUS + 6.0, UP_THICK)

func heel(f: RefCounted) -> RefCounted:
	var back: float = HEEL[0].x
	var stretch := maxf(target(f).x + 10.0 - back, HEEL[2].x - back) / (HEEL[2].x - back)
	var keys: Array = []
	for key: Vector2 in HEEL:
		keys.append(Vector2(back + (key.x - back) * stretch, key.y))
	return cut(keys, HEEL_THICK)

func emit(f: RefCounted, actor: Node2D, tick: int) -> void:
	var move: Resource = f.move
	var awake: bool = actor.form_active()
	mark_origin(f, tick, 0)
	var seed: int = f.attack_instance * 809 + f.slot * 7919 + tick * 31
	if tick == 0:
		vfx.glint_burst(vfx.world(f, CENTRE), 14, Vector2(0.0, -0.5), 50.0, 160.0, seed + 70, awake)
		vfx.petal_burst(vfx.world(f, Vector2(-20, -50)), 10, Vector2(-0.4, -0.8), 90.0, seed + 71, awake)
	var list := starts(move)
	for index in range(list.size()):
		if tick != int(list[index]):
			continue
		if index > 0 and index < list.size() - 1:
			# A pass: a gold thread across the opponent where she ran through.
			var victim = vfx.combat.fighters[1 - f.slot]
			var at := Vector2(float(victim.x), float(victim.y) - 34.0)
			var lane: Vector2 = THREADS[(index - 1) % THREADS.size()]
			vfx.bursts.append({"kind": "thread", "technique": self, "at": at, "age": 0.0, "life": THREAD_LIFE, "facing": float(f.facing), "seed": seed + index,
				"awake": awake, "from": lane.x, "to": lane.y})
			vfx.petal_burst(at, 4, Vector2(float(f.facing) * 0.8, -0.3), 120.0, seed + index * 3, awake)
			vfx.spark_burst(at, 8, Vector2(float(f.facing), -0.2), 90.0, 220.0, seed + index * 5, awake)
	if list.size() > 0 and f.grounded and tick == int(list[list.size() - 1]) + LAND:
		vfx.dust_burst(vfx.world(f, Vector2(10, 0)), 8, Vector2.ZERO, seed + 82, 1.2)

func contact(event: Dictionary, move: Resource, attacker: RefCounted, awakened: bool) -> void:
	var last: bool = int(event.get("segment", 0)) == move.hit_count() - 1
	vfx.strike(event, attacker, 1.5 if last else 0.7, awakened, last)
	if not last or event.type != "hit":
		return
	# The finish: the floor breaks under the opponent, thorns burst out of it and a huge rose of
	# light opens behind the fighters.
	var seed: int = attacker.attack_instance * 97 + 23
	var floor_at := Vector2(event.position.x, Arena.FLOOR_Y)
	var facing := float(attacker.facing)
	vfx.bursts.append({"kind": "crater", "technique": self, "at": floor_at, "age": 0.0, "life": CRATER, "size": 26.0, "facing": 1.0, "seed": seed, "awake": awakened})
	vfx.bursts.append({"kind": "thorns", "technique": self, "at": floor_at, "age": 0.0, "life": THORNS, "facing": facing, "seed": seed + 1, "awake": awakened})
	vfx.bursts.append({"kind": "bloom", "at": event.position + Vector2(0.0, -10.0), "age": 0.0, "life": FINAL_LIFE, "size": FINAL_BLOOM, "facing": facing, "seed": seed + 2,
		"awake": awakened, "cell": 1, "behind": true})
	vfx.bursts.append({"kind": "ring", "at": floor_at + Vector2(0.0, -2.0), "age": 0.0, "life": 0.32, "size": 46.0, "squash": 0.38, "facing": facing, "seed": seed + 3,
		"awake": awakened})
	vfx.petal_burst(event.position, 24, Vector2(0.0, -0.9), 240.0, seed + 4, awakened, 1.3)
	vfx.debris_burst(floor_at, 8, Vector2(0.0, -0.3), seed + 5, 1.2)
	vfx.dust_burst(floor_at, 9, Vector2.ZERO, seed + 6, 1.3)

func draw(canvas: Node2D, layer: int, f: RefCounted, actor: Node2D) -> void:
	var move: Resource = f.move
	var awake: bool = actor.form_active()
	var t := clock(f)
	var age := charge_age(f)
	var freeze := float(move.freeze_frames)
	if age < freeze + 8.0:
		# Thorns climbing behind her and a rose of light opening behind her, through the freeze.
		var k := smoothstep(0.0, 3.0, age) * (1.0 - smoothstep(freeze - 2.0, freeze + 8.0, age))
		var grow := smoothstep(0.0, freeze * 0.7, age)
		if layer == Kit.SIGIL or layer == Kit.FLOOR:
			vfx.bloom(canvas, layer, SHADOW_ROSE, SHADOW_SIZE * lerpf(0.55, 1.0, grow), k * 0.85, 1, age * 0.01, awake)
		for n in range(VINES.size()):
			_vine(canvas, layer, Kit.FLOOR, cut(VINES[n], VINE_THICK), clampf(grow * 1.2 - n * 0.12, 0.0, 1.0), k, n)
		vfx.activation(canvas, layer, f, actor, k * 0.6, awake, CENTRE)
	var list := starts(move)
	if list.is_empty():
		return
	var first: float = float(list[0])
	var up_head := cut_head(t, first, KICK_LEAD + 1.0)
	var up_tail := cut_tail(t, first, 1.5, 10.0)
	if up_head > 0.0 and up_tail < 1.0:
		vfx.arc_stroke(canvas, layer, up_kick(), up_head, up_tail, 1.0, awake, f.attack_instance)
	var last: float = float(list[list.size() - 1])
	var heel_head := cut_head(t, last, 3.0)
	var heel_tail := cut_tail(t, last, 2.0, 14.0)
	if heel_head > 0.0 and heel_tail < 1.0:
		vfx.arc_stroke(canvas, layer, heel(f), heel_head, heel_tail, 1.0, awake, f.attack_instance + 1)

## A thorny vine grown `grow` of the way along `path` from the floor, narrowing to its tip, on
## `solid` (FLOOR or FRONT) with its glow (YorVfx.thorn_vine).
func _vine(canvas: Node2D, layer: int, solid: int, path: RefCounted, grow: float, alpha: float, row: int) -> void:
	if grow <= 0.02 or alpha <= 0.01:
		return
	var points := PackedVector2Array()
	var widths := PackedFloat32Array()
	var tint := PackedColorArray()
	for n in range(20):
		var s := n / 19.0
		points.append(path.point(s * grow, 0.0))
		widths.append(float(path.thick) * lerpf(1.0, 0.35, s * grow) * smoothstep(0.0, 0.08, 1.0 - s))
		tint.append(Color(1, 1, 1, alpha))
	vfx.thorn_vine(canvas, layer, solid, points, widths, tint, row, float(path.thick) * 7.0)

func draw_burst(canvas: Node2D, layer: int, burst: Dictionary, k: float) -> void:
	match burst.kind:
		"thread":
			if not layer in [Kit.GLOW, Kit.FRONT, Kit.LIGHT]:
				return
			var shoot := clampf(k / 0.07, 0.0, 1.0)
			var thin := smoothstep(0.35, 1.0, k)
			var from := Vector2(-THREAD, float(burst.from))
			var to := Vector2(THREAD, float(burst.to))
			var head: Vector2 = from.lerp(to, shoot)
			vfx.needle(canvas, layer, from.lerp(head, thin * 0.6), head, lerpf(5.0, 2.0, thin), 1.0 - thin, bool(burst.awake), int(burst.seed), 20)
		"crater":
			vfx.crater(canvas, layer, Vector2.ZERO, float(burst.size), float(burst.age), float(burst.life), int(burst.seed))
		"thorns":
			# Five vines burst out of the floor in a fan, then sink back.
			var rise := 1.0 - pow(1.0 - clampf(k / 0.12, 0.0, 1.0), 3.0)
			var sink := 1.0 - smoothstep(0.55, 1.0, k)
			var seed: int = burst.seed
			for n in range(5):
				var solid: int = Kit.FRONT if n % 2 == 1 else Kit.FLOOR
				var side := lerpf(-1.0, 1.0, n / 4.0)
				var root := Vector2(side * 18.0, 1.0)
				var tip := Vector2(side * lerpf(40.0, 60.0, vfx.rand(seed, n)), -lerpf(56.0, 92.0, vfx.rand(seed, n + 10)))
				var bend := root.lerp(tip, 0.5) + Vector2(-side * 18.0, -6.0)
				_vine(canvas, layer, solid, cut([root, bend, tip], VINE_THICK + 2.0), rise * sink, 1.0 - smoothstep(0.8, 1.0, k), n)

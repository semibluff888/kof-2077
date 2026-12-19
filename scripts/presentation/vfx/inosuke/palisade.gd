extends "res://scripts/presentation/vfx/inosuke/technique.gd"

const CENTRE := Vector2(0, -32)
const TARGET := Vector2(44, -32)
const REACH := 120.0
## The giant wave, fighter-local: from above his raised blades at the top of the leap
## (palisade frame 12, blade tips at about (8, -91)) over the front and down through the
## opponent to the floor; and the smaller one that runs on low in front of him as he lands
## (frame 14, blades swept low to about (35, -1)). Widths.
const FINAL := [Vector2(-16, -112), Vector2(104, -132), Vector2(126, -4)]
const FINAL_THICK := 52.0
const ECHO := [Vector2(4, -34), Vector2(70, -40), Vector2(112, -6)]
const ECHO_THICK := 22.0
## Frames the big wave takes to sweep down from the top of the leap: it is whole when the
## last blow lands (hitstop holds it there; the drawn cut follows two frames later), then
## erodes as he comes down. Frames after the last blow when the small wave starts.
const SWEEP := 2.5
const ECHO_DELAY := 3.5
## Ticks after the last blow when he springs (frame 11 is a frame before it) and lands.
const SPRING := -1
const LAND := 3
## The dome of light: width (local units) and frames it takes to grow.
const DOME := 150.0
const DOME_GROW := 5.0
## Seconds a spark shower lasts, and its size (local units) on the sawing blows and the last.
const SHOWER := 0.3
const SHOWER_SIZE := 84.0
const SHOWER_LAST := 120.0
const BACK := -14.0

func target(f: RefCounted) -> Vector2:
	return target_local(f, TARGET, REACH)

## The short sawing stroke of blow `segment` across the target (alternating directions).
func saw(f: RefCounted, segment: int) -> Paths.Sweep:
	var c := target(f)
	var dip := 6.0 if segment % 2 == 0 else -6.0
	var keys: Array = [c + Vector2(-26, -4 + dip), c + Vector2(0, dip * 1.6), c + Vector2(26, 4 - dip)]
	if segment % 2 == 1:
		keys.reverse()
	return cut(keys, 11.0)

func emit(f: RefCounted, actor: Node2D, tick: int) -> void:
	var move: Resource = f.move
	var awake: bool = actor.form_active()
	mark_origin(f, tick, 0)
	var seed: int = f.attack_instance * 809 + f.slot * 7919 + tick * 31
	if tick == 0:
		vfx.glint_burst(vfx.world(f, CENTRE), 14, Vector2(0.0, -0.5), 50.0, 160.0, seed + 70, awake)
		vfx.spark_burst(vfx.world(f, Vector2(0, -6)), 18, Vector2(0.0, -1.2), 70.0, 200.0, seed + 71)
	var list := starts(move)
	for index in range(list.size()):
		if tick != int(list[index]):
			continue
		var at: Vector2 = vfx.world(f, target(f))
		var last: bool = index == list.size() - 1
		vfx.spark_burst(at, 18 if last else 12, vfx.world_dir(f, Vector2(0.5, -0.7)), 110.0, 280.0, seed + index)
		vfx.bursts.append({"kind": "shower", "technique": self, "at": at, "age": 0.0, "life": SHOWER * (1.4 if last else 1.0),
			"size": SHOWER_LAST if last else SHOWER_SIZE, "facing": float(f.facing), "seed": seed + index, "awake": awake, "cell": index,
			"heading": lerpf(-0.75, -0.3, vfx.rand(seed, index))})
		if last:
			vfx.glint_burst(vfx.world(f, Vector2(FINAL[2]) * 0.9), 12, vfx.world_dir(f, Vector2(0.4, -0.5)), 60.0, 180.0, seed + 50, awake)
	if list.size() > 0 and f.grounded:
		var final_blow: int = int(list[list.size() - 1])
		if tick == final_blow + SPRING:
			vfx.dust_burst(vfx.world(f, Vector2(0, 0)), 6, Vector2.ZERO, seed + 80, 1.0)
			vfx.glint_burst(vfx.world(f, Vector2(4, -4)), 8, Vector2(0.0, -1.0), 50.0, 150.0, seed + 81, awake)
		elif tick == final_blow + LAND:
			vfx.dust_burst(vfx.world(f, Vector2(10, 0)), 9, Vector2.ZERO, seed + 82, 1.3)
			vfx.bursts.append({"kind": "ring", "at": vfx.world(f, Vector2(10, -1)), "age": 0.0, "life": 0.28, "size": 34.0, "squash": 0.4, "facing": float(f.facing),
				"seed": seed + 83, "awake": awake})

func contact(event: Dictionary, move: Resource, attacker: RefCounted, awakened: bool) -> void:
	var last: bool = int(event.get("segment", 0)) == move.hit_count() - 1
	vfx.strike(event, attacker, 1.5 if last else 0.7, awakened, last)

func draw(canvas: Node2D, layer: int, f: RefCounted, actor: Node2D) -> void:
	var move: Resource = f.move
	var awake: bool = actor.form_active()
	var t := clock(f)
	var age := charge_age(f)
	var freeze := float(move.freeze_frames)
	if age < freeze + 6.0:
		# The dome of light where he stands, through the freeze.
		var k := smoothstep(0.0, 2.0, age) * (1.0 - smoothstep(freeze - 4.0, freeze + 6.0, age))
		var grow := lerpf(0.65, 1.0, smoothstep(0.0, DOME_GROW, age))
		vfx.set_base(canvas, vfx.world_transform(Vector2(f.x, Arena.FLOOR_Y)))
		vfx.dome_flash(canvas, layer, Vector2.ZERO, DOME * grow, k * (0.92 + 0.08 * sin(age * 2.3)))
		vfx.set_base(canvas, vfx.frame_transform(f.x, f.y, f.facing))
		if layer == Kit.LIGHT:
			vfx.body_flash(canvas, f, actor, Color(Kit.GOLD, 0.35 * k))
	if t < float(move.startup) + 6.0:
		# The dash in: white brush slashes wheeling round him and speed streaks behind.
		var origin := origin_local(f, 0.0)
		var fade := 1.0 - smoothstep(float(move.startup), float(move.startup) + 6.0, t)
		vfx.speed_lines(canvas, layer, Vector2(minf(origin.x, BACK - 40.0), -30.0), Vector2(BACK, -30.0), 18.0, fade * smoothstep(1.0, 3.0, t), f.attack_instance, awake)
		for n in range(2):
			var slash := Paths.Arc.new(Vector2(8.0 + n * 10.0, -30.0), -2.5 + n * 0.4, 0.8 - n * 0.3, 30.0 + n * 9.0, 36.0 + n * 6.0, 8.0 - n * 2.5)
			vfx.crescent(canvas, layer, slash, clampf((t - 1.0 - n * 2.0) / 3.0, 0.0, 1.0), clampf((t - 5.0 - n * 2.0) / 6.0, 0.0, 1.0), 0.95, awake)
	var list := starts(move)
	for index in range(list.size()):
		var start: float = float(list[index])
		if index == list.size() - 1:
			vfx.wave(canvas, layer, cut(FINAL, FINAL_THICK), cut_head(t, start, SWEEP), cut_tail(t, start, 4.0, 14.0), 1.0, awake, 0)
			var later := start + ECHO_DELAY
			vfx.wave(canvas, layer, cut(ECHO, ECHO_THICK), cut_head(t, later, 2.5), cut_tail(t, later, 2.0, 12.0), 0.9, awake, 1)
			continue
		var head := cut_head(t, start, 1.5)
		var tail := cut_tail(t, start, 0.5, 5.0)
		if head > 0.0 and tail < 1.0:
			vfx.fang(canvas, layer, saw(f, index), head, tail, 1.0, awake, index)

## A spark shower off a sawing blow: it bursts out to full size and fades.
func draw_burst(canvas: Node2D, layer: int, burst: Dictionary, k: float) -> void:
	if burst.kind != "shower":
		return
	var grow := lerpf(0.6, 1.0, 1.0 - pow(1.0 - clampf(k / 0.35, 0.0, 1.0), 3.0))
	vfx.shower(canvas, layer, Vector2.ZERO, float(burst.heading), float(burst.size) * grow, 1.0 - smoothstep(0.4, 1.0, k), int(burst.cell))

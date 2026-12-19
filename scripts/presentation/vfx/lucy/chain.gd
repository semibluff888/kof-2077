extends "res://scripts/presentation/vfx/lucy/technique.gd"
## 单分子线·连斩 (5A > A > C). The second blow (wire_2) is a backhand lash: the head hooks out
## from her shoulder and across the front of the box at shoulder height, leaving a thin cut, and
## snaps back. The last (wire_3): she raises the hand and the wire whirls once round above her
## head (a flat loop, its far side fainter), then two cuts come down in front of her, the first
## from overhead diagonally down onto the box (hit 1), the second lower (hit 2), each leaving a
## thin iridescent cut, and the wire is reeled in.

## Heads of the cuts (start, control, end), fighter-local, stretched to the front of the box.
const SECOND := [Vector2(18, -66), Vector2(62, -80), Vector2(56, -48)]
const FIRST_CUT := [Vector2(4, -96), Vector2(74, -88), Vector2(84, -40)]
const SECOND_CUT := [Vector2(34, -72), Vector2(88, -54), Vector2(80, -10)]
## Where along a cut the head is on its hit frame, and how many frames the whole curve takes.
const HIT_U := 0.7
const SWEEP_FRAMES := 3.0
const CUT_THICK := 4.5
## The whirl over her head: frames it spans, its loop (radii round a point above her hand) and
## how many turns it makes.
const WHIRL := Vector2(2.5, 7.0)
const LOOP := Vector2(22.0, 7.0)
const LOOP_RISE := 8.0
const TURNS := 1.25

func cuts(move: Resource) -> Array:
	if move.clip_id() == "wire_2":
		return [cut(reaching(move, SECOND, 0.92), CUT_THICK)]
	return [cut(reaching(move, FIRST_CUT, 0.92), CUT_THICK + 0.5), cut(reaching(move, SECOND_CUT, 0.92), CUT_THICK)]

## How far along cut `index` the head is at move time `t`.
func cut_u(move: Resource, index: int, t: float) -> float:
	return clampf((t - float(starts(move)[index])) / SWEEP_FRAMES + HIT_U, 0.0, 1.0)

func emit(f: RefCounted, actor: Node2D, tick: int) -> void:
	var move: Resource = f.move
	var hits := starts(move)
	if not tick in hits:
		return
	var index: int = hits.find(tick)
	var seed: int = f.attack_instance * 157 + f.slot * 7919 + tick * 31
	var path: RefCounted = cuts(move)[mini(index, cuts(move).size() - 1)]
	vfx.mote_burst(vfx.world(f, path.point(HIT_U, 0.0)), 3, vfx.world_dir(f, Vector2(0.6, 0.6)), 40.0, 120.0, seed, actor.form_active())

func draw(canvas: Node2D, layer: int, f: RefCounted, actor: Node2D) -> void:
	var move: Resource = f.move
	var awake: bool = actor.form_active()
	var t := clock(f)
	var pose := hand(f, actor)
	var from: Vector2 = pose[1] if pose.size() == 2 else Vector2(12, -60)
	var paths := cuts(move)
	var hits := starts(move)
	# The cuts the head leaves.
	for index in range(paths.size()):
		var start := float(hits[index])
		if t >= start - HIT_U * SWEEP_FRAMES:
			vfx.arc_stroke(canvas, layer, paths[index], cut_u(move, index, t), cut_tail(t, start + 1.0), 1.0, awake, f.attack_instance + index, 1.0, "wire")
	var head := Vector2.INF
	var bend := 0.0
	var first := float(hits[0]) - HIT_U * SWEEP_FRAMES
	if move.clip_id() == "wire_3" and t >= WHIRL.x and t < first:
		# The whirl above her head: the head runs round a flat loop over the raised hand.
		var turn := (t - WHIRL.x) / (WHIRL.y - WHIRL.x) * TAU * TURNS
		var centre := from + Vector2(0.0, -LOOP_RISE)
		head = centre + Vector2(sin(turn) * LOOP.x, -cos(turn) * LOOP.y)
		_loop_trail(canvas, layer, centre, turn, awake, f.attack_instance)
	var last := paths.size() - 1
	for index in range(paths.size()):
		var start := float(hits[index])
		var begin := start - HIT_U * SWEEP_FRAMES
		var finish := start + (1.0 - HIT_U) * SWEEP_FRAMES
		if t >= begin and t <= finish + 0.01:
			head = paths[index].point(cut_u(move, index, t), 0.0)
			bend = -0.1
		elif index < last and t > finish and t < float(hits[index + 1]) - HIT_U * SWEEP_FRAMES:
			# Carried over from the end of one cut to the start of the next.
			var next_begin := float(hits[index + 1]) - HIT_U * SWEEP_FRAMES
			var k := clampf((t - finish) / maxf(next_begin - finish, 0.01), 0.0, 1.0)
			head = paths[index].point(1.0, 0.0).lerp(paths[index + 1].point(0.0, 0.0), k)
			bend = 0.08
	var end := float(hits[last]) + (1.0 - HIT_U) * SWEEP_FRAMES
	var back := clampf((t - end - 1.0) / BACK, 0.0, 1.0)
	if head == Vector2.INF and t > end:
		if back >= 1.0:
			return
		head = paths[last].point(1.0, 0.0).lerp(from, Wire.ease_out(back))
	if head == Vector2.INF:
		return
	var length := from.distance_to(head)
	var line := Wire.points(from, head, 26, length * bend, 0.55, length * 0.1 * sin(PI * back), 2.0 * sin(PI * back), 2.5, float(f.attack_instance))
	vfx.wire(canvas, layer, line, 1.0 - smoothstep(0.7, 1.0, back), awake, f.attack_instance, -1.0, 1.0 - back)

## The light the whirling head leaves round the loop: the last half turn behind it, fainter and
## slimmer where the loop passes behind her head.
func _loop_trail(canvas: Node2D, layer: int, centre: Vector2, turn: float, awake: bool, variant: int) -> void:
	if not layer in [Kit.GLOW, Kit.FRONT, Kit.LIGHT]:
		return
	var points := PackedVector2Array()
	var widths := PackedFloat32Array()
	var tint := PackedColorArray()
	var count := 18
	for n in range(count):
		var s := float(n) / (count - 1)
		var a := turn - PI * (1.0 - s)
		var near := 0.5 + 0.5 * cos(a)
		points.append(centre + Vector2(sin(a) * LOOP.x, -cos(a) * LOOP.y))
		widths.append(3.2 * vfx.taper(s) * lerpf(0.5, 1.0, near))
		tint.append(Color(1, 1, 1, lerpf(0.35, 1.0, near) * smoothstep(0.0, 0.3, s)))
	vfx.stroke(canvas, layer, points, widths, tint, awake, variant, "wire")

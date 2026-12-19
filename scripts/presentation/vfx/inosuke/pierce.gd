extends "res://scripts/presentation/vfx/inosuke/technique.gd"
## 壹之牙 穿透 (236A/C): a pale start-up light, then he drives forward low with both
## blades thrust out. Two jagged cyan lances run from where he set off to points out
## past the front of the hit box (ahead of his body), white pressure arcs bow out in
## front of him and white speed streaks run back to where he set off, glints flying off
## his feet. 236C's second blow sweeps up in a big rising arc.

const CENTRE := Vector2(0, -32)
## The two lances (fang_pierce frames 2-5: both blades level at the waist), fighter-local:
## [height, thickness share, how far short of the main head it stops, ink variant]. The
## main lance leads; the second is thinner and shorter, so the pair is not symmetric.
const LANES := [[-26.0, 1.0, 0.0, 0], [-18.0, 0.5, 16.0, 2]]
## How far past the hit box the lances' heads run.
const LEAD_SHARE := 1.04
## Just behind his back, where the speed streaks end.
const BACK := -14.0
## 236C's rising second blow, fighter-local.
const RISING := [Vector2(8, -8), Vector2(80, -16), Vector2(56, -84)]
## Frames the trail and arcs take to clear after the dash stops (~0.15 s).
const CLEAR := 9.0

## The lances' head at move time `t`, fighter-local times the drawing scale.
func head(f: RefCounted, t: float) -> Vector2:
	var move: Resource = f.move
	var out := clampf((t - float(move.startup) + 1.0) / 2.0, 0.0, 1.0)
	return Vector2(lerpf(20.0, box_front(move, LEAD_SHARE), out), -24.0) * vfx.body_scale()

func emit(f: RefCounted, actor: Node2D, tick: int) -> void:
	var move: Resource = f.move
	var awake: bool = actor.form_active()
	emit_activation(f, tick, awake, CENTRE)
	mark_origin(f, tick, move.startup - 1)
	if tick < move.startup or tick >= move.startup + move.active:
		return
	var seed: int = f.attack_instance * 389 + f.slot * 7919 + tick * 17
	if tick % 2 == 0:
		vfx.glint_burst(vfx.world(f, Vector2(-4, -2)), 3, vfx.world_dir(f, Vector2(-1.0, -0.5)), 30.0, 110.0, seed, awake)
	var list := starts(move)
	if list.size() > 1 and tick == int(list[1]):
		vfx.glint_burst(vfx.world(f, RISING[2]), 6, vfx.world_dir(f, Vector2(0.2, -1.0)), 40.0, 140.0, seed + 2, awake)

func draw(canvas: Node2D, layer: int, f: RefCounted, actor: Node2D) -> void:
	var move: Resource = f.move
	var awake: bool = actor.form_active()
	var t := clock(f)
	var gather := activation_strength(t)
	if gather > 0.0:
		vfx.activation(canvas, layer, f, actor, gather, awake, CENTRE)
	var since := t - float(move.startup)
	if since < -1.0:
		return
	var end := float(move.active)
	var out := clampf((since + 1.0) / 2.0, 0.0, 1.0)
	var fade := 1.0 - smoothstep(end, end + CLEAR, since)
	if fade <= 0.0:
		return
	var origin := origin_local(f, 0.0)
	var big := heavy(move)
	vfx.speed_lines(canvas, layer, Vector2(minf(origin.x, BACK - 40.0), -24.0), Vector2(BACK, -24.0), 14.0, fade * out, f.attack_instance, awake)
	var front: float = head(f, t).x / vfx.body_scale()
	var shine := out * (1.0 - smoothstep(end - 2.0, end + 4.0, since))
	for lane: Array in LANES:
		var y: float = lane[0]
		var tip: float = front - float(lane[2])
		vfx.lance(canvas, layer, Vector2(minf(origin.x, tip - 50.0) + float(lane[2]) * 2.0, y + 2.0), Vector2(tip, y), (14.0 if big else 11.0) * float(lane[1]), shine, awake,
			int(lane[3]) + f.attack_instance)
	for n in range(2):
		var bow := Paths.Arc.new(Vector2(26.0 + n * 10.0, -26.0), -1.25, 1.25, 20.0 + n * 6.0, 20.0 + n * 6.0, 6.0 - n)
		vfx.crescent(canvas, layer, bow, clampf((since + 1.0 - n) / 2.0, 0.0, 1.0), clampf((since - 3.0 - n) / 6.0, 0.0, 1.0), 0.9 * fade, awake)
	var list := starts(move)
	if list.size() > 1:
		var rise: float = float(list[1])
		vfx.fang(canvas, layer, cut(RISING, 18.0), cut_head(t, rise), cut_tail(t, rise), 1.0, awake, f.attack_instance + 1)

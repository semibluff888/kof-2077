extends "res://scripts/presentation/vfx/zenitsu/technique.gd"
## 霹雳一闪·神速 (MAX): one pass at full speed straight through the opponent (combat's
## pass-through, DuelMove.cross_turn; Zenitsu plays the composed clip godspeed_flash,
## art/characters/zenitsu/sequences.json), who is struck twice more behind his back.
## Through the super freeze a white-gold pillar and a dense sphere of lightning build round
## him, lightning crackling at his feet as he coils. The release is one massive beam drawn
## in the world where he ran: its spiked head and lance lead him through the opponent, thick
## bolts race along it, and it thins to a crackling scar through the opponent once he has
## skidded to a stop beyond them. On the second cut lightning runs along the scar once more;
## as the sword clicks home a bolt falls from the sky onto the opponent, the scar flares
## and everything erodes. A whiffed or blocked opening leaves the beam to erode like
## 霹雳一闪's.

## Beam height above the floor, width, and how far its head leads his feet.
const HEIGHT := -38.0
const WIDTH := 24.0
const LEAD := 56.0
## Frames the beam holds at full once he has stopped, then frames it takes to thin to a scar.
const HOLD := 2.0
const THIN := 6.0
## The scar's width (share of the beam's) and brightness.
const SCAR_WIDTH := 0.3
const SCAR_ALPHA := 0.65
## Frames a cut makes the scar flare for, and how far either side of the opponent.
const FLARE := 7.0
const FLARE_REACH := 100.0
## Frames after the last cut before the beam and scar erode, and how long that takes.
const AFTER := 4.0
const ERODE := 16.0
## Frames the bolt from the sky lasts.
const SKY := 6.0

## Combat tick on which he stopped beyond the opponent, by slot: {"instance", "tick"}.
var _arrivals: Dictionary = {}

func reset() -> void:
	super.reset()
	_arrivals.clear()

func emit(f: RefCounted, actor: Node2D, tick: int) -> void:
	var move: Resource = f.move
	var awake: bool = actor.form_active()
	var seed: int = f.attack_instance * 163 + f.slot * 7919 + tick * 31
	mark_origin(f, tick, move.startup - 1)
	if tick < move.startup:
		vfx.mote_burst(vfx.world(f, Vector2(0.0, -40.0)), 4, 70.0, seed, awake)
		return
	var feet := Vector2(f.x, f.y - 2.0)
	if tick == move.startup:
		vfx.spark_burst(feet, 26, Vector2(-1.0, -0.4) * float(f.facing), 100.0, 280.0, seed + 1)
		vfx.debris_burst(feet, 8, Vector2(-float(f.facing) * 0.6, 0.0), seed + 2)
	var rushing: bool = f.rushing()
	var stopped := arrival(f)
	if rushing and stopped < 0 and absf(f.x - goal(f, move)) < 0.5:
		# He skids to a stop beyond the opponent: sparks spray back the way he came.
		_arrivals[f.slot] = {"instance": f.attack_instance, "tick": tick}
		stopped = tick
		vfx.spark_burst(feet, 18, Vector2(-float(f.facing), -0.5), 80.0, 240.0, seed + 3)
		vfx.debris_burst(feet, 5, Vector2(-float(f.facing) * 0.7, 0.0), seed + 4)
	var dashing: bool = stopped < 0 if rushing else (tick < move.cross_turn and not f.connected)
	if dashing:
		_stream(f, move, float(tick), seed)
	if not rushing:
		return
	if tick == move.hit_frames[1] or tick == move.hit_frames[2]:
		# A cut behind his back: lightning bursts along the scar through the opponent.
		var cut := flare_span(f, beam_line(f, move))
		var big: bool = tick == move.hit_frames[2]
		for n in range(12 if big else 8):
			var at: Vector2 = _world(cut.from.lerp(cut.to, (n + vfx.rand(seed, n)) / (12.0 if big else 8.0)))
			vfx.sparks.spawn(at, Vector2.from_angle(vfx.rand(seed, n + 17) * TAU) * lerpf(50.0, 160.0, vfx.rand(seed, n + 19)),
				lerpf(0.2, 0.42, vfx.rand(seed, n + 23)), lerpf(1.4, 2.8, vfx.rand(seed, n + 29)), 0, Kit.GOLD_HOT, 160.0, 1.4, 0.0, 0.0, 0.6, 2.4)
	if tick == move.hit_frames[2]:
		# The sword clicks home at his hip.
		var hilt: Vector2 = vfx.world(f, Vector2(6.0, -40.0))
		vfx.bursts.append({"kind": "star", "at": hilt, "age": 0.0, "life": 0.14, "size": 12.0, "facing": float(f.facing), "seed": seed + 5,
			"fill": Kit.GOLD_HOT, "rim": Kit.EMBER})
		vfx.spark_burst(hilt, 10, Vector2(0.0, -0.6), 60.0, 160.0, seed + 6)
		vfx.mote_burst(_world(Vector2(f.rush_anchor, -60.0)), 10, 80.0, seed + 7, awake)

## Sparks streaming back off the head of the beam while he dashes.
func _stream(f: RefCounted, move: Resource, t: float, seed: int) -> void:
	var line := beam_line(f, move)
	var at := _world(line.from.lerp(line.to, reveal(f, line, t)))
	var back: Vector2 = (line.from - line.to).normalized()
	for n in range(4):
		var spread := back.rotated(lerpf(-0.6, 0.6, vfx.rand(seed, n + 5)))
		vfx.sparks.spawn(at, spread * lerpf(80.0, 220.0, vfx.rand(seed, n)), lerpf(0.15, 0.32, vfx.rand(seed, n + 10)),
			lerpf(1.6, 2.8, vfx.rand(seed, n + 15)), 0, Kit.GOLD_HOT, 180.0, 1.5, 0.0, 0.0, 0.6, 2.5)

## The pass flashes mid-sized; the cut behind his back a little bigger; the sheath's cut
## lands biggest.
func contact(event: Dictionary, move: Resource, attacker: RefCounted, awakened: bool) -> void:
	var segment: int = int(event.get("segment", 0))
	var last: bool = segment >= move.hit_count() - 1
	vfx.strike(event, attacker, 1.6 if last else (0.8 if segment > 0 else 0.7), awakened, segment > 0)

## Where a pass-through stops: cross_reach beyond the spot it struck.
func goal(f: RefCounted, move: Resource) -> float:
	return f.rush_anchor + float(f.rush_facing) * move.cross_reach

## Combat tick on which he stopped beyond the opponent, or -1.
func arrival(f: RefCounted) -> int:
	var held: Dictionary = _arrivals.get(f.slot, {})
	return int(held.tick) if int(held.get("instance", -1)) == f.attack_instance else -1

## The beam in floor units (x as in the world, y above the floor): {"from" (where his dash
## began), "to" (its far end, LEAD past where he stops), "direction"}. Before the pass
## connects (and after a whiff or a block) its far end follows him.
func beam_line(f: RefCounted, move: Resource) -> Dictionary:
	var floor_y: float = vfx.combat.FLOOR_Y
	var rushing: bool = f.rushing()
	var direction := float(f.rush_facing if rushing else f.facing)
	var held: Dictionary = _origins.get(f.slot, {})
	var mine: bool = int(held.get("instance", -1)) == f.attack_instance
	var origin := Vector2(float(held.x), float(held.y)) if mine else Vector2(f.x, f.y)
	var to := Vector2(f.x + direction * LEAD, f.y - floor_y + HEIGHT)
	if rushing:
		to = Vector2(goal(f, move) + direction * LEAD, HEIGHT)
	return {"from": Vector2(origin.x, origin.y - floor_y + HEIGHT), "to": to, "direction": direction}

## The stretch of the scar a cut behind his back lights up: FLARE_REACH either side of
## the spot the opponent hangs over, within the beam.
func flare_span(f: RefCounted, line: Dictionary) -> Dictionary:
	var direction := float(line.direction)
	var near: float = maxf((f.rush_anchor - line.from.x) * direction - FLARE_REACH, 0.0)
	var far: float = minf((f.rush_anchor - line.from.x) * direction + FLARE_REACH, absf(line.to.x - line.from.x))
	return {"from": Vector2(line.from.x + direction * near, HEIGHT), "to": Vector2(line.from.x + direction * far, HEIGHT)}

## How much of the beam is out: its head leads him by LEAD until he stops.
func reveal(f: RefCounted, line: Dictionary, _t: float) -> float:
	var length: float = absf(line.to.x - line.from.x)
	if length < 1.0:
		return 1.0
	return clampf(((f.x - line.from.x) * float(line.direction) + LEAD) / length, 0.0, 1.0)

## Move time for the shapes. A whiffed or blocked opening skips combat to the recovery;
## its beam carries on from the cutoff instead of jumping.
func shape_time(f: RefCounted, t: float) -> float:
	var move: Resource = f.move
	var recovery := float(move.startup + move.active)
	if not f.rushing() and t >= recovery:
		return float(move.cross_turn) + t - recovery
	return t

func draw(canvas: Node2D, layer: int, f: RefCounted, actor: Node2D) -> void:
	var move: Resource = f.move
	var awake: bool = actor.form_active()
	var t := clock(f)
	var start := float(move.startup)
	var seed: int = f.attack_instance * 67 + f.move_frame
	if t < start + 1.0:
		var k := clampf(charge_age(f) / float(move.freeze_frames + move.startup), 0.0, 1.0)
		vfx.pillar(canvas, layer, Vector2(0.0, -60.0), 220.0, 70.0, k, awake, seed)
		vfx.sphere(canvas, layer, Vector2(2.0, -38.0), lerpf(30.0, 52.0, k), k, awake, seed + 3)
		if layer == Kit.LIGHT:
			vfx.body_flash(canvas, f, actor, Color(Kit.WHITE, 0.5 * k))
		if f.move_frame > 0:
			# Coiled to go: lightning crackles at his feet.
			for n in range(3):
				var x := lerpf(-16.0, 22.0, vfx.rand(seed, n))
				vfx.bolt(canvas, layer, Bolt.path(Vector2(x, -1.0), Vector2(x + lerpf(-8.0, 8.0, vfx.rand(seed, n + 3)), -lerpf(16.0, 34.0, vfx.rand(seed, n + 6))),
					seed + n * 11, 0.35, 3), 1.6, awake, 0.85)
		if t < start:
			return
	var now := shape_time(f, t)
	var rushing: bool = f.rushing()
	var line := beam_line(f, move)
	var out := reveal(f, line, now)
	if out <= 0.0:
		return
	vfx.set_base(canvas, Transform2D(0.0, Vector2(vfx.camera.zoom, vfx.camera.zoom), 0.0, vfx.camera.point(Vector2(0.0, vfx.combat.FLOOR_Y))))
	var last := float(move.hit_frames[move.hit_count() - 1])
	var erode_from: float = last + AFTER if rushing else float(move.cross_turn) + 2.0
	var erosion := clampf((now - erode_from) / ERODE, 0.0, 1.0)
	var head: Vector2 = line.from.lerp(line.to, out)
	var tail: Vector2 = line.from.lerp(head, erosion)
	var fade := 1.0 - smoothstep(0.7, 1.0, erosion)
	var direction: Vector2 = (line.to - line.from).normalized()
	var stopped := float(arrival(f))
	var running: bool = stopped < 0.0 if rushing else (now < float(move.cross_turn) and not f.connected)
	var finish: float = stopped if stopped >= 0.0 else (float(move.cross_turn) if not rushing else now)
	var thin := clampf((now - finish - HOLD) / THIN, 0.0, 1.0) if rushing and stopped >= 0.0 else 0.0
	var point := 1.0 if running else 1.0 - clampf((now - finish) / 4.0, 0.0, 1.0)
	var width := WIDTH * lerpf(1.0, 0.55, erosion)
	var alpha := fade * (1.0 - thin)
	if alpha > 0.01:
		vfx.beam(canvas, layer, tail, head, width, alpha, awake, seed, false)
		vfx.spearhead(canvas, layer, head, head + direction * width * lerpf(0.8, 2.2, point), width, alpha, point * alpha, awake)
		vfx.star(canvas, layer, head, width * lerpf(0.8, 1.4, point), 11, seed, point * alpha, Color(0.92, 0.98, 1.0), Kit.bolt_glow(awake))
		for n in range(3):
			var offset := direction.orthogonal() * (n - 1) * width * 0.38
			vfx.bolt(canvas, layer, Bolt.path(tail + offset, head + offset * 0.3, seed + n * 17, 0.07, 5), 2.2, awake, alpha)
		if point > 0.0 and layer == Kit.FRONT:
			vfx.speed_lines(canvas, tail, head, seed, 12, point)
	# Thinned, the beam is a crackling scar through the opponent; each cut behind his back
	# makes lightning run along it once more.
	var flare := 0.0
	if rushing:
		for index in [1, 2]:
			var age := now - float(move.hit_frames[index])
			if age >= 0.0 and age < FLARE:
				flare = maxf(flare, (1.0 - age / FLARE) * (1.0 if index == 2 else 0.7))
	var scar := fade * thin
	if scar > 0.01:
		var crack := Bolt.path(tail, head, seed + 7, 0.04, 5)
		match layer:
			Kit.BACK:
				canvas.draw_polyline(crack, Color(Kit.bolt_tint(awake), SCAR_ALPHA * scar), maxf(width * SCAR_WIDTH * 0.6, 1.4), true)
				canvas.draw_polyline(crack, Color(Kit.WHITE, 0.85 * scar), 0.9, true)
			Kit.GLOW:
				canvas.draw_polyline(crack, Color(Kit.GOLD, 0.24 * scar), width * SCAR_WIDTH * 3.0, true)
	if flare > 0.01:
		var cut := flare_span(f, line)
		vfx.beam(canvas, layer, cut.from, cut.to, width * 0.5 * (0.6 + 0.4 * flare), flare * fade, awake, seed + 11, false)
		for n in range(3):
			var offset := direction.orthogonal() * (n - 1) * width * 0.4
			vfx.bolt(canvas, layer, Bolt.path(cut.from + offset, cut.to - offset, seed + 23 + n * 13, 0.08, 4), 2.0, awake, flare * fade)
	if rushing:
		var sky := now - last
		if sky >= 0.0 and sky < SKY:
			# The sword clicks home and a bolt falls from the sky onto the opponent.
			var strike := 1.0 - sky / SKY
			var foot := Vector2(f.rush_anchor, -move.cross_float - 34.0)
			var top := foot + Vector2(lerpf(-40.0, 40.0, vfx.rand(seed, 3)) * float(f.rush_facing), -320.0)
			var trunk := Bolt.path(top, foot, seed + 41, 0.1, 5)
			vfx.bolt(canvas, layer, trunk, 3.0, awake, strike)
			for branch in Bolt.forks(trunk, seed + 47, 4, 44.0):
				vfx.bolt(canvas, layer, branch, 1.4, awake, strike * 0.7)
	if layer == Kit.BACK:
		vfx.scorch(canvas, tail.x, head.x, fade * 0.6)
	if layer != Kit.LIGHT:
		return
	if running:
		vfx.body_flash(canvas, f, actor, Color(Kit.WHITE, 0.6))
	elif rushing and now >= last:
		vfx.body_flash(canvas, f, actor, Color(Kit.GOLD_HOT, 0.5 * (1.0 - clampf((now - last) / 6.0, 0.0, 1.0))))

## A point in floor units back to the world.
func _world(point: Vector2) -> Vector2:
	return Vector2(point.x, point.y + vfx.combat.FLOOR_Y)

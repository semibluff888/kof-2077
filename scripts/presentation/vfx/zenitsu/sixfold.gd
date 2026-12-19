extends "res://scripts/presentation/vfx/zenitsu/technique.gd"
## 霹雳一闪·六连 (super): six passes straight through the opponent, who hangs in the air
## between the cuts (combat's cross-up rush, DuelMove.rush_turns; Zenitsu plays the
## composed clip sixfold_rush, art/characters/zenitsu/sequences.json).
## Through the super freeze a gold aura and crackling lightning gather round him and a
## ring of lightning spreads over the floor. Every pass is a dash beam drawn in the world
## where he ran it: its spiked head and lance lead him through the opponent, then it
## thins to a crackling scar behind the fighters, so the passes weave a lattice of
## lightning round the opponent. Each turn plants him in a spray of sparks with lightning
## crackling at his feet; before the last pass the light gathers on him for a beat. The
## last cut flashes big, the scars burst into sparks and erode with the last beam, and as
## he sheathes the sword a last crack of lightning bursts on the opponent. A whiffed or
## blocked opening leaves one beam that erodes like 霹雳一闪's.

## Beam heights above the floor at the start and the end of each pass: the opening draw
## low and level, the flying thrust at the hips, the rising cut up through the body, the
## thrust slanting down, the airborne cut steeply up, the last draw level.
const HEIGHTS := [Vector2(-32.0, -32.0), Vector2(-38.0, -46.0), Vector2(-16.0, -74.0), Vector2(-48.0, -30.0), Vector2(-18.0, -84.0), Vector2(-36.0, -36.0)]
const THICKNESS := [12.0, 8.0, 8.0, 8.0, 9.0, 18.0]
## How far a beam's head leads his feet along the pass.
const LEAD := 40.0
## Frames a beam holds at full once its dash is over, then frames it takes to thin to a scar.
const HOLD := 1.0
const THIN := 6.0
## A scar's width (share of its beam's) and brightness.
const SCAR_WIDTH := 0.3
const SCAR_ALPHA := 0.6
## Frames after the last cut before every beam and scar erodes, and how long that takes.
const AFTER := 5.0
const ERODE := 14.0
## The sword clicks home this many frames into the recovery (sixfold_rush's last drawing).
const SHEATHE := 17
## Frames the plant flash at his feet lasts after each turn.
const PLANT := 3.0

func emit(f: RefCounted, actor: Node2D, tick: int) -> void:
	var move: Resource = f.move
	var awake: bool = actor.form_active()
	var seed: int = f.attack_instance * 151 + f.slot * 7919 + tick * 29
	mark_origin(f, tick, move.startup - 1)
	if tick < move.startup:
		vfx.mote_burst(vfx.world(f, Vector2(0.0, -36.0)), 3, 50.0, seed, awake)
		return
	var feet := Vector2(f.x, f.y - 2.0)
	if tick == move.startup:
		vfx.spark_burst(feet, 16, Vector2(-1.0, -0.4) * float(f.facing), 80.0, 220.0, seed + 1)
		vfx.debris_burst(feet, 4, Vector2(-float(f.facing) * 0.5, 0.0), seed + 2)
	var rushing: bool = f.rushing()
	if not rushing:
		if tick < move.rush_turns[0]:
			_stream(f, move, 0, tick, seed)
		return
	var index: int = move.rush_pass(tick)
	var end: int = move.rush_pass_end(index)
	var dash_start: int = end - move.rush_dash if index > 0 else move.startup
	if index > 0 and tick == move.rush_turns[index - 1]:
		# He plants and turns: sparks fly on the way he came.
		vfx.spark_burst(feet, 12, Vector2(-float(f.facing), -0.5), 70.0, 190.0, seed + 3)
		vfx.debris_burst(feet, 3, Vector2(-float(f.facing) * 0.5, 0.0), seed + 4)
	if index > 0 and tick < dash_start and tick % 2 == 0:
		vfx.mote_burst(vfx.world(f, Vector2(0.0, -22.0)), 2, 40.0, seed + 5, awake)
	if tick >= dash_start and tick < end:
		_stream(f, move, index, tick, seed)
	var last: int = move.hit_count() - 1
	if tick == move.hit_frames[last]:
		# The last cut: every scar bursts into sparks.
		for each in range(last):
			var line := pass_line(f, move, each)
			for n in range(6):
				var at: Vector2 = _world(line.from.lerp(line.to, (n + vfx.rand(seed, each * 11 + n)) / 6.0))
				vfx.sparks.spawn(at, Vector2.from_angle(vfx.rand(seed, each * 17 + n) * TAU) * lerpf(40.0, 140.0, vfx.rand(seed, each * 19 + n)),
					lerpf(0.2, 0.4, vfx.rand(seed, each * 23 + n)), lerpf(1.4, 2.6, vfx.rand(seed, each * 29 + n)), 0, Kit.GOLD_HOT, 160.0, 1.4, 0.0, 0.0, 0.6, 2.4)
	if tick == move.startup + move.active + SHEATHE and last in f.hit_registry:
		# The sword clicks home: a last crack of lightning bursts on the opponent.
		var victim: RefCounted = vfx.combat.fighters[1 - f.slot]
		var at := Vector2(victim.x, victim.y - 34.0)
		vfx.bursts.append({"kind": "bolts", "at": at, "age": 0.0, "life": 0.2, "size": 44.0, "facing": float(f.facing), "seed": seed + 6, "awakened": awake})
		vfx.bursts.append({"kind": "star", "at": at, "age": 0.0, "life": 0.18, "size": 20.0, "facing": float(f.facing), "seed": seed + 7,
			"fill": Kit.GOLD_HOT, "rim": Kit.EMBER})
		vfx.spark_burst(at, 22, Vector2(0.0, -0.4), 90.0, 240.0, seed + 8)
		vfx.mote_burst(at, 6, 60.0, seed + 9, awake)

## Sparks streaming back off the head of the beam a pass is dashing out.
func _stream(f: RefCounted, move: Resource, index: int, tick: int, seed: int) -> void:
	var line := pass_line(f, move, index)
	var at := _world(line.from.lerp(line.to, reveal(f, move, index, float(tick), line)))
	var back: Vector2 = (line.from - line.to).normalized()
	for n in range(2):
		var spread := back.rotated(lerpf(-0.5, 0.5, vfx.rand(seed, n + 5)))
		vfx.sparks.spawn(at, spread * lerpf(60.0, 160.0, vfx.rand(seed, n)), lerpf(0.15, 0.3, vfx.rand(seed, n + 10)),
			lerpf(1.4, 2.4, vfx.rand(seed, n + 15)), 0, Kit.GOLD_HOT, 180.0, 1.5, 0.0, 0.0, 0.6, 2.5)

## Repeated cuts flash small so the beams stay readable; the last one lands big.
func contact(event: Dictionary, move: Resource, attacker: RefCounted, awakened: bool) -> void:
	var last: bool = int(event.get("segment", 0)) >= move.hit_count() - 1
	vfx.strike(event, attacker, 1.4 if last else 0.55, awakened, last)

## Pass `index` of the rush in floor units (x as in the world, y above the floor):
## {"from", "to" (the beam's far end, LEAD past where he stops), "start" (first dash
## frame), "end" (the frame after the dash)}. The opening runs from where his dash
## began; before it hits (and after a whiff) its far end follows him.
func pass_line(f: RefCounted, move: Resource, index: int) -> Dictionary:
	var floor_y: float = vfx.combat.FLOOR_Y
	var heights: Vector2 = HEIGHTS[mini(index, HEIGHTS.size() - 1)]
	var end: int = move.rush_pass_end(index)
	var rushing: bool = f.rushing()
	var direction := float(f.rush_facing if rushing else f.facing) * (1.0 if index % 2 == 0 else -1.0)
	if index == 0:
		var held: Dictionary = _origins.get(f.slot, {})
		var mine: bool = int(held.get("instance", -1)) == f.attack_instance
		var origin := Vector2(float(held.x), float(held.y)) if mine else Vector2(f.x, f.y)
		var to := Vector2(f.x + direction * LEAD, f.y - floor_y + heights.y)
		if rushing:
			to = Vector2(f.rush_anchor + direction * (move.rush_reach + LEAD), heights.y)
		return {"from": Vector2(origin.x, origin.y - floor_y + heights.x), "to": to, "start": move.startup, "end": end, "direction": direction}
	return {"from": Vector2(f.rush_anchor - direction * move.rush_reach, heights.x),
		"to": Vector2(f.rush_anchor + direction * (move.rush_reach + LEAD), heights.y),
		"start": end - move.rush_dash, "end": end, "direction": direction}

## How much of a pass's beam (from `from` to `to`) is out at move time `t`: its head
## leads him by LEAD. The opening follows where he is; later passes follow the dash
## combat runs (rush_dash even steps across the spot).
func reveal(f: RefCounted, move: Resource, index: int, t: float, line: Dictionary) -> float:
	var length: float = absf(line.to.x - line.from.x)
	if length < 1.0:
		return 1.0
	if index == 0:
		if not f.rushing() or t < float(line.end):
			return clampf(((f.x - line.from.x) * float(line.direction) + LEAD) / length, 0.0, 1.0)
		return 1.0
	var run := clampf((t - float(line.start) + 1.0) / float(move.rush_dash), 0.0, 1.0)
	if run <= 0.0:
		return 0.0
	return clampf((run * (length - LEAD) + LEAD) / length, 0.0, 1.0)

## Move time for the shapes. A whiffed or blocked opening skips combat to the recovery;
## its beam carries on from the end of the opening instead of jumping.
func shape_time(f: RefCounted, t: float) -> float:
	var move: Resource = f.move
	var recovery := float(move.startup + move.active)
	if not f.rushing() and t >= recovery:
		return float(move.rush_turns[0]) + t - recovery
	return t

func draw(canvas: Node2D, layer: int, f: RefCounted, actor: Node2D) -> void:
	var move: Resource = f.move
	var awake: bool = actor.form_active()
	var t := clock(f)
	var start := float(move.startup)
	var seed: int = f.attack_instance * 61 + f.move_frame
	if t < start + 1.0:
		var k := clampf(charge_age(f) / float(move.freeze_frames + move.startup), 0.0, 1.0)
		vfx.sphere(canvas, layer, Vector2(2.0, -38.0), lerpf(34.0, 48.0, k), k, awake, seed)
		vfx.lightning_ring(canvas, layer, Vector2(4.0, -2.0), Vector2(lerpf(30.0, 78.0, k), lerpf(6.0, 13.0, k)), k, awake, seed + 7)
		if layer == Kit.LIGHT:
			vfx.body_flash(canvas, f, actor, Color(Kit.GOLD_HOT, 0.45 * k))
		if t < start:
			return
	var now := shape_time(f, t)
	var rushing: bool = f.rushing()
	var last: int = move.hit_count() - 1
	vfx.set_base(canvas, Transform2D(0.0, Vector2(vfx.camera.zoom, vfx.camera.zoom), 0.0, vfx.camera.point(Vector2(0.0, vfx.combat.FLOOR_Y))))
	var erode_from: float = float(move.hit_frames[last]) + AFTER if rushing else float(move.rush_turns[0]) + 2.0
	var erosion := clampf((now - erode_from) / ERODE, 0.0, 1.0)
	for index in range(last + 1 if rushing else 1):
		draw_pass(canvas, layer, f, move, index, now, erosion, rushing and index < last, awake, seed)
	if not rushing:
		if layer == Kit.LIGHT and now < float(move.rush_turns[0]):
			vfx.body_flash(canvas, f, actor, Color(Kit.GOLD_HOT, 0.55))
		return
	if f.move_frame >= move.startup + move.active:
		return
	var index: int = move.rush_pass(f.move_frame)
	var end: int = move.rush_pass_end(index)
	var dash_start: float = float(end - move.rush_dash) if index > 0 else start
	var dashing: bool = now >= dash_start - 1.0
	var feet := Vector2(f.x, f.y - vfx.combat.FLOOR_Y)
	if index > 0 and not dashing:
		var turn := float(move.rush_turns[index - 1])
		var plant := 1.0 - clampf((now - turn) / PLANT, 0.0, 1.0)
		vfx.star(canvas, layer, feet + Vector2(0.0, -5.0), 16.0 * (0.6 + 0.4 * plant), 8, seed + 3, plant, Kit.GOLD_HOT, Kit.EMBER)
		if index == last:
			# The beat before the last pass: the light gathers on him.
			var k := clampf((now - turn) / maxf(1.0, dash_start - turn), 0.0, 1.0)
			vfx.sphere(canvas, layer, feet + Vector2(2.0, -38.0), lerpf(46.0, 28.0, k), k, awake, seed + 5)
			vfx.lightning_ring(canvas, layer, feet + Vector2(0.0, -2.0), Vector2(lerpf(74.0, 34.0, k), lerpf(13.0, 6.0, k)), k, awake, seed + 9)
			if layer == Kit.LIGHT:
				vfx.body_flash(canvas, f, actor, Color(Kit.GOLD_HOT, lerpf(0.2, 0.6, k)))
		else:
			# Poised to go again, lightning crackling at his feet.
			for n in range(2):
				var x := feet.x + float(f.facing) * lerpf(-14.0, 20.0, vfx.rand(seed, n))
				vfx.bolt(canvas, layer, Bolt.path(Vector2(x, feet.y - 1.0), Vector2(x + lerpf(-8.0, 8.0, vfx.rand(seed, n + 3)), feet.y - lerpf(14.0, 30.0, vfx.rand(seed, n + 6))),
					seed + n * 11, 0.35, 3), 1.4, awake, 0.8)
			if layer == Kit.LIGHT:
				vfx.body_flash(canvas, f, actor, Color(Kit.GOLD, 0.18))
	elif dashing and layer == Kit.LIGHT:
		vfx.body_flash(canvas, f, actor, Color(Kit.GOLD_HOT, 0.55))

## One pass's beam: fresh, it is drawn over the fighters with a spiked head and a lance
## while he dashes and bolts racing along it; once it has held, a `scars` beam thins into
## a crackling line behind the fighters. `erosion` takes everything away from the tail.
func draw_pass(canvas: Node2D, layer: int, f: RefCounted, move: Resource, index: int, now: float, erosion: float, scars: bool, awake: bool, seed: int) -> void:
	var line := pass_line(f, move, index)
	var out := reveal(f, move, index, now, line)
	if out <= 0.0:
		return
	var head: Vector2 = line.from.lerp(line.to, out)
	var tail: Vector2 = line.from.lerp(head, erosion)
	var fade := 1.0 - smoothstep(0.7, 1.0, erosion)
	var finish := float(line.end)
	var thin := clampf((now - finish - HOLD) / THIN, 0.0, 1.0) if scars else 0.0
	var width: float = float(THICKNESS[mini(index, THICKNESS.size() - 1)]) * lerpf(1.0, 0.55, erosion)
	var point := 1.0 - clampf((now - finish) / 4.0, 0.0, 1.0)
	var direction: Vector2 = (line.to - line.from).normalized()
	var pass_seed := seed + index * 13
	var alpha := fade * (1.0 - thin)
	if alpha > 0.01:
		vfx.beam(canvas, layer, tail, head, width, alpha, awake, pass_seed, false)
		vfx.spearhead(canvas, layer, head, head + direction * width * lerpf(0.8, 1.9, point), width, alpha, point * alpha, awake)
		vfx.star(canvas, layer, head, width * lerpf(0.7, 1.25, point), 9, pass_seed, point * alpha, Color(0.9, 0.98, 1.0), Kit.bolt_glow(awake))
		for n in range(2):
			var offset := direction.orthogonal() * (n - 0.5) * width * 0.9
			vfx.bolt(canvas, layer, Bolt.path(tail + offset, head + offset * 0.3, pass_seed + n * 29, 0.06, 4), 1.4, awake, alpha * 0.9)
		if point > 0.0 and layer == Kit.FRONT:
			vfx.speed_lines(canvas, tail, head, pass_seed, 7, point)
	var scar := fade * thin
	if scar > 0.01:
		var crack := Bolt.path(tail, head, pass_seed + 7, 0.04, 4)
		match layer:
			Kit.BACK:
				canvas.draw_polyline(crack, Color(Kit.bolt_tint(awake), SCAR_ALPHA * scar), maxf(width * SCAR_WIDTH * 0.6, 1.2), true)
				canvas.draw_polyline(crack, Color(Kit.WHITE, 0.8 * scar), 0.8, true)
			Kit.GLOW:
				canvas.draw_polyline(crack, Color(Kit.GOLD, 0.22 * scar), width * SCAR_WIDTH * 3.0, true)
	if layer == Kit.BACK:
		# Every pass runs over the same floor: each scorch is faint, so they deepen together.
		vfx.scorch(canvas, tail.x, head.x, fade * 0.35)

## A point in floor units back to the world.
func _world(point: Vector2) -> Vector2:
	return Vector2(point.x, point.y + vfx.combat.FLOOR_Y)

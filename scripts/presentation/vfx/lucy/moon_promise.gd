extends "res://scripts/presentation/vfx/lucy/technique.gd"
## 月面之约 (MAX): seven passes through the opponent held in the air (combat's cross-up rush,
## DuelMove.rush_turns; she plays the composed clip moon_waltz, art/characters/lucy/sequences.json),
## each pass a dance step. Through the MAX freeze a hex ring opens under her and her eye lights
## (the shared activation ball and the dimmer cover the rest). As the freeze lifts the stage
## sinks into a deep-blue night (FLOOR, under the fighters) and a huge full moon rises behind the
## spot the rush holds the opponent on (FLOOR, its halo on SIGIL).
## Every pass lays a ribbon of wire in the air the way a gymnast's ribbon follows the dance: its
## head runs out with her across the pass, the wire joining her fingertips to it while she draws
## it, then it stays on, fainter: the launch rises, the whirl arcs over the opponent's head, the
## heel drop curves down, the leap draws a long arch, the kick sweeps under them and the cartwheel
## rings them (月轮). Each turn flickers her (optical camouflage). The last pass is a silver
## crescent slashed across the moon's face: every ribbon flares and draws tight round the
## opponent, then moon, ribbons and night fade. A whiffed or blocked opening leaves the night and
## the moon to fade.

## The moon: its radius and how high its centre stands over the floor; how far it rises from
## as it appears.
const RADIUS := 60.0
const HANG := 100.0
const RISE := 30.0
## How far in front of her the moon is centred when nobody is there to hold up.
const AWAY := 75.0
const REACH := 150.0
## Where the ribbons wrap round: the held opponent's body, above the floor at the rush's spot.
const HEART := Vector2(0.0, -70.0)
## The ribbons of the first five passes in pass space (x along the pass from the side it starts
## on, y above the floor), start, control, end: the launch rising, the whirl over the head, the
## heel drop curving down, the leap's long arch, the kick sweeping under the body.
## They stay within the moon's disc (a first try reaching 80 past the spot crossed the night
## outside it and read as a tangle).
const RIBBONS := [
	[Vector2(-60.0, -30.0), Vector2(6.0, -44.0), Vector2(64.0, -128.0)],
	[Vector2(-62.0, -104.0), Vector2(0.0, -162.0), Vector2(62.0, -100.0)],
	[Vector2(-56.0, -142.0), Vector2(20.0, -140.0), Vector2(62.0, -40.0)],
	[Vector2(-64.0, -60.0), Vector2(0.0, -122.0), Vector2(64.0, -74.0)],
	[Vector2(-62.0, -86.0), Vector2(0.0, -34.0), Vector2(64.0, -94.0)],
]
## The cartwheel's ring round the body (月轮): radius, squash, and how far past a full turn it runs.
const RING_RADIUS := 46.0
const RING_SQUASH := 0.9
const RING_TURN := 1.06
## A ribbon's width, how bright it stays once drawn and how many frames it takes to settle.
const RIBBON_THICK := 2.4
const SETTLE_ALPHA := 0.45
const SETTLE := 8.0
## The last cut across the moon's face (start, control, end), in moon radii from its centre,
## facing her way; its thickness.
const SLASH := [Vector2(-0.88, -0.58), Vector2(0.32, -0.28), Vector2(0.96, 0.6)]
const SLASH_THICK := 13.0
## On the last cut the ribbons flare, then draw in toward the body by this share over TIGHTEN frames.
const TIGHT := 0.35
const TIGHTEN := 7.0
## Frames after the last cut before the moon and the night fade, and how long that takes.
const LINGER := 3.0
const FADE_OUT := 26.0
## How long her turn's camouflage flicker lasts, seconds.
const FLICKER := 0.12

## The moon of each slot's MAX: {"instance", "x", "y", "facing"} (world).
var _moons: Dictionary = {}

func reset() -> void:
	super()
	_moons.clear()

## Where the moon of `f`'s MAX stands (recorded from emit; draw only reads): over the spot the
## rush will hold the opponent on (the opponent in reach, kept clear of the walls as the rush
## keeps it), on that spot exactly once the opening has hit; in front of her otherwise.
func moon_of(f: RefCounted, store: bool = true) -> Dictionary:
	var held: Dictionary = _moons.get(f.slot, {})
	if int(held.get("instance", -1)) != f.attack_instance:
		var move: Resource = f.move
		var other = vfx.combat.fighters[1 - f.slot]
		var ahead: float = (other.x - f.x) * f.facing
		var room: float = move.rush_reach + 26.0
		var x: float = clampf(other.x, Arena.LEFT + room, Arena.RIGHT - room) if ahead > 0.0 and ahead <= REACH else f.x + f.facing * AWAY
		held = {"instance": f.attack_instance, "x": x, "y": vfx.combat.FLOOR_Y - HANG, "facing": float(f.facing)}
	if f.rushing():
		held = held.duplicate()
		held.x = f.rush_anchor
		held.facing = float(f.rush_facing)
	if store:
		_moons[f.slot] = held
	return held

func emit(f: RefCounted, actor: Node2D, tick: int) -> void:
	var move: Resource = f.move
	var awake: bool = actor.form_active()
	var held := moon_of(f)
	var seed: int = f.attack_instance * 263 + tick * 31
	var hits := starts(move)
	var index: int = move.rush_pass(tick)
	if index > 0 and f.rushing() and tick == move.rush_turns[index - 1]:
		# She turns on the far side: a flicker of her optical camouflage.
		vfx.glitch_burst(f.slot, FLICKER, 0.7, seed, awake)
		vfx.mote_burst(vfx.world(f, Vector2(0.0, -40.0)), 3, Vector2(0.0, -0.3), 20.0, 60.0, seed + 1, awake)
	if index < hits.size() and tick >= int(hits[index]) and tick < move.rush_pass_end(index) and f.rushing():
		# Drawing a ribbon: data motes shed from her hand.
		var tip: Vector2 = vfx.world(f, fingers(f, actor, Vector2(18, -60), tick))
		vfx.mote_burst(tip, 2, Vector2(-float(f.facing) * 0.4, -0.2), 20.0, 70.0, seed + 2, awake)
	if tick in hits and hits.find(tick) < RIBBONS.size():
		var centre := Vector2(float(held.x), vfx.combat.FLOOR_Y)
		vfx.mote_burst(centre + HEART, 4, Vector2.ZERO, 30.0, 90.0, seed + 3, awake)

func contact(event: Dictionary, move: Resource, attacker: RefCounted, awakened: bool) -> void:
	var segment: int = int(event.get("segment", 0))
	var seed: int = attacker.attack_instance * 59 + segment * 11
	if segment >= move.hit_count() - 1:
		vfx.strike(event, attacker, 1.6, awakened, true)
		if event.type == "hit":
			vfx.glitch_burst(int(event.defender), 0.25, 1.3, seed, awakened)
			vfx.shard_burst(event.position, 16, Vector2(float(attacker.facing) * 0.4, -0.4), 170.0, seed + 1, awakened, 1.3)
		return
	vfx.strike(event, attacker, 0.6, awakened)

## Ribbon `index` (one per pass before the last) as points in floor space round the rush's
## spot (x from it, y above the floor), the pass running toward `direction`.
func ribbon(index: int, direction: float, count: int = 28) -> PackedVector2Array:
	var points := PackedVector2Array()
	if index < RIBBONS.size():
		var keys: Array = RIBBONS[index]
		for n in range(count):
			var s := float(n) / (count - 1)
			var a: Vector2 = keys[0].lerp(keys[1], s)
			var b: Vector2 = keys[1].lerp(keys[2], s)
			var at := a.lerp(b, s)
			points.append(Vector2(at.x * direction, at.y))
		return points
	# The cartwheel's ring: from behind the body, over the top and round, the way she wheels.
	for n in range(count):
		var angle := PI + TAU * RING_TURN * float(n) / (count - 1)
		points.append(HEART + Vector2(direction * RING_RADIUS * cos(angle), RING_RADIUS * RING_SQUASH * sin(angle)))
	return points

## The direction pass `index` runs (alternating from the opening's).
static func pass_direction(facing: float, index: int) -> float:
	return facing * (1.0 if index % 2 == 0 else -1.0)

## How many passes lay their ribbons (and whether the last cut is slashed): all of them once the
## opening has hit, none otherwise. Ribbons are tied round the held opponent; a whiffed or
## blocked opening skips straight to the recovery, past every pass's time, and would otherwise
## lay out the whole finished dance round nobody.
func ribbons_drawn(f: RefCounted) -> int:
	return starts(f.move).size() - 1 if f.rushing() else 0

## How far ribbon `index` is drawn at move time `t` (0..1): its head runs with her from just
## before the pass's hit to the end of its dash.
func drawn(move: Resource, index: int, t: float) -> float:
	var start := float(move.hit_frames[index]) - 1.0
	var end := float(move.rush_pass_end(index))
	return Wire.ease_out(clampf((t - start) / maxf(end - start, 1.0), 0.0, 1.0))

func draw(canvas: Node2D, layer: int, f: RefCounted, actor: Node2D) -> void:
	var move: Resource = f.move
	var awake: bool = actor.form_active()
	var t := clock(f)
	var seed: int = f.attack_instance * 71
	if t < 2.0:
		var k := clampf(charge_age(f) / float(move.freeze_frames), 0.0, 1.0)
		charge(canvas, layer, f, actor, k * (1.0 - smoothstep(0.0, 2.0, t)), awake, seed)
	var held := moon_of(f, false)
	var hits := starts(move)
	var last := float(hits[hits.size() - 1])
	var night := smoothstep(0.0, 8.0, t) * (1.0 - smoothstep(last + LINGER, last + LINGER + FADE_OUT, t))
	var shown := smoothstep(2.0, 14.0, t) * (1.0 - smoothstep(last + LINGER + 4.0, last + LINGER + FADE_OUT + 4.0, t))
	if night <= 0.0 and shown <= 0.0:
		return
	var facing := float(held.facing)
	var spot := Vector2(float(held.x), vfx.combat.FLOOR_Y)
	var rise := (1.0 - Wire.ease_out(smoothstep(0.0, 14.0, t))) * RISE
	var centre := Vector2(float(held.x), float(held.y))
	vfx.set_base(canvas, vfx.world_transform(centre))
	vfx.wash(canvas, layer, night)
	vfx.moon(canvas, layer, Vector2(0.0, rise), RADIUS, shown)
	# The ribbons, in world units from the rush's spot on the floor.
	vfx.set_base(canvas, vfx.world_transform(spot))
	var flare := 1.0 + 0.9 * (1.0 - clampf((t - last) / 8.0, 0.0, 1.0)) if t >= last else 1.0
	var tighten := smoothstep(last, last + TIGHTEN, t) * TIGHT
	var head_point := Vector2.INF
	var head_pass := -1
	var passes := ribbons_drawn(f)
	for index in range(passes):
		var reveal := drawn(move, index, t)
		if reveal <= 0.0:
			continue
		var direction := pass_direction(facing, index)
		var points := ribbon(index, direction)
		if tighten > 0.0:
			for n in range(points.size()):
				points[n] = points[n].lerp(HEART, tighten)
		var settle := lerpf(1.0, SETTLE_ALPHA, smoothstep(0.0, SETTLE, t - float(move.rush_pass_end(index))))
		_ribbon(canvas, layer, points, reveal, minf(1.0, shown * 1.2) * settle * flare, awake, f.attack_instance + index)
		if reveal < 1.0:
			head_point = spot + Wire.along(points, reveal)
			head_pass = index
	# The last cut, slashed across the moon's face.
	vfx.set_base(canvas, vfx.world_transform(centre))
	var slash_head := cut_head(t, last, 3.0)
	var slash_tail := cut_tail(t, last, 2.0, 12.0)
	if passes > 0 and slash_head > 0.0 and slash_tail < 1.0:
		var keys: Array = []
		for key: Vector2 in SLASH:
			keys.append(Vector2(key.x * facing, key.y) * RADIUS + Vector2(0.0, rise))
		vfx.arc_stroke(canvas, layer, cut(keys, SLASH_THICK), slash_head, slash_tail, 1.0, awake, f.attack_instance)
		vfx.arc_stroke(canvas, layer, cut(keys, SLASH_THICK * 0.35), slash_head, slash_tail, 0.9, awake, f.attack_instance, 1.0, "wire")
		if slash_head < 1.0:
			head_point = centre + cut(keys, SLASH_THICK).point(slash_head, 0.0)
			head_pass = hits.size() - 1
	# The wire from her hand to whatever she is drawing.
	vfx.set_base(canvas, vfx.frame_transform(f.x, f.y, f.facing))
	if head_point != Vector2.INF:
		var from := fingers(f, actor, Vector2(18, -60))
		var tip := local_of(f, head_point)
		vfx.wire(canvas, layer, Wire.points(from, tip, 30, from.distance_to(tip) * 0.06, 0.6), 0.95, awake, f.attack_instance + head_pass, -1.0, 1.0)

## A ribbon revealed to `reveal` along `points` (a thin iridescent stroke, both ends tapered, a
## fine point at its head while it is drawn).
func _ribbon(canvas: Node2D, layer: int, points: PackedVector2Array, reveal: float, alpha: float, awake: bool, variant: int) -> void:
	if not layer in [Kit.GLOW, Kit.FRONT, Kit.LIGHT] or alpha <= 0.01 or reveal <= 0.02:
		return
	var shown := PackedVector2Array()
	var widths := PackedFloat32Array()
	var tint := PackedColorArray()
	var count := 24
	for n in range(count):
		var s := float(n) / (count - 1)
		shown.append(Wire.along(points, s * reveal))
		var ends := smoothstep(0.0, 0.12, s) * lerpf(1.0, 0.25, smoothstep(0.82, 1.0, s))
		widths.append(RIBBON_THICK * lerpf(0.35, 1.0, ends))
		tint.append(Color(1, 1, 1, alpha))
	vfx.stroke(canvas, layer, shown, widths, tint, awake, variant, "wire")

## Whether the moon of `slot`'s MAX has been placed (tests).
func moon_placed(slot: int) -> bool:
	return _moons.has(slot)

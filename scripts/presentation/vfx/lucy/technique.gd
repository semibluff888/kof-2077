extends "res://scripts/presentation/vfx/technique_base.gd"
## One of Lucy's rebuilt techniques. LucyVfx calls these hooks; the shared ones are in
## technique_base.gd. Most of her blows are the monowire: it leaves the fingertips of the
## hand the drawing casts with (art/characters/lucy/hand-tracks.json), whips out to what the
## blow reaches, goes taut on the hit and is reeled back in.
const Kit = preload("res://scripts/presentation/vfx/lucy/kit.gd")
const Wire = preload("res://scripts/presentation/vfx/lucy/wire.gd")
const CamoCloak = preload("res://scripts/presentation/camo_cloak.gd")
## Frames the start-up light of a special lasts.
const ACTIVATION := 5.0
## A lash: the head flies out over the OUT frames before the hit frame (whole on it, so hitstop
## holds it taut there), stays taut HOLD frames and is reeled in over BACK frames.
const OUT := 2.0
const HOLD := 2.0
const BACK := 7.0
## A cut left by the wire's head (or a kick crescent) is drawn out over the LEAD frames before
## its hit frame and erodes from its tail HOLD_CUT frames later, gone FADE frames after that.
const LEAD := 1.5
const HOLD_CUT := 1.0
const FADE := 6.0
const KICK_LEAD := 2.0
const KICK_FADE := 9.0

## A curved stroke along `keys` (start, control, end), fighter-local.
static func cut(keys: Array, thickness: float) -> Paths.Sweep:
	return Paths.Sweep.new(keys[0], keys[1], keys[2], thickness)

## How far a stroke landing on frame `start` is drawn out at move time `t` (0..1).
static func cut_head(t: float, start: float, lead: float = LEAD) -> float:
	return clampf((t - start + lead) / lead, 0.0, 1.0)

## How far its tail has eroded (0..1; 1 is gone).
static func cut_tail(t: float, start: float, hold: float = HOLD_CUT, fade: float = FADE) -> float:
	return clampf((t - start - hold) / fade, 0.0, 1.0)

## Her wire meets the opponent at the chest.
func chest_height() -> float:
	return 38.0

## [wrist, fingertips] of her wire hand, fighter-local, on the drawing shown at move tick
## `tick` of the current move (the current drawing when `tick` < 0); empty when not known.
func hand(f: RefCounted, actor: Node2D, tick: int = -1) -> PackedVector2Array:
	var index: int = actor.frame_index
	if tick >= 0 and f.move != null and actor.clip == f.move.clip_id():
		index = actor.move_clip_frame(tick)
	return vfx.hand(actor, actor.clip, index)

## Her fingertips (or `fallback` when the hand is not known).
func fingers(f: RefCounted, actor: Node2D, fallback: Vector2, tick: int = -1) -> Vector2:
	var pose := hand(f, actor, tick)
	return pose[1] if pose.size() == 2 else fallback

## Where a wire whipped from `pose` (wrist, fingertips) reaches: on along the hand's direction
## to `share` of the front of the move's hit box, held within the box's height (the drawn hand
## points roughly at it; the box is what the blow really reaches).
func reach_point(move: Resource, pose: PackedVector2Array, share: float = 0.92) -> Vector2:
	var front: float = box_front(move, share)
	var box: Rect2 = move.box
	var scale: float = vfx.body_scale()
	var top: float = box.position.y / scale + 4.0
	var bottom: float = box.end.y / scale - 4.0
	if pose.size() != 2:
		return Vector2(front, (top + bottom) * 0.5)
	var direction := (pose[1] - pose[0]).normalized()
	var y := pose[1].y
	if direction.x > 0.2:
		y += direction.y / direction.x * (front - pose[1].x)
	return Vector2(front, clampf(y, top, bottom))

## The lash of a single blow landing on frame `start` at move time `t`: the wire from `from`
## (her fingertips) whipped out to `to`, taut on the hit, reeled back in. `curl` signs the bend
## (negative bends it up for a wire whipped forward). Returns false once it is gone.
func lash(canvas: Node2D, layer: int, from: Vector2, to: Vector2, t: float, start: float, awake: bool, variant: int,
		curl: float = -1.0, width: float = 1.0) -> bool:
	var out := clampf((t - (start - OUT)) / OUT, 0.0, 1.0)
	if out <= 0.0:
		return true
	var back := clampf((t - start - HOLD) / BACK, 0.0, 1.0)
	if back >= 1.0:
		return false
	var head: Vector2 = from.lerp(to, Wire.ease_out(out))
	if back > 0.0:
		head = to.lerp(from, Wire.ease_out(back))
	var length := from.distance_to(to)
	var bend := curl * length * 0.16 * (1.0 - out)
	var sag := length * 0.1 * sin(PI * back)
	var coil := 2.2 * sin(PI * back)
	var line := Wire.points(from, head, 26, bend, lerpf(0.15, 0.85, out), sag, coil, 2.5, float(variant))
	var pulse := (t - start) / HOLD if t >= start and t < start + HOLD else -1.0
	vfx.wire(canvas, layer, line, 1.0 - smoothstep(0.7, 1.0, back), awake, variant, pulse, 1.0 - back, width)
	return true

## The start-up light (a short 0..1 envelope over the first frames).
func activation_strength(t: float) -> float:
	if t >= ACTIVATION:
		return 0.0
	return smoothstep(0.0, 1.0, t + 1.0) * (1.0 - smoothstep(ACTIVATION * 0.4, ACTIVATION, t))

func emit_activation(f: RefCounted, tick: int, awake: bool, centre: Vector2 = Vector2(0.0, -40.0)) -> void:
	if tick != 0:
		return
	var seed: int = f.attack_instance * 211 + f.slot * 7919
	vfx.mote_burst(vfx.world(f, centre), 8, Vector2(0.0, -0.4), 40.0, 120.0, seed, awake)

## A super's charge through its freeze, strength `k` (fighter-local base set): a hex ring opening
## on the floor under her, data motes drawn in to her hand, a soft glow and her eye lit.
func charge(canvas: Node2D, layer: int, f: RefCounted, actor: Node2D, k: float, awake: bool, seed: int) -> void:
	if k <= 0.01:
		return
	var pose := hand(f, actor)
	var tip: Vector2 = pose[1] if pose.size() == 2 else Vector2(14, -56)
	match layer:
		Kit.FLOOR, Kit.SIGIL:
			vfx.set_base(canvas, vfx.world_transform(Vector2(f.x, vfx.combat.FLOOR_Y)))
			vfx.hex_ring(canvas, layer, Vector2(0.0, -0.5), lerpf(14.0, 38.0, k), minf(1.0, k * 1.6), awake)
			vfx.set_base(canvas, vfx.frame_transform(f.x, f.y, f.facing))
		Kit.GLOW:
			if vfx.glow != null:
				canvas.draw_texture_rect(vfx.glow, Rect2(tip - Vector2.ONE * 16.0, Vector2.ONE * 32.0), false, Color(Kit.tone(awake), 0.45 * k))
		Kit.LIGHT:
			# Motes drawn in from a ring round her to her hand.
			for n in range(12):
				var phase := fposmod(k * 2.4 + vfx.rand(seed, n), 1.0)
				var start := tip + Vector2.from_angle(vfx.rand(seed, n + 20) * TAU) * lerpf(30.0, 52.0, vfx.rand(seed, n + 40))
				var at := start.lerp(tip, phase * phase)
				if vfx.glow != null:
					canvas.draw_texture_rect(vfx.glow, Rect2(at - Vector2.ONE * 1.6, Vector2.ONE * 3.2), false, Color(Kit.iris(awake, vfx.rand(seed, n + 60)), 0.9 * k * (1.0 - phase * 0.5)))
			var at_eye: Vector2 = vfx.eye(actor, actor.clip, actor.frame_index)
			if at_eye != Vector2.INF and vfx.glow != null:
				canvas.draw_texture_rect(vfx.glow, Rect2(at_eye - Vector2.ONE * 4.0, Vector2.ONE * 8.0), false, Color(Kit.WHITE, 0.8 * k))
				canvas.draw_texture_rect(vfx.glow, Rect2(at_eye - Vector2.ONE * 9.0, Vector2.ONE * 18.0), false, Color(Kit.accent(awake), 0.5 * k))

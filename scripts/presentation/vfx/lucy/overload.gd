extends "res://scripts/presentation/vfx/lucy/technique.gd"
## 骇入·神经过载 (super). Through the super freeze a hex ring opens under her, data motes are
## drawn in to her hand and her eye lights. She flicks the wire out to the opponent's chest and
## it binds them (a small loop round them); for each of the six blows a bead of light runs
## down the wire from her hand to them while a stream of data flows along it (the upload), and
## the victim glitches (slices of their drawing torn sideways in cyan and magenta) in a burst of
## sparks. On the last she yanks the wire back: a flash at her hand, a big glitch and a spray of
## shards off the victim. A whiffed or guarded hack binds nobody: the wire flies out and is
## yanked back, with no loop, no upload and no beads after the first (which rides it out).

## Where the wire goes when nobody is in front of her (fighter-local), and how far she reaches.
const TARGET := Vector2(110, -40)
const REACH := 170.0
## Frames the wire takes to fly out (from move frame 2) and to be yanked back.
const OUT_FROM := 2.0
const OUT_TIME := 4.0
const YANK := 5.0
## The loop round the victim (radii) and the frames a bead takes down the wire.
const LOOP := Vector2(9.0, 4.5)
const BEAD := 4.0

func target(f: RefCounted) -> Vector2:
	return target_local(f, TARGET, REACH)

func emit(f: RefCounted, actor: Node2D, tick: int) -> void:
	var move: Resource = f.move
	var awake: bool = actor.form_active()
	var seed: int = f.attack_instance * 241 + f.slot * 7919 + tick * 29
	if tick == int(OUT_FROM):
		var tip := fingers(f, actor, Vector2(20, -56), tick)
		vfx.spark_burst(vfx.world(f, tip), 6, vfx.world_dir(f, Vector2(1.0, 0.0)), 60.0, 150.0, seed, awake)
	var last := float(starts(move)[starts(move).size() - 1])
	if f.confirmed and tick >= int(OUT_FROM + OUT_TIME) and tick < int(last) and tick % 3 == 0:
		# Data drifting off the bound wire.
		var tip := fingers(f, actor, Vector2(20, -56), tick)
		var at: Vector2 = tip.lerp(target(f), vfx.rand(seed, 1))
		vfx.mote_burst(vfx.world(f, at), 1, Vector2(0.0, -0.6), 10.0, 40.0, seed + 2, awake)

func contact(event: Dictionary, move: Resource, attacker: RefCounted, awakened: bool) -> void:
	var segment: int = int(event.get("segment", 0))
	var last: bool = segment >= move.hit_count() - 1
	var seed: int = attacker.attack_instance * 53 + segment * 7
	if last:
		vfx.strike(event, attacker, 1.4, awakened, true)
		if event.type == "hit":
			vfx.glitch_burst(int(event.defender), 0.3, 1.4, seed, awakened)
			vfx.shard_burst(event.position, 14, Vector2(float(attacker.facing) * 0.6, -0.6), 160.0, seed + 1, awakened, 1.2)
			vfx.mote_burst(event.position, 12, Vector2.ZERO, 50.0, 160.0, seed + 2, awakened)
		return
	vfx.strike(event, attacker, 0.7, awakened)
	if event.type == "hit":
		vfx.glitch_burst(int(event.defender), 0.12, 1.0, seed, awakened)

func draw(canvas: Node2D, layer: int, f: RefCounted, actor: Node2D) -> void:
	var move: Resource = f.move
	var awake: bool = actor.form_active()
	var t := clock(f)
	var seed: int = f.attack_instance * 67
	if t < OUT_FROM + 2.0:
		var k := clampf(charge_age(f) / float(move.freeze_frames + int(OUT_FROM)), 0.0, 1.0)
		charge(canvas, layer, f, actor, k * (1.0 - smoothstep(OUT_FROM, OUT_FROM + 2.0, t)), awake, seed)
	if t < OUT_FROM:
		return
	var from := fingers(f, actor, Vector2(20, -56))
	var to := target(f)
	var hits := starts(move)
	var last := float(hits[hits.size() - 1])
	var out := clampf((t - OUT_FROM) / OUT_TIME, 0.0, 1.0)
	var back := clampf((t - last) / YANK, 0.0, 1.0)
	if back >= 1.0:
		return
	var tip: Vector2 = from.lerp(to, Wire.ease_out(out))
	if back > 0.0:
		tip = to.lerp(from, Wire.ease_out(back))
	var length := from.distance_to(tip)
	var line := Wire.points(from, tip, 30, -length * 0.14 * (1.0 - out), lerpf(0.2, 0.85, out), 0.0, 2.6 * sin(PI * back), 3.0, float(seed))
	var pulse := -1.0
	for index in range(beads(f)):
		var u := (t - (float(hits[index]) - BEAD)) / BEAD
		if u >= 0.0 and u <= 1.0:
			pulse = u
	vfx.wire(canvas, layer, line, 1.0 - smoothstep(0.7, 1.0, back), awake, f.attack_instance, pulse, 1.0 - back)
	if out >= 1.0 and back <= 0.0 and bound(f):
		# The upload: data flowing down the wire, and the loop round the victim.
		var widths := PackedFloat32Array()
		for n in range(line.size()):
			widths.append(2.6)
		vfx.data(canvas, layer, line, widths, 0.38, awake, f.attack_instance, t * 0.18)
		_loop(canvas, layer, to, t, awake, f.attack_instance)
	if back > 0.0 and layer == Kit.LIGHT and vfx.glow != null:
		# The yank: a flash at her hand.
		var flash := 1.0 - back
		canvas.draw_texture_rect(vfx.glow, Rect2(from - Vector2.ONE * 9.0 * flash, Vector2.ONE * 18.0 * flash), false, Color(Kit.WHITE, 0.9 * flash))

## Whether the wire has caught the opponent: a blow has landed (a guarded one does not bind).
## The loop, the upload and the data drifting off the wire need someone tied to it; a whiffed
## or guarded wire would otherwise hang its loop in the air.
static func bound(f: RefCounted) -> bool:
	return f.confirmed

## How many beads run down the wire: the first rides it out before anything is known; the rest
## carry the upload to a bound victim.
static func beads(f: RefCounted) -> int:
	return f.move.hit_count() if bound(f) else 1

## The loop of wire round the victim's chest, turning slowly (its far side fainter).
func _loop(canvas: Node2D, layer: int, at: Vector2, t: float, awake: bool, variant: int) -> void:
	var points := PackedVector2Array()
	for n in range(21):
		var a := t * 0.35 + TAU * n / 20.0
		points.append(at + Vector2(cos(a) * LOOP.x, sin(a) * LOOP.y))
	vfx.wire(canvas, layer, points, 0.85, awake, variant + 1, -1.0, 0.0, 0.9)

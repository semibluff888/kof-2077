extends "res://scripts/presentation/vfx/akaza/technique.gd"
## 破坏杀·脚式 流闪群光 (6B): the first kick bursts a shock off his foot with a
## short arc of air; the second sends a long needle of light streaking along the
## kick and well past it, a big rising crescent and a puff of dust at his feet.

const LEAD := 40.0

const FOOT := Vector2(30.0, -48.0)
## The snap kick hangs a bowl under the leg (Technique.swing: start under the thigh,
## centre above the leg, foot), its tip running on a little past the foot.
const FIRST := [Vector2(4.0, -31.0), Vector2(4.0, -58.0), Vector2(30.0, -49.0)]
## How far toward the front of the long hit box (it also covers the needle) the first
## kick's tip reaches.
const FIRST_SHARE := 0.5
## The rising kick's foot path round his hip: [the chambered foot (frame 4), the hip,
## the raised toes (frames 5-6)], swelling out in front (BULGE of the radius) so the
## big arc of the reference stands clear of the first kick's burst, which the leg
## rises through, and still starts and ends on the foot.
const SECOND := [Vector2(22.0, -20.0), Vector2(2.0, -42.0), Vector2(32.0, -68.0)]
const BULGE := 0.25

func first(move: Resource) -> Swing:
	return swing(FIRST, 11.0, move, FIRST_SHARE)

func second(_move: Resource) -> Swing:
	var path := swing(SECOND, 16.0)
	path.bulge = BULGE
	return path

func emit(f: RefCounted, actor: Node2D, tick: int) -> void:
	var move: Resource = f.move
	var awake: bool = actor.form_active()
	var seed: int = f.attack_instance * 239 + f.slot * 7919 + tick * 17
	var cuts := starts(move)
	if tick == int(cuts[0]):
		var foot: Vector2 = vfx.world(f, target_local(f, FOOT, 60.0))
		vfx.bursts.append({"kind": "shock", "at": foot, "age": 0.0, "life": 0.18, "size": 14.0, "facing": float(f.facing), "seed": seed, "awake": awake})
		vfx.spark_burst(foot, 8, Vector2(float(f.facing), -0.3), 70.0, 180.0, seed + 1)
	if cuts.size() > 1 and tick == int(cuts[1]):
		vfx.flake_burst(vfx.world(f, FOOT), 6, 70.0, seed + 2, awake, 20.0)
		if f.grounded:
			vfx.dust_burst(vfx.world(f, Vector2(10.0, 0.0)), 4, Vector2(0.6, 0.0) * float(f.facing), seed + 4, 1.1)

func contact(event: Dictionary, move: Resource, attacker: RefCounted, awakened: bool) -> void:
	var last: bool = int(event.get("segment", 0)) >= move.hit_count() - 1
	vfx.strike(event, attacker, 0.95 if last else 0.7, awakened)

func draw(canvas: Node2D, layer: int, f: RefCounted, actor: Node2D) -> void:
	var move: Resource = f.move
	var awake: bool = actor.form_active()
	var t := clock(f)
	var cuts := starts(move)
	var a := t - float(cuts[0])
	# Each kick snaps out in one drawn frame, so its trail starts a frame early.
	vfx.crescent(canvas, layer, first(move), clampf((a + 2.0) / 2.5, 0.0, 1.0), clampf((a - 1.5) / 5.0, 0.0, 1.25), 0.9, awake)
	if cuts.size() < 2:
		return
	var b := t - float(cuts[1])
	if b < -1.0:
		return
	var box: Rect2 = move.box
	var out := 1.0 - pow(1.0 - clampf((b + 1.0) / 2.0, 0.0, 1.0), 2.0)
	var head := Vector2(lerpf(40.0, box.end.x + LEAD, out), -48.0)
	var erosion := clampf((b - 3.0) / 7.0, 0.0, 1.0)
	vfx.needle(canvas, layer, Vector2(-6.0, -44.0).lerp(head, erosion), head, 6.0, 1.0 - smoothstep(0.7, 1.0, erosion), awake)
	vfx.crescent(canvas, layer, second(move), clampf((b + 2.0) / 2.5, 0.0, 1.0), clampf((b - 2.0) / 7.0, 0.0, 1.25), 1.0, awake, 26)

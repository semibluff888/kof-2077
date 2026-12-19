extends "res://scripts/presentation/vfx/yor/technique.gd"
## The throw: her grabbing hands close in a small gold flash; where the opponent is slammed
## into the floor (the scissor throw's fall, or the back kick's landing) dust rolls out, a
## white ring of air runs along the ground, a star flashes, petals scatter and a shallow
## crater stays.

## The grabbing hands on the throw clip (frames 2-3), fighter-local.
const HAND := Vector2(20, -48)
const CRATER := 1.0

func draw(canvas: Node2D, layer: int, f: RefCounted, actor: Node2D) -> void:
	var move: Resource = f.move
	var since := clock(f) - float(move.startup)
	if since < -1.0 or since > move.active + 5.0:
		return
	var k := clampf((since + 1.0) / 5.0, 0.0, 1.0)
	vfx.ring(canvas, layer, HAND, Vector2(lerpf(3.0, 7.0, k), lerpf(7.0, 12.0, k)), 0.0, 1.0 - k, 1.6, actor.form_active())
	vfx.star(canvas, layer, HAND, lerpf(10.0, 16.0, k), 1.0 - k, f.attack_instance, actor.form_active())

## The opponent hits the floor (the combat "throw" event, at the impact tick).
func slam(event: Dictionary, thrower: RefCounted, awakened: bool) -> void:
	var at: Vector2 = event.position
	var floor_at := Vector2(at.x, Arena.FLOOR_Y)
	var facing := float(thrower.facing)
	var seed: int = thrower.attack_instance * 277 + thrower.slot * 13
	vfx.bursts.append({"kind": "star", "at": at + Vector2(0.0, -6.0), "age": 0.0, "life": 0.16, "size": 26.0, "facing": facing, "seed": seed, "awake": awakened})
	vfx.bursts.append({"kind": "ring", "at": floor_at + Vector2(0.0, -2.0), "age": 0.0, "life": 0.26, "size": 30.0, "squash": 0.4, "facing": facing, "seed": seed + 1,
		"awake": awakened})
	vfx.bursts.append({"kind": "crater", "technique": self, "at": floor_at, "age": 0.0, "life": CRATER, "size": 16.0, "facing": 1.0, "seed": seed + 2, "awake": awakened})
	vfx.debris_burst(floor_at, 4, Vector2(0.0, -0.3), seed + 3, 0.9)
	vfx.dust_burst(floor_at, 8, Vector2.ZERO, seed + 4, 1.2)
	vfx.spark_burst(at, 8, Vector2(0.0, -0.6), 80.0, 200.0, seed + 5, awakened)
	vfx.petal_burst(at, 6, Vector2(0.0, -0.8), 120.0, seed + 6, awakened)

func draw_burst(canvas: Node2D, layer: int, burst: Dictionary, k: float) -> void:
	if burst.kind == "crater":
		vfx.crater(canvas, layer, Vector2.ZERO, float(burst.size), float(burst.age), float(burst.life), int(burst.seed))

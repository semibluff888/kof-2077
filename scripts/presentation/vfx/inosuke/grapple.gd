extends "res://scripts/presentation/vfx/inosuke/technique.gd"
## The throw (the reference's grab): his grabbing hand closes in a small white ring with black ink
## spikes, and where the opponent is slammed and stamped into the floor dust rolls
## out, a white ring of air runs along the ground, a white impact star flashes and a
## shallow crater stays.

## The grabbing hand on the throw clip (frames 2-3), fighter-local.
const HAND := Vector2(18, -34)
const CRATER := 1.0

func draw(canvas: Node2D, layer: int, f: RefCounted, actor: Node2D) -> void:
	var move: Resource = f.move
	var since := clock(f) - float(move.startup)
	if since < -1.0 or since > move.active + 5.0:
		return
	var k := clampf((since + 1.0) / 5.0, 0.0, 1.0)
	vfx.ring(canvas, layer, HAND, Vector2(lerpf(3.0, 7.0, k), lerpf(8.0, 14.0, k)), 0.0, 1.0 - k, 1.8, actor.form_active())
	if layer == Kit.FRONT:
		for n in range(8):
			var a: float = TAU * (n + vfx.rand(f.attack_instance, n) * 0.6) / 8.0
			var direction := Vector2.from_angle(a)
			var from := HAND + direction * 5.0
			var to := HAND + direction * lerpf(11.0, 19.0, vfx.rand(f.attack_instance, n + 20)) * (0.6 + 0.4 * k)
			var side := direction.orthogonal() * 1.6
			canvas.draw_colored_polygon(PackedVector2Array([from - side, to, from + side]), Color(Kit.INK, 0.75 * (1.0 - k)))

## The opponent hits the floor (the combat "throw" event, at the impact tick).
func slam(event: Dictionary, thrower: RefCounted, awakened: bool) -> void:
	var at: Vector2 = event.position
	var floor_at := Vector2(at.x, Arena.FLOOR_Y)
	var facing := float(thrower.facing)
	var seed: int = thrower.attack_instance * 277 + thrower.slot * 13
	vfx.bursts.append({"kind": "impact", "at": at + Vector2(0.0, -6.0), "age": 0.0, "life": 0.2, "size": 18.0, "facing": facing, "seed": seed, "awake": awakened})
	vfx.bursts.append({"kind": "ring", "at": floor_at + Vector2(0.0, -2.0), "age": 0.0, "life": 0.26, "size": 30.0, "squash": 0.4, "facing": facing, "seed": seed + 1,
		"awake": awakened})
	vfx.bursts.append({"kind": "crater", "technique": self, "at": floor_at, "age": 0.0, "life": CRATER, "size": 18.0, "facing": 1.0, "seed": seed + 2, "awake": awakened})
	vfx.debris_burst(floor_at, 5, Vector2(0.0, -0.3), seed + 3, 1.0)
	vfx.dust_burst(floor_at, 8, Vector2.ZERO, seed + 4, 1.2)
	vfx.spark_burst(at, 10, Vector2(0.0, -0.6), 90.0, 220.0, seed + 5)
	vfx.ink_burst(at, 5, Vector2(0.0, -0.5), 120.0, seed + 6)

func draw_burst(canvas: Node2D, layer: int, burst: Dictionary, k: float) -> void:
	if burst.kind == "crater":
		vfx.crater(canvas, layer, Vector2.ZERO, float(burst.size), float(burst.age), float(burst.life), int(burst.seed))

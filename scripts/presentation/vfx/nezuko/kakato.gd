extends "res://scripts/presentation/vfx/nezuko/technique.gd"
## 踵落 (6B), after 踵落: the heel goes up behind her head and chops down in front
## of her in a thick arc of air and pink fire; where it plants, a flat ring of air
## and a little dust run over the floor; a clean hit bursts into a white manga
## impact star over the blood flame.

const HEEL := [Vector2(-5, -67), Vector2(30, -82), Vector2(30, -3)]
const DEMON_HEEL := [Vector2(8, -80), Vector2(52, -84), Vector2(36, -3)]
## The arc's thickness, and how much of it the fire fills.
const THICK := 18.0
const FLAME := 1.1
## Frames after the start of the attack that the heel plants on the floor, and that the
## ring of air takes to spread.
const PLANT := 3.0
const RING_TICKS := 8.0

func path(f: RefCounted) -> Paths.Sweep:
	var heel: Array = fit(f, HEEL, DEMON_HEEL)
	return Paths.Sweep.new(heel[0], heel[1], heel[2], THICK)

## On the floor under the end of the chop.
func landing(f: RefCounted) -> Vector2:
	return Vector2(path(f).point(1.0, 0.0).x, 0.0)

func emit(f: RefCounted, actor: Node2D, tick: int) -> void:
	var move: Resource = f.move
	var awake: bool = actor.form_active()
	var seed: int = f.attack_instance * 197 + f.slot * 7919 + tick * 43
	if tick == move.startup - 6:
		vfx.dust_burst(vfx.world(f, Vector2(0.0, 0.0)), 4, Vector2.ZERO, seed, 0.9)
	if tick == move.startup:
		var tip: Vector2 = vfx.world(f, path(f).point(0.45, 0.0))
		vfx.ember_burst(tip, 12, Vector2(0.0, 1.0), 80.0, 200.0, seed + 1, awake)
		vfx.flake_burst(tip, 4, 60.0, seed + 2, awake, 10.0)
	if tick == move.startup + int(PLANT):
		vfx.dust_burst(vfx.world(f, landing(f)), 4, Vector2.ZERO, seed + 3, 0.7)

func contact(event: Dictionary, move: Resource, attacker: RefCounted, awakened: bool) -> void:
	vfx.strike(event, attacker, 0.85, awakened)
	if event.type == "hit":
		vfx.bursts.append({"kind": "star", "at": event.position, "age": 0.0, "life": 0.2, "size": 24.0, "facing": float(attacker.facing),
			"seed": attacker.attack_instance * 7 + 3})

func draw(canvas: Node2D, layer: int, f: RefCounted, actor: Node2D) -> void:
	var move: Resource = f.move
	var awake: bool = actor.form_active()
	var since := clock(f) - float(move.startup)
	# The drawing holds the heel overhead to the end of the start-up, and it reaches the
	# floor PLANT frames into the attack: the arc leaves just before the chop and gets
	# there with the heel.
	var head := clampf((since + 2.5) / (PLANT + 2.5), 0.0, 1.0)
	var tail := clampf((since - 2.0) / 6.0, 0.0, 1.25)
	var curve: Paths.Sweep = path(f)
	vfx.crescent(canvas, layer, curve, head, tail, 1.0, awake)
	vfx.flame_along(canvas, layer, curve, head, clampf(tail + 0.15, 0.0, 1.0), 1.0, awake, FLAME, f.attack_instance)
	var spread := (since - PLANT) / RING_TICKS
	if spread >= 0.0 and spread < 1.0:
		var grow := 1.0 - pow(1.0 - spread, 2.0)
		vfx.ring(canvas, layer, landing(f) + Vector2(0.0, -1.0), Vector2(lerpf(10.0, 38.0, grow), lerpf(3.0, 9.0, grow)) * vfx.drawn(f), 0.0, 1.0 - spread, 2.2, awake)

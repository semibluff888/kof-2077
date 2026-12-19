extends "res://scripts/presentation/vfx/inosuke/technique.gd"
## 兽扑 (6B), the overhead: he hops and stamps down on the opponent with both feet. A
## white pressure arc follows his leap down in front of him; where his feet come down on
## the floor dust rolls out under a flat white ring, and a clean hit adds a white impact
## star ringed with black ink spikes.

## The leap's arc, fighter-local: from above and behind his raised body (pounce frames
## 2-3) over the front of the hit box down to where his feet land (frame 4).
const LEAP := [Vector2(-8, -58), Vector2(40, -70), Vector2(36, -6)]
## Where his feet come down (pounce frame 4).
const FEET := Vector2(9, 0)

func path(move: Resource) -> RefCounted:
	return cut(reaching(move, LEAP, 0.9), 11.0)

func emit(f: RefCounted, actor: Node2D, tick: int) -> void:
	var move: Resource = f.move
	if tick != move.startup or not f.grounded:
		return
	var seed: int = f.attack_instance * 131 + f.slot * 7919
	var at: Vector2 = vfx.world(f, FEET)
	vfx.dust_burst(at, 7, Vector2.ZERO, seed, 1.0)
	vfx.glint_burst(at + Vector2(0.0, -4.0), 4, Vector2(0.0, -0.6), 40.0, 100.0, seed + 1, actor.form_active())
	vfx.bursts.append({"kind": "ring", "at": at + Vector2(0.0, -1.0), "age": 0.0, "life": 0.24, "size": 22.0, "squash": 0.42, "facing": float(f.facing), "seed": seed + 2,
		"awake": actor.form_active()})

func contact(event: Dictionary, move: Resource, attacker: RefCounted, awakened: bool) -> void:
	vfx.strike(event, attacker, 0.8, awakened)
	if event.type == "hit":
		vfx.bursts.append({"kind": "impact", "at": event.position, "age": 0.0, "life": 0.18, "size": 16.0, "facing": float(attacker.facing),
			"seed": attacker.attack_instance * 17 + 3, "awake": awakened})

func draw(canvas: Node2D, layer: int, f: RefCounted, actor: Node2D) -> void:
	var move: Resource = f.move
	var t := clock(f)
	var start := float(move.startup)
	var head := cut_head(t, start, 3.0)
	var tail := cut_tail(t, start, 1.0, 8.0)
	if head > 0.0 and tail < 1.0:
		vfx.crescent(canvas, layer, path(move), head, tail, 1.0, actor.form_active())

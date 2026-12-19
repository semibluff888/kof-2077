extends "res://scripts/presentation/vfx/inosuke/technique.gd"
## Kicks and knees (5B 2B jB 5D 2D jD): a white pressure arc as a shallow bowl under
## the striking leg (Nezuko's rule: it starts under the thigh and ends past the foot at
## the front of the hit box), a faint cyan rim, glints off the foot; the low sweep (2D)
## kicks up dust along the floor.

const KEYS := {
	"body_stand_light": [Vector2(4, -6), Vector2(-2, -32), Vector2(20, -31)],
	"body_stand_heavy": [Vector2(2, -6), Vector2(-4, -34), Vector2(22, -37)],
	"body_crouch_light": [Vector2(-2, -2), Vector2(-6, -22), Vector2(20, -11)],
	"body_crouch_heavy": [Vector2(-18, -2), Vector2(-4, -20), Vector2(22, -3)],
	"body_air_light": [Vector2(-4, -12), Vector2(-8, -38), Vector2(12, -30)],
	"body_air_heavy": [Vector2(-14, -14), Vector2(-6, -42), Vector2(20, -21)],
}

func path(f: RefCounted, move: Resource) -> RefCounted:
	return swing(KEYS.get(move.clip_id(), KEYS.body_stand_light), 10.0 if heavy(move) else 7.0, move, 0.9)

func emit(f: RefCounted, actor: Node2D, tick: int) -> void:
	var move: Resource = f.move
	if tick != move.startup:
		return
	var seed: int = f.attack_instance * 149 + f.slot * 7919
	var foot: Vector2 = path(f, move).point(1.0, 0.0)
	vfx.glint_burst(vfx.world(f, foot), 4 if heavy(move) else 2, vfx.world_dir(f, Vector2(1.0, -0.2)), 40.0, 120.0, seed, actor.form_active())
	if move.clip_id() == "body_crouch_heavy" and f.grounded:
		vfx.dust_burst(vfx.world(f, Vector2(10.0, 0.0)), 5, vfx.world_dir(f, Vector2(0.8, 0.0)), seed + 1, 0.9)

func draw(canvas: Node2D, layer: int, f: RefCounted, actor: Node2D) -> void:
	var move: Resource = f.move
	var t := clock(f)
	var start := float(move.startup)
	var head := cut_head(t, start)
	var tail := cut_tail(t, start, 1.0, 8.0)
	if head <= 0.0 or tail >= 1.0:
		return
	vfx.crescent(canvas, layer, path(f, move), head, tail, 1.0, actor.form_active())

extends "res://scripts/presentation/vfx/technique_base.gd"
## One of Tanjiro's rebuilt techniques. TanjiroVfx calls these hooks; the shared ones are
## in technique_base.gd.
const Kit = preload("res://scripts/presentation/vfx/tanjiro/kit.gd")

## A hit or block event from this move.
func contact(_event: Dictionary, _move: Resource, _attacker: RefCounted, _hybrid: bool) -> void:
	pass

# Released projectiles (only the water slash has one).
func emit_projectile(_p: Dictionary, _move: Resource, _tick: int, _age: int) -> void:
	pass

func draw_projectile(_canvas: Node2D, _layer: int, _p: Dictionary, _move: Resource) -> void:
	pass

func release_projectile(_record: Dictionary) -> void:
	pass

func clear_anchors() -> void:
	_anchors.clear()

## Beads of water drawn in toward the raised blade during startup.
func gather_beads(f: RefCounted, actor: Node2D, tick: int, seed: int, tint: Color = Color(1, 1, 1, 0.95)) -> void:
	var held: PackedVector2Array = vfx.blade(actor, actor.move_clip_frame(tick) if actor.clip == f.move.clip_id() else actor.frame_index)
	if held.size() != 2:
		return
	for n in range(3):
		var target := held[0].lerp(held[1], 0.3 + 0.65 * vfx.rand(seed, n))
		var offset: Vector2 = Vector2.from_angle(vfx.rand(seed, n + 3) * TAU) * (10.0 + 8.0 * vfx.rand(seed, n + 5))
		vfx.drops.spawn(vfx.world(f, target + offset), vfx.world_dir(f, -offset) / 0.2, 0.2, lerpf(1.4, 2.4, vfx.rand(seed, n + 7)), 0, tint)

extends "res://scripts/presentation/vfx/lucy/technique.gd"
## Kicks (5B 2B jB 5D 2D jD): a lavender-silver crescent along the kicking foot's path, motes
## off the heel; the low sweep (2D) kicks up dust along the floor.

const SWINGS := {
	"body_stand_light": [Vector2(6, -32), Vector2(0, -46), Vector2(35, -47)],
	"body_stand_heavy": [Vector2(8, -32), Vector2(0, -46), Vector2(37, -56)],
	"body_air_light": [Vector2(2, -30), Vector2(-2, -44), Vector2(27, -22)],
	"body_air_heavy": [Vector2(4, -32), Vector2(-2, -46), Vector2(41, -41)],
}
## Low kicks follow the foot along the floor (start, control, end), stretched to the front of
## the hit box: 2B flicks out from the kneel, 2D sweeps from behind her along the floor.
const CURVES := {
	"body_crouch_light": [Vector2(4, -12), Vector2(20, -11), Vector2(35, -7)],
	"body_crouch_heavy": [Vector2(-12, -3), Vector2(18, -2), Vector2(48, -5)],
}

func path(_f: RefCounted, move: Resource) -> RefCounted:
	var thick := 6.5 if heavy(move) else 5.0
	if SWINGS.has(move.clip_id()):
		return swing(SWINGS[move.clip_id()], thick, move, 0.9)
	return cut(reaching(move, CURVES.get(move.clip_id(), CURVES.body_crouch_light), 0.9), thick)

func emit(f: RefCounted, actor: Node2D, tick: int) -> void:
	var move: Resource = f.move
	if tick != move.startup:
		return
	var seed: int = f.attack_instance * 149 + f.slot * 7919
	var foot: Vector2 = path(f, move).point(1.0, 0.0)
	vfx.mote_burst(vfx.world(f, foot), 4 if heavy(move) else 2, vfx.world_dir(f, Vector2(1.0, -0.2)), 40.0, 120.0, seed, actor.form_active())
	if move.clip_id() == "body_crouch_heavy" and f.grounded:
		vfx.dust_burst(vfx.world(f, Vector2(20.0, 0.0)), 5, vfx.world_dir(f, Vector2(0.8, 0.0)), seed + 1, 0.9)

func draw(canvas: Node2D, layer: int, f: RefCounted, actor: Node2D) -> void:
	var move: Resource = f.move
	var t := clock(f)
	var start := float(move.startup)
	var head := cut_head(t, start, KICK_LEAD)
	var tail := cut_tail(t, start, 1.0, KICK_FADE)
	if head <= 0.0 or tail >= 1.0:
		return
	vfx.arc_stroke(canvas, layer, path(f, move), head, tail, 1.0, actor.form_active(), f.attack_instance)

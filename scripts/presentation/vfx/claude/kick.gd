extends "res://scripts/presentation/vfx/claude/technique.gd"
## Kicks (5B 2B jB 5D 2D jD): an ivory crescent with a golden edge along the kicking foot's
## path, gold dust off the toe; the low sweep (2D) kicks up dust along the floor.

## Kicks out in front hang a shallow bowl under the extended leg (Technique.swing): [start just
## under the hip, the hip, the foot], measured on the hit drawings.
const SWINGS := {
	"body_stand_light": [Vector2(6, -20), Vector2(-2, -38), Vector2(34, -33)],
	"body_stand_heavy": [Vector2(6, -22), Vector2(0, -42), Vector2(36, -50)],
	"body_air_light": [Vector2(0, -20), Vector2(-2, -42), Vector2(28, -25)],
	"body_air_heavy": [Vector2(0, -24), Vector2(-4, -46), Vector2(38, -24)],
}
## Low kicks follow the foot along the floor (start, control, end), stretched to the front of
## the hit box.
const CURVES := {
	"body_crouch_light": [Vector2(6, -11), Vector2(22, -10), Vector2(38, -6)],
	"body_crouch_heavy": [Vector2(-12, -3), Vector2(18, -1), Vector2(50, -5)],
}

func path(move: Resource) -> RefCounted:
	var thick := 7.0 if heavy(move) else 5.4
	if SWINGS.has(move.clip_id()):
		return swing(SWINGS[move.clip_id()], thick, move, 0.9)
	return cut(reaching(move, CURVES[move.clip_id()], 0.9), thick)

func emit(f: RefCounted, actor: Node2D, tick: int) -> void:
	var move: Resource = f.move
	if tick != move.startup:
		return
	var seed: int = f.attack_instance * 149 + f.slot * 7919
	vfx.mote_burst(vfx.world(f, path(move).point(1.0, 0.0)), 4 if heavy(move) else 2, vfx.world_dir(f, Vector2(1.0, -0.2)), 40.0, 120.0, seed)
	if move.clip_id() == "body_crouch_heavy" and f.grounded:
		vfx.dust_burst(vfx.world(f, Vector2(20.0, 0.0)), 5, vfx.world_dir(f, Vector2(0.8, 0.0)), seed + 1, 0.9)

func draw(canvas: Node2D, layer: int, f: RefCounted, actor: Node2D) -> void:
	var t := clock(f)
	var start := float(f.move.startup)
	var head := cut_head(t, start, KICK_LEAD)
	var tail := cut_tail(t, start, 1.0, KICK_FADE)
	if head > 0.0 and tail < 1.0:
		vfx.arc_stroke(canvas, layer, path(f.move), head, tail, 1.0, actor.form_active(), f.attack_instance, 1.0, "kick")

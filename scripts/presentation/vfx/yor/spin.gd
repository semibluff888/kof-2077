extends "res://scripts/presentation/vfx/yor/technique.gd"
## 荆棘·回旋踢 (214B/D): she turns right round (thorn_spin frames 1-5) and her heel sweeps
## the first blow; then the high kick lands the second. A crimson ribbon winds once round her
## waist as she turns (faint where it passes behind her), and a big crescent follows the
## high kick out to the front of the hit box, with a gold flash off the heel as it lands.

## The ribbon round her waist: an ellipse seen from the side (radius, squash), wound from
## the front over the far side and back round the near side to the front again.
const LOOP_CENTRE := Vector2(0, -40)
const LOOP_RADIUS := 26.0
const LOOP_SQUASH := 0.34
const LOOP_THICK := 6.5
## Frames into the move when the ribbon starts to wind (she starts turning).
const LOOP_FROM := 2.0
## [start just under the hip, the hip, the foot] of the high kick (thorn_spin frames 8-9: the foot
## at (38, -50) then (38, -41)), fighter-local, stretched to the front of the hit box.
const KEYS := [Vector2(6, -34), Vector2(2, -48), Vector2(38, -52)]
const THICK := 9.0

func kick(move: Resource) -> RefCounted:
	return swing(KEYS, THICK, move, 0.9)

func emit(f: RefCounted, actor: Node2D, tick: int) -> void:
	var move: Resource = f.move
	var awake: bool = actor.form_active()
	emit_activation(f, tick, awake)
	var list := starts(move)
	if list.size() < 2 or tick != int(list[1]):
		return
	var seed: int = f.attack_instance * 223 + f.slot * 7919
	var foot: Vector2 = vfx.world(f, kick(move).point(1.0, 0.0))
	vfx.bursts.append({"kind": "star", "at": foot, "age": 0.0, "life": 0.14, "size": 22.0, "facing": float(f.facing), "seed": seed, "awake": awake})
	vfx.glint_burst(foot, 6, vfx.world_dir(f, Vector2(1.0, -0.3)), 50.0, 150.0, seed + 1, awake)

func draw(canvas: Node2D, layer: int, f: RefCounted, actor: Node2D) -> void:
	var move: Resource = f.move
	var awake: bool = actor.form_active()
	var t := clock(f)
	var light := activation_strength(t)
	if light > 0.0:
		vfx.activation(canvas, layer, f, actor, light * 0.6, awake)
	var list := starts(move)
	var first: float = float(list[0])
	# The ribbon winds round her as she turns: whole when the heel sweeps.
	var head := clampf((t - LOOP_FROM) / (first - LOOP_FROM), 0.0, 1.0)
	var tail := cut_tail(t, first, 1.0, 8.0)
	wind(canvas, layer, LOOP_CENTRE, LOOP_RADIUS, LOOP_SQUASH, LOOP_THICK, head, tail, awake, f.attack_instance)
	if list.size() > 1:
		var start: float = float(list[1])
		var out := cut_head(t, start, KICK_LEAD)
		var gone := cut_tail(t, start, 1.5, KICK_FADE)
		if out > 0.0 and gone < 1.0:
			vfx.arc_stroke(canvas, layer, kick(move), out, gone, 1.0, awake, f.attack_instance + 1)

func contact(event: Dictionary, move: Resource, attacker: RefCounted, awakened: bool) -> void:
	var last: bool = int(event.get("segment", 0)) == move.hit_count() - 1
	vfx.strike(event, attacker, 1.0 if last else 0.6, awakened)

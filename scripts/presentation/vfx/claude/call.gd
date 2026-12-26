extends "res://scripts/presentation/vfx/claude/technique.gd"
## 召回 and 绽页 (214B/D, j.214B/D): one stroke of golden ink close in front of her, drawn back
## toward her for 召回 and thrown open for 绽页, and the word it gives to her pages. Pages called
## home come spinning to her hand on a line of light with a fine thread between them and her
## fingertips; pages set off open like a flower: a burst of light, petals of paper, a ring of
## their own writing.

const STROKES := {
	"214B": [Vector2(60, -14), Vector2(74, -86), Vector2(6, -56), 9.0],
	"214D": [Vector2(6, -16), Vector2(80, -8), Vector2(50, -80), 10.5],
	"j214B": [Vector2(58, 0), Vector2(74, -74), Vector2(6, -50), 9.0],
	"j214D": [Vector2(4, -4), Vector2(80, 10), Vector2(50, -66), 10.5],
}
const PAGE := 21.0

func path(move: Resource) -> RefCounted:
	var keys: Array = STROKES[vfx.key(move)]
	return cut(reaching(move, keys.slice(0, 3), 0.92), keys[3])

func quill(f: RefCounted, _actor: Node2D) -> Dictionary:
	var t := clock(f)
	var start := float(f.move.startup)
	if t < start - LEAD - 1.0 or t > start + 3.0:
		return {}
	return at_head(path(f.move), cut_head(t, start), 70.0)

func emit(f: RefCounted, actor: Node2D, tick: int) -> void:
	emit_activation(f, actor, tick)
	if tick != f.move.startup:
		return
	var seed: int = f.attack_instance * 157 + f.slot * 7919
	var line := path(f.move)
	var along: Vector2 = line.point(1.0, 0.0) - line.point(0.85, 0.0)
	vfx.drop_burst(vfx.world(f, line.point(0.96, 0.0)), 5, vfx.world_dir(f, along.normalized()), 50.0, 140.0, seed, true)
	vfx.glint_burst(vfx.world(f, fingers(f, actor, tick)), 26.0, 1, 0.24, seed + 1)

func draw(canvas: Node2D, layer: int, f: RefCounted, _actor: Node2D) -> void:
	var t := clock(f)
	var start := float(f.move.startup)
	var head := cut_head(t, start, LEAD + 0.5)
	var tail := cut_tail(t, start, HOLD + 1.0, FADE + 2.0)
	if head <= 0.0 or tail >= 1.0:
		return
	var line := path(f.move)
	vfx.arc_stroke(canvas, layer, line, head, tail, 1.0, true, f.attack_instance, 1.0, "ink")
	if layer == Kit.LIGHT:
		vfx.arc_writing(canvas, line, head, tail, 11.0, 0.8, f.attack_instance)

## A page called home strikes from behind: its cut runs toward her.
func contact(event: Dictionary, move: Resource, attacker: RefCounted, awakened: bool) -> void:
	if event.get("projectile", false):
		vfx.page_strike(event, attacker, awakened, -1.0 if vfx.key(move) == "recall" else 1.0, 0.9)
		return
	vfx.strike(event, attacker, 0.9, true)

func draw_shot(canvas: Node2D, layer: int, shot: Dictionary, track: Dictionary, awakened: bool) -> void:
	var move: Resource = vfx.combat.moves[str(shot.move)]
	if str(shot.call) == "burst":
		return # Drawn by the `bloom` burst its call set off, which outlives the shot.
	var f = vfx.combat.fighters[int(shot.owner)]
	var waiting: bool = int(shot.get("pause", 0)) > 0
	var age: float = float(move.projectile_lifetime - int(shot.life)) + (0.0 if waiting else vfx.frac)
	if layer == Kit.LIGHT:
		# The thread she draws it home on.
		var tip: Vector2 = vfx.world(f, fingers(f, vfx.actors[f.slot]))
		vfx.thread(canvas, track.now, tip, 0.5, vfx.time)
		if not waiting:
			vfx.page_trail(canvas, layer, track, 9.0, 0.9, awakened, int(shot.instance))
		vfx.light(canvas, Vector2.ZERO, 15.0, Color(Kit.GOLD, 0.4))
	elif layer == Kit.FRONT:
		if not waiting:
			vfx.page_trail(canvas, layer, track, 6.0, 0.85, true, int(shot.instance))
		vfx.page(canvas, Vector2.ZERO, posmod(int(age * 1.25), 16), PAGE, 0.0 if waiting else age * 0.32 * float(shot.facing), 1.0)
	elif layer == Kit.GLOW:
		vfx.light(canvas, Vector2.ZERO, 26.0, Color(Kit.AMBER, 0.3))

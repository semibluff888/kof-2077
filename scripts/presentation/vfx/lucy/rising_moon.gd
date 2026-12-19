extends "res://scripts/presentation/vfx/lucy/technique.gd"
## 单分子线·升月 (623A/C): she springs up sweeping the wire from low in front of her up over her
## head, and its head cuts a silver crescent moon in the air: from low in front, up through the
## front of the hit box on the hit frame and on over the top behind her as she flips, with a
## thin iridescent edge along its inside. The wire runs from her raised hand to the crescent's
## head while it is cut, then is reeled in.

## The crescent's arc, fighter-local, centred on her body: from low in front of her over the top
## to behind her head (Paths.Arc angles, y down), its radius growing a little.
const CENTRE := Vector2(0, -50)
const SPAN := Vector2(0.55, -3.2)
const RADIUS := Vector2(52.0, 60.0)
const THICK := 9.0
## The iridescent edge just inside it.
const EDGE_INSET := 4.0
const EDGE_THICK := 3.2
## How far along the arc the head is on the hit frame (up in front of her, over the box), and the
## frames it takes to get there from low in front.
const HIT_U := 0.42
const RISE := 3.0

func arc(move: Resource, inset: float = 0.0, thick: float = THICK) -> Paths.Arc:
	var scale := 1.15 if heavy(move) else 1.0
	return Paths.Arc.new(CENTRE, SPAN.x, SPAN.y, RADIUS.x - inset, RADIUS.y - inset, thick * scale)

## How far the crescent is drawn out at move time `t`: up to HIT_U as the blow lands, then on over
## the top to the end of the active frames.
func reveal(move: Resource, t: float) -> float:
	var hit := float(move.startup)
	if t < hit:
		return HIT_U * clampf((t - hit + RISE) / RISE, 0.0, 1.0)
	var to := float(move.startup + move.active) - 1.0
	return lerpf(HIT_U, 1.0, clampf((t - hit) / (to - hit), 0.0, 1.0))

func emit(f: RefCounted, actor: Node2D, tick: int) -> void:
	var move: Resource = f.move
	var awake: bool = actor.form_active()
	emit_activation(f, tick, awake)
	if tick < move.startup or tick >= move.startup + move.active:
		return
	var seed: int = f.attack_instance * 199 + f.slot * 7919 + tick * 17
	var path := arc(move)
	var u := reveal(move, float(tick))
	var at: Vector2 = path.point(u, 0.0)
	vfx.mote_burst(vfx.world(f, at), 2, Vector2(0.0, -0.8), 40.0, 110.0, seed, awake)
	if tick == move.startup:
		vfx.spark_burst(vfx.world(f, at), 7, Vector2(0.4, -1.0), 60.0, 170.0, seed + 1, awake)

func draw(canvas: Node2D, layer: int, f: RefCounted, actor: Node2D) -> void:
	var move: Resource = f.move
	var awake: bool = actor.form_active()
	var t := clock(f)
	var light := activation_strength(t)
	if light > 0.0:
		vfx.activation(canvas, layer, f, actor, light * 0.7, awake)
	var head := reveal(move, t)
	var tail := cut_tail(t, float(move.startup) + 1.0, 0.0, float(move.active) + 4.0)
	if head <= 0.0 or tail >= 1.0:
		return
	vfx.arc_stroke(canvas, layer, arc(move), head, maxf(tail, head - 0.8), 1.0, awake, f.attack_instance, 1.0, "kick", 30)
	vfx.arc_stroke(canvas, layer, arc(move, EDGE_INSET, EDGE_THICK), head, maxf(tail, head - 0.8), 0.9, awake, f.attack_instance, 1.0, "wire", 30)
	# The wire from her hand to the crescent's head while it cuts, then reeled in.
	var end := float(move.startup + move.active) - 1.0
	var back := clampf((t - end) / BACK, 0.0, 1.0)
	if back >= 1.0:
		return
	var pose := hand(f, actor)
	var from: Vector2 = pose[1] if pose.size() == 2 else Vector2(-4, -86)
	var tip: Vector2 = arc(move).point(head, 0.0)
	if back > 0.0:
		tip = tip.lerp(from, Wire.ease_out(back))
	var length := from.distance_to(tip)
	var line := Wire.points(from, tip, 24, length * 0.12 * (1.0 - back), 0.5, 0.0, 2.0 * sin(PI * back), 2.5, float(f.attack_instance))
	vfx.wire(canvas, layer, line, 1.0 - smoothstep(0.6, 1.0, back), awake, f.attack_instance, -1.0, 1.0 - back)

func contact(event: Dictionary, move: Resource, attacker: RefCounted, awakened: bool) -> void:
	vfx.strike(event, attacker, 1.1 if heavy(move) else 1.0, awakened)

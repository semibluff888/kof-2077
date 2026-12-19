extends "res://scripts/presentation/vfx/yor/technique.gd"
## 荆棘·逆蔷薇 (623A/C): a rising kick that carries her up and over in a back somersault
## (reverse_rose frames 3-7, the legs split at the top). A crimson crescent follows the kicking
## foot from low in front of her up over her head and round behind, with a thinner inner
## curl of the spiral a beat later; petals are flung off the foot as it climbs and swirl up
## after her.

## The crescent's arc, fighter-local: centred on her hips, from low in front of her
## (about (40, -19)) over the top (0, -88) to behind her head; radius growing a little.
const CENTRE := Vector2(0, -42)
const SPAN := Vector2(0.5, -3.3)
const RADIUS := Vector2(44.0, 50.0)
const THICK := 9.0
## The inner curl: its own centre, span and radius, lighter and later.
const INNER_CENTRE := Vector2(2, -40)
const INNER_SPAN := Vector2(0.9, -2.6)
const INNER_RADIUS := Vector2(32.0, 38.0)
const INNER_THICK := 4.5
const INNER_DELAY := 2.0

func arc(move: Resource) -> Paths.Arc:
	return Paths.Arc.new(CENTRE, SPAN.x, SPAN.y, RADIUS.x, RADIUS.y, THICK * (1.2 if heavy(move) else 1.0))

func inner(move: Resource) -> Paths.Arc:
	return Paths.Arc.new(INNER_CENTRE, INNER_SPAN.x, INNER_SPAN.y, INNER_RADIUS.x, INNER_RADIUS.y, INNER_THICK * (1.2 if heavy(move) else 1.0))

const HIT_U := 0.43

## How far the crescent is drawn out at move time `t`: up to the foot as the kick lands, then
## on over the top to the end of the active frames, when the somersault is over.
func reveal(move: Resource, t: float, delay: float = 0.0) -> float:
	var hit: float = float(move.startup) + delay
	if t < hit:
		return HIT_U * clampf((t - hit + 2.0) / 2.0, 0.0, 1.0)
	var to: float = float(move.startup + move.active) - 1.0 + delay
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
	var foot: Vector2 = path.point(u, 0.0)
	var along: Vector2 = path.point(minf(u + 0.05, 1.0), 0.0) - path.point(maxf(u - 0.05, 0.0), 0.0)
	vfx.petal_burst(vfx.world(f, foot), 1, vfx.world_dir(f, along.normalized()) + Vector2(0.0, -0.6), 70.0, seed, awake, 0.85)
	if tick == move.startup:
		vfx.glint_burst(vfx.world(f, foot), 6, Vector2(0.0, -1.0), 50.0, 150.0, seed + 1, awake)

func draw(canvas: Node2D, layer: int, f: RefCounted, actor: Node2D) -> void:
	var move: Resource = f.move
	var awake: bool = actor.form_active()
	var t := clock(f)
	var light := activation_strength(t)
	if light > 0.0:
		vfx.activation(canvas, layer, f, actor, light * 0.7, awake)
	var end := float(move.startup + move.active) - 1.0
	var head := reveal(move, t)
	var tail := cut_tail(t, float(move.startup) + 1.0, 0.0, float(move.active) + 4.0)
	if head > 0.0 and tail < 1.0:
		vfx.arc_stroke(canvas, layer, arc(move), head, maxf(tail, head - 0.75), 1.0, awake, f.attack_instance, 1.0, "kick", 30)
	var second := reveal(move, t, INNER_DELAY)
	var second_tail := cut_tail(t, float(move.startup) + 1.0 + INNER_DELAY, 0.0, float(move.active) + 3.0)
	if second > 0.0 and second_tail < 1.0 and t < end + 10.0:
		vfx.arc_stroke(canvas, layer, inner(move), second, maxf(second_tail, second - 0.6), 0.75, awake, f.attack_instance + 1, 1.0, "kick", 24)

func contact(event: Dictionary, move: Resource, attacker: RefCounted, awakened: bool) -> void:
	vfx.strike(event, attacker, 1.1 if heavy(move) else 1.0, awakened)
	if event.type == "hit":
		vfx.petal_burst(event.position, 6, Vector2(0.0, -1.0), 140.0, attacker.attack_instance * 61 + 3, awakened)

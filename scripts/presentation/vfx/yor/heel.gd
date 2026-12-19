extends "res://scripts/presentation/vfx/yor/technique.gd"
## 荆棘·坠踵 (6B): she swings her leg up over her head and drives the heel down. A crimson
## crescent follows the heel from overhead down in front of her to the front of the hit box;
## a glint flashes off the heel at the top of the swing. A clean hit flashes a big star and
## cracks the floor under a standing opponent.

const KEYS := [Vector2(8, -112), Vector2(32, -100), Vector2(48, -38)]
const THICK := 9.0
## Frames the crescent takes to come down: it is whole when the blow lands.
const SWEEP := 3.0
const CRACKS := 0.9

func path(move: Resource) -> RefCounted:
	return cut(reaching(move, KEYS, 0.9), THICK)

func emit(f: RefCounted, actor: Node2D, tick: int) -> void:
	var move: Resource = f.move
	if tick == move.startup - int(SWEEP):
		var seed: int = f.attack_instance * 181 + f.slot * 7919
		vfx.glint_burst(vfx.world(f, KEYS[0]), 5, Vector2(0.0, -0.4), 30.0, 100.0, seed, actor.form_active())

func draw(canvas: Node2D, layer: int, f: RefCounted, actor: Node2D) -> void:
	var move: Resource = f.move
	var t := clock(f)
	var start := float(move.startup)
	var head := cut_head(t, start, SWEEP)
	var tail := cut_tail(t, start, 1.5, KICK_FADE)
	if head > 0.0 and tail < 1.0:
		vfx.arc_stroke(canvas, layer, path(move), head, tail, 1.0, actor.form_active(), f.attack_instance + 1)

func contact(event: Dictionary, move: Resource, attacker: RefCounted, awakened: bool) -> void:
	vfx.strike(event, attacker, 0.9, awakened, event.type == "hit")
	if event.type != "hit":
		return
	var victim = vfx.combat.fighters[1 - attacker.slot]
	if victim.grounded:
		vfx.bursts.append({"kind": "cracks", "technique": self, "at": Vector2(float(victim.x), Arena.FLOOR_Y), "age": 0.0, "life": CRACKS, "size": 16.0,
			"facing": 1.0, "seed": attacker.attack_instance * 53 + 5})
		vfx.dust_burst(Vector2(float(victim.x), Arena.FLOOR_Y), 5, Vector2.ZERO, attacker.attack_instance * 53 + 6, 0.9)

func draw_burst(canvas: Node2D, layer: int, burst: Dictionary, k: float) -> void:
	if burst.kind == "cracks":
		vfx.cracks(canvas, layer, Vector2.ZERO, float(burst.size) * lerpf(0.7, 1.0, smoothstep(0.0, 0.08, k)), 1.0 - smoothstep(0.5, 1.0, k), int(burst.seed))

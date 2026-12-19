extends "res://scripts/presentation/vfx/inosuke/technique.gd"
## 伍之牙 狂裂 (623A/C), the anti-air: a pale start-up light and a white whirl at his
## feet as he springs, then big jagged arcs wheel round him as he flips upward: the
## first rises in front of him with his blades, the second runs up behind him and
## over his head; 623C adds a third, cut down and forward from overhead. The arcs ride
## up with him while the blow is out and stay where he left them as they fade.

const CENTRE := Vector2(0, -34)
## [keys, thickness, frames after the start-up, bristle variant], fighter-local:
## mad_fang frames 2-3 raise both blades up in front of him, 4 is the upside-down flip,
## 5-6 hold them overhead.
const ARCS := [[[Vector2(18, -4), Vector2(66, -40), Vector2(14, -98)], 18.0, 0.0, 0], [[Vector2(-30, -26), Vector2(-46, -94), Vector2(26, -100)], 15.0, 2.0, 2]]
const FINAL := [[Vector2(-14, -88), Vector2(58, -98), Vector2(60, -34)], 16.0, 5.0, 1]

func arcs(move: Resource) -> Array:
	return ARCS + [FINAL] if heavy(move) else ARCS

func emit(f: RefCounted, actor: Node2D, tick: int) -> void:
	var move: Resource = f.move
	var awake: bool = actor.form_active()
	emit_activation(f, tick, awake, CENTRE)
	anchor(f, tick)
	var seed: int = f.attack_instance * 431 + f.slot * 7919 + tick * 7
	if tick == move.startup - 1 and f.grounded:
		vfx.glint_burst(vfx.world(f, Vector2(4, -2)), 10, Vector2(0.0, -1.0), 50.0, 150.0, seed, awake)
		vfx.dust_burst(vfx.world(f, Vector2(0, 0)), 4, Vector2.ZERO, seed + 1, 0.8)
	for spec: Array in arcs(move):
		if tick == move.startup + int(float(spec[2])):
			var keys: Array = spec[0]
			vfx.glint_burst(vfx.world(f, Vector2(keys[2])), 4, vfx.world_dir(f, Vector2(0.3, -0.6)), 40.0, 120.0, seed + 5, awake)

func contact(event: Dictionary, move: Resource, attacker: RefCounted, awakened: bool) -> void:
	vfx.strike(event, attacker, 1.1 if heavy(move) else 1.0, awakened, true)

func draw(canvas: Node2D, layer: int, f: RefCounted, actor: Node2D) -> void:
	var move: Resource = f.move
	var awake: bool = actor.form_active()
	var t := clock(f)
	var gather := activation_strength(t)
	if gather > 0.0:
		vfx.activation(canvas, layer, f, actor, gather, awake, CENTRE)
	var start := float(move.startup)
	# The whirl at his feet as he springs (where he stood).
	var whirl := clampf((t - start + 3.0) / 3.0, 0.0, 1.0)
	var gone := clampf((t - start - 1.0) / 6.0, 0.0, 1.0)
	if whirl > 0.0 and gone < 1.0:
		var stood := frame(f, t)
		vfx.set_base(canvas, vfx.world_transform(Vector2(float(stood.x), Arena.FLOOR_Y), float(stood.facing)))
		for n in range(2):
			var turn := Paths.Arc.new(Vector2(0, -8 - n * 6), PI * 0.9, PI * 2.6, 18.0 + n * 8.0, 22.0 + n * 8.0, 4.0)
			turn.squash = 0.4
			vfx.crescent(canvas, layer, turn, whirl, gone, 0.85, awake)
	var held := frame(f, t)
	vfx.set_base(canvas, vfx.frame_transform(float(held.x), float(held.y), float(held.facing)))
	for spec: Array in arcs(move):
		var at: float = start + float(spec[2])
		var head := cut_head(t, at, 2.5)
		var tail := cut_tail(t, at, 2.0, 9.0)
		if head > 0.0 and tail < 1.0:
			vfx.fang(canvas, layer, cut(spec[0], float(spec[1])), head, tail, 1.0, awake, int(spec[3]) + f.attack_instance)

extends "res://scripts/presentation/vfx/inosuke/technique.gd"
## 猪突猛进 (214B/D): a pale start-up light, then he charges head down like a boar.
## White pressure arcs and a white cone of air run ahead of his head (out past the
## front of the hit box), white speed streaks run back behind him and dust rolls off his
## feet.
## Each blow lands with a white manga impact star; the last one throws up a half ring
## of stone slabs round the opponent's feet with rock flying.

const CENTRE := Vector2(0, -26)
## The front of his head while he charges (boar_rush frames 3-5) and his back.
const HEAD := Vector2(24, -30)
const BACK := -30.0
const LEAD_SHARE := 1.02
const CLEAR := 9.0
## Seconds the stone wall stands.
const WALL := 0.55

## The cone's tip at move time `t`, fighter-local times the drawing scale.
func head(f: RefCounted, t: float) -> Vector2:
	var move: Resource = f.move
	var out := clampf((t - float(move.startup) + 1.0) / 2.0, 0.0, 1.0)
	return Vector2(lerpf(HEAD.x, box_front(move, LEAD_SHARE), out), HEAD.y) * vfx.body_scale()

func emit(f: RefCounted, actor: Node2D, tick: int) -> void:
	var move: Resource = f.move
	var awake: bool = actor.form_active()
	emit_activation(f, tick, awake, CENTRE)
	mark_origin(f, tick, move.startup - 1)
	if tick < move.startup or tick >= move.startup + move.active:
		return
	var seed: int = f.attack_instance * 523 + f.slot * 7919 + tick * 19
	if tick % 2 == 0 and f.grounded:
		vfx.dust_burst(vfx.world(f, Vector2(-8, 0)), 2, vfx.world_dir(f, Vector2(-0.8, 0.0)), seed, 0.8)
	if tick % 3 == 1:
		vfx.glint_burst(vfx.world(f, HEAD + Vector2(10, 0)), 2, vfx.world_dir(f, Vector2(-0.6, -0.4)), 40.0, 120.0, seed + 2, awake)

func contact(event: Dictionary, move: Resource, attacker: RefCounted, awakened: bool) -> void:
	vfx.strike(event, attacker, 1.0, awakened)
	if event.type != "hit":
		return
	var seed: int = attacker.attack_instance * 61 + int(event.get("segment", 0)) * 7
	var big := heavy(move)
	vfx.bursts.append({"kind": "impact", "at": event.position, "age": 0.0, "life": 0.2, "size": 22.0 if big else 18.0, "facing": float(attacker.facing), "seed": seed,
		"awake": awakened})
	if int(event.get("segment", 0)) < move.hit_count() - 1:
		return
	var floor_at := Vector2(float(event.position.x), Arena.FLOOR_Y)
	vfx.bursts.append({"kind": "wall", "technique": self, "at": floor_at, "age": 0.0, "life": WALL, "size": 26.0 if big else 22.0, "facing": float(attacker.facing),
		"seed": seed + 1, "awake": awakened})
	vfx.debris_burst(floor_at + Vector2(0.0, -4.0), 8 if big else 6, Vector2(float(attacker.facing) * 0.4, -0.2), seed + 2, 1.1)
	vfx.dust_burst(floor_at, 7, Vector2(float(attacker.facing) * 0.3, 0.0), seed + 3, 1.2)

func draw(canvas: Node2D, layer: int, f: RefCounted, actor: Node2D) -> void:
	var move: Resource = f.move
	var awake: bool = actor.form_active()
	var t := clock(f)
	var gather := activation_strength(t)
	if gather > 0.0:
		vfx.activation(canvas, layer, f, actor, gather, awake, CENTRE)
	var since := t - float(move.startup)
	if since < -1.0:
		return
	var end := float(move.active)
	var out := clampf((since + 1.0) / 2.0, 0.0, 1.0)
	var fade := 1.0 - smoothstep(end, end + CLEAR, since)
	if fade <= 0.0:
		return
	var big := heavy(move)
	var origin := origin_local(f, 0.0)
	vfx.speed_lines(canvas, layer, Vector2(minf(origin.x, BACK - 40.0), -22.0), Vector2(BACK, -22.0), 14.0, fade * out, f.attack_instance, awake)
	var tip: Vector2 = head(f, t) / vfx.body_scale()
	var shine := out * (1.0 - smoothstep(end - 2.0, end + 4.0, since))
	if layer == Kit.FRONT or layer == Kit.LIGHT:
		# A cone of air pushed ahead of his head.
		var cone := PackedVector2Array([HEAD + Vector2(-6, 0), HEAD.lerp(tip, 0.5), tip])
		var widths := PackedFloat32Array([16.0 if big else 13.0, 9.0, 0.0])
		var tone := Kit.WHITE if layer == Kit.FRONT else Kit.tone(awake)
		var alpha := (0.55 if layer == Kit.FRONT else 0.3) * shine
		Ribbon.draw(canvas, cone, widths, PackedColorArray([Color(tone, 0.0), Color(tone, alpha), Color(tone, alpha)]), vfx.band)
	for n in range(3):
		var bow := Paths.Arc.new(HEAD + Vector2(4.0 + n * 9.0, 0.0), -1.3, 1.3, 13.0 + n * 6.0, 13.0 + n * 6.0, 5.0 - n)
		vfx.crescent(canvas, layer, bow, clampf((since + 1.0 - n * 0.7) / 2.0, 0.0, 1.0), clampf((since - end + 3.0 - n) / 6.0, 0.0, 1.0), 0.85 * fade, awake)

func draw_burst(canvas: Node2D, layer: int, burst: Dictionary, k: float) -> void:
	if burst.kind != "wall":
		return
	var rise := 1.0 - pow(1.0 - clampf(k / 0.16, 0.0, 1.0), 3.0)
	var sink := 1.0 - smoothstep(0.55, 1.0, k)
	vfx.rubble(canvas, layer, Vector2.ZERO, float(burst.size), rise * sink, int(burst.seed), 9, 1.0)

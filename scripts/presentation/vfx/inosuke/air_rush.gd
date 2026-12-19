extends "res://scripts/presentation/vfx/inosuke/technique.gd"
## 猪突猛进·空 (j.214B/D): a pale start-up light as he stops in the air, then he
## rams down and forward head first. A white cone of air runs ahead of his head (past
## the front of the hit box), white pressure arcs bow round it and white speed streaks
## run back along the slant.

const CENTRE := Vector2(0, -38)
## The front of his head and his back on the charge (air_rush frames 3-5).
const HEAD := Vector2(28, -42)
const BACK := Vector2(-14, -40)
const LEAD_SHARE := 1.02
const CLEAR := 8.0

## Unit direction of the charge (its strongest air velocity) in fighter-local units.
func heading(move: Resource) -> Vector2:
	var best := Vector2(0.86, 0.5)
	var fastest := 0.0
	for v: Vector2 in move.air_velocities:
		if v.length() > fastest:
			fastest = v.length()
			best = v.normalized()
	return best

## The cone's tip at move time `t`, fighter-local times the drawing scale.
func head(f: RefCounted, t: float) -> Vector2:
	var move: Resource = f.move
	var out := clampf((t - float(move.startup) + 1.0) / 2.0, 0.0, 1.0)
	var aim := heading(move)
	var reach: float = maxf(box_front(move, LEAD_SHARE) - HEAD.x, 0.0) / maxf(aim.x, 0.3)
	return (HEAD + aim * reach * out) * vfx.body_scale()

func emit(f: RefCounted, actor: Node2D, tick: int) -> void:
	var move: Resource = f.move
	var awake: bool = actor.form_active()
	emit_activation(f, tick, awake, CENTRE)
	mark_origin(f, tick, move.startup - 1)
	if tick >= move.startup and tick < move.startup + move.active and tick % 2 == 0:
		var seed: int = f.attack_instance * 607 + f.slot * 7919 + tick * 23
		vfx.glint_burst(vfx.world(f, HEAD), 2, vfx.world_dir(f, -heading(move)), 40.0, 120.0, seed + 1, awake)

func contact(event: Dictionary, move: Resource, attacker: RefCounted, awakened: bool) -> void:
	vfx.strike(event, attacker, 1.0, awakened)
	if event.type == "hit":
		vfx.bursts.append({"kind": "impact", "at": event.position, "age": 0.0, "life": 0.18, "size": 20.0 if heavy(move) else 17.0, "facing": float(attacker.facing),
			"seed": attacker.attack_instance * 29 + 5, "awake": awakened})

func draw(canvas: Node2D, layer: int, f: RefCounted, actor: Node2D) -> void:
	var move: Resource = f.move
	var awake: bool = actor.form_active()
	var t := clock(f)
	var gather := activation_strength(t)
	if gather > 0.0:
		vfx.activation(canvas, layer, f, actor, gather * 0.85, awake, CENTRE)
	var since := t - float(move.startup)
	if since < -1.0:
		return
	var end := float(move.active)
	var out := clampf((since + 1.0) / 2.0, 0.0, 1.0)
	var fade := 1.0 - smoothstep(end, end + CLEAR, since)
	if fade <= 0.0:
		return
	var aim := heading(move)
	var from: Vector2 = origin_local(f, BACK.y)
	from.x += BACK.x
	vfx.speed_lines(canvas, layer, from, BACK, 12.0, fade * out, f.attack_instance, awake)
	var tip: Vector2 = head(f, t) / vfx.body_scale()
	var shine := out * (1.0 - smoothstep(end - 2.0, end + 3.0, since))
	if layer == Kit.FRONT or layer == Kit.LIGHT:
		var cone := PackedVector2Array([HEAD - aim * 6.0, HEAD.lerp(tip, 0.5), tip])
		var tone := Kit.WHITE if layer == Kit.FRONT else Kit.tone(awake)
		var alpha := (0.55 if layer == Kit.FRONT else 0.3) * shine
		Ribbon.draw(canvas, cone, PackedFloat32Array([14.0, 8.0, 0.0]), PackedColorArray([Color(tone, 0.0), Color(tone, alpha), Color(tone, alpha)]), vfx.band)
	for n in range(2):
		var bow := Paths.Arc.new(HEAD + aim * (4.0 + n * 9.0), aim.angle() - 1.3, aim.angle() + 1.3, 12.0 + n * 6.0, 12.0 + n * 6.0, 5.0 - n)
		vfx.crescent(canvas, layer, bow, clampf((since + 1.0 - n * 0.7) / 2.0, 0.0, 1.0), clampf((since - end + 3.0 - n) / 6.0, 0.0, 1.0), 0.85 * fade, awake)

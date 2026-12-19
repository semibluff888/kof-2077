extends "res://scripts/presentation/vfx/yor/technique.gd"
## 荆棘·飞刺 (236A/C) and 荆棘·飞刺·坠 (j.236A/C): gold light gathers at her hand and flashes as
## she lets the stiletto fly; it flies as itself (stiletto.png, the drawn design) with a thin
## gold trail streaming off its pommel and sparks shed behind it. The C versions throw two
## (one projectile in combat, drawn as two side by side). A hit flashes a star with petals,
## a guard knocks it aside in sparks; the air version that reaches the floor sticks in it
## with a puff of dust and fades; one spent at the end of its range glints out.

## Her throwing hand on the release drawings (stiletto_throw frames 3-4, air_throw frames
## 2-3), fighter-local. Combat spawns the stiletto at (27, -32): the drawn one leaves the
## hand and settles onto that line over SETTLE frames.
const RELEASE := Vector2(26, -49)
const AIR_RELEASE := Vector2(26, -40)
const SPAWN := Vector2(27, -32)
const SETTLE := 5.0
## The stiletto's drawn length, the trail's longest reach behind its pommel and its width.
const LENGTH := 30.0
const TRAIL := 64.0
const TRAIL_THICK := 6.0
## The second stiletto of a C throw: offset across the flight and back along it.
const PAIR := Vector2(-7.0, 4.0)
## Seconds a stiletto stuck in the floor stays.
const STUCK := 0.5

func release(move: Resource) -> Vector2:
	return AIR_RELEASE if move.stance == "air" else RELEASE

## Whether the throw is drawn as two stilettos.
static func pair(move: Resource) -> bool:
	return heavy(move)

func emit(f: RefCounted, actor: Node2D, tick: int) -> void:
	var move: Resource = f.move
	var awake: bool = actor.form_active()
	emit_activation(f, tick, awake)
	if tick != move.startup:
		return
	var seed: int = f.attack_instance * 193 + f.slot * 7919
	var at: Vector2 = vfx.world(f, release(move))
	vfx.glint_burst(at, 8, vfx.world_dir(f, Vector2(1.0, 0.0)), 50.0, 150.0, seed, awake)
	vfx.spark_burst(at, 5, vfx.world_dir(f, Vector2(1.0, -0.2)), 60.0, 160.0, seed + 1, awake)
	vfx.bursts.append({"kind": "star", "at": at, "age": 0.0, "life": 0.12, "size": 16.0, "facing": float(f.facing), "seed": seed + 2, "awake": awake})

func draw(canvas: Node2D, layer: int, f: RefCounted, actor: Node2D) -> void:
	var move: Resource = f.move
	var awake: bool = actor.form_active()
	var t := clock(f)
	var light := activation_strength(t)
	if light > 0.0:
		vfx.activation(canvas, layer, f, actor, light * 0.8, awake)
	# Gold gathering at the throwing hand just before she lets go.
	var gather := smoothstep(float(move.startup) - 4.0, float(move.startup), t) * (1.0 - smoothstep(float(move.startup), float(move.startup) + 2.0, t))
	if gather > 0.01 and layer == Kit.LIGHT and vfx.glow != null:
		var hand := release(move)
		canvas.draw_texture_rect(vfx.glow, Rect2(hand - Vector2.ONE * 10.0, Vector2.ONE * 20.0), false, Color(Kit.HOT, 0.7 * gather))

func contact(event: Dictionary, move: Resource, attacker: RefCounted, awakened: bool) -> void:
	vfx.strike(event, attacker, 1.1 if pair(move) else 0.95, awakened)

## Where the drawn stiletto sits against the projectile's own position (shot-local): from the
## hand at release onto the projectile's line.
func settle(move: Resource, age: float) -> Vector2:
	return (release(move) - SPAWN) * (1.0 - smoothstep(0.0, SETTLE, age))

func emit_shot(shot: Dictionary, awakened: bool) -> void:
	var move: Resource = vfx.combat.moves[shot.move]
	var seed: int = int(shot.instance) * 97 + int(shot.life) * 13
	var back := -Vector2(float(shot.vx), float(shot.vy)).normalized()
	var at := Vector2(float(shot.x), float(shot.y)) + back * LENGTH * 0.5
	vfx.sparks.spawn(at, back * lerpf(30.0, 90.0, vfx.rand(seed, 0)) + Vector2(0.0, lerpf(-20.0, 20.0, vfx.rand(seed, 1))), lerpf(0.1, 0.2, vfx.rand(seed, 2)),
		lerpf(1.2, 2.0, vfx.rand(seed, 3)), 0, Kit.tone(awakened).lerp(Kit.HOT, 0.4), 0.0, 3.0, 0.0, 0.0, 0.5, 2.0)
	if int(shot.life) % 3 == 0:
		vfx.glint_burst(at, 1, back, 10.0, 30.0, seed + 5, awakened)
	if pair(move) and int(shot.life) % 2 == 0:
		vfx.sparks.spawn(at + Vector2(back.x * PAIR.x, PAIR.y), back * 50.0, 0.14, 1.4, 0, Kit.tone(awakened), 0.0, 3.0, 0.0, 0.0, 0.5, 2.0)

func draw_shot(canvas: Node2D, layer: int, shot: Dictionary, awakened: bool) -> void:
	var move: Resource = vfx.combat.moves[shot.move]
	var age: float = float(move.projectile_lifetime - int(shot.life)) + vfx.frac
	var heading := Vector2(absf(float(shot.vx)), float(shot.get("vy", 0.0))).normalized()
	var at := settle(move, age)
	var speed: float = Vector2(float(shot.vx), float(shot.get("vy", 0.0))).length() / vfx.body_scale()
	var hand: Vector2 = release(move) - SPAWN - heading * speed * age
	var lanes: Array = [Vector2.ZERO]
	if pair(move):
		lanes.append(heading * PAIR.x + heading.orthogonal() * -PAIR.y)
	for lane: Vector2 in lanes:
		var centre: Vector2 = at + lane
		var pommel: Vector2 = centre - heading * LENGTH * 0.5
		var reach := minf(TRAIL, maxf((pommel - hand).dot(heading), 0.0))
		if reach > 3.0:
			vfx.needle(canvas, layer, pommel - heading * reach, pommel + heading * 3.0, TRAIL_THICK, 0.85, awakened, int(shot.instance))
		match layer:
			Kit.GLOW:
				if vfx.glow != null:
					canvas.draw_texture_rect(vfx.glow, Rect2(centre - Vector2.ONE * 18.0, Vector2.ONE * 36.0), false, Color(Kit.tone(awakened), 0.35))
			Kit.FRONT:
				vfx.stiletto(canvas, centre, heading.angle(), LENGTH, 1.0)
			Kit.LIGHT:
				if vfx.glow != null:
					var tip: Vector2 = centre + heading * LENGTH * 0.5
					canvas.draw_texture_rect(vfx.glow, Rect2(tip - Vector2.ONE * 5.0, Vector2.ONE * 10.0), false, Color(Kit.HOT, 0.8))

func shot_ended(shot: Dictionary, awakened: bool) -> void:
	var at := Vector2(float(shot.x), float(shot.y))
	var seed: int = int(shot.instance) * 211 + 17
	var facing := 1.0 if float(shot.vx) >= 0.0 else -1.0
	var move: Resource = vfx.combat.moves[shot.move]
	if float(shot.vy) > 0.0 and at.y >= Arena.FLOOR_Y - 14.0:
		# The air stiletto meets the floor: it sticks in, dust puffs out and it fades.
		var floor_at := Vector2(at.x, Arena.FLOOR_Y)
		var heading := Vector2(absf(float(shot.vx)), float(shot.vy)).normalized()
		vfx.bursts.append({"kind": "stuck", "technique": self, "at": floor_at, "age": 0.0, "life": STUCK, "facing": facing, "seed": seed, "awake": awakened,
			"angle": heading.angle(), "pair": pair(move)})
		vfx.dust_burst(floor_at, 4, Vector2(facing * 0.3, 0.0), seed + 1, 0.8)
		vfx.spark_burst(floor_at + Vector2(0.0, -4.0), 6, Vector2(0.0, -0.8), 60.0, 150.0, seed + 2, awakened)
	else:
		# Spent at the end of its range (or knocked out of the air by a clash): it glints out.
		vfx.glint_burst(at, 6, Vector2.ZERO, 30.0, 90.0, seed, awakened)
		vfx.bursts.append({"kind": "star", "at": at, "age": 0.0, "life": 0.1, "size": 10.0, "facing": facing, "seed": seed + 1, "awake": awakened, "pale": true})

func draw_burst(canvas: Node2D, layer: int, burst: Dictionary, k: float) -> void:
	if burst.kind != "stuck" or layer != Kit.FRONT:
		return
	# Its point driven a little into the floor along its flight, the rest standing out of it,
	# fading out.
	var heading := Vector2.from_angle(float(burst.angle))
	var alpha := 1.0 - smoothstep(0.5, 1.0, k)
	var centre := -heading * (LENGTH * 0.5 - 4.0)
	vfx.stiletto(canvas, centre, float(burst.angle), LENGTH, alpha)
	if bool(burst.pair):
		vfx.stiletto(canvas, centre + Vector2(PAIR.x, 0.0), float(burst.angle), LENGTH, alpha)

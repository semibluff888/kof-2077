extends "res://scripts/presentation/vfx/lucy/technique.gd"
## 单分子线·远袭 (236A/C) and 单分子线·坠袭 (j.236A/C): light gathers at her fingertips and the
## wire's head flies (the engine's projectile; the default blue projectile is not drawn): a
## white-hot point with a short iridescent tail. The wire runs from her fingertips to it the
## whole flight: a bend runs out along it as it leaves, then it goes taut, beads of light
## running down it. A hit snaps it taut and it is reeled in; spent at the end of its range it
## goes slack and is reeled in; the air version that reaches the floor bites into it in a spray
## of sparks first. The wire is drawn from `draw_lingering`, so it stays
## joined to her hand after the move itself has ended (the air version's head can outlive it);
## a blow that interrupts her cuts it.

## Her fingertips on the release drawings (wire_lance 3, air_lance 2), fighter-local. Combat
## spawns the head at (27, -32): the drawn head leaves the fingertips and settles onto that
## line over SETTLE frames.
const RELEASE := Vector2(22, -56)
const AIR_RELEASE := Vector2(19, -40)
const SPAWN := Vector2(27, -32)
const SETTLE := 5.0
## The head's tail and how long (s) the wire takes to be reeled in once the head is gone.
const TAIL := 16.0
const REEL := 0.24
## How long (s) a wire whose head struck stays taut before it is reeled in.
const TAUT := 0.08
## Frames between the beads of light running down the taut wire.
const BEAD := 8.0

## Wires being reeled in, by slot: {"instance", "at" (world), "born" (vfx.time), "struck"}.
var _ends: Dictionary = {}

func reset() -> void:
	super()
	_ends.clear()

## Wires that have been reeled in all the way are dropped (state never changes while drawing).
func linger(_fighters: Array, _actors: Array) -> void:
	for slot in _ends.keys():
		var held: Dictionary = _ends[slot]
		if vfx.time - float(held.born) >= REEL + TAUT:
			_ends.erase(slot)

func release(move: Resource) -> Vector2:
	return AIR_RELEASE if move.stance == "air" else RELEASE

func emit(f: RefCounted, actor: Node2D, tick: int) -> void:
	var move: Resource = f.move
	var awake: bool = actor.form_active()
	emit_activation(f, tick, awake)
	if tick != move.startup:
		return
	var seed: int = f.attack_instance * 193 + f.slot * 7919
	var at: Vector2 = vfx.world(f, fingers(f, actor, release(move), tick))
	vfx.mote_burst(at, 6, vfx.world_dir(f, Vector2(1.0, 0.0)), 50.0, 150.0, seed, awake)
	vfx.spark_burst(at, 5, vfx.world_dir(f, Vector2(1.0, -0.2)), 60.0, 160.0, seed + 1, awake)
	vfx.bursts.append({"kind": "zap", "at": at, "age": 0.0, "life": 0.1, "size": 14.0, "facing": float(f.facing), "seed": seed + 2, "awake": awake, "pale": true})

func draw(canvas: Node2D, layer: int, f: RefCounted, actor: Node2D) -> void:
	var move: Resource = f.move
	var awake: bool = actor.form_active()
	var t := clock(f)
	var light := activation_strength(t)
	if light > 0.0:
		vfx.activation(canvas, layer, f, actor, light * 0.8, awake)
	# Light gathering at her fingertips just before the head leaves them.
	var gather := smoothstep(float(move.startup) - 4.0, float(move.startup), t) * (1.0 - smoothstep(float(move.startup), float(move.startup) + 2.0, t))
	if gather > 0.01 and layer == Kit.LIGHT and vfx.glow != null:
		var tip := fingers(f, actor, release(move))
		canvas.draw_texture_rect(vfx.glow, Rect2(tip - Vector2.ONE * 8.0, Vector2.ONE * 16.0), false, Color(Kit.iris(awake, 0.3), 0.7 * gather))

func contact(event: Dictionary, move: Resource, attacker: RefCounted, awakened: bool) -> void:
	vfx.strike(event, attacker, 1.1 if heavy(move) else 0.95, awakened)

## Where the drawn head sits against the projectile's own position (shot-local): from her
## fingertips at release onto the projectile's line.
func settle(move: Resource, age: float) -> Vector2:
	return (release(move) - SPAWN) * (1.0 - smoothstep(0.0, SETTLE, age))

## The drawn head of `shot` in the world (sub-tick when interpolating).
func head_world(shot: Dictionary) -> Vector2:
	var move: Resource = vfx.combat.moves[shot.move]
	var age: float = float(move.projectile_lifetime - int(shot.life)) + vfx.frac
	var offset := settle(move, age)
	var scale: float = vfx.body_scale()
	return Vector2(float(shot.x) + float(shot.vx) * vfx.frac + offset.x * float(shot.facing) * scale,
		float(shot.y) + float(shot.get("vy", 0.0)) * vfx.frac + offset.y * scale)

func emit_shot(shot: Dictionary, awakened: bool) -> void:
	var seed: int = int(shot.instance) * 97 + int(shot.life) * 13
	var back := -Vector2(float(shot.vx), float(shot.vy)).normalized()
	var at := Vector2(float(shot.x), float(shot.y))
	vfx.sparks.spawn(at + back * 4.0, back * lerpf(30.0, 90.0, vfx.rand(seed, 0)) + Vector2(0.0, lerpf(-20.0, 20.0, vfx.rand(seed, 1))), lerpf(0.1, 0.18, vfx.rand(seed, 2)),
		lerpf(1.0, 1.8, vfx.rand(seed, 3)), 0, Kit.iris(awakened, 0.8), 0.0, 3.0, 0.0, 0.0, 0.5, 2.0)
	if int(shot.life) % 3 == 0:
		vfx.mote_burst(at, 1, back, 10.0, 30.0, seed + 5, awakened)

func draw_shot(canvas: Node2D, layer: int, shot: Dictionary, awakened: bool) -> void:
	var move: Resource = vfx.combat.moves[shot.move]
	var age: float = float(move.projectile_lifetime - int(shot.life)) + vfx.frac
	var heading := Vector2(absf(float(shot.vx)), float(shot.get("vy", 0.0))).normalized()
	var at := settle(move, age)
	# A short iridescent tail behind the head (the wire itself is drawn from her hand).
	var points := PackedVector2Array()
	var widths := PackedFloat32Array()
	var tint := PackedColorArray()
	for n in range(10):
		var s := float(n) / 9.0
		points.append(at - heading * TAIL * (1.0 - s))
		widths.append(2.8 * vfx.taper(s))
		tint.append(Color(1, 1, 1, smoothstep(0.0, 0.5, s)))
	vfx.stroke(canvas, layer, points, widths, tint, awakened, int(shot.instance), "wire")
	match layer:
		Kit.GLOW:
			if vfx.glow != null:
				canvas.draw_texture_rect(vfx.glow, Rect2(at - Vector2.ONE * 12.0, Vector2.ONE * 24.0), false, Color(Kit.tone(awakened), 0.4))
		Kit.LIGHT:
			if vfx.glow != null:
				canvas.draw_texture_rect(vfx.glow, Rect2(at - Vector2.ONE * 3.5, Vector2.ONE * 7.0), false, Color(Kit.WHITE, 0.95))

func shot_ended(shot: Dictionary, awakened: bool, struck: bool) -> void:
	var at := Vector2(float(shot.x), float(shot.y))
	_ends[int(shot.owner)] = {"instance": int(shot.instance), "at": at, "born": vfx.time, "struck": struck}
	if struck:
		return
	var seed: int = int(shot.instance) * 211 + 17
	var facing := 1.0 if float(shot.vx) >= 0.0 else -1.0
	if float(shot.vy) > 0.0 and at.y >= Arena.FLOOR_Y - 14.0:
		# The air head meets the floor: it bites in with a spray of sparks and a little dust.
		var floor_at := Vector2(at.x, Arena.FLOOR_Y)
		_ends[int(shot.owner)].at = floor_at + Vector2(0.0, -1.0)
		vfx.spark_burst(floor_at + Vector2(0.0, -2.0), 9, Vector2(0.0, -0.9), 60.0, 160.0, seed, awakened)
		vfx.dust_burst(floor_at, 3, Vector2(facing * 0.3, 0.0), seed + 1, 0.6)
	else:
		# Spent at the end of its range (or knocked out of the air by a clash): it flickers out.
		vfx.mote_burst(at, 6, Vector2.ZERO, 30.0, 90.0, seed, awakened)
		vfx.bursts.append({"kind": "zap", "at": at, "age": 0.0, "life": 0.1, "size": 10.0, "facing": facing, "seed": seed + 1, "awake": awakened, "pale": true})

## The wire from her fingertips to the head in flight, and the wires being reeled in.
func draw_lingering(canvas: Node2D, layer: int) -> void:
	if not layer in [Kit.GLOW, Kit.FRONT, Kit.LIGHT]:
		return
	for f in vfx.combat.fighters:
		if str(f.character) != "lucy" or f.slot >= vfx.actors.size() or vfx.actors[f.slot] == null:
			continue
		if f.state in ["hit", "knockdown", "thrown"] or not f.throw_role.is_empty():
			continue
		var actor: Node2D = vfx.actors[f.slot]
		var awake: bool = actor.form_active()
		vfx.focus = f.slot
		vfx.set_base(canvas, vfx.frame_transform(f.x, f.y, f.facing))
		var pose: PackedVector2Array = vfx.hand(actor, actor.clip, actor.frame_index)
		var from: Vector2 = pose[1] if pose.size() == 2 else RELEASE
		for p: Dictionary in vfx.combat.projectiles:
			if int(p.owner) != f.slot or not vfx.handles(vfx.combat.moves.get(str(p.move))):
				continue
			var move: Resource = vfx.combat.moves[str(p.move)]
			var age: float = float(move.projectile_lifetime - int(p.life)) + vfx.frac
			var tip := local_of(f, head_world(p))
			var length := from.distance_to(tip)
			var out := smoothstep(0.0, 8.0, age)
			var line := Wire.points(from, tip, 32, -length * 0.12 * (1.0 - out), lerpf(0.15, 0.9, out))
			vfx.wire(canvas, layer, line, 1.0, awake, int(p.instance), fposmod(age, BEAD) / BEAD if age > 4.0 else -1.0, 0.0)
		var held: Dictionary = _ends.get(f.slot, {})
		if not held.is_empty():
			var since: float = vfx.time - float(held.born)
			var hold := TAUT if bool(held.struck) else 0.0
			var k := clampf((since - hold) / REEL, 0.0, 1.0)
			if k < 1.0:
				var end := local_of(f, held.at)
				var tip := end.lerp(from, smoothstep(0.0, 1.0, k))
				var length := from.distance_to(tip)
				var slack := 0.0 if bool(held.struck) and since < hold else 1.0
				var line := Wire.points(from, tip, 28, 0.0, 0.5, length * 0.14 * sin(PI * k) * slack, 2.4 * sin(PI * k), 3.0, float(held.instance))
				vfx.wire(canvas, layer, line, 1.0 - smoothstep(0.6, 1.0, k), awake, int(held.instance), -1.0, 1.0 - k)
		vfx.focus = -1
	canvas.draw_set_transform_matrix(Transform2D.IDENTITY)

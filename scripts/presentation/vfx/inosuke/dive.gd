extends "res://scripts/presentation/vfx/inosuke/technique.gd"
## 壹之牙 穿透·落 (j.236A/C): a pale start-up light in the air, then he dives blades
## first. A jagged lance runs from where the dive began to a point ahead of his blade
## tips, white speed streaks trail off his back and glints stream off the blades. Where he
## lands the floor breaks: slabs of stone tip up, rock and dust fly, a white ring of air
## runs out along the floor and a crater stays. Only a real landing breaks the floor,
## once per dive.

const CENTRE := Vector2(4, -30)
## His blade tips while diving (pierce_dive frames 2-3) and his back, fighter-local.
const TIP := Vector2(40, -2)
const BACK := Vector2(-16, -40)
## How far ahead of the blade tips, along the dive, the lance's head runs.
const AHEAD := 14.0
const ERUPTION := 0.55
const CRATER := 1.4

var _landed: Dictionary = {}

func reset() -> void:
	super()
	_landed.clear()

## Unit direction of the dive in fighter-local units (forward, down).
func heading(move: Resource) -> Vector2:
	var index: int = move.air_velocities.size() - 1
	return move.air_velocities[index].normalized() if index >= 0 else Vector2(0.4, 0.9)

func emit(f: RefCounted, actor: Node2D, tick: int) -> void:
	var move: Resource = f.move
	var awake: bool = actor.form_active()
	emit_activation(f, tick, awake, CENTRE)
	mark_origin(f, tick, move.startup)
	if tick >= move.startup and tick % 2 == 0:
		var seed: int = f.attack_instance * 239 + f.slot * 7919 + tick * 61
		var aim := heading(move)
		vfx.glint_burst(vfx.world(f, TIP), 2, vfx.world_dir(f, -aim), 40.0, 120.0, seed, awake)

func contact(event: Dictionary, move: Resource, attacker: RefCounted, awakened: bool) -> void:
	vfx.strike(event, attacker, 1.1 if heavy(move) else 1.0, awakened)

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
	var out := clampf((since + 1.0) / 2.0, 0.0, 1.0)
	var aim := heading(move)
	var head: Vector2 = TIP + aim * AHEAD * out
	var from: Vector2 = origin_local(f, TIP.y)
	from.x += TIP.x
	if from.distance_to(head) < 30.0:
		from = head - aim * 30.0
	vfx.lance(canvas, layer, from, head, 16.0 if heavy(move) else 13.0, out, awake, f.attack_instance)
	var back_from: Vector2 = origin_local(f, BACK.y)
	back_from.x += BACK.x
	vfx.speed_lines(canvas, layer, back_from, BACK, 10.0, out * 0.85, f.attack_instance + 1, awake, 5)

## The landing: once per dive, when he lands out of it.
func linger(fighters: Array, actors: Array) -> void:
	for f in fighters:
		if f.move != null or not f.grounded or not str(f.landing_move) in ["inosuke_j236A", "inosuke_j236C"]:
			continue
		if int(_landed.get(f.slot, -1)) == f.attack_instance:
			continue
		_landed[f.slot] = f.attack_instance
		var awake: bool = f.slot < actors.size() and actors[f.slot] != null and actors[f.slot].form_active()
		var seed: int = f.attack_instance * 251 + 7
		vfx.focus = f.slot
		var at: Vector2 = vfx.world(f, Vector2(TIP.x * 0.6, 0.0))
		vfx.focus = -1
		var facing := float(f.facing)
		vfx.bursts.append({"kind": "eruption", "technique": self, "at": at, "age": 0.0, "life": ERUPTION, "size": 24.0, "facing": facing, "seed": seed, "awake": awake})
		vfx.bursts.append({"kind": "crater", "technique": self, "at": at, "age": 0.0, "life": CRATER, "size": 20.0, "facing": 1.0, "seed": seed + 1, "awake": awake})
		vfx.bursts.append({"kind": "ring", "at": at + Vector2(0.0, -1.0), "age": 0.0, "life": 0.3, "size": 34.0, "squash": 0.36, "facing": facing, "seed": seed + 2, "awake": awake})
		vfx.bursts.append({"kind": "impact", "at": at + Vector2(0.0, -8.0), "age": 0.0, "life": 0.16, "size": 16.0, "facing": facing, "seed": seed + 3, "awake": awake})
		vfx.debris_burst(at, 8, Vector2(0.0, -0.3), seed + 4, 1.2)
		vfx.dust_burst(at, 7, Vector2.ZERO, seed + 5, 1.2)
		vfx.glint_burst(at + Vector2(0.0, -6.0), 8, Vector2(0.0, -1.0), 60.0, 170.0, seed + 6, awake)

func draw_burst(canvas: Node2D, layer: int, burst: Dictionary, k: float) -> void:
	match burst.kind:
		"eruption":
			var rise := 1.0 - pow(1.0 - clampf(k / 0.14, 0.0, 1.0), 3.0)
			var sink := 1.0 - smoothstep(0.55, 1.0, k)
			vfx.rubble(canvas, layer, Vector2.ZERO, float(burst.size), rise * sink, int(burst.seed), 8)
		"crater":
			vfx.crater(canvas, layer, Vector2.ZERO, float(burst.size), float(burst.age), float(burst.life), int(burst.seed))

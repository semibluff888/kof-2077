extends "res://scripts/presentation/vfx/yor/technique.gd"
## 荆棘·蔷薇坠 (j.214B/D): she stops dead in the air and turns right round (rose_dive frames
## 0-2), a crimson ribbon winding once round her, then dives heel first. A crimson comet runs
## from where the dive began to a point ahead of her heel, past the front of the hit box, so
## it leads her body, with pressure rings round its head. Where she lands the floor breaks
## (the shared crater), dust and petals fly and a ring runs along the floor; only a real
## landing breaks the floor, once per dive.

## Her heel while diving (rose_dive frames 3-5: about (40, -31) to (41, -43)), fighter-local.
const FOOT := Vector2(40, -38)
## How far past the front of the hit box the comet's head runs.
const AHEAD := 6.0
const THICK := 10.0
## The turning ribbon round her waist (smaller than 回旋踢's).
const LOOP_CENTRE := Vector2(0, -42)
const LOOP_RADIUS := 22.0
const LOOP_SQUASH := 0.36
const LOOP_THICK := 5.5
const CRATER := 1.2
const LANDINGS := ["yor_j214B", "yor_j214D"]

var _landed: Dictionary = {}
## The dive each slot is still coming down from, by slot (its attack instance).
var _diving: Dictionary = {}

func reset() -> void:
	super()
	_landed.clear()
	_diving.clear()

## Unit direction of the dive in fighter-local units (forward, down).
func heading(move: Resource) -> Vector2:
	var index: int = mini(1, move.air_velocities.size() - 1)
	return move.air_velocities[index].normalized() if index >= 0 else Vector2(0.86, 0.5)

## The comet's head at move time `t`, fighter-local: from the heel out along the dive to
## AHEAD past the front of the hit box.
func head(f: RefCounted, t: float) -> Vector2:
	var move: Resource = f.move
	var out := clampf((t - float(move.startup) + 1.0) / 2.0, 0.0, 1.0)
	var aim := heading(move)
	var reach: float = (move.box.end.x / vfx.body_scale() + AHEAD - FOOT.x) / maxf(aim.x, 0.2)
	return FOOT + aim * reach * out

func emit(f: RefCounted, actor: Node2D, tick: int) -> void:
	var move: Resource = f.move
	var awake: bool = actor.form_active()
	emit_activation(f, tick, awake)
	mark_origin(f, tick, move.startup)
	if tick >= move.startup and tick < move.startup + move.active and tick % 2 == 0:
		var seed: int = f.attack_instance * 239 + f.slot * 7919 + tick * 61
		vfx.petal_burst(vfx.world(f, FOOT), 1, vfx.world_dir(f, -heading(move)), 60.0, seed, awake, 0.8)

func contact(event: Dictionary, move: Resource, attacker: RefCounted, awakened: bool) -> void:
	vfx.strike(event, attacker, 1.1 if heavy(move) else 1.0, awakened)

func draw(canvas: Node2D, layer: int, f: RefCounted, actor: Node2D) -> void:
	var move: Resource = f.move
	var awake: bool = actor.form_active()
	var t := clock(f)
	var start := float(move.startup)
	# The ribbon winding round her as she turns in the air.
	var wound := clampf(t / maxf(start - 1.0, 1.0), 0.0, 1.0)
	var unwound := cut_tail(t, start - 1.0, 0.0, 6.0)
	wind(canvas, layer, LOOP_CENTRE, LOOP_RADIUS, LOOP_SQUASH, LOOP_THICK, wound, unwound, awake, f.attack_instance)
	var since := t - start
	if since < -1.0:
		return
	var fade := 1.0 - smoothstep(float(move.active), float(move.active) + 6.0, since)
	if fade <= 0.0:
		return
	var tip := head(f, t)
	var aim := heading(move)
	var from: Vector2 = origin_local(f, FOOT.y)
	from.x += FOOT.x
	if from.distance_to(tip) < 40.0:
		from = tip - aim * 40.0
	_comet(canvas, layer, from, tip, THICK * (1.15 if heavy(move) else 1.0), fade * clampf((since + 1.0) / 2.0, 0.0, 1.0), awake, f.attack_instance)
	for n in range(2):
		var at: Vector2 = tip - aim * (6.0 + 12.0 * n)
		vfx.ring(canvas, layer, at, Vector2(5.0 + 3.0 * n, 13.0 + 5.0 * n), aim.angle(), fade * (0.8 - 0.3 * n), 1.6, awake)

## A crimson comet from `from` to its head `to` (fighter-local), the kick strip laid with its
## dark outer edge on top.
func _comet(canvas: Node2D, layer: int, from: Vector2, to: Vector2, thick: float, alpha: float, awake: bool, variant: int) -> void:
	if alpha <= 0.01:
		return
	var length := from.distance_to(to)
	var points := PackedVector2Array()
	var widths := PackedFloat32Array()
	var tint := PackedColorArray()
	for n in range(18):
		var s: float = vfx.comet_at(n, 18)
		points.append(from.lerp(to, s))
		widths.append(thick * vfx.comet(s, length, thick * 0.7))
		tint.append(Color(1, 1, 1, alpha * smoothstep(0.0, 0.3, s)))
	vfx.stroke(canvas, layer, points, widths, tint, awake, variant, "kick", true)

## The landing: once per dive, when she lands out of it. The dive's drop (about 68 units over
## its active and recovery frames) is a little short of a jump's height (about 72), so from
## the top of a jump it often ends just before she touches down: a dive that ended in the air
## still breaks the floor if she lands without starting anything else.
func linger(fighters: Array, actors: Array) -> void:
	for f in fighters:
		if f.move != null:
			if str(f.move.id) in LANDINGS:
				_diving[f.slot] = f.attack_instance
			else:
				_diving.erase(f.slot)
			continue
		if not f.grounded:
			continue
		var instance: int = f.attack_instance if str(f.landing_move) in LANDINGS else int(_diving.get(f.slot, -1))
		_diving.erase(f.slot)
		if instance < 0 or int(_landed.get(f.slot, -1)) == instance:
			continue
		_landed[f.slot] = instance
		var awake: bool = f.slot < actors.size() and actors[f.slot] != null and actors[f.slot].form_active()
		var seed: int = f.attack_instance * 251 + 7
		vfx.focus = f.slot
		var at: Vector2 = vfx.world(f, Vector2(FOOT.x * 0.6, 0.0))
		vfx.focus = -1
		var facing := float(f.facing)
		vfx.bursts.append({"kind": "crater", "technique": self, "at": at, "age": 0.0, "life": CRATER, "size": 17.0, "facing": 1.0, "seed": seed + 1, "awake": awake})
		vfx.bursts.append({"kind": "ring", "at": at + Vector2(0.0, -1.0), "age": 0.0, "life": 0.3, "size": 30.0, "squash": 0.36, "facing": facing, "seed": seed + 2, "awake": awake})
		vfx.bursts.append({"kind": "star", "at": at + Vector2(0.0, -6.0), "age": 0.0, "life": 0.14, "size": 22.0, "facing": facing, "seed": seed + 3, "awake": awake})
		vfx.debris_burst(at, 5, Vector2(0.0, -0.3), seed + 4, 1.0)
		vfx.dust_burst(at, 7, Vector2.ZERO, seed + 5, 1.1)
		vfx.petal_burst(at + Vector2(0.0, -6.0), 8, Vector2(0.0, -1.2), 130.0, seed + 6, awake)

func draw_burst(canvas: Node2D, layer: int, burst: Dictionary, k: float) -> void:
	if burst.kind == "crater":
		vfx.crater(canvas, layer, Vector2.ZERO, float(burst.size), float(burst.age), float(burst.life), int(burst.seed))

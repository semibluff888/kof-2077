extends "res://scripts/presentation/vfx/lucy/technique.gd"
## 光学迷彩·坠影 (j.214B/D): in the air she flickers out of sight for a moment (camo.gdshader
## while CamoCloak.strength says so), reappears in a flash of shards just before the dive and
## comes down foot first: an iridescent comet runs from where the dive began to a point ahead
## of her foot, past the front of the hit box, so it leads her body, with thin rings round its
## head. Where she lands, a pale flash, sparks and dust (no crater: she is light, and no hex
## ring: that is the awakening's), once per dive, also when the dive ended in the air just before she touched down.

## Her foot while diving (camo_dive drawings 3-5: about (20, -9)), fighter-local.
const FOOT := Vector2(20, -10)
const AHEAD := 6.0
const THICK := 6.5
const FLASH := 5.0
const LANDINGS := ["lucy_j214B", "lucy_j214D"]

var _landed: Dictionary = {}
var _diving: Dictionary = {}
var _reveals: Dictionary = {}

func reset() -> void:
	super()
	_landed.clear()
	_diving.clear()
	_reveals.clear()

## Unit direction of the dive in fighter-local units (forward, down).
func heading(move: Resource) -> Vector2:
	var index: int = mini(1, move.air_velocities.size() - 1)
	return move.air_velocities[index].normalized() if index >= 0 else Vector2(0.86, 0.5)

## The comet's head at move time `t`: from the foot out along the dive to AHEAD past the front of
## the hit box.
func head(f: RefCounted, t: float) -> Vector2:
	var move: Resource = f.move
	var out := clampf((t - float(move.startup) + 1.0) / 2.0, 0.0, 1.0)
	var aim := heading(move)
	var reach: float = (move.box.end.x / vfx.body_scale() + AHEAD - FOOT.x) / maxf(aim.x, 0.2)
	# Never into the floor: a dive from low runs out along it instead.
	var floor_y: float = (vfx.combat.FLOOR_Y - f.y) / vfx.body_scale() - 1.0
	if aim.y > 0.01 and FOOT.y + aim.y * reach > floor_y:
		reach = maxf((floor_y - FOOT.y) / aim.y, 0.0)
	return FOOT + aim * reach * out

func emit(f: RefCounted, actor: Node2D, tick: int) -> void:
	var move: Resource = f.move
	var awake: bool = actor.form_active()
	var seed: int = f.attack_instance * 239 + f.slot * 7919 + tick * 61
	if tick == 0:
		vfx.mote_burst(vfx.world(f, Vector2(0.0, -40.0)), 8, Vector2(0.0, -0.3), 40.0, 110.0, seed, awake)
	mark_origin(f, tick, move.startup)
	var now := CamoCloak.strength(move, float(tick))
	var before := CamoCloak.strength(move, float(tick - 1)) if tick > 0 else 0.0
	if before > 0.4 and now < before - 0.2 and int(_reveals.get(f.slot, {}).get("instance", -1)) != f.attack_instance:
		_reveals[f.slot] = {"instance": f.attack_instance, "tick": tick}
		vfx.shard_burst(vfx.world(f, Vector2(0.0, -40.0)), 7, Vector2(0.0, 0.2), 70.0, seed + 1, awake, 0.9)
	if tick >= move.startup and tick < move.startup + move.active and tick % 2 == 0:
		vfx.spark_burst(vfx.world(f, FOOT), 2, vfx.world_dir(f, -heading(move)), 50.0, 120.0, seed + 2, awake)

func contact(event: Dictionary, move: Resource, attacker: RefCounted, awakened: bool) -> void:
	vfx.strike(event, attacker, 1.1 if heavy(move) else 1.0, awakened)

func draw(canvas: Node2D, layer: int, f: RefCounted, actor: Node2D) -> void:
	var move: Resource = f.move
	var awake: bool = actor.form_active()
	var t := clock(f)
	var held: Dictionary = _reveals.get(f.slot, {})
	if int(held.get("instance", -1)) == f.attack_instance and layer == Kit.LIGHT:
		var since := t - float(held.tick)
		if since >= 0.0 and since < FLASH:
			vfx.body_flash(canvas, f, actor, Color(Kit.WHITE.lerp(Kit.accent(awake), since / FLASH), 0.5 * (1.0 - since / FLASH)))
	var since_start := t - float(move.startup)
	if since_start < -1.0:
		return
	var fade := 1.0 - smoothstep(float(move.active), float(move.active) + 6.0, since_start)
	if fade <= 0.0:
		return
	var tip := head(f, t)
	var aim := heading(move)
	var from: Vector2 = origin_local(f, FOOT.y)
	from.x += FOOT.x
	if from.distance_to(tip) < 36.0:
		from = tip - aim * 36.0
	_comet(canvas, layer, from, tip, THICK * (1.15 if heavy(move) else 1.0), fade * clampf((since_start + 1.0) / 2.0, 0.0, 1.0), awake, f.attack_instance)
	for n in range(2):
		var at: Vector2 = tip - aim * (6.0 + 12.0 * n)
		vfx.ring(canvas, layer, at, Vector2(4.0 + 3.0 * n, 11.0 + 5.0 * n), aim.angle(), fade * (0.7 - 0.25 * n), 1.3, awake)

## An iridescent comet from `from` to its head `to` (fighter-local).
func _comet(canvas: Node2D, layer: int, from: Vector2, to: Vector2, thick: float, alpha: float, awake: bool, variant: int) -> void:
	if alpha <= 0.01:
		return
	var points := PackedVector2Array()
	var widths := PackedFloat32Array()
	var tint := PackedColorArray()
	for n in range(18):
		var s := float(n) / 17.0
		s = 1.0 - pow(1.0 - s, 1.8)
		points.append(from.lerp(to, s))
		widths.append(thick * pow(s, 0.7) * clampf((1.0 - s) / 0.12, 0.0, 1.0))
		tint.append(Color(1, 1, 1, alpha * smoothstep(0.0, 0.3, s)))
	vfx.stroke(canvas, layer, points, widths, tint, awake, variant, "wire")

## The landing: once per dive, when she lands out of it (also when the dive ended in the air
## just before she touched down without starting anything else).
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
		vfx.bursts.append({"kind": "zap", "at": at + Vector2(0.0, -6.0), "age": 0.0, "life": 0.12, "size": 18.0, "facing": float(f.facing), "seed": seed + 3,
			"awake": awake, "pale": true})
		vfx.dust_burst(at, 7, Vector2.ZERO, seed + 5, 1.0)
		vfx.spark_burst(at + Vector2(0.0, -3.0), 8, Vector2(0.0, -0.9), 50.0, 140.0, seed + 6, awake)

## Dives landed so far (tests): slot -> attack instance.
func landed() -> Dictionary:
	return _landed

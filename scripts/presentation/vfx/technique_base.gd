extends RefCounted
## What every character's rebuilt techniques share. A character's own base class
## (vfx/<id>/technique.gd) extends this with its Kit and whatever differs for that
## character; its per-move scripts extend that. The owning <Id>Vfx calls the hooks
## (emit, draw, contact, linger...); shapes are drawn from the move clock, particles are
## emitted once per combat tick.
## Centrelines of strokes (Sweep, Arc...).
const Paths = preload("res://scripts/presentation/vfx/tanjiro/paths.gd")
const Ribbon = preload("res://scripts/presentation/vfx/vfx_ribbon.gd")
const Arena = preload("res://scripts/arena_rules.gd")

## The owning <Id>Vfx: pools, textures, drawing helpers.
var vfx: Node2D
## World point where a dash began, by slot: {"instance", "x", "y", "facing"}.
var _origins: Dictionary = {}
## Where a shape stays once the move's active frames end, by slot.
var _anchors: Dictionary = {}

## Particles for combat tick `tick` of the fighter's move.
func emit(_f: RefCounted, _actor: Node2D, _tick: int) -> void:
	pass

## Shapes for one layer, with the canvas already in fighter-local units.
func draw(_canvas: Node2D, _layer: int, _f: RefCounted, _actor: Node2D) -> void:
	pass

## A hit or block event from this move.
func contact(event: Dictionary, move: Resource, attacker: RefCounted, awakened: bool) -> void:
	var scale: float = 1.0 if move.kind in ["skill", "super", "max"] else (0.75 if move.kind == "heavy" else 0.5)
	vfx.strike(event, attacker, scale, awakened)

## A burst this technique added with "technique": self, at age fraction `k`.
func draw_burst(_canvas: Node2D, _layer: int, _burst: Dictionary, _k: float) -> void:
	pass

func reset() -> void:
	_origins.clear()
	_anchors.clear()

## Every presentation step, after emission: effects that outlive their move.
func linger(_fighters: Array, _actors: Array) -> void:
	pass

## Shapes that outlive their move, drawn on every layer with no base set.
func draw_lingering(_canvas: Node2D, _layer: int) -> void:
	pass

static func heavy(move: Resource) -> bool:
	return move.id.ends_with("C") or move.id.ends_with("D")

## The front of the move's hit box in fighter-local units, times `share`.
func box_front(move: Resource, share: float = 0.9) -> float:
	return move.box.end.x / vfx.body_scale() * share

func reaching(move: Resource, keys: Array, share: float = 0.9) -> Array:
	var front: float = box_front(move, share)
	var back: float = minf(minf(Vector2(keys[0]).x, Vector2(keys[1]).x), Vector2(keys[2]).x)
	var reach: float = maxf(maxf(Vector2(keys[0]).x, Vector2(keys[1]).x), Vector2(keys[2]).x)
	if reach >= front or reach - back < 1.0:
		return keys
	var stretch: float = (front - back) / (reach - back)
	var result: Array = []
	for key in keys:
		var point: Vector2 = key
		result.append(Vector2(back + (point.x - back) * stretch, point.y))
	return result

## A kick's trail as a shallow bowl under the extended leg: the arc starts under the thigh,
## is centred above the leg and ends at the foot, the way a pendulum swings, so it stays close
## under the leg along its whole length instead of rising out of the planted foot. Its last
## stretch is pulled straight ahead past the foot (`pull`) so that its sharp tip shows the
## true reach of the blow.
class Swing extends Paths.Arc:
	var pull := 0.0

	func point(u: float, offset: float) -> Vector2:
		return super(u, offset) + Vector2(pull * pow(clampf(u, 0.0, 1.0), 3.0), 0.0)

## The swing for `keys` [start under the thigh, centre of the arc, foot], fighter-local. With
## `move`, its tip reaches `share` of the front of the hit box.
func swing(keys: Array, thickness: float, move: Resource = null, share: float = 0.9) -> Swing:
	var centre: Vector2 = keys[1]
	var foot: Vector2 = keys[2]
	var from: Vector2 = Vector2(keys[0]) - centre
	var to: Vector2 = foot - centre
	var path := Swing.new(centre, from.angle(), to.angle(), from.length(), to.length(), thickness)
	if move != null:
		path.pull = maxf(box_front(move, share) - foot.x, 0.0)
		path.length += path.pull * 0.7
	return path

## Move time in frames, with the sub-tick fraction when interpolating.
func clock(f: RefCounted) -> float:
	return float(f.move_frame) + vfx.frac

## Frames since a super began, counting the super freeze (during which the move
## clock holds at 0 while combat ticks on), so the charge keeps moving.
func charge_age(f: RefCounted) -> float:
	var held: int = f.move.freeze_frames
	var waiting: int = mini(int(vfx.combat.super_freeze), held) if f.move_frame == 0 else 0
	return float(held - waiting) + clock(f)

## Records where this attack's dash starts (the first emitted tick at or past `from_tick`).
func mark_origin(f: RefCounted, tick: int, from_tick: int = 0) -> void:
	var held: Dictionary = _origins.get(f.slot, {})
	if tick >= from_tick and int(held.get("instance", -1)) != f.attack_instance:
		_origins[f.slot] = {"instance": f.attack_instance, "x": f.x, "y": f.y, "facing": f.facing}

## The dash origin in the fighter's local frame (falls back to the fighter itself).
func origin_local(f: RefCounted, height: float) -> Vector2:
	var held: Dictionary = _origins.get(f.slot, {})
	if int(held.get("instance", -1)) != f.attack_instance:
		return Vector2(0.0, height)
	return Vector2((float(held.x) - f.x) * f.facing / vfx.body_scale(), (float(held.y) - f.y) / vfx.body_scale() + height)

## Records the anchor on the last active tick, so the shape stops following.
func anchor(f: RefCounted, tick: int) -> void:
	if tick == f.move.startup + f.move.active - 1:
		_anchors[f.slot] = {"instance": f.attack_instance, "x": f.x, "y": f.y, "facing": f.facing}

## Fighter-local frame for drawing and emitting: the fighter while active, the
## recorded anchor afterwards.
func frame(f: RefCounted, t: float) -> Dictionary:
	var held: Dictionary = _anchors.get(f.slot, {})
	if t >= f.move.startup + f.move.active and int(held.get("instance", -1)) == f.attack_instance:
		return held
	return {"x": f.x, "y": f.y, "facing": f.facing}

## How far above its feet the opponent's chest is, in world units (target_local).
func chest_height() -> float:
	return 38.0

## The opponent's chest in this fighter's local frame when it stands within
## `reach` in front of the fighter, else `fallback`: blows burst on the target, not past it.
func target_local(f: RefCounted, fallback: Vector2, reach: float) -> Vector2:
	var other = vfx.combat.fighters[1 - f.slot]
	var dx: float = (other.x - f.x) * f.facing
	if dx > 0.0 and dx <= reach:
		return Vector2(dx, other.y - f.y - chest_height()) / vfx.body_scale()
	return fallback

## A world point in this fighter's local frame.
func local_of(f: RefCounted, world_point: Vector2) -> Vector2:
	return Vector2((world_point.x - f.x) * f.facing, world_point.y - f.y) / vfx.body_scale()

## Start indices of the move's hit segments.
func starts(move: Resource) -> Array:
	return Array(move.hit_frames) if not move.hit_frames.is_empty() else [move.startup]

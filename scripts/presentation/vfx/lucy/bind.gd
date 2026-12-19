extends "res://scripts/presentation/vfx/lucy/technique.gd"
## 单分子线·绞 (throws). The grab flicks a short wire out of her hand. Once she has the
## opponent, the wire runs from her drawn hand to their upper body and winds round it in a small
## loop; beads of light run down it while she hauls them over (the throw clips, driven by the
## throw's own clock), and on the throw's impact (the forward throw's fling) it lets go in a
## flash and a spray of shards and is reeled back in.

## Throw frames the wire takes to fly from her hand to the victim.
const CATCH := 3.0
## Frames between beads running down the wire.
const BEAD := 6.0
## The loop round the victim (radii) and how long (s) the wire takes to be reeled in.
const LOOP := Vector2(8.0, 4.0)
const REEL := 0.15

## Wires let go and being reeled in, by slot: {"at" (world), "born" (vfx.time)}.
var _released: Dictionary = {}

func reset() -> void:
	super()
	_released.clear()

## Wires that have been reeled in all the way are dropped (state never changes while drawing).
func linger(_fighters: Array, _actors: Array) -> void:
	for slot in _released.keys():
		if vfx.time - float(_released[slot].born) >= REEL:
			_released.erase(slot)

func draw(canvas: Node2D, layer: int, f: RefCounted, actor: Node2D) -> void:
	# The grab: a short flick out to the front of the throw box.
	var move: Resource = f.move
	var pose := hand(f, actor)
	var from: Vector2 = pose[1] if pose.size() == 2 else Vector2(16, -52)
	lash(canvas, layer, from, reach_point(move, pose, 0.95), clock(f), float(move.startup), actor.form_active(), f.attack_instance, -1.0, 0.9)

## The victim's upper body in the world (the upper part of their drawing while it stands, its
## middle once it lies or flies flat).
func victim_point(f: RefCounted) -> Vector2:
	var other = vfx.combat.fighters[1 - f.slot]
	var actor: Node2D = vfx.actors[1 - f.slot] if 1 - f.slot < vfx.actors.size() else null
	if actor == null or actor.texture == null:
		return Vector2(other.x, other.y - 50.0)
	var bounds: Rect2 = actor.visual_bounds()
	var y: float = bounds.position.y + bounds.size.y * (0.22 if bounds.size.y > bounds.size.x * 1.2 else 0.5)
	return Vector2(other.x + bounds.get_center().x, other.y + y)

func release(event: Dictionary, thrower: RefCounted, awakened: bool) -> void:
	var at := victim_point(thrower)
	_released[thrower.slot] = {"at": at, "born": vfx.time}
	var seed: int = thrower.attack_instance * 271 + 11
	vfx.shard_burst(at, 8, Vector2.ZERO, 110.0, seed, awakened)
	vfx.spark_burst(at, 8, Vector2.ZERO, 70.0, 180.0, seed + 1, awakened)
	vfx.bursts.append({"kind": "zap", "at": at, "age": 0.0, "life": 0.12, "size": 26.0, "facing": float(thrower.facing), "seed": seed + 2, "awake": awakened})
	var landing: Vector2 = event.get("position", at)
	vfx.dust_burst(Vector2(landing.x, Arena.FLOOR_Y), 6, Vector2.ZERO, seed + 3, 1.0)

## The wire through the throw, and a let-go wire being reeled in.
func draw_lingering(canvas: Node2D, layer: int) -> void:
	if not layer in [Kit.GLOW, Kit.FRONT, Kit.LIGHT]:
		return
	for f in vfx.combat.fighters:
		if str(f.character) != "lucy" or f.slot >= vfx.actors.size() or vfx.actors[f.slot] == null:
			continue
		var actor: Node2D = vfx.actors[f.slot]
		var awake: bool = actor.form_active()
		vfx.focus = f.slot
		vfx.set_base(canvas, vfx.frame_transform(f.x, f.y, f.facing))
		var pose: PackedVector2Array = vfx.hand(actor, actor.clip, actor.frame_index)
		var from: Vector2 = pose[1] if pose.size() == 2 else Vector2(16, -52)
		if f.throw_role == "thrower" and f.throw_frame < Arena.THROW_IMPACT_TICK:
			var frame: float = float(f.throw_frame) + vfx.frac
			var catch := clampf(frame / CATCH, 0.0, 1.0)
			var target := local_of(f, victim_point(f))
			var tip: Vector2 = from.lerp(target, Wire.ease_out(catch))
			var length := from.distance_to(tip)
			var line := Wire.points(from, tip, 26, -length * 0.12 * (1.0 - catch), lerpf(0.2, 0.8, catch))
			var pulse := fposmod(frame, BEAD) / BEAD if catch >= 1.0 else -1.0
			vfx.wire(canvas, layer, line, 1.0, awake, f.attack_instance, pulse, 0.0)
			if catch >= 1.0:
				var loop := PackedVector2Array()
				for n in range(17):
					var a := frame * 0.4 + TAU * n / 16.0
					loop.append(target + Vector2(cos(a) * LOOP.x, sin(a) * LOOP.y))
				vfx.wire(canvas, layer, loop, 0.85, awake, f.attack_instance + 1, -1.0, 0.0, 0.9)
		var held: Dictionary = _released.get(f.slot, {})
		if not held.is_empty():
			var k := clampf((vfx.time - float(held.born)) / REEL, 0.0, 1.0)
			if k < 1.0:
				var tip := local_of(f, held.at).lerp(from, Wire.ease_out(k))
				var length := from.distance_to(tip)
				vfx.wire(canvas, layer, Wire.points(from, tip, 24, 0.0, 0.5, length * 0.14 * sin(PI * k), 2.2 * sin(PI * k)), 1.0 - k, awake, f.attack_instance, -1.0, 1.0 - k)
		vfx.focus = -1
	canvas.draw_set_transform_matrix(Transform2D.IDENTITY)

extends "res://scripts/presentation/vfx/claude/technique.gd"
## 恕难从命 (throws): she takes nobody by the collar. A line of her writing runs from the quill
## to the opponent and closes round them in a turning ring; it lifts them as she raises her
## hand; she waves them out, and where they land it goes up in a burst of paper.

const CATCH := 4.0
const RING := Vector2(15.0, 4.6)
const HEIGHT := 9.5

func quill(f: RefCounted, _actor: Node2D) -> Dictionary:
	var t := clock(f)
	var start := float(f.move.startup)
	if t < start - 2.0 or t > start + 3.0:
		return {}
	return at_head(_reach(f.move), cut_head(t, start), 60.0)

func _reach(move: Resource) -> RefCounted:
	return cut(reaching(move, [Vector2(14, -60), Vector2(34, -70), Vector2(42, -46)], 0.95), 5.0)

func draw(canvas: Node2D, layer: int, f: RefCounted, actor: Node2D) -> void:
	# The grab: a short line written out to where it takes hold.
	var t := clock(f)
	var start := float(f.move.startup)
	var head := cut_head(t, start)
	var tail := cut_tail(t, start, 2.0, 7.0)
	if head > 0.0 and tail < 1.0:
		vfx.arc_stroke(canvas, layer, _reach(f.move), head, tail, 0.8, actor.form_active(), f.attack_instance, 1.0, "ink")
		if layer == Kit.LIGHT:
			vfx.arc_writing(canvas, _reach(f.move), head, tail, 9.0, 0.9, f.attack_instance)

## The middle of the held opponent's drawing in the world.
func held_point(f: RefCounted) -> Vector2:
	var other = vfx.combat.fighters[1 - f.slot]
	var actor: Node2D = vfx.actors[1 - f.slot] if 1 - f.slot < vfx.actors.size() else null
	if actor == null or actor.texture == null:
		return Vector2(other.x, other.y - 40.0)
	var bounds: Rect2 = actor.visual_bounds()
	return Vector2(other.x + bounds.get_center().x, other.y + bounds.position.y + bounds.size.y * 0.42)

func release(event: Dictionary, thrower: RefCounted, _awakened: bool) -> void:
	var at := Vector2(vfx.combat.fighters[1 - thrower.slot].x, vfx.combat.FLOOR_Y - 13.0)
	var seed: int = thrower.attack_instance * 271 + 11
	vfx.glint_burst(at, 44.0, 0, 0.2, seed, 0.8)
	vfx.scrap_burst(at, 12, Vector2(0.0, -0.9), 130.0, seed + 1, 1.2)
	vfx.drop_burst(at, 9, Vector2(0.0, -0.9), 60.0, 170.0, seed + 2, false)
	vfx.splash_burst(at, 46.0, float(thrower.facing), seed + 3)
	vfx.dust_burst(Vector2(at.x, vfx.combat.FLOOR_Y), 8, Vector2.ZERO, seed + 4, 0.9, 22.0)

func draw_lingering(canvas: Node2D, layer: int) -> void:
	if not layer in [Kit.SIGIL, Kit.GLOW, Kit.LIGHT]:
		return
	for f in vfx.combat.fighters:
		if str(f.character) != "claude" or f.throw_role != "thrower" or f.throw_frame >= Arena.THROW_IMPACT_TICK or f.slot >= vfx.actors.size():
			continue
		var frame: float = float(f.throw_frame) + vfx.frac
		var caught := smoothstep(0.0, CATCH, frame)
		var at := held_point(f)
		var tip: Vector2 = vfx.world(f, fingers(f, vfx.actors[f.slot]))
		vfx.set_base(canvas, vfx.world_transform(at))
		if layer == Kit.LIGHT:
			vfx.thread(canvas, at, tip, 0.8 * caught, vfx.time)
		elif layer == Kit.GLOW:
			vfx.light(canvas, Vector2.ZERO, 30.0, Color(Kit.AMBER, 0.28 * caught))
		var radii := RING * lerpf(2.2, 1.0, caught)
		vfx.writing_ring(canvas, layer, Vector2(0.0, -7.0), radii, HEIGHT, 0.16, caught, vfx.time * 1.6, 0)
		vfx.writing_ring(canvas, layer, Vector2(0.0, 7.0), radii * 0.9, HEIGHT, -0.12, caught, -vfx.time * 1.4, 1)
	canvas.draw_set_transform_matrix(Transform2D.IDENTITY)

extends "res://scripts/presentation/vfx/tanjiro/technique.gd"

## Frames from the awakening event to the end of its start-up (freeze 12 + start-up 18).
const CAST := 30
## The frame the flame bursts out: body flash, the water and flame coil, the burst.
const IGNITE := 12
## Frames the coil takes to wind up round him, then to unravel.
const WIND := 8.0
const UNRAVEL := 10.0
## Where the light gathers before the flame bursts out (fighter-local).
const CHEST := Vector2(4.0, -46.0)
## Strength of the outline and of the glow under his feet while awakened.
const OUTLINE := 0.22
const FLOOR_GLOW := 0.35
## Frames between the flame pieces drifting off his body.
const EMBER_EVERY := 3
## Seconds the outline and the glow take to fade when the awakening ends.
const FADE := 0.35
## Red-orange between the hybrid crimson and the sun's orange.
const TONE := Color(1.0, 0.36, 0.14)

## Awakened Tanjiro fighters by slot: {"age": frames since the awakening began}.
var _awake: Dictionary = {}
## Looks fading out: {"slot", "x", "born"}.
var _fading: Array[Dictionary] = []

func reset() -> void:
	super()
	_awake.clear()
	_fading.clear()

func consume(events: Array, fighters: Array, actors: Array) -> void:
	for event: Dictionary in events:
		if event.type != "awakening_start" or not event.has("attacker") or int(event.attacker) >= fighters.size():
			continue
		var f = fighters[int(event.attacker)]
		if str(f.character) == "tanjiro":
			_awake[f.slot] = {"age": 0}
	var frozen: bool = int(vfx.combat.hitstop) > 0 or int(vfx.combat.super_freeze) > 0
	for f in fighters:
		if str(f.character) != "tanjiro":
			continue
		if f.awakening_ticks <= 0 or f.hp <= 0:
			if _awake.has(f.slot):
				_fading.append({"slot": f.slot, "x": float(f.x), "born": vfx.time})
				_awake.erase(f.slot)
			continue
		if not _awake.has(f.slot):
			# Already awake (a restored round, a test): no activation, just the sustained look.
			_awake[f.slot] = {"age": CAST}
		var state: Dictionary = _awake[f.slot]
		state.age = int(state.age) + 1
		var age: int = state.age
		var seed: int = f.slot * 977 + age * 13
		if age == IGNITE:
			var centre: Vector2 = vfx.world(f, CHEST)
			vfx.petal_burst(centre, 24, 150.0, seed)
			vfx.droplets(centre, 20, Vector2(0.0, -0.4), 80.0, 210.0, seed + 1)
			vfx.mist_burst(centre, 6, 34.0, seed + 2)
			vfx.bursts.append({"kind": "ring", "at": centre, "age": 0.0, "life": 0.3, "size": 46.0, "tone": TONE})
		var actor: Node2D = actors[f.slot] if f.slot < actors.size() else null
		if age > IGNITE and age % EMBER_EVERY == 0 and not frozen and actor != null and actor.texture != null:
			# Small flame pieces drifting up off his body (none pile up through a freeze).
			var bounds: Rect2 = actor.visual_bounds()
			var at := Vector2(f.x, f.y) + bounds.position + Vector2(vfx.rand(seed, 1) * bounds.size.x, lerpf(0.1, 0.85, vfx.rand(seed, 2)) * bounds.size.y)
			vfx.cinders.spawn(at, Vector2((vfx.rand(seed, 3) - 0.5) * 16.0, -lerpf(30.0, 56.0, vfx.rand(seed, 4))), lerpf(0.35, 0.6, vfx.rand(seed, 5)),
				lerpf(2.8, 4.4, vfx.rand(seed, 6)), Kit.FLAME_CELLS[int(vfx.rand(seed, 7) * Kit.FLAME_CELLS.size()) % Kit.FLAME_CELLS.size()], Color.WHITE,
				-30.0, 1.0, vfx.rand(seed, 8) * TAU, (vfx.rand(seed, 9) - 0.5) * 8.0, 0.7)
	_fading = _fading.filter(func(held: Dictionary) -> bool: return vfx.time - float(held.born) < FADE)

func draw_all(canvas: Node2D, layer: int, fighters: Array, actors: Array) -> void:
	for f in fighters:
		if f.slot >= actors.size() or actors[f.slot] == null:
			continue
		var actor: Node2D = actors[f.slot]
		var strength := 0.0
		if _awake.has(f.slot):
			var age: float = float(_awake[f.slot].age) + vfx.frac
			strength = smoothstep(float(IGNITE) - 2.0, float(IGNITE) + 6.0, age)
			vfx.set_base(canvas, vfx.frame_transform(f.x, f.y, f.facing))
			if age < float(CAST) + 4.0:
				_activation(canvas, layer, f, actor, age)
		for held: Dictionary in _fading:
			if int(held.slot) == f.slot:
				strength = maxf(strength, 1.0 - clampf((vfx.time - float(held.born)) / FADE, 0.0, 1.0))
		if strength <= 0.01 or layer != Kit.AURA:
			continue
		var flicker: int = floori(vfx.time * 20.0)
		vfx.aura(canvas, f, actor, Color(TONE, OUTLINE * strength * lerpf(0.8, 1.0, vfx.rand(f.slot, flicker))), f.slot * 101 + flicker)
		# The glow under his feet, fainter the higher he is.
		var lift := 1.0 - clampf((float(vfx.combat.FLOOR_Y) - float(f.y)) / 160.0, 0.0, 0.7)
		vfx.set_base(canvas, vfx.frame_transform(f.x, float(vfx.combat.FLOOR_Y), 1.0))
		if vfx.glow != null:
			canvas.draw_texture_rect(vfx.glow, Rect2(Vector2(-46.0, -12.0), Vector2(92.0, 24.0)), false, Color(TONE, FLOOR_GLOW * strength * lift))
			canvas.draw_texture_rect(vfx.glow, Rect2(Vector2(-24.0, -6.0), Vector2(48.0, 12.0)), false, Color(Kit.SUN_GLOW, 0.3 * FLOOR_GLOW * strength * lift))

## The activation, `age` frames after the awakening began (fighter-local frame).
func _activation(canvas: Node2D, layer: int, f: RefCounted, actor: Node2D, age: float) -> void:
	# Light gathering at his chest until the flame bursts out.
	var gather := smoothstep(0.0, float(IGNITE), age) * (1.0 - smoothstep(float(IGNITE), float(IGNITE) + 4.0, age))
	if layer == Kit.LIGHT and gather > 0.01 and vfx.glow != null:
		var size := lerpf(14.0, 34.0, gather)
		canvas.draw_texture_rect(vfx.glow, Rect2(CHEST - Vector2.ONE * size, Vector2.ONE * size * 2.0), false, Color(TONE, 0.7 * gather))
		vfx.lens_streak(canvas, CHEST, lerpf(10.0, 34.0, gather), lerpf(1.0, 2.4, gather), Color(Kit.SUN_GLOW, 0.6 * gather))
	var since := age - float(IGNITE)
	if since < 0.0:
		return
	if layer == Kit.LIGHT and since < 10.0:
		vfx.body_flash(canvas, f, actor, Color(TONE, 0.45 * (1.0 - since / 10.0)))
	# A coil of water and flame winding up round him, then unravelling.
	var lead := clampf(since / WIND, 0.0, 1.0)
	var erosion := clampf((since - WIND - 2.0) / UNRAVEL, 0.0, 1.2)
	if lead <= 0.0 or erosion >= 1.0:
		return
	var spin := -since * 0.12
	var water := Paths.Helix.new(Vector2(0.0, 0.0), 40.0, -2.0, -80.0, 1.6, spin, 12.0)
	var flame := Paths.Helix.new(Vector2(0.0, 0.0), 47.0, -4.0, -86.0, 1.5, spin + PI * 0.7, 13.0)
	water.squash = 0.27
	flame.squash = 0.27
	match layer:
		Kit.BACK, Kit.WATER:
			var side := -1 if layer == Kit.BACK else 1
			var shade := Color(0.72, 0.8, 0.93) if side < 0 else Color.WHITE
			var rows := [0.08, 0.92] if side < 0 else [0.92, 0.08]
			var flow: float = -vfx.time * 2.4
			vfx.strand(canvas, water, lead, erosion - 0.05, 0.0, 1.0, 0.0, 1.0, shade, rows, water.length / 3.0, flow * 1.3, null, side, 64)
			vfx.strand(canvas, flame, lead, erosion, 0.0, 1.0, 0.04, 1.0, shade, rows, flame.length / 3.5, flow * 1.2, vfx.textures.get("hybrid-fire-strands"), side, 64)
		Kit.LIGHT:
			vfx.glow_along(canvas, flame, lead, erosion, Color(TONE, 0.18), 2.4)

## Whether the awakened look is shown for `slot` (tests).
func showing(slot: int) -> bool:
	return _awake.has(slot)

## Looks fading out right now (tests).
func fading() -> int:
	return _fading.size()

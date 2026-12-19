extends "res://scripts/presentation/vfx/inosuke/technique.gd"

## Frames from the awakening event to the end of its start-up (freeze 12 + start-up 18).
const CAST := 30
## The visible eye of the mask on the awakening start-up and idle frames, fighter-local.
const EYE := Vector2(7, -41)
## The frame his senses open: body flash and the ring of lines.
const OPEN := 10
## Frames from the awakening event at which the cast ripples start, their strength and reach.
const WAVES := [[10, 1.0, 140.0], [15, 0.85, 165.0], [20, 0.7, 190.0]]
## Frames between the ripples while awakened, and theirs.
const PERIOD := 60
const FAINT := 0.6
const FAINT_REACH := 120.0
## Seconds a ripple takes to run out and fade; a ping at the opponent's feet; the outline's
## fade when the awakening ends.
const LIFE := 1.0
const PING := 0.45
const OUTLINE_FADE := 0.35
## Strength of the outline while awakened.
const OUTLINE := 0.3

## Awakened Inosuke fighters by slot: {"age": frames since the awakening began}.
var _awake: Dictionary = {}
## Ripples on the floor: {"x", "born", "strength", "reach", "slot", "pinged"}.
var _ripples: Array[Dictionary] = []
## Pings at the opponent's feet: {"x", "born"}.
var _pings: Array[Dictionary] = []
## Outlines fading out: {"slot", "born"}.
var _fading: Array[Dictionary] = []

func reset() -> void:
	super()
	_awake.clear()
	_ripples.clear()
	_pings.clear()
	_fading.clear()

func consume(events: Array, fighters: Array, actors: Array) -> void:
	for event: Dictionary in events:
		if event.type != "awakening_start" or not event.has("attacker") or int(event.attacker) >= fighters.size():
			continue
		var f = fighters[int(event.attacker)]
		if str(f.character) == "inosuke":
			_awake[f.slot] = {"age": 0}
	var frozen: bool = int(vfx.combat.hitstop) > 0 or int(vfx.combat.super_freeze) > 0
	for f in fighters:
		if str(f.character) != "inosuke":
			continue
		if f.awakening_ticks <= 0 or f.hp <= 0:
			if _awake.has(f.slot):
				_fading.append({"slot": f.slot, "born": vfx.time})
				_awake.erase(f.slot)
			continue
		if not _awake.has(f.slot):
			# Already awake (a restored round, a test): no casting, just the sustained effects.
			_awake[f.slot] = {"age": CAST}
		var state: Dictionary = _awake[f.slot]
		state.age = int(state.age) + 1
		var age: int = state.age
		var seed: int = f.slot * 131 + age
		vfx.focus = f.slot
		for wave: Array in WAVES:
			if age == int(wave[0]):
				_ripples.append({"x": f.x, "born": vfx.time, "strength": float(wave[1]), "reach": float(wave[2]), "slot": f.slot, "pinged": false})
		if age == OPEN:
			vfx.glint_burst(Vector2(f.x, Arena.FLOOR_Y - 4.0), 18, Vector2(0.0, -1.2), 50.0, 170.0, seed, true)
			vfx.bursts.append({"kind": "sense_lines", "technique": self, "at": vfx.world(f, Vector2(0, -30)), "age": 0.0, "life": 0.4, "size": 90.0,
				"facing": float(f.facing), "seed": seed, "awake": true})
		if age > CAST and (age - CAST) % PERIOD == 0:
			_ripples.append({"x": f.x, "born": vfx.time, "strength": FAINT, "reach": FAINT_REACH, "slot": f.slot, "pinged": false})
		if age > CAST and age % 6 == 0 and not frozen and f.slot < actors.size() and actors[f.slot] != null and actors[f.slot].texture != null:
			# Pale glints drifting up off his body (none pile up through a freeze).
			var bounds: Rect2 = actors[f.slot].visual_bounds()
			var at := Vector2(f.x, f.y) + bounds.position + Vector2(vfx.rand(seed, 1) * bounds.size.x, vfx.rand(seed, 2) * bounds.size.y * 0.8)
			vfx.glints.spawn(at, Vector2((vfx.rand(seed, 3) - 0.5) * 12.0, -lerpf(24.0, 44.0, vfx.rand(seed, 4))), lerpf(0.4, 0.7, vfx.rand(seed, 5)),
				lerpf(1.6, 2.6, vfx.rand(seed, 6)), 0, Kit.ICE.lerp(Kit.WHITE, 0.4 * vfx.rand(seed, 7)), -10.0, 1.0, 0.0, 0.0, 0.6)
		vfx.focus = -1
	for ripple: Dictionary in _ripples:
		var slot: int = ripple.slot
		if bool(ripple.pinged) or slot >= fighters.size() or fighters.size() < 2:
			continue
		var other = fighters[1 - slot]
		vfx.focus = slot
		var radius: float = lerpf(10.0, float(ripple.reach), run(ripple)) * vfx.body_scale()
		vfx.focus = -1
		if absf(float(other.x) - float(ripple.x)) <= radius:
			ripple.pinged = true
			_pings.append({"x": float(other.x), "born": vfx.time})
	_ripples = _ripples.filter(func(r: Dictionary) -> bool: return vfx.time - float(r.born) < LIFE)
	_pings = _pings.filter(func(p: Dictionary) -> bool: return vfx.time - float(p.born) < PING)
	_fading = _fading.filter(func(o: Dictionary) -> bool: return vfx.time - float(o.born) < OUTLINE_FADE)

## How far a ripple has run out (0..1, eased).
func run(ripple: Dictionary) -> float:
	var k := clampf((vfx.time - float(ripple.born)) / LIFE, 0.0, 1.0)
	return 1.0 - pow(1.0 - k, 2.2)

func draw_all(canvas: Node2D, layer: int, fighters: Array, actors: Array) -> void:
	for ripple: Dictionary in _ripples:
		var k := clampf((vfx.time - float(ripple.born)) / LIFE, 0.0, 1.0)
		vfx.set_base(canvas, vfx.world_transform(Vector2(float(ripple.x), Arena.FLOOR_Y)))
		vfx.ripple(canvas, layer, Vector2.ZERO, lerpf(10.0, float(ripple.reach), run(ripple)), float(ripple.strength) * pow(1.0 - k, 1.1) * smoothstep(0.0, 0.06, k))
	for ping: Dictionary in _pings:
		var k := clampf((vfx.time - float(ping.born)) / PING, 0.0, 1.0)
		vfx.set_base(canvas, vfx.world_transform(Vector2(float(ping.x), Arena.FLOOR_Y)))
		vfx.ripple(canvas, layer, Vector2.ZERO, lerpf(6.0, 26.0, 1.0 - pow(1.0 - k, 2.0)), 0.9 * (1.0 - k))
		if layer == Kit.LIGHT:
			Ribbon.draw(canvas, PackedVector2Array([Vector2(0, 0), Vector2(0, -30), Vector2(0, -64)]), PackedFloat32Array([3.0, 2.0, 0.0]),
				PackedColorArray([Color(Kit.ICE, 0.7 * (1.0 - k)), Color(Kit.ICE, 0.4 * (1.0 - k)), Color(Kit.ICE, 0.0)]), vfx.band)
	for f in fighters:
		if f.slot >= actors.size() or actors[f.slot] == null:
			continue
		var actor: Node2D = actors[f.slot]
		var outline := 0.0
		if _awake.has(f.slot):
			var age: float = float(_awake[f.slot].age) + vfx.frac
			outline = OUTLINE * smoothstep(float(OPEN) - 2.0, float(OPEN) + 6.0, age)
			vfx.focus = f.slot
			vfx.set_base(canvas, vfx.frame_transform(f.x, f.y, f.facing))
			vfx.focus = -1
			if age < 16.0:
				# The mask's eyes flash as his senses open.
				var k := smoothstep(0.0, 2.0, age) * (1.0 - smoothstep(10.0, 16.0, age))
				if layer == Kit.GLOW and vfx.glow != null:
					canvas.draw_texture_rect(vfx.glow, Rect2(EYE - Vector2.ONE * 20.0, Vector2.ONE * 40.0), false, Color(Kit.ICE, 0.65 * k))
				elif layer == Kit.LIGHT:
					vfx.cross(canvas, layer, EYE, lerpf(16.0, 28.0, k), k, f.slot * 7 + 1, true)
			if layer == Kit.LIGHT and age >= float(OPEN) and age < float(OPEN) + 8.0:
				vfx.body_flash(canvas, f, actor, Color(Kit.ICE, 0.5 * (1.0 - (age - float(OPEN)) / 8.0)))
		for held: Dictionary in _fading:
			if int(held.slot) == f.slot:
				outline = maxf(outline, OUTLINE * (1.0 - clampf((vfx.time - float(held.born)) / OUTLINE_FADE, 0.0, 1.0)))
		if layer == Kit.SIGIL and outline > 0.01:
			var flicker: int = floori(vfx.time * 20.0)
			vfx.aura(canvas, f, actor, Color(Kit.ICE, outline * lerpf(0.8, 1.0, vfx.rand(f.slot, flicker))), f.slot * 101 + flicker)

## The ring of thin lines of light shooting out round him as his senses open (LIGHT).
func draw_burst(canvas: Node2D, layer: int, burst: Dictionary, k: float) -> void:
	if burst.kind != "sense_lines" or layer != Kit.LIGHT:
		return
	var size: float = burst.size
	var seed: int = burst.seed
	for n in range(18):
		var direction := Vector2.from_angle(TAU * (n + vfx.rand(seed, n) * 0.5) / 18.0)
		var near: float = size * lerpf(0.25, 0.45, vfx.rand(seed, n + 20)) * (0.6 + 0.8 * k)
		var far: float = near + size * lerpf(0.3, 0.6, vfx.rand(seed, n + 40))
		Ribbon.draw(canvas, PackedVector2Array([direction * near, direction * (near + far) * 0.5, direction * far]), PackedFloat32Array([0.0, 2.2, 0.0]),
			PackedColorArray([Color(Kit.ICE, 0.0), Color(Kit.WHITE, 0.85 * (1.0 - k)), Color(Kit.ICE, 0.0)]), vfx.band)

## Whether the sense effects are running for `slot` (tests).
func showing(slot: int) -> bool:
	return _awake.has(slot)

## Ripples on the floor right now (tests).
func ripples() -> int:
	return _ripples.size()

## Pings at the opponent's feet right now (tests).
func pings() -> int:
	return _pings.size()

## Outlines fading out right now (tests).
func fading() -> int:
	return _fading.size()

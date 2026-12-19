extends "res://scripts/presentation/vfx/yor/technique.gd"
## 荆棘公主·血蔷薇 (Yor's awakening).
## - Activation (awakening freeze + start-up, 30 frames): as she raises her head her eyes
##   light red; crimson thorn vines coil up round her from her feet to her shoulders, her
##   body flashes crimson, and the coils burst into a swirl of rose petals.
## - While awakened: a flickering crimson outline clings to her, a ring of thorns lies on the
##   floor round her feet, turning slowly, and every second a few petals fall off her
##   shoulders.
## - When it ends the outline and the ring fade out.
## Driven by the fighters' awakening state and events, not by a move.

## Frames from the awakening event to the end of its start-up (freeze 12 + start-up 18).
const CAST := 30
## Her eyes on the awakening start-up and idle drawings, fighter-local.
const EYE := Vector2(3, -65)
const SECOND_EYE := Vector2(-1.5, -65.5)
## The coils: from her feet to her shoulders, turns, radius, width; frames they take to climb,
## and the frame they burst into petals.
const COIL_BOTTOM := -2.0
const COIL_TOP := -62.0
const COIL_TURNS := 2.4
const COIL_RADIUS := 22.0
const COIL_SQUASH := 0.3
const COIL_THICK := 8.0
const CLIMB := Vector2(3.0, 18.0)
const BURST := 22
## The floor ring while awakened: radius, width and strength; a full turn takes this long (s).
const RING := 34.0
const RING_THICK := 7.0
const RING_ALPHA := 0.6
const RING_TURN := 9.0
## Frames between the falling petals while awakened.
const PERIOD := 60
## Strength of the outline while awakened; the fade when the awakening ends (s).
const OUTLINE := 0.45
const OUTLINE_FADE := 0.35

## Awakened Yor fighters by slot: {"age": frames since the awakening began}.
var _awake: Dictionary = {}
## Outlines and rings fading out: {"slot", "born", "x"}.
var _fading: Array[Dictionary] = []

func reset() -> void:
	super()
	_awake.clear()
	_fading.clear()

func coil() -> Paths.Helix:
	var path := Paths.Helix.new(Vector2.ZERO, COIL_RADIUS, COIL_BOTTOM, COIL_TOP, COIL_TURNS, 0.4, COIL_THICK)
	path.squash = COIL_SQUASH
	return path

func consume(events: Array, fighters: Array, actors: Array) -> void:
	for event: Dictionary in events:
		if event.type != "awakening_start" or not event.has("attacker") or int(event.attacker) >= fighters.size():
			continue
		var f = fighters[int(event.attacker)]
		if str(f.character) == "yor":
			_awake[f.slot] = {"age": 0}
	var frozen: bool = int(vfx.combat.hitstop) > 0 or int(vfx.combat.super_freeze) > 0
	for f in fighters:
		if str(f.character) != "yor":
			continue
		if f.awakening_ticks <= 0 or f.hp <= 0:
			if _awake.has(f.slot):
				_fading.append({"slot": f.slot, "born": vfx.time, "x": float(f.x)})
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
		if age == 4:
			vfx.glint_burst(vfx.world(f, EYE), 6, Vector2.ZERO, 30.0, 90.0, seed, true)
		if age == BURST:
			# The coils burst into petals.
			var path := coil()
			for n in range(14):
				var u := (n + 0.5) / 14.0
				var at: Vector2 = vfx.world(f, path.point(u, 0.0))
				var out := Vector2(cos(path.theta(u)), -0.4)
				vfx.petal_burst(at, 1, vfx.world_dir(f, out), 120.0, seed + n * 7, true, 1.1)
			vfx.glint_burst(vfx.world(f, Vector2(0, -36)), 12, Vector2(0.0, -0.5), 50.0, 160.0, seed + 99, true)
		if age > CAST and (age - CAST) % PERIOD == 0 and not frozen:
			# A few petals fall off her shoulders.
			for n in range(2):
				var at: Vector2 = vfx.world(f, Vector2(lerpf(-12.0, 12.0, vfx.rand(seed, n)), -58.0 + 6.0 * vfx.rand(seed, n + 4)))
				vfx.petals.spawn(at, Vector2((vfx.rand(seed, n + 8) - 0.5) * 30.0, -10.0), lerpf(1.0, 1.4, vfx.rand(seed, n + 12)), lerpf(4.0, 6.0, vfx.rand(seed, n + 16)),
					int(vfx.rand(seed, n + 20) * 16.0), Color(1.0, 0.85, 0.88), 28.0, 0.8, vfx.rand(seed, n + 24) * TAU, vfx.rand(seed, n + 28) * 4.0 - 2.0, 0.9)
		vfx.focus = -1
	_fading = _fading.filter(func(o: Dictionary) -> bool: return vfx.time - float(o.born) < OUTLINE_FADE)

func draw_all(canvas: Node2D, layer: int, fighters: Array, actors: Array) -> void:
	for f in fighters:
		if f.slot >= actors.size() or actors[f.slot] == null:
			continue
		var actor: Node2D = actors[f.slot]
		var outline := 0.0
		var ring := 0.0
		if _awake.has(f.slot):
			var age: float = float(_awake[f.slot].age) + vfx.frac
			outline = OUTLINE * smoothstep(float(BURST) - 4.0, float(BURST) + 4.0, age)
			ring = RING_ALPHA * smoothstep(float(BURST) - 2.0, float(BURST) + 10.0, age)
			vfx.focus = f.slot
			vfx.set_base(canvas, vfx.frame_transform(f.x, f.y, f.facing))
			if age < float(CAST):
				_cast(canvas, layer, f, actor, age)
			if ring > 0.01 and (layer == Kit.FLOOR or layer == Kit.SIGIL):
				vfx.set_base(canvas, vfx.world_transform(Vector2(f.x, Arena.FLOOR_Y)))
				floor_ring(canvas, layer, ring, vfx.time)
			vfx.focus = -1
		for held: Dictionary in _fading:
			if int(held.slot) == f.slot:
				var left := 1.0 - clampf((vfx.time - float(held.born)) / OUTLINE_FADE, 0.0, 1.0)
				outline = maxf(outline, OUTLINE * left)
				if layer == Kit.FLOOR or layer == Kit.SIGIL:
					vfx.focus = f.slot
					vfx.set_base(canvas, vfx.world_transform(Vector2(float(held.x), Arena.FLOOR_Y)))
					floor_ring(canvas, layer, RING_ALPHA * left, vfx.time)
					vfx.focus = -1
		if layer == Kit.SIGIL and outline > 0.01:
			var flicker: int = floori(vfx.time * 20.0)
			vfx.aura(canvas, f, actor, Color(Kit.BLOOD, outline * lerpf(0.8, 1.0, vfx.rand(f.slot, flicker))), f.slot * 101 + flicker)

## The awakening start-up at `age` frames (fighter-local base set): red eyes, the thorn coils
## climbing round her, the crimson flash.
func _cast(canvas: Node2D, layer: int, f: RefCounted, actor: Node2D, age: float) -> void:
	var eyes := smoothstep(2.0, 6.0, age) * (1.0 - smoothstep(16.0, 26.0, age))
	if eyes > 0.01:
		if layer == Kit.GLOW and vfx.glow != null:
			canvas.draw_texture_rect(vfx.glow, Rect2(EYE - Vector2.ONE * 14.0, Vector2.ONE * 28.0), false, Color(Kit.BLOOD, 0.6 * eyes))
		elif layer == Kit.LIGHT:
			vfx.star(canvas, layer, EYE, 10.0, eyes, f.slot * 7 + 1, true)
			vfx.star(canvas, layer, SECOND_EYE, 6.0, eyes * 0.6, f.slot * 7 + 2, true)
	var climb := clampf((age - CLIMB.x) / (CLIMB.y - CLIMB.x), 0.0, 1.0)
	var gone := smoothstep(float(BURST) - 1.0, float(BURST) + 3.0, age)
	if climb > 0.0 and gone < 1.0:
		_coil(canvas, layer, climb, 1.0 - gone)
	if layer == Kit.GLOW and vfx.glow != null:
		var light := smoothstep(CLIMB.x, CLIMB.y, age) * (1.0 - smoothstep(float(BURST), float(CAST), age))
		canvas.draw_texture_rect(vfx.glow, Rect2(Vector2(-44, -80), Vector2(88, 88)), false, Color(Kit.BLOOD, 0.5 * light))
	if layer == Kit.LIGHT and age >= float(BURST) - 2.0 and age < float(BURST) + 6.0:
		vfx.body_flash(canvas, f, actor, Color(Kit.BLOOD, 0.55 * (1.0 - (age - float(BURST) + 2.0) / 8.0)))

## The thorn coils climbed `climb` of the way up: the part behind her under the fighters
## (FLOOR, glowing on SIGIL), the part in front over her (FRONT, glowing on GLOW).
func _coil(canvas: Node2D, layer: int, climb: float, alpha: float) -> void:
	var path := coil()
	var count := 60
	var points := PackedVector2Array()
	var depths := PackedFloat32Array()
	for n in range(count):
		var u := climb * n / (count - 1.0)
		points.append(path.point(u, 0.0))
		depths.append(path.depth(u))
	for run: Array in Ribbon.depth_runs(depths):
		var part := PackedVector2Array()
		var widths := PackedFloat32Array()
		var tint := PackedColorArray()
		for n in range(int(run[0]), int(run[1]) + 1):
			var s := float(n) / (count - 1.0)
			part.append(points[n])
			widths.append(COIL_THICK * (0.75 + 0.25 * depths[n]) * smoothstep(0.0, 0.06, 1.0 - s))
			tint.append(Color(1, 1, 1, alpha * (1.0 if depths[n] >= 0.0 else 0.8)))
		if part.size() >= 2:
			vfx.thorn_vine(canvas, layer, Kit.FRONT if bool(run[2]) else Kit.FLOOR, part, widths, tint, 0, COIL_THICK * 7.0)

## The ring of thorns on the floor round her feet (FLOOR, glowing on SIGIL; base at her feet on
## the floor).
func floor_ring(canvas: Node2D, layer: int, alpha: float, clock_time: float) -> void:
	if alpha <= 0.01:
		return
	var points := PackedVector2Array()
	var widths := PackedFloat32Array()
	var tint := PackedColorArray()
	var turn := clock_time * TAU / RING_TURN
	for n in range(41):
		var a := turn + TAU * n / 40.0
		points.append(Vector2(cos(a) * RING, -1.0 + sin(a) * RING * Kit.FLOOR_SQUASH))
		widths.append(RING_THICK * lerpf(0.7, 1.0, 0.5 + 0.5 * sin(a)))
		tint.append(Color(1, 1, 1, alpha * lerpf(0.75, 1.0, 0.5 + 0.5 * sin(a))))
	vfx.thorn_vine(canvas, layer, Kit.FLOOR, points, widths, tint, 1, RING_THICK * 7.0)

## Whether the 血蔷薇 effects are running for `slot` (tests).
func showing(slot: int) -> bool:
	return _awake.has(slot)

## Outlines fading out right now (tests).
func fading() -> int:
	return _fading.size()

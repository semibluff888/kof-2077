extends "res://scripts/presentation/vfx/lucy/technique.gd"
## 网络行者·深潜 (Lucy's awakening) and the scan of her round intro.
## - Activation (awakening freeze + start-up, 30 frames): a hex ring opens on the floor under her
##   and streams of data rush up round her from her feet; her eye flares as it opens; then her
##   body flashes, glitches and sheds a spray of shards.
## - While awakened: a flat iridescent outline clings to her (AURA, slowly turning from cyan to
##   magenta and back), her eye glows, a bright hex ring runs out across the floor from her feet
##   every second, data motes drift up off her, and every two or three seconds she glitches for
##   a few frames. Her optical camouflage hides all of it.
## - When it ends the outline fades.
## - Round intro: when she has touched her temple and opened her eyes (round_intro drawing 3), a
##   scan line runs down over the opponent between brackets, her eye lit; once per intro.
## Driven by the fighters' awakening state, the round intro and events, not by a move.

## Frames from the awakening event to the end of its start-up (freeze 12 + start-up 18).
const CAST := 30
## The data streams of the activation: how many, their spread round her, how high they climb
## and when; the frame the eye flares on, and the frame she flashes and sheds shards on.
const STREAMS := 8
const STREAM_SPREAD := 26.0
const STREAM_HEIGHT := 112.0
const STREAM_TIME := Vector2(2.0, 20.0)
const FLARE := 14.0
const BURST := 22
## Frames between the hex rings while awakened, between motes, and between glitches (a seeded
## spread round the mean).
const PERIOD := 60
const MOTE := 7
const GLITCH := 150
## Strength of the outline while awakened; the fade when the awakening ends (s); its colour turn
## (s).
const OUTLINE := 0.36
const OUTLINE_FADE := 0.35
const TURN := 3.0
## The intro's scan: frames it takes and the drawing of round_intro it starts on; the beam from
## her eye: half the height of its wedge where it meets the opponent, and the wedge's strength.
const SCAN := 40
const SCAN_DRAWING := 3
const BEAM_SPREAD := 9.0
const BEAM_WEDGE := 0.12

## Awakened Lucy fighters by slot: {"age": frames since the awakening began}.
var _awake: Dictionary = {}
## Outlines fading out: {"slot", "born"}.
var _fading: Array[Dictionary] = []
## The intro scan by slot: {"age": frames since it began}; -1 once done in this intro.
var _scans: Dictionary = {}

func reset() -> void:
	super()
	_awake.clear()
	_fading.clear()
	_scans.clear()

func consume(events: Array, fighters: Array, actors: Array) -> void:
	for event: Dictionary in events:
		if event.type != "awakening_start" or not event.has("attacker") or int(event.attacker) >= fighters.size():
			continue
		var f = fighters[int(event.attacker)]
		if str(f.character) == "lucy":
			_awake[f.slot] = {"age": 0}
	var frozen: bool = int(vfx.combat.hitstop) > 0 or int(vfx.combat.super_freeze) > 0
	for f in fighters:
		if str(f.character) != "lucy":
			continue
		_scan_tick(f, actors)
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
		var hidden: bool = vfx.cloak(f.slot) > 0.3
		vfx.focus = f.slot
		if age == 2:
			vfx.hex_pulse(Vector2(f.x, vfx.combat.FLOOR_Y), 10.0, 52.0, 0.6, 1.0, true)
		if age == BURST:
			vfx.shard_burst(vfx.world(f, Vector2(0.0, -40.0)), 14, Vector2(0.0, -0.8), 140.0, seed, true, 1.1)
			vfx.mote_burst(vfx.world(f, Vector2(0.0, -40.0)), 14, Vector2(0.0, -0.6), 50.0, 160.0, seed + 1, true)
			vfx.glitch_burst(f.slot, 0.12, 1.0, seed + 2, true)
		if age > CAST and not frozen and not hidden:
			var since := age - CAST
			if since % PERIOD == 0 and f.grounded:
				vfx.hex_pulse(Vector2(f.x, vfx.combat.FLOOR_Y), 14.0, 46.0, 0.8, 0.85, true)
			if since % MOTE == 0:
				var at: Vector2 = vfx.world(f, Vector2(lerpf(-12.0, 12.0, vfx.rand(seed, 3)), -lerpf(10.0, 66.0, vfx.rand(seed, 4))))
				vfx.motes.spawn(at, Vector2((vfx.rand(seed, 5) - 0.5) * 16.0, -lerpf(20.0, 40.0, vfx.rand(seed, 6))), lerpf(0.6, 1.0, vfx.rand(seed, 7)), lerpf(0.9, 1.5, vfx.rand(seed, 8)), 0,
					Kit.iris(true, vfx.rand(seed, 9)).lerp(Kit.WHITE, 0.3), -10.0, 1.0, 0.0, 0.0, 0.5)
			var gap := GLITCH + int(vfx.rand(f.slot * 17 + since / GLITCH, 1) * 60.0) - 30
			if since % maxi(gap, 60) == gap / 2:
				vfx.glitch_burst(f.slot, 0.07, 0.7, seed + 3, true)
		vfx.focus = -1
	_fading = _fading.filter(func(o: Dictionary) -> bool: return vfx.time - float(o.born) < OUTLINE_FADE)

## The intro scan's clock: starts when her intro reaches the drawing where her eyes open, once.
func _scan_tick(f: RefCounted, actors: Array) -> void:
	if vfx.combat.phase != "intro":
		_scans.erase(f.slot)
		return
	var state: Dictionary = _scans.get(f.slot, {})
	if not state.is_empty():
		if int(state.age) >= 0:
			state.age = int(state.age) + 1
			if int(state.age) >= SCAN:
				state.age = -1
		return
	if f.slot >= actors.size() or actors[f.slot] == null:
		return
	var actor: Node2D = actors[f.slot]
	if actor.clip == "round_intro" and actor.frame_index >= SCAN_DRAWING and vfx.combat.intro_pose(f.slot) == "intro":
		_scans[f.slot] = {"age": 0}

func draw_all(canvas: Node2D, layer: int, fighters: Array, actors: Array) -> void:
	for f in fighters:
		if f.slot >= actors.size() or actors[f.slot] == null or str(f.character) != "lucy":
			continue
		var actor: Node2D = actors[f.slot]
		var shown: float = 1.0 - vfx.cloak(f.slot)
		var outline := 0.0
		vfx.focus = f.slot
		vfx.set_base(canvas, vfx.frame_transform(f.x, f.y, f.facing))
		var scan: Dictionary = _scans.get(f.slot, {})
		if not scan.is_empty() and int(scan.age) >= 0:
			_scan(canvas, layer, f, actor, float(scan.age) + vfx.frac)
		if _awake.has(f.slot):
			var age: float = float(_awake[f.slot].age) + vfx.frac
			outline = OUTLINE * smoothstep(float(BURST) - 4.0, float(BURST) + 4.0, age)
			if age < float(CAST):
				_cast(canvas, layer, f, actor, age)
			elif layer == Kit.LIGHT and shown > 0.01:
				_eye_glow(canvas, actor, 0.7 * shown * lerpf(0.8, 1.0, vfx.rand(f.slot, floori(vfx.time * 12.0))), true)
		for held: Dictionary in _fading:
			if int(held.slot) == f.slot:
				outline = maxf(outline, OUTLINE * (1.0 - clampf((vfx.time - float(held.born)) / OUTLINE_FADE, 0.0, 1.0)))
		vfx.focus = -1
		if layer == Kit.AURA and outline * shown > 0.01:
			var flicker: int = floori(vfx.time * 20.0)
			var turn: float = 0.5 + 0.5 * sin(vfx.time * TAU / TURN)
			var colour: Color = Kit.CYAN.lerp(Kit.HOT, turn)
			vfx.aura(canvas, f, actor, Color(colour, outline * shown * lerpf(0.8, 1.0, vfx.rand(f.slot, flicker))), f.slot * 101 + flicker, 1.3)

## The awakening start-up at `age` frames (fighter-local base set).
func _cast(canvas: Node2D, layer: int, f: RefCounted, actor: Node2D, age: float) -> void:
	var climb := clampf((age - STREAM_TIME.x) / (STREAM_TIME.y - STREAM_TIME.x), 0.0, 1.0)
	var gone := smoothstep(float(BURST) - 2.0, float(CAST), age)
	if climb > 0.0 and gone < 1.0 and layer in [Kit.SIGIL, Kit.LIGHT]:
		# Streams of data rushing up round her: the ones behind her under the fighters, the ones
		# in front over her.
		for n in range(STREAMS):
			var behind := n % 2 == 1
			if behind != (layer == Kit.SIGIL):
				continue
			var x: float = lerpf(-STREAM_SPREAD, STREAM_SPREAD, (n + 0.5) / STREAMS) + (vfx.rand(f.slot, n) - 0.5) * 6.0
			var top := -STREAM_HEIGHT * clampf(climb * lerpf(0.8, 1.2, vfx.rand(f.slot, n + 10)), 0.0, 1.0)
			var points := PackedVector2Array([Vector2(x, 0.0), Vector2(x, top * 0.5), Vector2(x, top)])
			var widths := PackedFloat32Array([3.0, 3.6, 2.6])
			vfx.data(canvas, layer, points, widths, (0.75 if behind else 0.55) * (1.0 - gone), true, n, age * 0.12 + vfx.rand(f.slot, n + 20))
	var flare := smoothstep(FLARE - 3.0, FLARE, age) * (1.0 - smoothstep(FLARE + 4.0, FLARE + 12.0, age))
	if flare > 0.01 and layer == Kit.LIGHT:
		_eye_glow(canvas, actor, flare * 1.6, true)
	if layer == Kit.GLOW and vfx.glow != null:
		var light := smoothstep(STREAM_TIME.x, STREAM_TIME.y, age) * (1.0 - smoothstep(float(BURST), float(CAST), age))
		canvas.draw_texture_rect(vfx.glow, Rect2(Vector2(-42, -82), Vector2(84, 88)), false, Color(Kit.HOT, 0.45 * light))
	if layer == Kit.LIGHT and age >= float(BURST) - 2.0 and age < float(BURST) + 6.0:
		vfx.body_flash(canvas, f, actor, Color(Kit.HOT.lerp(Kit.WHITE, 0.3), 0.5 * (1.0 - (age - float(BURST) + 2.0) / 8.0)))

## A glow on her eye (fighter-local base set), `k` its strength (bigger above 1).
func _eye_glow(canvas: Node2D, actor: Node2D, k: float, awake: bool) -> void:
	if vfx.glow == null or k <= 0.01:
		return
	var at: Vector2 = vfx.eye(actor, actor.clip, actor.frame_index)
	if at == Vector2.INF:
		return
	var size := 3.0 + 3.0 * maxf(k - 1.0, 0.0)
	canvas.draw_texture_rect(vfx.glow, Rect2(at - Vector2.ONE * size, Vector2.ONE * size * 2.0), false, Color(Kit.WHITE, minf(k, 1.0) * 0.85))
	canvas.draw_texture_rect(vfx.glow, Rect2(at - Vector2.ONE * size * 2.6, Vector2.ONE * size * 5.2), false, Color(Kit.accent(awake), minf(k, 1.0) * 0.5))

## The intro scan at `age` frames: brackets close round the opponent, a scan line runs down over
## them (fine lines above it fading), and her eye is lit.
func _scan(canvas: Node2D, layer: int, f: RefCounted, actor: Node2D, age: float) -> void:
	var k := age / float(SCAN)
	var alpha := smoothstep(0.0, 0.12, k) * (1.0 - smoothstep(0.8, 1.0, k))
	if layer == Kit.LIGHT:
		_eye_glow(canvas, actor, alpha, false)
	if not layer in [Kit.GLOW, Kit.LIGHT] or alpha <= 0.01:
		return
	var slot: int = 1 - f.slot
	if slot >= vfx.actors.size() or vfx.actors[slot] == null or vfx.actors[slot].texture == null:
		return
	var other = vfx.combat.fighters[slot]
	var bounds: Rect2 = vfx.actors[slot].visual_bounds()
	bounds = bounds.grow(4.0)
	# Her eye in the opponent's frame (world units from its feet), where the beam starts.
	var eye: Vector2 = vfx.eye(actor, actor.clip, actor.frame_index)
	if eye != Vector2.INF:
		eye = vfx.world(f, eye) - Vector2(other.x, other.y)
	vfx.set_base(canvas, vfx.world_transform(Vector2(other.x, other.y)))
	var tone := Kit.CYAN
	if layer == Kit.LIGHT:
		# Brackets at the corners.
		var corner := minf(bounds.size.x, bounds.size.y) * 0.18
		var close := lerpf(10.0, 0.0, Wire.ease_out(clampf(k / 0.25, 0.0, 1.0)))
		var box := bounds.grow(close)
		for c in [[box.position, Vector2(1, 0), Vector2(0, 1)], [Vector2(box.end.x, box.position.y), Vector2(-1, 0), Vector2(0, 1)],
				[Vector2(box.position.x, box.end.y), Vector2(1, 0), Vector2(0, -1)], [box.end, Vector2(-1, 0), Vector2(0, -1)]]:
			var at: Vector2 = c[0]
			canvas.draw_polyline(PackedVector2Array([at + Vector2(c[1]) * corner, at, at + Vector2(c[2]) * corner]), Color(tone, 0.8 * alpha), 0.5, true)
	var line_y := lerpf(bounds.position.y, bounds.end.y, clampf((k - 0.1) / 0.75, 0.0, 1.0))
	var left := Vector2(bounds.position.x, line_y)
	var right := Vector2(bounds.end.x, line_y)
	if eye != Vector2.INF:
		_beam(canvas, layer, eye, left if eye.x < bounds.get_center().x else right, alpha, tone)
	if layer == Kit.GLOW and vfx.glow != null:
		canvas.draw_texture_rect(vfx.band, Rect2(left - Vector2(0, 4), Vector2(bounds.size.x, 8)), false, Color(tone, 0.35 * alpha))
	if layer == Kit.LIGHT:
		Ribbon.draw(canvas, PackedVector2Array([left, (left + right) * 0.5, right]), PackedFloat32Array([0.9, 1.4, 0.9]),
			PackedColorArray([Color(tone, 0.0), Color(Kit.WHITE, 0.9 * alpha), Color(tone, 0.0)]), vfx.band)
		for n in range(5):
			var y := line_y - 3.0 * (n + 1)
			if y < bounds.position.y:
				break
			canvas.draw_line(Vector2(bounds.position.x, y), Vector2(bounds.end.x, y), Color(tone, 0.18 * alpha * (1.0 - n / 5.0)), 0.3, true)
	vfx.set_base(canvas, vfx.frame_transform(f.x, f.y, f.facing))

## The scan beam from her eye to the near end of the scan line (opponent's base set): a faint
## wedge (GLOW) round a slim line brightening toward the line (LIGHT). It follows the line down,
## so the scan reads as hers; the brackets alone on the opponent looked like a stray effect.
func _beam(canvas: Node2D, layer: int, eye: Vector2, end: Vector2, alpha: float, tone: Color) -> void:
	if layer == Kit.GLOW:
		var spread := Vector2(0.0, BEAM_SPREAD)
		canvas.draw_polygon(PackedVector2Array([eye, end - spread, end + spread]),
			PackedColorArray([Color(tone, 0.0), Color(tone, BEAM_WEDGE * alpha), Color(tone, BEAM_WEDGE * alpha)]))
	elif layer == Kit.LIGHT:
		Ribbon.draw(canvas, PackedVector2Array([eye, eye.lerp(end, 0.5), end]), PackedFloat32Array([0.4, 0.6, 0.9]),
			PackedColorArray([Color(tone, 0.2 * alpha), Color(tone, 0.45 * alpha), Color(Kit.WHITE, 0.75 * alpha)]), vfx.band)

## Whether the 深潜 effects are running for `slot` (tests).
func showing(slot: int) -> bool:
	return _awake.has(slot)

## Outlines fading out right now (tests).
func fading() -> int:
	return _fading.size()

## The intro scan's age for `slot` (-1 done, -2 none) (tests).
func scan_age(slot: int) -> int:
	return int(_scans.get(slot, {}).get("age", -2))

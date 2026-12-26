extends "res://scripts/presentation/vfx/claude/technique.gd"
## 言灵·长思 (her awakening) and the thought she writes down in the round intro.
## - Activation (awakening freeze + start-up, 30 frames): a ring of writing opens on the floor
##   and rises up her body, a dozen sheets whirl up round her; then her figure flashes, light
##   breaks behind her and the sheets fly off.
## - While awakened: a golden outline clings to her, a ring of writing turns slowly round her,
##   three sheets circle her, gold dust drifts up, and every second a ring of writing runs out
##   across the floor from her feet.
## - When it ends the outline fades and the sheets come down.
## - Round intro: while she thinks, chin on her hand, the quill beside her writes two lines in
##   the air; when she has it they draw together into one star at its nib.

const CAST := 30
const BURST := 22
const SHEETS := 12
const PERIOD := 60
const MOTE := 6
const OUTLINE := 0.42
const OUTLINE_FADE := 0.4
## The ring that stays: its centre, radii, the height of its writing and how bright it is.
const HALO := Vector2(0.0, -30.0)
const HALO_RADII := Vector2(27.0, 6.5)
const HALO_HEIGHT := 9.0
const HALO_ALPHA := 0.62
const ORBIT := 33.0
## The intro (frames of its drawings): the lines are written until she has the answer.
const THINK := Vector2(8.0, 62.0)
const ANSWER := 72.0

var _awake: Dictionary = {}
var _fading: Array[Dictionary] = []
## Slots whose intro has already lit its star.
var _answered: Dictionary = {}

func reset() -> void:
	super()
	_awake.clear()
	_fading.clear()
	_answered.clear()

func consume(events: Array, fighters: Array, actors: Array) -> void:
	for event: Dictionary in events:
		if event.type == "awakening_start" and event.has("attacker") and str(fighters[int(event.attacker)].character) == "claude":
			_awake[int(event.attacker)] = {"age": 0}
	var frozen: bool = int(vfx.combat.hitstop) > 0 or int(vfx.combat.super_freeze) > 0
	for f in fighters:
		if str(f.character) != "claude" or f.slot >= actors.size() or actors[f.slot] == null:
			continue
		_intro_tick(f, actors[f.slot])
		if f.awakening_ticks <= 0 or f.hp <= 0:
			if _awake.has(f.slot):
				_fading.append({"slot": f.slot, "born": vfx.time})
				_awake.erase(f.slot)
				for n in range(3):
					vfx.page_fall(_orbit(f, n).at, f.slot * 31 + n, 10.5)
			continue
		if not _awake.has(f.slot):
			# Already awake (a restored round, a test): no casting, just what stays.
			_awake[f.slot] = {"age": CAST}
		var state: Dictionary = _awake[f.slot]
		state.age = int(state.age) + 1
		var age: int = state.age
		var seed: int = f.slot * 131 + age
		if age == 2:
			vfx.floor_burst(Vector2(f.x, vfx.combat.FLOOR_Y), 10.0, 62.0, 0.65, 1.0, true)
		if age == BURST:
			var at: Vector2 = vfx.world(f, Vector2(0.0, -40.0))
			vfx.glint_burst(at, 128.0, 4, 0.36, seed, 0.85, true)
			vfx.scrap_burst(at, 16, Vector2(0.0, -0.5), 170.0, seed + 1, 1.4, 26.0)
			vfx.mote_burst(at, 22, Vector2(0.0, -0.5), 60.0, 200.0, seed + 2, 1.2)
			vfx.floor_burst(Vector2(f.x, vfx.combat.FLOOR_Y), 20.0, 84.0, 0.7, 1.0, true)
		if age > CAST and not frozen:
			if (age - CAST) % PERIOD == 0 and f.grounded:
				vfx.floor_burst(Vector2(f.x, vfx.combat.FLOOR_Y), 14.0, 52.0, 0.8, 0.9, true)
			if (age - CAST) % MOTE == 0:
				vfx.mote_burst(vfx.world(f, Vector2(lerpf(-13.0, 13.0, vfx.rand(seed, 3)), -lerpf(4.0, 60.0, vfx.rand(seed, 4)))), 1, Vector2(0.0, -2.0), 16.0, 34.0, seed + 5, 0.9)
	_fading = _fading.filter(func(o: Dictionary) -> bool: return vfx.time - float(o.born) < OUTLINE_FADE)

## Frames into the thinking of her intro, or -1.
func _thinking(f: RefCounted, actor: Node2D) -> float:
	if vfx.combat.phase != "intro" or actor.clip != "round_intro" or vfx.combat.intro_pose(f.slot) != "intro":
		return -1.0
	return float(vfx.combat.intro_pose_ticks(f.slot)) + vfx.frac

func _intro_tick(f: RefCounted, actor: Node2D) -> void:
	if vfx.combat.phase != "intro":
		_answered.erase(f.slot)
	elif not _answered.has(f.slot) and _thinking(f, actor) >= ANSWER:
		_answered[f.slot] = true
		var at: Vector2 = vfx.world(f, _star_at())
		vfx.glint_burst(at, 38.0, 1, 0.4, f.slot * 71)
		vfx.mote_burst(at, 10, Vector2.ZERO, 20.0, 80.0, f.slot * 71 + 1)

func _star_at() -> Vector2:
	return Vector2(19.0, -66.0)

## Sheet `n` circling her: {"at" (world), "near" (-1 behind, 1 in front), "turn"}.
func _orbit(f: RefCounted, n: int) -> Dictionary:
	var turn: float = vfx.time * 1.25 + n * TAU / 3.0
	return {"at": Vector2(f.x + cos(turn) * ORBIT, f.y - 40.0 - n * 11.0 + sin(turn * 2.0) * 3.0 + sin(turn) * 5.0), "near": sin(turn), "turn": turn}

func draw_all(canvas: Node2D, layer: int, fighters: Array, actors: Array) -> void:
	for f in fighters:
		if str(f.character) != "claude" or f.slot >= actors.size() or actors[f.slot] == null:
			continue
		var actor: Node2D = actors[f.slot]
		vfx.set_base(canvas, vfx.frame_transform(f.x, f.y, f.facing))
		var thought := _thinking(f, actor)
		if thought >= THINK.x and layer in [Kit.FRONT, Kit.LIGHT]:
			_thought(canvas, layer, thought)
		var outline := 0.0
		if _awake.has(f.slot):
			var age: float = float(_awake[f.slot].age) + vfx.frac
			outline = OUTLINE * smoothstep(float(BURST) - 4.0, float(BURST) + 4.0, age)
			if age < float(CAST):
				_cast(canvas, layer, f, actor, age)
			_stay(canvas, layer, f, smoothstep(float(BURST), float(CAST), age))
		for held: Dictionary in _fading:
			if int(held.slot) == f.slot:
				outline = maxf(outline, OUTLINE * (1.0 - clampf((vfx.time - float(held.born)) / OUTLINE_FADE, 0.0, 1.0)))
		if layer == Kit.AURA and outline > 0.01:
			var flicker: int = floori(vfx.time * 14.0)
			vfx.aura(canvas, f, actor, Color(Kit.AMBER.lerp(Kit.GOLD, 0.5 + 0.5 * sin(vfx.time * 2.1)), outline * lerpf(0.8, 1.0, vfx.rand(f.slot, flicker))), f.slot * 101 + flicker, 1.4)

func _stay(canvas: Node2D, layer: int, f: RefCounted, k: float) -> void:
	if k <= 0.01:
		return
	vfx.writing_ring(canvas, layer, HALO, HALO_RADII, HALO_HEIGHT, -0.08, HALO_ALPHA * k, vfx.time * 0.35, 2)
	if layer == Kit.GLOW:
		vfx.light(canvas, Vector2(0.0, -40.0), 46.0, Color(Kit.AMBER, 0.16 * k))
	for n in range(3):
		var o := _orbit(f, n)
		var behind: bool = float(o.near) < 0.0
		if layer == (Kit.FLOOR if behind else Kit.FRONT):
			vfx.set_base(canvas, vfx.world_transform(o.at))
			vfx.page(canvas, Vector2.ZERO, posmod(int(float(o.turn) * 16.0 / TAU + n * 5), 16), 9.5 + 1.5 * float(o.near), 0.0, k * (0.75 if behind else 0.95))
			vfx.set_base(canvas, vfx.frame_transform(f.x, f.y, f.facing))

func _cast(canvas: Node2D, layer: int, f: RefCounted, actor: Node2D, age: float) -> void:
	var climb := clampf((age - 2.0) / float(BURST - 2), 0.0, 1.0)
	var gone := smoothstep(float(BURST) - 1.0, float(BURST) + 3.0, age)
	if climb <= 0.0:
		return
	vfx.writing_ring(canvas, layer, Vector2(0.0, lerpf(-2.0, -66.0, climb)), Vector2(lerpf(34.0, 20.0, climb), lerpf(9.0, 5.0, climb)), 11.0, 0.0, (1.0 - gone), age * 0.05, 0)
	if layer in [Kit.FLOOR, Kit.FRONT] and gone < 1.0:
		for n in range(SHEETS):
			var own := clampf(climb * 1.5 - n * 0.045, 0.0, 1.0)
			if own <= 0.0:
				continue
			var angle := own * 7.5 + n * TAU * 0.382
			var front := sin(angle) > 0.0
			if front == (layer == Kit.FRONT):
				vfx.page(canvas, Vector2(cos(angle) * lerpf(20.0, 34.0, own), lerpf(-3.0, -92.0, own) + sin(angle) * 6.0), posmod(int(age * 0.9) + n * 5, 16), 11.0 + 3.0 * sin(angle), angle * 0.3, (1.0 - gone) * minf(1.0, own * 6.0))
	if layer == Kit.GLOW:
		vfx.light(canvas, Vector2(0.0, -40.0), 58.0, Color(Kit.AMBER, 0.32 * climb * (1.0 - smoothstep(float(BURST), float(CAST), age))))
	if layer == Kit.LIGHT and age >= float(BURST) - 2.0 and age < float(BURST) + 7.0:
		vfx.body_flash(canvas, f, actor, Color(Kit.GOLD, 0.34 * (1.0 - (age - float(BURST) + 2.0) / 9.0)))

## Where the quill is while she thinks: at the end of the line it writes, then where the two
## draw together. Empty when she is not thinking.
func quill(f: RefCounted, actor: Node2D) -> Dictionary:
	var t := _thinking(f, actor)
	if t < 0.0 or t >= ANSWER:
		return {}
	var span := (THINK.y - THINK.x) * 0.5
	var n := 0 if t < THINK.x + span else 1
	var head := clampf((t - THINK.x - n * span) / span, 0.0, 1.0)
	return {"at": _written(n, head, 1.0, t).lerp(_star_at(), smoothstep(ANSWER - 9.0, ANSWER, t)) + Vector2(0.0, 2.0 + sin(t * 1.1) * 1.4), "angle": sin(t * 0.9) * 0.12, "rate": 18.0}

## Point `s` of what is written of line `n` up to `head`.
func _written(n: int, head: float, s: float, t: float) -> Vector2:
	return Vector2(20.0 + 50.0 * s * head, -78.0 + n * 12.0 + sin(s * 3.0 + t * 0.05) * 1.6)

## Two lines the quill writes in the air while she thinks; they draw together into the star.
func _thought(canvas: Node2D, layer: int, t: float) -> void:
	var gather := smoothstep(ANSWER - 9.0, ANSWER, t)
	if gather >= 1.0:
		return
	for n in range(2):
		var span := (THINK.y - THINK.x) * 0.5
		var head := clampf((t - THINK.x - n * span) / span, 0.0, 1.0)
		if head <= 0.01:
			continue
		var points := PackedVector2Array()
		var widths := PackedFloat32Array()
		var tint := PackedColorArray()
		for i in range(21):
			var s := i / 20.0
			points.append(_written(n, head, s, t).lerp(_star_at(), gather))
			widths.append(9.0 * (1.0 - gather * 0.8))
			tint.append(Color(1, 1, 1, smoothstep(0.0, 0.1, s) * (1.0 - gather * 0.4)))
		vfx.writing(canvas, points, widths, tint, Color(Kit.SEPIA, 0.5) if layer == Kit.FRONT else Color(1, 1, 1, 0.9), n, 0.0, head * 0.55)

## Whether 言灵·长思 is drawn for `slot` (tests).
func showing(slot: int) -> bool:
	return _awake.has(slot)

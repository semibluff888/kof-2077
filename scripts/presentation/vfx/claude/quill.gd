extends RefCounted
## Claude's quill. She never holds it: it hangs with its nib at the fingertips of her writing
## hand (art/characters/claude/hand-tracks.json), follows that hand through every drawing, runs
## ahead of it along a stroke (Technique.quill), and leaves a short line of light wherever it
## moves fast. Standing, it writes a small flourish in the air. Knocked about it drifts behind
## her shoulder; when she is knocked out it sinks to the floor like a feather.
const Kit = preload("res://scripts/presentation/vfx/claude/kit.gd")
const Ribbon = preload("res://scripts/presentation/vfx/vfx_ribbon.gd")
## How tall it is drawn (world units) and where the nib is in the picture (fractions).
const HEIGHT := 15.0
const NIB := Vector2(0.039, 0.98)
## Seconds its line of light lasts, and the longest step that still joins on (a turn, a new
## round: no line across the stage).
const TRAIL := 0.15
const JUMP := 46.0
const TRAIL_WIDTH := 4.2
## The ink she writes in the air while she waits, from the nib, and how long one flourish lasts.
const FLOURISH: Array[Vector2] = [Vector2(0, 0), Vector2(2.2, 0.2), Vector2(4.6, -1.4), Vector2(7.0, -2.2), Vector2(8.8, -1.6), Vector2(8.6, -0.5), Vector2(7.2, 0.0), Vector2(6.0, -0.2)]
const FLOURISH_TIME := 3.4
## How it sinks once she is out: units a second, the sway, and the angle it comes to lie at.
const SINK := 46.0
const SWAY := 9.0
const LYING := 1.05

var vfx: Node2D
## By slot: {"at" (fighter-local), "angle", "trail": [{"at" (world), "born"}], "led"
## (a technique moves it), "fall": {}}.
var held: Dictionary = {}

func reset() -> void:
	held.clear()

func advance(delta: float) -> void:
	for f in vfx.combat.fighters:
		if str(f.character) != "claude" or f.slot >= vfx.actors.size() or vfx.actors[f.slot] == null:
			held.erase(f.slot)
			continue
		var goal := _goal(f, vfx.actors[f.slot])
		var state: Dictionary = held.get(f.slot, {"at": goal.at, "angle": goal.angle, "trail": [], "fall": {}, "led": false})
		if f.hp <= 0:
			_sink(f, state, delta)
		else:
			state.fall = {}
			# Only a stroke leaves light: not the way out to where it starts, nor the way back.
			var led: bool = goal.get("led", false)
			if led and not state.led:
				state.trail.clear()
			state.led = led
			var weight := 1.0 - exp(-delta * float(goal.rate))
			state.at = Vector2(state.at).lerp(goal.at, weight)
			state.angle = lerp_angle(float(state.angle), float(goal.angle), weight)
		held[f.slot] = state
		_mark(state, _world(f, state))

func _world(f: RefCounted, state: Dictionary) -> Vector2:
	return state.fall.at if not state.fall.is_empty() else Vector2(f.x + state.at.x * f.facing, f.y + state.at.y)

func _mark(state: Dictionary, now: Vector2) -> void:
	var trail: Array = state.trail
	if not trail.is_empty() and now.distance_to(trail[-1].at) > JUMP:
		trail.clear()
	if state.led and (trail.is_empty() or now.distance_to(trail[-1].at) > 0.4):
		trail.append({"at": now, "born": vfx.time})
	while not trail.is_empty() and vfx.time - float(trail[0].born) > TRAIL:
		trail.pop_front()

func _sink(f: RefCounted, state: Dictionary, delta: float) -> void:
	if state.fall.is_empty():
		state.fall = {"at": Vector2(f.x + state.at.x * f.facing, f.y + state.at.y), "age": 0.0, "side": float(f.facing)}
	var fall: Dictionary = state.fall
	var floor_y: float = vfx.combat.FLOOR_Y - 1.5
	if fall.at.y >= floor_y:
		fall.at.y = floor_y
		state.angle = lerp_angle(float(state.angle), LYING, 1.0 - exp(-delta * 9.0))
		return
	fall.age += delta
	fall.at += Vector2(cos(float(fall.age) * 4.6) * SWAY * 2.0, SINK * minf(1.0, float(fall.age) * 2.4)) * delta
	state.angle = 0.5 + sin(float(fall.age) * 4.6) * 0.55

func _goal(f: RefCounted, actor: Node2D) -> Dictionary:
	var move: Resource = f.move
	if vfx.handles(move) and vfx.combat.presents_attack(f.slot):
		var led: Dictionary = vfx.technique(move).quill(f, actor)
		if not led.is_empty():
			led["led"] = true
			return led
	var thinking: Dictionary = vfx.long_thought.quill(f, actor)
	if not thinking.is_empty():
		return thinking
	var bob: float = sin(vfx.time * 2.4)
	if f.state in ["hit", "knockdown", "thrown"] or f.roll_frame >= 0:
		return {"at": Vector2(-16, -64 + bob * 1.6), "angle": -0.5, "rate": 7.0}
	var tip: Vector2 = vfx.hand(actor, actor.clip, actor.frame_index)
	if tip == Vector2.INF:
		tip = Vector2(9.7, -60.4)
	var writing: bool = move != null and move.is_super()
	return {"at": tip + Vector2(0, bob * (0.0 if writing else 0.25)), "angle": sin(vfx.time * (9.0 if writing else 1.7)) * (0.16 if writing else 0.05), "rate": 46.0 if writing else 26.0}

## The nib of `slot`'s quill, fighter-local, or Vector2.INF.
func nib(slot: int) -> Vector2:
	return held[slot].at if held.has(slot) else Vector2.INF

## Whether `slot`'s quill has come to lie on the floor (tests).
func fallen(slot: int) -> bool:
	return held.has(slot) and not held[slot].fall.is_empty() and held[slot].fall.at.y >= vfx.combat.FLOOR_Y - 2.0

func draw(canvas: Node2D, layer: int) -> void:
	if not layer in [Kit.FRONT, Kit.LIGHT]:
		return
	for slot: int in held:
		var f = vfx.combat.fighters[slot]
		var state: Dictionary = held[slot]
		var at := _world(f, state)
		if layer == Kit.LIGHT:
			_trail(canvas, state.trail)
			if state.fall.is_empty():
				vfx.set_base(canvas, vfx.world_transform(at, f.facing))
				vfx.light(canvas, Vector2.ZERO, 4.6, Color(Kit.GOLD, 0.42))
				if f.move == null and f.state in ["idle", "walk"] and vfx.combat.phase != "intro":
					_flourish(canvas)
			continue
		var art: Texture2D = vfx.quill_art
		var size := Vector2(art.get_width(), art.get_height()) * HEIGHT / art.get_height()
		vfx.set_base(canvas, vfx.world_transform(at, f.facing) * Transform2D(float(state.angle), Vector2.ZERO))
		canvas.draw_texture_rect(art, Rect2(-size * NIB, size), false)

## The line of light behind a nib that moves fast: none while it only hangs there.
func _trail(canvas: Node2D, trail: Array) -> void:
	if trail.size() < 3:
		return
	var points := PackedVector2Array()
	var length := 0.0
	for n in range(trail.size()):
		points.append(trail[n].at)
		if n > 0:
			length += points[n].distance_to(points[n - 1])
	var strength := smoothstep(7.0, 24.0, length)
	if strength <= 0.01:
		return
	points = Ribbon.resample(points, 18)
	var widths := PackedFloat32Array()
	var tint := PackedColorArray()
	for n in range(points.size()):
		var s := n / float(points.size() - 1)
		widths.append(TRAIL_WIDTH * (0.25 + 0.75 * s) * strength)
		tint.append(Color(1, 1, 1, strength * s))
	vfx.set_base(canvas, vfx.world_transform(Vector2.ZERO))
	vfx.strip(canvas, points, widths, tint, "light", 0)

## The line of light it writes and lets fade while she stands (base at the nib).
func _flourish(canvas: Node2D) -> void:
	var k := fposmod(vfx.time, FLOURISH_TIME) / FLOURISH_TIME
	var head := smoothstep(0.0, 0.42, k)
	var fade := (1.0 - smoothstep(0.55, 0.95, k)) * 0.9
	if head < 0.04 or fade < 0.02:
		return
	var points := PackedVector2Array()
	var widths := PackedFloat32Array()
	var tint := PackedColorArray()
	var last := FLOURISH.size() - 1
	for n in range(29):
		var u := n / 28.0 * head * last
		var i := mini(int(u), last - 1)
		points.append(FLOURISH[i].cubic_interpolate(FLOURISH[i + 1], FLOURISH[maxi(i - 1, 0)], FLOURISH[mini(i + 2, last)], u - i))
		widths.append(0.34 + 0.36 * sin(PI * n / 28.0))
		tint.append(Color(Kit.GOLD, fade * (0.35 + 0.65 * n / 28.0)))
	Ribbon.draw(canvas, points, widths, tint)

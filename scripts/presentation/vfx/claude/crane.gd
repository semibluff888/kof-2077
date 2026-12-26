extends "res://scripts/presentation/vfx/claude/technique.gd"
## 寓言·千纸鹤 (623A/C): she kneels to a sheet on the floor and throws her arm up; the sheet
## folds itself into cranes that spiral up round the column of the blow, each drawing a thread
## of light and a hair of ink, and fly off over its top.

const AXIS := 32.0
const RADIUS := 19.0
const SQUASH := 0.32
## Frames before the first active one that the cranes set off, and after the last that they go.
const EARLY := 3.0
const AFTER := 13.0
const TURNS := 1.15
const SIZE := 25.0

func _count(move: Resource) -> int:
	return 5 if heavy(move) else 4

## Crane `n` at climb `k` (0 floor, 1 over the top): position, depth and heading, fighter-local.
func _crane(move: Resource, n: int, k: float) -> Dictionary:
	var top: float = -(move.box.size.y + 12.0)
	var own := clampf(k * 1.25 - n * 0.07, 0.0, 1.2)
	var angle := own * TURNS * TAU + n * TAU / _count(move) + 0.4
	var radius := RADIUS * (0.55 + 0.45 * minf(own * 2.0, 1.0)) * (1.0 + 0.7 * maxf(own - 0.85, 0.0))
	var at := Vector2(AXIS + cos(angle) * radius, lerpf(-4.0, top, own) + sin(angle) * radius * SQUASH)
	return {"at": at, "near": sin(angle), "toward": -signf(sin(angle)) if absf(sin(angle)) > 0.05 else 1.0, "own": own}

func _climb(f: RefCounted, t: float) -> float:
	return (t - float(f.move.startup) + EARLY) / (float(f.move.active) + EARLY + 1.0)

func emit(f: RefCounted, actor: Node2D, tick: int) -> void:
	emit_activation(f, actor, tick)
	var move: Resource = f.move
	var seed: int = f.attack_instance * 173 + tick * 29 + f.slot * 7919
	if tick == move.startup - int(EARLY):
		vfx.scrap_burst(vfx.world(f, Vector2(24.0, -4.0)), 7, Vector2(0.0, -1.1), 60.0, seed, 1.0)
		vfx.glint_burst(vfx.world(f, Vector2(22.0, -6.0)), 34.0, 7, 0.22, seed)
		vfx.dust_burst(vfx.world(f, Vector2(24.0, 0.0)), 5, Vector2.ZERO, seed + 2, 0.8)
	if tick >= move.startup and tick < move.startup + move.active:
		var c := _crane(move, tick % _count(move), _climb(f, float(tick)))
		vfx.mote_burst(vfx.world(f, c.at), 2, Vector2(0.0, 0.6), 10.0, 50.0, seed + 3)

func draw(canvas: Node2D, layer: int, f: RefCounted, actor: Node2D) -> void:
	var move: Resource = f.move
	var t := clock(f)
	var start := float(move.startup)
	var awake: bool = actor.form_active()
	# The sheet on the floor before it folds.
	if t < start - EARLY and layer == Kit.FRONT:
		var seen := smoothstep(0.0, 3.0, t)
		vfx.page(canvas, Vector2(23.0, -3.0 - 2.0 * seen), 14, 17.0 * seen, 0.0, seen, Vector2(1.0, 0.42))
	var k := _climb(f, t)
	var gone := clampf((t - start - float(move.active)) / AFTER, 0.0, 1.0)
	if k <= 0.0 or gone >= 1.0:
		return
	k += gone * 0.55
	if layer == Kit.GLOW:
		vfx.light(canvas, Vector2(AXIS, -move.box.size.y * 0.5), 40.0, Color(Kit.tone(awake), 0.26 * (1.0 - gone)))
	if not layer in [Kit.GLOW, Kit.FRONT, Kit.LIGHT]:
		return
	for n in range(_count(move)):
		var c := _crane(move, n, k)
		if c.own <= 0.02:
			continue
		var fade := (1.0 - gone) * (1.0 - smoothstep(1.1, 1.2, float(c.own)))
		var points := PackedVector2Array()
		var widths := PackedFloat32Array()
		var tint := PackedColorArray()
		for i in range(17):
			var s := i / 16.0
			var past := _crane(move, n, maxf(k - 0.34 * (1.0 - s), 0.0))
			points.append(past.at)
			widths.append(vfx.taper(s))
			tint.append(Color(1, 1, 1, fade * s * (0.45 + 0.55 * smoothstep(-0.6, 0.5, float(past.near)))))
		if layer == Kit.FRONT:
			vfx.strip(canvas, points, vfx.scaled(widths, 6.4), tint, "ink", n, awake)
		elif layer == Kit.LIGHT:
			vfx.strip(canvas, points, vfx.scaled(widths, 7.0), tint, "light", n)
	if layer != Kit.FRONT:
		return
	var order := range(_count(move))
	order.sort_custom(func(a: int, b: int) -> bool: return float(_crane(move, a, k).near) < float(_crane(move, b, k).near))
	for n: int in order:
		var c := _crane(move, n, k)
		if c.own <= 0.02:
			continue
		var near := smoothstep(-1.0, 1.0, float(c.near))
		var fade := (1.0 - gone) * (1.0 - smoothstep(1.1, 1.2, float(c.own)))
		vfx.crane(canvas, c.at, int(t * 0.55 + n * 1.7) % 6, SIZE * (0.72 + 0.28 * near) * minf(1.0, float(c.own) * 5.0), float(c.toward), -0.62, fade, near)

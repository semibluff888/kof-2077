extends "res://scripts/presentation/vfx/lucy/technique.gd"
## 单分子线·贴地斩 (3C, low): from her low lunge the wire shoots out flat along the floor, its
## head running AHEAD past the front of the hit box (it leads her), skimming the floor in a
## spray of sparks and leaving a thin glowing scar on it; then it is reeled in.

## Where the wire leaves her hand on the lunge when the hand is not tracked, and the wire's
## height over the floor.
const HAND := Vector2(21, -5)
const SKIM := -2.5
## How far past the front of the hit box the head runs; frames it takes to shoot out.
const AHEAD := 6.0
const SHOOT := 3.0
## The scar on the floor: seconds it lasts and its width.
const SCAR := 0.45
const SCAR_WIDTH := 2.2

## The head at move time `t`, fighter-local: out from the hand along the floor to AHEAD past the
## front of the hit box, arriving on the hit frame.
func head(f: RefCounted, from: Vector2, t: float) -> Vector2:
	var move: Resource = f.move
	var out := Wire.ease_out((t - (float(move.startup) - SHOOT)) / SHOOT)
	var front: float = move.box.end.x / vfx.body_scale() + AHEAD
	return from.lerp(Vector2(front, SKIM), out)

func emit(f: RefCounted, actor: Node2D, tick: int) -> void:
	var move: Resource = f.move
	var awake: bool = actor.form_active()
	var seed: int = f.attack_instance * 167 + f.slot * 7919 + tick * 13
	var from := fingers(f, actor, HAND, tick)
	if tick == move.startup - int(SHOOT) and f.grounded:
		vfx.dust_burst(vfx.world(f, Vector2(18.0, 0.0)), 4, vfx.world_dir(f, Vector2(0.6, 0.0)), seed, 0.8)
	if tick >= move.startup - int(SHOOT) and tick <= move.startup + 1:
		var at: Vector2 = head(f, from, float(tick))
		vfx.spark_burst(vfx.world(f, Vector2(at.x, 0.0)), 3, vfx.world_dir(f, Vector2(-0.6, -0.8)), 50.0, 130.0, seed + 1, awake)
	if tick == move.startup:
		var front: float = move.box.end.x / vfx.body_scale() + AHEAD
		vfx.bursts.append({"kind": "scar", "technique": self, "at": Vector2(f.x, vfx.combat.FLOOR_Y), "age": 0.0, "life": SCAR, "facing": float(f.facing),
			"seed": seed, "awake": awake, "from": from.x * vfx.body_scale(), "to": front * vfx.body_scale()})

func draw(canvas: Node2D, layer: int, f: RefCounted, actor: Node2D) -> void:
	var move: Resource = f.move
	var awake: bool = actor.form_active()
	var t := clock(f)
	var start := float(move.startup)
	var from := fingers(f, actor, HAND)
	if t < start - SHOOT:
		return
	var tip := head(f, from, minf(t, start))
	var back := clampf((t - start - float(move.active) - 1.0) / BACK, 0.0, 1.0)
	if back >= 1.0:
		return
	if back > 0.0:
		tip = tip.lerp(from, Wire.ease_out(back))
	var length := from.distance_to(tip)
	var out := clampf((t - (start - SHOOT)) / SHOOT, 0.0, 1.0)
	var line := Wire.points(from, tip, 30, -length * 0.06 * (1.0 - out), lerpf(0.2, 0.9, out), 0.0, 1.6 * sin(PI * back), 3.0, float(f.attack_instance))
	vfx.wire(canvas, layer, line, 1.0 - smoothstep(0.7, 1.0, back), awake, f.attack_instance, (t - start) / 2.0 if t >= start and t < start + 2.0 else -1.0, 1.0 - back)

## The scar along the floor (base at her feet on the floor, mirrored to her facing).
func draw_burst(canvas: Node2D, layer: int, burst: Dictionary, k: float) -> void:
	if burst.kind != "scar" or not layer in [Kit.FLOOR, Kit.SIGIL]:
		return
	var alpha := 1.0 - smoothstep(0.3, 1.0, k)
	var points := PackedVector2Array([Vector2(float(burst.from), -0.6), Vector2(lerpf(float(burst.from), float(burst.to), 0.5), -0.8), Vector2(float(burst.to), -0.6)])
	var widths := PackedFloat32Array([0.0, SCAR_WIDTH, 0.0])
	if layer == Kit.FLOOR:
		Ribbon.draw(canvas, points, widths, PackedColorArray([Color(Kit.INK, 0.0), Color(Kit.INK, 0.35 * alpha), Color(Kit.INK, 0.0)]), vfx.band)
	else:
		var tone: Color = Kit.iris(bool(burst.awake), 0.5)
		Ribbon.draw(canvas, points, vfx._scaled(widths, 1.6), PackedColorArray([Color(tone, 0.0), Color(tone, 0.55 * alpha), Color(Kit.iris(bool(burst.awake), 1.0), 0.3 * alpha)]), vfx.band)

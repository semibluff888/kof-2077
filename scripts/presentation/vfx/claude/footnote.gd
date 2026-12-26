extends "res://scripts/presentation/vfx/claude/technique.gd"
## 脚注 (3C): she kneels, sets her fingers to the floor, and the quill shoots along it and writes
## one line right under the opponent's feet: a stroke of ink with a line of glowing handwriting
## standing on it. The writing then lifts off the floor and fades.

## Along the floor: where the line starts, how high the ink and the writing stand over it.
const FROM := 14.0
const INK_Y := -2.6
const TEXT_Y := -10.0
const TEXT_HEIGHT := 13.0
const RUN := 3.0
const REST := 4.0
const GONE := 17.0
const RISE := 9.0

func _front(move: Resource) -> float:
	return box_front(move, 0.95)

func quill(f: RefCounted, _actor: Node2D) -> Dictionary:
	var t := clock(f)
	var start := float(f.move.startup)
	if t < start - RUN - 1.0 or t > start + REST + 1.0:
		return {}
	var head := clampf((t - start + RUN) / RUN, 0.0, 1.0)
	return {"at": Vector2(lerpf(FROM, _front(f.move), head), INK_Y), "angle": 0.35, "rate": 80.0}

func emit(f: RefCounted, actor: Node2D, tick: int) -> void:
	var move: Resource = f.move
	var start: int = move.startup
	var seed: int = f.attack_instance * 131 + f.slot * 7919 + tick
	if tick > start - 3 and tick <= start:
		var x := lerpf(FROM, _front(move), float(tick - start + 3) / 3.0)
		vfx.drop_burst(vfx.world(f, Vector2(x, -3.0)), 2, vfx.world_dir(f, Vector2(0.3, -1.0)), 30.0, 90.0, seed, actor.form_active())
		vfx.dust_burst(vfx.world(f, Vector2(x, 0.0)), 2, vfx.world_dir(f, Vector2(0.5, 0.0)), seed + 1, 0.7)
	if tick >= start + int(REST) and tick < start + 12:
		vfx.mote_burst(vfx.world(f, Vector2(lerpf(FROM, _front(move), vfx.rand(seed, 1)), TEXT_Y)), 1, Vector2(0.0, -1.0), 10.0, 40.0, seed + 2)

func draw(canvas: Node2D, layer: int, f: RefCounted, actor: Node2D) -> void:
	var t := clock(f)
	var start := float(f.move.startup)
	var head := clampf((t - start + RUN) / RUN, 0.0, 1.0)
	var gone := clampf((t - start - REST) / GONE, 0.0, 1.0)
	if head <= 0.02 or gone >= 1.0:
		return
	var awake: bool = actor.form_active()
	var to := lerpf(FROM, _front(f.move), head)
	var ink := PackedVector2Array()
	var line := PackedVector2Array()
	var ink_widths := PackedFloat32Array()
	var tint := PackedColorArray()
	var widths := PackedFloat32Array()
	for n in range(25):
		var s := n / 24.0
		var x := lerpf(FROM, to, s)
		ink.append(Vector2(x, INK_Y + sin(s * PI) * -0.8))
		ink_widths.append(5.2 * vfx.taper(s) * (1.0 - 0.6 * gone))
		# The writing lifts off the floor, its far end first, like a ribbon let go.
		var lift := RISE * gone * (0.6 + 0.4 * sin(s * 7.0 + gone * 5.0))
		line.append(Vector2(x, TEXT_Y - lift))
		widths.append(TEXT_HEIGHT * smoothstep(0.0, 0.06, s))
		tint.append(Color(1, 1, 1, (1.0 - gone) * smoothstep(0.0, 0.08, s)))
	vfx.stroke(canvas, layer, ink, ink_widths, tint, awake, f.attack_instance, "ink")
	var share := head
	if layer == Kit.FRONT:
		vfx.writing(canvas, line, widths, tint, Color(Kit.SEPIA, 0.6), f.attack_instance, 0.0, share)
	elif layer == Kit.LIGHT:
		vfx.writing(canvas, line, widths, tint, Color(1, 1, 1, 0.95), f.attack_instance, 0.0, share)
	elif layer == Kit.GLOW:
		vfx.band_glow(canvas, line, 20.0, Color(Kit.AMBER, 0.24 * (1.0 - gone)))

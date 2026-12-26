extends "res://scripts/presentation/vfx/claude/technique.gd"
## 言灵·俳句 (236A/C) and 断章 (j.236A/C): the quill writes a sheet full beside her folded arm,
## and she sends it off: a page on a streak of light with a strip of its own writing fluttering
## behind it. Held (凝思) a ring of writing turns round the sheet while it grows; the finished
## page is half again as large, burns brighter and trails two strips.

const PAGE := 21.0
const LARGE := 31.0
## The sheet while it is written, and where it leaves her (fighter-local): her fingertips on the
## release drawing, which ClaudeVfx joins to the shot's own level flight.
const WRITTEN := Vector2(21.0, -56.0)
const LEAVES := Vector2(25.0, -50.6)
const AIR_WRITTEN := Vector2(20.0, -56.0)
const AIR_LEAVES := Vector2(26.0, -40.0)

static func large(move: Resource) -> bool:
	return move.projectile_hits > 1

func _air(move: Resource) -> bool:
	return str(vfx.key(move)).begins_with("j")

## How far 凝思 has come (0..1); 1 on a held page.
func focus(f: RefCounted) -> float:
	if large(f.move):
		return 1.0
	return clampf((float(f.hold_count) + vfx.frac) / maxf(1.0, float(f.move.hold_ticks)), 0.0, 1.0) if f.hold_count > 0 and f.move.hold_ticks > 0 and f.move_frame == f.move.hold_frame else 0.0

func sheet(f: RefCounted, t: float) -> Vector2:
	var start := float(f.move.startup)
	return (AIR_WRITTEN if _air(f.move) else WRITTEN).lerp(AIR_LEAVES if _air(f.move) else LEAVES, smoothstep(start - 3.0, start, t))

## Until she lets go the quill writes on the sheet, line after line.
func quill(f: RefCounted, _actor: Node2D) -> Dictionary:
	var t := clock(f)
	if t >= float(f.move.startup) - 2.0:
		return {}
	var hand := fposmod(vfx.time * 5.0, 1.0)
	var line := fposmod(floorf(vfx.time * 5.0) * 2.4, 9.0) - 4.5
	return {"at": sheet(f, t) + Vector2(lerpf(-5.0, 5.0, hand), line), "angle": sin(vfx.time * 31.0) * 0.12, "rate": 40.0}

func emit(f: RefCounted, actor: Node2D, tick: int) -> void:
	emit_activation(f, actor, tick)
	var move: Resource = f.move
	var seed: int = f.attack_instance * 179 + tick * 31 + f.slot * 7919
	if tick == move.startup:
		var way := Vector2(1.0, 0.7) if _air(move) else Vector2(1.0, 0.0)
		vfx.mote_burst(vfx.world(f, sheet(f, float(tick))), 9, vfx.world_dir(f, way), 50.0, 150.0, seed)
		vfx.glint_burst(vfx.world(f, sheet(f, float(tick))), 40.0 if large(move) else 27.0, 0 if large(move) else 1, 0.2, seed + 1)

func draw(canvas: Node2D, layer: int, f: RefCounted, actor: Node2D) -> void:
	var t := clock(f)
	var move: Resource = f.move
	if t >= float(move.startup):
		return
	var held := focus(f)
	var grown := smoothstep(0.0, 5.0, t)
	var at := sheet(f, t)
	var height := lerpf(PAGE, LARGE, held) * grown
	match layer:
		Kit.GLOW:
			vfx.light(canvas, at, height * (1.1 + 0.5 * held), Color(Kit.tone(actor.form_active()), (0.3 + 0.3 * held) * grown))
		Kit.FRONT:
			vfx.page(canvas, at, 0 if held > 0.0 else [3, 2, 1, 0][mini(int(t * 0.6), 3)], height, 0.08 * sin(vfx.time * 7.0), grown)
		Kit.LIGHT:
			vfx.light(canvas, at, height * 0.8, Color(Kit.GOLD, (0.16 + 0.22 * held) * grown))
	if held > 0.0 and layer in [Kit.SIGIL, Kit.LIGHT]:
		vfx.writing_ring(canvas, layer, at, Vector2(1.0, 0.34) * lerpf(17.0, 24.0, held), 9.0, 0.3, held * 0.95, vfx.time * 0.9, f.attack_instance)

func contact(event: Dictionary, move: Resource, attacker: RefCounted, awakened: bool) -> void:
	if event.get("projectile", false):
		vfx.page_strike(event, attacker, awakened, 1.0, 1.25 if large(move) else 1.0)
		return
	vfx.strike(event, attacker, 0.8, awakened)

func draw_shot(canvas: Node2D, layer: int, shot: Dictionary, track: Dictionary, awakened: bool) -> void:
	var move: Resource = vfx.combat.moves[str(shot.move)]
	var big := large(move)
	var height := LARGE if big else PAGE
	var held: bool = int(shot.get("pause", 0)) > 0
	var heading := Vector2(float(shot.vx), float(shot.get("vy", 0.0)))
	var tilt := atan2(heading.y, absf(heading.x)) * float(shot.facing)
	match layer:
		Kit.GLOW:
			vfx.light(canvas, Vector2.ZERO, height * 1.35, Color(Kit.tone(awakened), 0.5 if big else 0.34))
			vfx.page_trail(canvas, layer, track, height * 0.8, 0.5, awakened, int(shot.instance))
		Kit.FRONT:
			vfx.page_trail(canvas, layer, track, height * 0.36, 0.9, awakened, int(shot.instance))
			var cell: int = [1, 2, 3, 4, 3, 2][posmod(int(vfx.time * 22.0), 6)]
			var shake := sin(vfx.time * 90.0) * 0.12 if held else sin(vfx.time * 13.0) * 0.1
			vfx.page(canvas, Vector2.ZERO, cell, height, tilt + shake * float(shot.facing), 1.0, Vector2(float(shot.facing), 1.0))
		Kit.LIGHT:
			vfx.page_trail(canvas, layer, track, height * 0.5, 0.95, awakened, int(shot.instance))
			vfx.light(canvas, Vector2.ZERO, height * 0.8, Color(Kit.GOLD, 0.34 if big else 0.2))
			vfx.flutter(canvas, track, height * 0.24, height * (0.42 if big else 0.36), 0.9, int(shot.instance))
			if big:
				vfx.flutter(canvas, track, -height * 0.3, height * 0.34, 0.75, int(shot.instance) + 1)
	if big and layer in [Kit.SIGIL, Kit.LIGHT]:
		vfx.writing_ring(canvas, layer, Vector2.ZERO, Vector2(8.0, 22.0), 8.0, tilt * 0.6, 0.75, vfx.time * 1.1, int(shot.instance))

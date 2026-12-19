extends "res://scripts/presentation/vfx/lucy/technique.gd"
## 光学迷彩·瞬袭 (214B/D): she cloaks (FighterView draws her through camo.gdshader while
## CamoCloak.strength says so: near-transparent, a chromatic rim, scan lines) and dashes;
## thin streaks of refracted light peel off her as she runs. The dash cuts a single thin
## iridescent line through the opponent ("一线", like 霹雳一闪·神速's beam but a hair), which
## fades once she has stopped behind them. Just before the second blow she reappears in a
## flash, hexagonal shards falling off her, and the back kick leaves a silver crescent under
## the leg behind her. A blocked or whiffed dash jumps to its recovery: she reappears at once.

## The line's height over her feet and how far its head leads her.
const LINE_HEIGHT := -46.0
const LINE_LEAD := 10.0
const LINE_WIDTH := 2.4
## Frames the line takes to fade once she has stopped (or the dash was stopped).
const LINE_FADE := 10.0
## The back kick's bowl behind her (start under the hip, the hip, the foot), fighter-local
## (camo_strike drawings 7-8: the foot about (-44, -44)).
const BACK_KICK := [Vector2(-2, -32), Vector2(0, -46), Vector2(-44, -46)]
const KICK_THICK := 7.0
## Frames the reveal's flash lasts.
const FLASH := 5.0

## The frame each slot reappeared on, by slot: {"instance", "tick"}.
var _reveals: Dictionary = {}

func reset() -> void:
	super()
	_reveals.clear()

func emit(f: RefCounted, actor: Node2D, tick: int) -> void:
	var move: Resource = f.move
	var awake: bool = actor.form_active()
	emit_activation(f, tick, awake)
	mark_origin(f, tick, move.startup - 4)
	var seed: int = f.attack_instance * 227 + f.slot * 7919 + tick * 37
	var now := CamoCloak.strength(move, float(tick))
	var before := CamoCloak.strength(move, float(tick - 1)) if tick > 0 else 0.0
	if now > 0.3:
		# Refracted light peeling off her as she runs.
		for n in range(2):
			var at: Vector2 = vfx.world(f, Vector2(lerpf(-8.0, 10.0, vfx.rand(seed, n)), -lerpf(8.0, 74.0, vfx.rand(seed, n + 3))))
			vfx.sparks.spawn(at, vfx.world_dir(f, Vector2(-1.0, 0.0)) * lerpf(70.0, 150.0, vfx.rand(seed, n + 6)), lerpf(0.1, 0.18, vfx.rand(seed, n + 9)), 1.0, 0,
				Color(Kit.iris(awake, vfx.rand(seed, n + 12)), 0.55 * now), 0.0, 1.0, 0.0, 0.0, 0.6, 5.0)
	if before > 0.4 and now < before - 0.2 and int(_reveals.get(f.slot, {}).get("instance", -1)) != f.attack_instance:
		_reveals[f.slot] = {"instance": f.attack_instance, "tick": tick}
		vfx.shard_burst(vfx.world(f, Vector2(0.0, -42.0)), 8, Vector2(0.0, 0.3), 70.0, seed + 1, awake, 0.9)
		vfx.mote_burst(vfx.world(f, Vector2(0.0, -40.0)), 8, Vector2.ZERO, 40.0, 110.0, seed + 2, awake)

func contact(event: Dictionary, move: Resource, attacker: RefCounted, awakened: bool) -> void:
	var segment: int = int(event.get("segment", 0))
	vfx.strike(event, attacker, 1.0 if segment > 0 else 0.75, awakened)
	if segment == 0 and event.type == "hit":
		vfx.glitch_burst(int(event.defender), 0.1, 0.8, attacker.attack_instance * 31 + 5, awakened)

func draw(canvas: Node2D, layer: int, f: RefCounted, actor: Node2D) -> void:
	var move: Resource = f.move
	var awake: bool = actor.form_active()
	var t := clock(f)
	var light := activation_strength(t)
	if light > 0.0:
		vfx.activation(canvas, layer, f, actor, light * 0.6, awake)
	_line(canvas, layer, f, move, t, awake)
	var held: Dictionary = _reveals.get(f.slot, {})
	if int(held.get("instance", -1)) == f.attack_instance and layer == Kit.LIGHT:
		var since := t - float(held.tick)
		if since >= 0.0 and since < FLASH:
			vfx.body_flash(canvas, f, actor, Color(Kit.WHITE.lerp(Kit.accent(awake), since / FLASH), 0.55 * (1.0 - since / FLASH)))
	if f.rushing() and starts(move).size() > 1:
		var hit := float(starts(move)[1])
		var head := cut_head(t, hit, KICK_LEAD)
		var tail := cut_tail(t, hit, 1.0, KICK_FADE)
		if head > 0.0 and tail < 1.0:
			vfx.arc_stroke(canvas, layer, swing(BACK_KICK, KICK_THICK), head, tail, 1.0, awake, f.attack_instance)

## The thin line the dash cuts, from where it began to just ahead of her, at chest height.
func _line(canvas: Node2D, layer: int, f: RefCounted, move: Resource, t: float, awake: bool) -> void:
	if not layer in [Kit.GLOW, Kit.FRONT, Kit.LIGHT] or t < float(move.startup) - 3.0:
		return
	var stop := float(move.cross_turn) if f.rushing() else float(move.startup)
	if not f.rushing() and f.connected:
		stop = t
	var fade := 1.0 - clampf((t - stop - 2.0) / LINE_FADE, 0.0, 1.0)
	if fade <= 0.0:
		return
	var origin := origin_local(f, LINE_HEIGHT)
	var head := Vector2(LINE_LEAD * (1.0 - clampf((t - stop) / 3.0, 0.0, 1.0)), LINE_HEIGHT)
	if head.x - origin.x < 4.0:
		return
	var points := PackedVector2Array()
	var widths := PackedFloat32Array()
	var tint := PackedColorArray()
	for n in range(16):
		var s := float(n) / 15.0
		points.append(origin.lerp(head, s))
		widths.append(LINE_WIDTH * lerpf(0.4, 1.0, smoothstep(0.0, 0.3, s)) * lerpf(1.0, 0.5, smoothstep(0.85, 1.0, s)) * lerpf(0.5, 1.0, fade))
		tint.append(Color(1, 1, 1, fade * smoothstep(0.0, 0.15, s)))
	vfx.stroke(canvas, layer, points, widths, tint, awake, f.attack_instance, "wire")

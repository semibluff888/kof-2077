extends "res://scripts/presentation/vfx/technique_base.gd"
## One of Akaza's rebuilt techniques. AkazaVfx calls these hooks; the shared ones are in
## technique_base.gd.
const Kit = preload("res://scripts/presentation/vfx/akaza/kit.gd")
## Frames the red start-up of a special lasts.
const ACTIVATION := 7.0

## A projectile of this move moved one tick: `shot` is a copy of its combat state.
func emit_shot(_shot: Dictionary, _awakened: bool) -> void:
	pass

## A projectile of this move vanished without striking anyone (floor, range, clash).
func shot_ended(_shot: Dictionary, _awakened: bool) -> void:
	pass

## A live projectile, with the canvas in its local units (+x along its facing).
func draw_shot(_canvas: Node2D, _layer: int, _shot: Dictionary, _awakened: bool) -> void:
	pass

## The red start-up flash (a short 0..1 envelope over the first frames).
func activation_strength(t: float) -> float:
	if t >= ACTIVATION:
		return 0.0
	return smoothstep(0.0, 1.5, t + 1.0) * (1.0 - smoothstep(ACTIVATION * 0.45, ACTIVATION, t))

## Red sparks and ink flung off the start-up, on its first ticks.
func emit_activation(f: RefCounted, tick: int, centre: Vector2 = Vector2(0.0, -40.0)) -> void:
	if tick > 1:
		return
	var seed: int = f.attack_instance * 211 + f.slot * 7919 + tick * 13
	vfx.spark_burst(vfx.world(f, centre), 10, Vector2(0.0, -0.4), 60.0, 170.0, seed, Kit.RED_HOT)

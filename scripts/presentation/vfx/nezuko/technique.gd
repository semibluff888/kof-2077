extends "res://scripts/presentation/vfx/technique_base.gd"
## One of Nezuko's rebuilt techniques. NezukoVfx calls these hooks; the shared ones are in
## technique_base.gd.
const Kit = preload("res://scripts/presentation/vfx/nezuko/kit.gd")
## Frames the blood-gathering start-up of a special lasts.
const ACTIVATION := 7.0

func fit(f: RefCounted, normal: Variant, demon: Variant) -> Variant:
	return demon if vfx.demon_art(f) else normal

## The blood-gathering start-up (a short 0..1 envelope over the first frames).
func activation_strength(t: float) -> float:
	if t >= ACTIVATION:
		return 0.0
	return smoothstep(0.0, 1.5, t + 1.0) * (1.0 - smoothstep(ACTIVATION * 0.45, ACTIVATION, t))

## Pink embers and torn flakes flung off the start-up, on its first ticks.
func emit_activation(f: RefCounted, tick: int, awake: bool, centre: Vector2 = Vector2(0.0, -40.0)) -> void:
	if tick > 1:
		return
	var seed: int = f.attack_instance * 211 + f.slot * 7919 + tick * 13
	var at: Vector2 = vfx.world(f, centre * vfx.drawn(f))
	vfx.ember_burst(at, 10, Vector2(0.0, -0.4), 60.0, 170.0, seed, awake)
	vfx.flake_burst(at, 4, 80.0, seed + 1, awake)

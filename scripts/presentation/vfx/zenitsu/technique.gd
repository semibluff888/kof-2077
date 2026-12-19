extends "res://scripts/presentation/vfx/technique_base.gd"
## One of Zenitsu's rebuilt techniques. ZenitsuVfx calls these hooks; the shared ones are
## in technique_base.gd.
const Kit = preload("res://scripts/presentation/vfx/zenitsu/kit.gd")
const Bolt = preload("res://scripts/presentation/vfx/zenitsu/bolt.gd")

## A hit or block event from this move.
func contact(event: Dictionary, move: Resource, attacker: RefCounted, awakened: bool) -> void:
	vfx.strike(event, attacker, 1.0 if move.kind in ["skill", "super", "max"] else (0.75 if move.kind == "heavy" else 0.55), awakened, move.kind != "light")

## The dash origin in the fighter's local frame (falls back to the fighter itself). His
## effects are drawn in world units, not divided by a body scale.
func origin_local(f: RefCounted, height: float) -> Vector2:
	var held: Dictionary = _origins.get(f.slot, {})
	if int(held.get("instance", -1)) != f.attack_instance:
		return Vector2(0.0, height)
	return Vector2((float(held.x) - f.x) * f.facing, float(held.y) - f.y + height)

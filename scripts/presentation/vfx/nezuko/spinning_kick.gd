extends "res://scripts/presentation/vfx/nezuko/technique.gd"
## 回旋踢 (214B/D), after the reference's roundhouse: each spinning kick sweeps a wave of pink blood
## fire round her from behind to the front, passing behind her body and coming out at the
## height of the kicking foot, inside a white arc of air, the second the larger; embers fly
## off the wave's edge.

const CENTRE := Vector2(3, -44)
const RADII := Vector2(31, 11)
const DEMON_CENTRE := Vector2(4, -46)
const DEMON_RADII := Vector2(46, 15)
## How much of the wave the fire fills.
const FLAME := 1.1

## The sweep runs round the far side of her and comes out past her front: the stretch
## before `EMERGES` is behind her body and the rest is in front of it.
class Wave extends Paths.Arc:
	const EMERGES := 0.58

	func depth(u: float) -> float:
		return u - EMERGES

func wave(f: RefCounted, index: int, move: Resource) -> Wave:
	var big := heavy(move) or index > 0
	var centre: Vector2 = fit(f, CENTRE, DEMON_CENTRE)
	var radii: Vector2 = fit(f, RADII, DEMON_RADII)
	# The wave opens out as it comes round the front, to the reach of the kick's hit box.
	var front: float = maxf(radii.x * (1.15 if big else 1.05), box_front(move) - centre.x)
	# It starts close behind her, so its first frames are not a scrap of fire out in the air.
	var path := Wave.new(centre, PI * 0.95, PI * 2.05, radii.x * (0.8 if big else 0.7), front, 18.0 if big else 14.0)
	path.squash = radii.y / radii.x
	path.tilt = -0.12
	return path

func emit(f: RefCounted, actor: Node2D, tick: int) -> void:
	var move: Resource = f.move
	var awake: bool = actor.form_active()
	var seed: int = f.attack_instance * 233 + f.slot * 7919 + tick * 59
	emit_activation(f, tick, awake)
	var list := starts(move)
	for index in range(list.size()):
		var since := tick - int(list[index])
		if since >= 0 and since < 4:
			var u := clampf((since + 1.0) / 4.0, 0.0, 1.0)
			vfx.ember_burst(vfx.world(f, wave(f, index, move).point(u, 0.0)), 4, Vector2(1.0, -0.3), 70.0, 190.0, seed + index, awake)
		if since == 0:
			vfx.dust_burst(vfx.world(f, Vector2(0.0, 0.0)), 3, Vector2.ZERO, seed + 9 + index, 0.9)

func contact(event: Dictionary, move: Resource, attacker: RefCounted, awakened: bool) -> void:
	var last: bool = int(event.get("segment", 0)) >= move.hit_count() - 1
	vfx.strike(event, attacker, 1.1 if last else 0.7, awakened)

func draw(canvas: Node2D, layer: int, f: RefCounted, actor: Node2D) -> void:
	var move: Resource = f.move
	var awake: bool = actor.form_active()
	var t := clock(f)
	var gather := activation_strength(t)
	if gather > 0.0:
		vfx.activation(canvas, layer, f, actor, gather * 0.8, f.attack_instance * 17, awake)
	# What lies behind her is drawn on the layers under the fighters, with the look of the
	# layers it would have had in front of them.
	var behind: bool = layer == Kit.FLOOR or layer == Kit.SIGIL
	var looks: Array = ([Kit.FRONT] if layer == Kit.FLOOR else [Kit.GLOW, Kit.LIGHT]) if behind else [layer]
	var side := -1.0 if behind else 1.0
	var list := starts(move)
	for index in range(list.size()):
		var since := t - float(list[index])
		var lead := clampf((since + 2.0) / 4.0, 0.0, 1.0)
		var erosion := clampf((since - 1.0) / 7.0, 0.0, 1.25)
		if lead <= 0.0 or erosion >= 1.0:
			continue
		var path := wave(f, index, move)
		for look: int in looks:
			vfx.flame_along(canvas, look, path, lead, erosion, 1.0, awake, FLAME, f.attack_instance + index, 22, side)
			vfx.crescent(canvas, look, path, lead, clampf(erosion + 0.15, 0.0, 1.0), 0.75, awake, 24, side)

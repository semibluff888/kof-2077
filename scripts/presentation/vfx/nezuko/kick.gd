extends "res://scripts/presentation/vfx/nezuko/technique.gd"
## Kicks (5B/5D, 2B/2D, jB/jD): a white crescent of displaced air along the path
## of the foot; heavies drag a tongue of pink fire along it and kick up dust at
## the planted foot, and the 2D sweep skims a flat ring and a dust trail along
## the floor.

const CURVES := {
	"body_crouch_light": [Vector2(5, -2), Vector2(18, -13), Vector2(33, -12)],
	"body_crouch_heavy": [Vector2(-25, -2), Vector2(0, -3), Vector2(32, -3)],
	"body_air_heavy": [Vector2(-7, -38), Vector2(20, -34), Vector2(25, -13)],
}
const DEMON_CURVES := {
	"body_crouch_light": [Vector2(6, -6), Vector2(20, -1), Vector2(33, -9)],
	"body_crouch_heavy": [Vector2(-26, -3), Vector2(10, -8), Vector2(42, -9)],
	"body_air_heavy": [Vector2(7, -38), Vector2(32, -22), Vector2(35, 2)],
}
## Kicks out to the side hang a shallow bowl under the extended leg (Technique.swing): [start
## under the thigh, centre of the arc above the leg, foot at full extension], the foot measured
## on the active frames. It sweeps forward and up to the toes as a pendulum does, and stays
## close under the leg from thigh to foot, so it reads as the leg's own path. Both forms' jD
## stamp downward, so they use CURVES instead.
const SWINGS := {
	"body_stand_light": [Vector2(4, -27), Vector2(5, -49), Vector2(27, -47)],
	"body_stand_heavy": [Vector2(5, -28), Vector2(3, -54), Vector2(29, -54)],
	"body_air_light": [Vector2(7, -19), Vector2(8, -41), Vector2(30, -39)],
}
const DEMON_SWINGS := {
	"body_stand_light": [Vector2(7, -32), Vector2(11, -58), Vector2(37, -52)],
	"body_stand_heavy": [Vector2(12, -34), Vector2(16, -64), Vector2(45, -56)],
	"body_air_light": [Vector2(4, -34), Vector2(8, -60), Vector2(33, -54)],
}

func path(f: RefCounted, move: Resource) -> RefCounted:
	var thickness := 13.0 if heavy(move) else 8.0
	var swings: Dictionary = fit(f, SWINGS, DEMON_SWINGS)
	if swings.has(move.clip_id()):
		return swing(swings[move.clip_id()], thickness, move)
	var table: Dictionary = fit(f, CURVES, DEMON_CURVES)
	var curve: Array = reaching(move, table[move.clip_id()])
	return Paths.Sweep.new(curve[0], curve[1], curve[2], thickness)

func sweep(move: Resource) -> bool:
	return move.clip_id() == "body_crouch_heavy"

func emit(f: RefCounted, actor: Node2D, tick: int) -> void:
	var move: Resource = f.move
	if tick != move.startup:
		return
	var awake: bool = actor.form_active()
	var seed: int = f.attack_instance * 181 + f.slot * 7919 + tick * 37
	var curve: RefCounted = path(f, move)
	var tip: Vector2 = vfx.world(f, curve.point(1.0, 0.0))
	var bias := Vector2(float(f.facing), -0.2)
	if move.clip_id() == "body_air_heavy" and vfx.demon_art(f):
		bias.y = 1.0
	vfx.ember_burst(tip, 10 if heavy(move) else 5, bias, 60.0, 170.0, seed, awake)
	if heavy(move):
		vfx.flake_burst(tip, 3, 40.0, seed + 1, awake, 10.0)
		if f.grounded:
			vfx.dust_burst(vfx.world(f, Vector2(-8.0, 0.0)), 3, Vector2(-0.3, 0.0), seed + 2, 0.9)
	if sweep(move):
		for n in range(4):
			vfx.dust_burst(vfx.world(f, Vector2(lerpf(-16.0, 56.0, n / 3.0) * vfx.drawn(f), 0.0)), 2, Vector2(0.6, 0.0), seed + 10 + n, 0.8)

func draw(canvas: Node2D, layer: int, f: RefCounted, actor: Node2D) -> void:
	var move: Resource = f.move
	var awake: bool = actor.form_active()
	var since := clock(f) - float(move.startup)
	# The drawing jumps from the raised knee to the full kick in one frame, so the trail
	# starts a frame early and has nearly reached the foot when the leg is out.
	var head := clampf((since + 2.0) / 2.5, 0.0, 1.0)
	var tail := clampf((since - 1.5) / (7.0 if heavy(move) else 5.0), 0.0, 1.25)
	if head <= 0.0 or tail >= 1.0:
		return
	var curve: RefCounted = path(f, move)
	vfx.crescent(canvas, layer, curve, head, tail, 1.0 if heavy(move) else 0.8, awake)
	if heavy(move):
		vfx.flame_along(canvas, layer, curve, head, clampf(tail + 0.15, 0.0, 1.0), 0.9, awake, 1.0, f.attack_instance)
	if sweep(move) and layer == Kit.FRONT:
		# The sweep's flat ring of air skims the floor round the planted foot.
		var k := clampf((since + 1.0) / 6.0, 0.0, 1.0)
		var size: float = vfx.drawn(f)
		vfx.ring(canvas, layer, Vector2(14.0, -1.0) * size, Vector2(lerpf(20.0, 46.0, k), lerpf(4.0, 9.0, k)) * size, 0.0, 1.0 - tail, 2.0, awake)

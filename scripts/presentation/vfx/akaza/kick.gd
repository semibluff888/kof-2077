extends "res://scripts/presentation/vfx/akaza/technique.gd"
## Kicks (5B/5D, 2B/2D, jB/jD): a white crescent of displaced air hanging close
## under the kicking leg, its sharp tip reaching the front of the hit box, with a
## stronger coloured rim on heavies; heavy ground kicks kick up dust at the
## planted foot, and the 2D sweep drags a low arc and a dust trail along the
## floor.

const SWINGS := {
	"body_stand_light": [Vector2(5, -31), Vector2(6, -58), Vector2(35, -49)],
	"body_stand_heavy": [Vector2(6, -36), Vector2(1, -68), Vector2(35, -57)],
	"body_air_light": [Vector2(6, -29), Vector2(6, -55), Vector2(33, -45)],
	"body_crouch_light": [Vector2(6, -3), Vector2(8, -30), Vector2(28, -8)],
}
## The kicks that do not swing out to the side (start, control, end): the 2D sweep skims
## the floor round his body to the toes and is stretched to the hit box (Technique.reaching);
## jD stamps down-forward along the front of the leg, from above the knee on past the foot
## in the leg's own direction (its hit box runs far ahead of the leg, so it is not stretched
## toward the front).
const CURVES := {
	"body_crouch_heavy": [Vector2(-18, -2), Vector2(8, -8), Vector2(32, -5)],
	"body_air_heavy": [Vector2(10, -37), Vector2(25, -30), Vector2(34, -9)],
}
const STAMPS := ["body_air_heavy"]

func path(move: Resource) -> RefCounted:
	var clip: String = move.clip_id()
	var thickness := 13.0 if heavy(move) else 8.0
	if SWINGS.has(clip):
		return swing(SWINGS[clip], thickness, move)
	var curve: Array = CURVES.get(clip, CURVES["body_crouch_heavy"])
	if not clip in STAMPS:
		curve = reaching(move, curve)
	return Paths.Sweep.new(curve[0], curve[1], curve[2], thickness)

func sweep(move: Resource) -> bool:
	return move.clip_id() == "body_crouch_heavy"

func emit(f: RefCounted, actor: Node2D, tick: int) -> void:
	var move: Resource = f.move
	if tick != move.startup:
		return
	var awake: bool = actor.form_active()
	var seed: int = f.attack_instance * 181 + f.slot * 7919 + tick * 37
	var curve: RefCounted = path(move)
	var tip: Vector2 = vfx.world(f, curve.point(1.0, 0.0))
	vfx.spark_burst(tip, 10 if heavy(move) else 5, Vector2(float(f.facing), -0.2), 60.0, 170.0, seed)
	if heavy(move):
		vfx.flake_burst(tip, 3, 40.0, seed + 1, awake, 10.0)
		if f.grounded:
			vfx.dust_burst(vfx.world(f, Vector2(-8.0, 0.0)), 3, Vector2(-0.3, 0.0), seed + 2, 0.9)
	if sweep(move):
		for n in range(4):
			vfx.dust_burst(vfx.world(f, Vector2(lerpf(-16.0, 56.0, n / 3.0), 0.0)), 2, Vector2(0.6, 0.0), seed + 10 + n, 0.8)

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
	vfx.crescent(canvas, layer, path(move), head, tail, 1.0 if heavy(move) else 0.8, awake)
	if sweep(move) and layer == Kit.FRONT:
		# The sweep's flat ring of air skims the floor round the planted foot.
		var k := clampf((since + 1.0) / 6.0, 0.0, 1.0)
		vfx.ring(canvas, layer, Vector2(14.0, -1.0), Vector2(lerpf(20.0, 46.0, k), lerpf(4.0, 9.0, k)), 0.0, 1.0 - tail, 2.0, awake)

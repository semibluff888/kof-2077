extends "res://scripts/presentation/vfx/yor/technique.gd"
## 荆棘·乱刺 (5A > A > C). The second blow is a backhand cut of the front stiletto: a curved
## gold needle rising from level to up and forward. The third stabs three times (5AAC, one
## hit per drawing, thorn_3 frames 3-5): the high stiletto, the low one rising under it, then
## both together (a main needle and a lighter one). Every blow sparks gold off its point.

## 5AA's cut, fighter-local (thorn_2 frames 2-3: the blade level at (16, -53) whipping up to
## (32, -66)), stretched forward to the front of the hit box.
const CUT := [Vector2(14, -50), Vector2(48, -50), Vector2(40, -72)]
const CUT_THICK := 7.0
## 5AAC's thrusts by hit, each a list of [tail at the hand, drawn tip, width, frames after the hit,
## how far the needle flashes past the tip] (thorn_3 frames 3, 4 and 5).
const THRUSTS := [
	[[Vector2(18, -52), Vector2(35, -52), 6.5, 0.0, THRUST_EXTEND]],
	[[Vector2(8, -38), Vector2(30, -42), 6.0, 0.0, THRUST_EXTEND]],
	[[Vector2(16, -48), Vector2(35, -47), 8.0, 0.0, THRUST_EXTEND], [Vector2(20, -42), Vector2(35, -44), 4.5, 1.0, SECOND_EXTEND]],
]

func cut_path(move: Resource) -> Paths.Sweep:
	return cut(reaching(move, CUT, 0.85), CUT_THICK)

## [tail, head, width] of thrust `index` of blow `segment` (5AAC).
func thrust(move: Resource, segment: int, index: int) -> Array:
	var spec: Array = THRUSTS[mini(segment, THRUSTS.size() - 1)][index]
	return [spec[0], thrust_head(move, spec[0], spec[1], float(spec[4])), float(spec[2])]

func emit(f: RefCounted, actor: Node2D, tick: int) -> void:
	var move: Resource = f.move
	var awake: bool = actor.form_active()
	var list := starts(move)
	for segment in range(list.size()):
		if tick != int(list[segment]):
			continue
		var seed: int = f.attack_instance * 173 + f.slot * 7919 + segment * 41
		var point: Vector2 = cut_path(move).point(1.0, 0.0) if move.clip_id() == "thorn_2" else thrust(move, segment, 0)[1]
		vfx.glint_burst(vfx.world(f, point), 4, vfx.world_dir(f, Vector2(1.0, -0.3)), 40.0, 130.0, seed, awake)

func draw(canvas: Node2D, layer: int, f: RefCounted, actor: Node2D) -> void:
	var move: Resource = f.move
	var awake: bool = actor.form_active()
	var t := clock(f)
	if move.clip_id() == "thorn_2":
		var start := float(move.startup)
		vfx.arc_stroke(canvas, layer, cut_path(move), cut_head(t, start, 2.0), cut_tail(t, start, 1.0, 7.0), 1.0, awake, f.attack_instance, 1.0, "needle")
		return
	var list := starts(move)
	for segment in range(list.size()):
		var lines: Array = THRUSTS[mini(segment, THRUSTS.size() - 1)]
		for index in range(lines.size()):
			var start: float = float(list[segment]) + float(lines[index][3])
			var out := cut_head(t, start, 1.0)
			var gone := cut_tail(t, start, 0.5, 6.0)
			if out <= 0.0 or gone >= 1.0:
				continue
			var line := thrust(move, segment, index)
			var tail: Vector2 = line[0]
			var head: Vector2 = tail.lerp(line[1], lerpf(0.35, 1.0, out))
			vfx.needle(canvas, layer, tail.lerp(head, gone * 0.85), head, float(line[2]) * lerpf(1.0, 0.6, gone), vfx.trail_strength(gone), awake, segment + index)

func contact(event: Dictionary, move: Resource, attacker: RefCounted, awakened: bool) -> void:
	var last: bool = int(event.get("segment", 0)) == move.hit_count() - 1
	vfx.strike(event, attacker, 0.85 if last and move.kind == "heavy" else 0.55, awakened)

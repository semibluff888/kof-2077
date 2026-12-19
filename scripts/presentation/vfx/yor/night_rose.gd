extends "res://scripts/presentation/vfx/yor/technique.gd"
## 荆棘公主·夜之蔷薇 (super, 236236A/C). Through the super freeze her eyes flash red, a ring of
## thorns grows on the floor round her feet and a crimson light gathers on her; petals stream
## off her back as she dashes in. The first three blows are stiletto thrusts (night_rose
## frames 4-6): each crosses a main needle and a lighter one on the opponent, never a mirror
## of each other. On the next two she turns right round (frames 7-8) and a crimson ribbon
## winds round her; the last is the high kick (frame 9): a big crescent out through the
## opponent, and behind the fighters a crimson rose of light bursts open, the petals flying.

const CENTRE := Vector2(0, -40)
## Her eyes on the start-up drawings (night_rose frame 0, awakening_start frames 3-4).
const EYE := Vector2(3, -65)
const SECOND_EYE := Vector2(-1.5, -65.5)
## Where the thrusts cross when the opponent is not in reach, and how far it may be.
const TARGET := Vector2(54, -40)
const REACH := 150.0
## The crossing needles of the three thrusts round the target: [from, to, width] of the main
## needle, then of the lighter one (thinner, shorter, a frame later at its own angle).
const CROSSES := [
	[[Vector2(-34, 8), Vector2(26, -8), 9.0], [Vector2(-22, -16), Vector2(14, 10), 5.0]],
	[[Vector2(-34, -12), Vector2(26, 10), 9.0], [Vector2(-20, 14), Vector2(16, -14), 5.0]],
	[[Vector2(-32, 18), Vector2(24, -20), 10.0], [Vector2(-24, -4), Vector2(16, 2), 5.5]],
]
## The turn's ribbon (frames 7-8), and the high kick: [just under the hip, the hip, the foot
## (frame 9: (38, -50))], pulled forward through the target.
const LOOP_CENTRE := Vector2(0, -42)
const LOOP_RADIUS := 26.0
const LOOP_SQUASH := 0.34
const LOOP_THICK := 7.0
const KEYS := [Vector2(6, -36), Vector2(2, -50), Vector2(38, -52)]
const KICK_THICK := 12.0
## The floor ring of thorns through the freeze: radius and width.
const RING := 40.0
const RING_THICK := 8.0
const BACK := -14.0
## The rose of light behind the fighters on the last hit: size and seconds.
const BLOOM := 100.0
const BLOOM_LIFE := 0.5

func target(f: RefCounted) -> Vector2:
	return target_local(f, TARGET, REACH)

## [tail, head, width] of needle `index` of thrust `segment`, fighter-local.
func needle_line(f: RefCounted, segment: int, index: int) -> Array:
	var c := target(f)
	var spec: Array = CROSSES[mini(segment, CROSSES.size() - 1)][index]
	return [c + Vector2(spec[0]), c + Vector2(spec[1]), float(spec[2])]

## The high kick's crescent: its foot pulled forward until it runs past the target.
func kick(f: RefCounted) -> RefCounted:
	var path := swing(KEYS, KICK_THICK)
	path.pull = maxf(target(f).x + 16.0 - KEYS[2].x, 0.0)
	path.length += path.pull * 0.7
	return path

func emit(f: RefCounted, actor: Node2D, tick: int) -> void:
	var move: Resource = f.move
	var awake: bool = actor.form_active()
	mark_origin(f, tick, 0)
	var seed: int = f.attack_instance * 701 + f.slot * 7919 + tick * 29
	if tick == 0:
		vfx.glint_burst(vfx.world(f, CENTRE), 14, Vector2.ZERO, 50.0, 160.0, seed, awake)
	if tick > 0 and tick < move.startup:
		vfx.petal_burst(vfx.world(f, Vector2(-10, -40)), 1, vfx.world_dir(f, Vector2(-1.0, -0.3)), 80.0, seed + 1, awake, 0.85)
	var list := starts(move)
	for index in range(list.size()):
		if tick != int(list[index]):
			continue
		var at: Vector2 = vfx.world(f, target(f))
		if index < CROSSES.size():
			vfx.glint_burst(at, 5, vfx.world_dir(f, Vector2(0.6, -0.4)), 60.0, 170.0, seed + index, awake)
		elif index == list.size() - 1:
			vfx.glint_burst(vfx.world(f, kick(f).point(1.0, 0.0)), 8, vfx.world_dir(f, Vector2(1.0, -0.3)), 60.0, 180.0, seed + 50, awake)

func contact(event: Dictionary, move: Resource, attacker: RefCounted, awakened: bool) -> void:
	var last: bool = int(event.get("segment", 0)) == move.hit_count() - 1
	vfx.strike(event, attacker, 1.4 if last else 0.75, awakened, last)
	if last and event.type == "hit":
		var seed: int = attacker.attack_instance * 89 + 11
		var at: Vector2 = event.position + Vector2(-float(attacker.facing) * 10.0, -6.0)
		vfx.bursts.append({"kind": "bloom", "at": at, "age": 0.0, "life": BLOOM_LIFE, "size": BLOOM, "facing": float(attacker.facing), "seed": seed, "awake": awakened,
			"cell": 0, "behind": true})
		vfx.petal_burst(event.position, 18, Vector2(float(attacker.facing) * 0.5, -0.6), 220.0, seed + 1, awakened, 1.2)

func draw(canvas: Node2D, layer: int, f: RefCounted, actor: Node2D) -> void:
	var move: Resource = f.move
	var awake: bool = actor.form_active()
	var t := clock(f)
	var age := charge_age(f)
	var held := float(move.freeze_frames + move.startup)
	if age < held + 4.0:
		# The charge: red eyes, a ring of thorns on the floor and a gathering crimson light.
		var k := smoothstep(0.0, 5.0, age) * (1.0 - smoothstep(held - 3.0, held + 4.0, age))
		vfx.activation(canvas, layer, f, actor, k * 0.6, awake, CENTRE)
		var eyes := smoothstep(0.0, 3.0, age) * (1.0 - smoothstep(float(move.freeze_frames) - 2.0, float(move.freeze_frames) + 4.0, age))
		if layer == Kit.LIGHT and eyes > 0.01:
			vfx.star(canvas, layer, EYE, 12.0, eyes, f.attack_instance, awake)
			vfx.star(canvas, layer, SECOND_EYE, 7.0, eyes * 0.6, f.attack_instance + 1, awake)
		thorn_ring(canvas, layer, RING * lerpf(0.6, 1.0, smoothstep(0.0, 8.0, age)), k, age)
	var since := t - float(move.startup)
	if since > -float(move.startup) and since < 4.0:
		var origin := origin_local(f, 0.0)
		var fade := 1.0 - smoothstep(0.0, 4.0, since)
		var from := Vector2(minf(origin.x, BACK - 30.0), -40.0)
		vfx.needle(canvas, layer, from, Vector2(BACK, -40.0), 7.0, fade * 0.7, awake, f.attack_instance)
	var list := starts(move)
	for index in range(mini(CROSSES.size(), list.size())):
		var start: float = float(list[index])
		for each in range(2):
			var at := start + float(each)
			var out := cut_head(t, at, 1.0)
			var gone := cut_tail(t, at, 1.0, 7.0)
			if out <= 0.0 or gone >= 1.0:
				continue
			var line := needle_line(f, index, each)
			var tail: Vector2 = line[0]
			var head: Vector2 = tail.lerp(line[1], lerpf(0.3, 1.0, out))
			vfx.needle(canvas, layer, tail.lerp(head, gone * 0.85), head, float(line[2]) * lerpf(1.0, 0.6, gone), vfx.trail_strength(gone), awake, index + each)
	if list.size() > CROSSES.size() + 1:
		# The turn (two blows): the ribbon winds round her once between them.
		var from_turn: float = float(list[CROSSES.size()]) - 3.0
		var to_turn: float = float(list[CROSSES.size() + 1])
		var wound := clampf((t - from_turn) / (to_turn - from_turn), 0.0, 1.0)
		wind(canvas, layer, LOOP_CENTRE, LOOP_RADIUS, LOOP_SQUASH, LOOP_THICK, wound, cut_tail(t, to_turn, 1.0, 8.0), awake, f.attack_instance + 2)
	var last: float = float(list[list.size() - 1])
	var head_u := cut_head(t, last, KICK_LEAD + 0.5)
	var tail_u := cut_tail(t, last, 2.0, 12.0)
	if head_u > 0.0 and tail_u < 1.0:
		vfx.arc_stroke(canvas, layer, kick(f), head_u, tail_u, 1.0, awake, f.attack_instance + 3)

## The ring of thorns on the floor round her feet (FLOOR with its glow on SIGIL, fighter-local):
## a thorny vine laid in a flat ellipse, turning slowly.
func thorn_ring(canvas: Node2D, layer: int, radius: float, alpha: float, age: float) -> void:
	if alpha <= 0.01:
		return
	var points := PackedVector2Array()
	var widths := PackedFloat32Array()
	var tint := PackedColorArray()
	var turn := age * 0.02
	for n in range(41):
		var a := turn + TAU * n / 40.0
		points.append(Vector2(cos(a) * radius, -1.0 + sin(a) * radius * Kit.FLOOR_SQUASH))
		widths.append(RING_THICK * lerpf(0.7, 1.0, 0.5 + 0.5 * sin(a)))
		tint.append(Color(1, 1, 1, alpha))
	vfx.thorn_vine(canvas, layer, Kit.FLOOR, points, widths, tint, 1, RING_THICK * 7.0)

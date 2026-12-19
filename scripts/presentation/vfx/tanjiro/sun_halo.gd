extends "res://scripts/presentation/vfx/tanjiro/technique.gd"
## 碧罗之天 (MAX): pure Hinokami Kagura in either form, eight cuts in one dance
## (art/characters/tanjiro/sequences.json "hinokami_kagura"). Sun heat gathers through
## the super freeze and a gold flare marks the release; then every cut leaves its own
## stroke of sun flame (white-yellow core, orange body, red rim) where it was drawn:
## the Dance's wide horizontal crescent, the overhead chop, the turning cut's slanted ring
## round the body (far half behind both fighters), the Sunflower Thrust's flame spear with a
## sunflower bloom, the three tilted rings of the 碧罗之天 leap, the landing sweep
## along the floor and the rising finisher. Each stroke burns, cools to a thin
## crimson band and breaks into crimson flame pieces and embers from its tail, so a
## few always overlap while the next is drawn. The blade carries flame throughout.

## One stroke per cut, in fighter-local units at the frame of its first tick. `at` is
## the move frame its head starts on, `draw` the frames it takes to reach full
## length; `from`/`to` are angles on the ellipse (`radius`, `squash`, then `tilt`), or
## the spear's start and end. `tongues` lets flame lick off the outer edge, `edge`
## adds a bright cut line; "spin" splits into a far half behind the fighters and a
## near half in front. Strokes stay slim so his drawings read through them.
const STROKES := [
	# Dance (Enbu): a wide flat crescent swept from behind, over the front and down.
	{"kind": "crescent", "segment": 0, "at": 10, "draw": 4.0, "centre": Vector2(22, -44), "radius": 58.0, "squash": 0.36, "tilt": -0.18,
		"from": -2.7, "to": 0.75, "thick": 18.0, "tongues": true, "edge": true},
	# The overhead chop: from above the head down to the floor in front.
	{"kind": "crescent", "segment": 1, "at": 19, "draw": 3.0, "centre": Vector2(16, -36), "radius": 44.0, "squash": 0.9, "tilt": 0.0,
		"from": -2.0, "to": 1.1, "thick": 16.0, "tongues": true, "edge": true},
	# The turning cut: a slanted ring once round the body.
	{"kind": "spin", "segment": 2, "at": 27, "draw": 5.0, "centre": Vector2(8, -34), "radius": 54.0, "squash": 0.24, "tilt": -0.14,
		"from": -2.8, "to": -2.8 + TAU * 1.12, "thick": 12.0, "tongues": false, "edge": false},
	# Sunflower Thrust: a flame spear thrust through the opponent, a sunflower opening on it.
	{"kind": "spear", "segment": 3, "at": 36, "draw": 2.0, "start": Vector2(4, -40), "end": Vector2(120, -41), "bloom": Vector2(60, -41),
		"thick": 18.0, "tongues": false, "edge": true},
	# 碧罗之天: the leap's forward flip draws three tilted rings, inner and outer late.
	{"kind": "ring", "segment": 4, "at": 45, "draw": 6.0, "centre": Vector2(30, -50), "radius": 58.0, "squash": 0.66, "tilt": -0.25,
		"from": -2.3, "to": -2.3 + TAU * 1.05, "thick": 16.0, "tongues": true, "edge": false},
	{"kind": "ring", "segment": 4, "at": 47, "draw": 5.0, "centre": Vector2(28, -48), "radius": 42.0, "squash": 0.7, "tilt": -0.16,
		"from": -2.6, "to": -2.6 + TAU * 0.85, "thick": 7.0, "tongues": false, "edge": false},
	{"kind": "ring", "segment": 5, "at": 49, "draw": 6.0, "centre": Vector2(34, -52), "radius": 74.0, "squash": 0.6, "tilt": -0.32,
		"from": -1.9, "to": -1.9 + TAU, "thick": 9.0, "tongues": false, "edge": false},
	# The landing sweep: a low crescent skimming the floor, fire along the boards.
	{"kind": "sweep", "segment": 6, "at": 56, "draw": 3.0, "centre": Vector2(26, -16), "radius": 66.0, "squash": 0.2, "tilt": 0.0,
		"from": PI + 0.15, "to": -0.25, "thick": 14.0, "tongues": false, "edge": true},
	# The rising finisher: from low in front up over the head.
	{"kind": "crescent", "segment": 7, "at": 62, "draw": 4.0, "centre": Vector2(10, -38), "radius": 52.0, "squash": 1.0, "tilt": 0.0,
		"from": 0.7, "to": -2.5, "thick": 21.0, "tongues": true, "edge": true},
]
const CRIMSON := Color(0.86, 0.22, 0.18)
## Contact bursts by segment: small through the dance so the cuts read, bigger for
## the leap and biggest for the finisher.
const CONTACT_SCALE := [0.45, 0.45, 0.5, 0.55, 0.55, 0.55, 0.5, 0.95]

## A turning ring: the lower half of the ellipse is the near side.
class Spin extends Paths.Arc:
	func _init(centre: Vector2, from_angle: float, to_angle: float, from_radius: float, to_radius: float, thickness: float) -> void:
		super(centre, from_angle, to_angle, from_radius, to_radius, thickness)

	func depth(u: float) -> float:
		return sin(lerpf(a0, a1, u))

func path(spec: Dictionary) -> Paths.Path:
	if spec.kind == "spear":
		var start: Vector2 = spec.start
		var end: Vector2 = spec.end
		return Paths.Sweep.new(start, start.lerp(end, 0.5) + Vector2(0, -2), end, spec.thick)
	var from: float = spec.from
	var to: float = spec.to
	var radius: float = spec.radius
	var arc: Paths.Arc = Spin.new(spec.centre, from, to, radius, radius, spec.thick) if spec.kind == "spin" else Paths.Arc.new(spec.centre, from, to, radius, radius, spec.thick)
	arc.squash = spec.squash
	arc.tilt = spec.tilt
	arc.profile = "ring" if spec.kind in ["ring", "spin"] else "crescent"
	return arc

func head(t: float, spec: Dictionary) -> float:
	return clampf((t - float(spec.at) + 0.6) / float(spec.draw), 0.0, 1.0)

## 0 burning, 1 cooled to a thin crimson band.
func cool(t: float, spec: Dictionary) -> float:
	return clampf((t - float(spec.at) - float(spec.draw) - 3.0) / 8.0, 0.0, 1.0)

func tail(t: float, spec: Dictionary) -> float:
	return clampf((t - float(spec.at) - float(spec.draw) - 5.0) / 14.0, 0.0, 1.25)

## Where stroke `k` was drawn: the fighter on the stroke's first tick, recorded as it
## was emitted, so the stroke stays there while he moves on.
func stroke_frame(f: RefCounted, k: int) -> Dictionary:
	var held: Dictionary = _anchors.get(f.slot, {})
	if int(held.get("instance", -1)) == f.attack_instance and held.strokes.has(k):
		return held.strokes[k]
	return {"x": f.x, "y": f.y, "facing": f.facing}

## Records the stroke frames and, on the last active tick, the move's own anchor.
func remember(f: RefCounted, tick: int) -> void:
	var held: Dictionary = _anchors.get(f.slot, {})
	if int(held.get("instance", -1)) != f.attack_instance:
		held = {"instance": f.attack_instance, "x": f.x, "y": f.y, "facing": f.facing, "strokes": {}}
		_anchors[f.slot] = held
	for k in range(STROKES.size()):
		if tick == int(STROKES[k].at):
			held.strokes[k] = {"x": f.x, "y": f.y, "facing": f.facing}
	if tick == f.move.startup + f.move.active - 1:
		held.x = f.x
		held.y = f.y
		held.facing = f.facing

func emit(f: RefCounted, actor: Node2D, tick: int) -> void:
	var move: Resource = f.move
	var seed: int = f.attack_instance * 163 + f.slot * 7919 + tick * 31
	var start: int = move.startup
	remember(f, tick)
	if tick < start - 1:
		# Embers drawn in toward the blade.
		var held: PackedVector2Array = vfx.blade(actor, actor.move_clip_frame(tick) if actor.clip == move.clip_id() else actor.frame_index)
		var target := held[1] if held.size() == 2 else Vector2(10, -50)
		for n in range(2):
			var offset := Vector2.from_angle(vfx.rand(seed, n) * TAU) * lerpf(16.0, 30.0, vfx.rand(seed, n + 3))
			vfx.embers.spawn(vfx.world(f, target + offset), vfx.world_dir(f, -offset) / 0.3, 0.3, lerpf(3.0, 5.0, vfx.rand(seed, n + 5)), Kit.SUN_SPARK_CELLS[n % 4], Color.WHITE)
		return
	var t := float(tick)
	if tick == start - 1:
		vfx.ember_burst(vfx.world(f, Vector2(10, -44)), 24, 150.0, seed + 1)
		vfx.petal_burst(vfx.world(f, Vector2(10, -44)), 8, 100.0, seed + 2)
	for k in range(STROKES.size()):
		var spec: Dictionary = STROKES[k]
		if t < float(spec.at) - 0.5 or t > float(spec.at) + float(spec.draw) + 24.0:
			continue
		var at := stroke_frame(f, k)
		var stroke := path(spec)
		var lead := head(t, spec)
		var heat := cool(t, spec)
		var erosion := tail(t, spec)
		var base: int = seed + k * 101
		if lead > 0.0 and lead < 1.0:
			# Flame thrown off the head of the stroke as it is drawn.
			var tip: Vector2 = stroke.point(lead, stroke.width(lead) * 0.3)
			for n in range(3):
				var velocity := Vector2.from_angle(stroke.angle(lead) + (vfx.rand(base, n) - 0.5) * 1.2) * lerpf(60.0, 170.0, vfx.rand(base, n + 4))
				vfx.embers.spawn(vfx.world(at, tip), vfx.world_dir(at, velocity), lerpf(0.3, 0.5, vfx.rand(base, n + 6)), lerpf(4.0, 8.0, vfx.rand(base, n + 8)),
					Kit.SUN_TONGUE_CELLS[(tick + n + k) % Kit.SUN_TONGUE_CELLS.size()], Color.WHITE, -60.0, 1.5, vfx.rand(base, n + 9) * TAU, 6.0, 0.6)
		if tick == int(spec.at) + int(ceil(float(spec.draw))):
			_landed(spec, stroke, at, base)
		if heat > 0.3 and erosion < 1.0 and float(spec.thick) >= 12.0:
			# Cooling strokes shed crimson flame pieces, densest where they erode.
			for n in range(2):
				var u := clampf(erosion + 0.25 * vfx.rand(base, n + 40), 0.0, 1.0)
				var spot: Vector2 = stroke.point(u, stroke.width(u) * (vfx.rand(base, n + 41) - 0.5))
				vfx.petals.spawn(vfx.world(at, spot), vfx.world_dir(at, Vector2(lerpf(-30.0, 30.0, vfx.rand(base, n + 42)), -lerpf(20.0, 60.0, vfx.rand(base, n + 43)))),
					lerpf(0.45, 0.7, vfx.rand(base, n + 44)), lerpf(4.0, 7.0, vfx.rand(base, n + 45)), Kit.FLAME_CELLS[(tick + n) % Kit.FLAME_CELLS.size()], Color.WHITE,
					-30.0, 1.4, vfx.rand(base, n + 46) * TAU, 4.0, 0.7)

## The tick a stroke reaches full length: the spear's bloom bursts, the sweep throws
## embers along the floor, the finisher sends a fountain of flame up.
func _landed(spec: Dictionary, stroke: Paths.Path, at: Dictionary, seed: int) -> void:
	match spec.kind:
		"spear":
			var bloom: Vector2 = spec.bloom
			vfx.ember_burst(vfx.world(at, bloom), 22, 170.0, seed + 60)
			vfx.bursts.append({"kind": "ring", "at": vfx.world(at, bloom), "age": 0.0, "life": 0.2, "size": 30.0, "tone": Color(1.0, 0.62, 0.22)})
		"sweep":
			for n in range(14):
				var x := lerpf(-10.0, 96.0, vfx.rand(seed, n + 70))
				vfx.embers.spawn(vfx.world(at, Vector2(x, -2.0)), vfx.world_dir(at, Vector2(lerpf(20.0, 120.0, vfx.rand(seed, n + 71)), -lerpf(40.0, 140.0, vfx.rand(seed, n + 72)))),
					lerpf(0.35, 0.6, vfx.rand(seed, n + 73)), lerpf(4.0, 8.0, vfx.rand(seed, n + 74)), Kit.SUN_TONGUE_CELLS[n % Kit.SUN_TONGUE_CELLS.size()], Color.WHITE,
					-50.0, 1.6, vfx.rand(seed, n + 75) * TAU, 6.0, 0.6)
		"crescent":
			if int(spec.segment) == 7:
				var top: Vector2 = stroke.point(0.85, 0.0)
				for n in range(26):
					var velocity := Vector2(lerpf(-60.0, 60.0, vfx.rand(seed, n + 80)), -lerpf(120.0, 280.0, vfx.rand(seed, n + 81)))
					vfx.embers.spawn(vfx.world(at, top + Vector2(lerpf(-20.0, 30.0, vfx.rand(seed, n + 82)), 0.0)), vfx.world_dir(at, velocity),
						lerpf(0.4, 0.7, vfx.rand(seed, n + 83)), lerpf(5.0, 10.0, vfx.rand(seed, n + 84)), Kit.SUN_TONGUE_CELLS[n % Kit.SUN_TONGUE_CELLS.size()], Color.WHITE,
						-40.0, 1.3, vfx.rand(seed, n + 85) * TAU, 6.0, 0.6)
				vfx.petal_burst(vfx.world(at, top), 14, 120.0, seed + 86)

func contact(event: Dictionary, move: Resource, attacker: RefCounted, _hybrid: bool) -> void:
	var segment := clampi(int(event.get("segment", 0)), 0, CONTACT_SCALE.size() - 1)
	vfx.sun_contact(event, attacker, CONTACT_SCALE[segment] if move.hit_count() == CONTACT_SCALE.size() else 1.25)

func draw(canvas: Node2D, layer: int, f: RefCounted, actor: Node2D) -> void:
	var move: Resource = f.move
	var t := clock(f)
	var start := float(move.startup)
	if t < start + 1.5:
		_draw_charge(canvas, layer, f, actor, t - start)
	if t >= start - 1.0 and t < start + move.active:
		vfx.set_base(canvas, vfx.frame_transform(f.x, f.y, f.facing))
		_blade_fire(canvas, layer, actor, clampf((t - start + 1.0) / 2.0, 0.0, 1.0) * (1.0 - clampf((t - start - move.active + 6.0) / 6.0, 0.0, 1.0)))
	var flame: Texture2D = vfx.textures.get("fire-strands")
	var ember: Texture2D = vfx.textures.get("hybrid-fire-strands")
	for k in range(STROKES.size()):
		var spec: Dictionary = STROKES[k]
		var lead := head(t, spec)
		var erosion := tail(t, spec)
		if lead <= 0.0 or erosion >= 1.2:
			continue
		var heat := cool(t, spec)
		var at := stroke_frame(f, k)
		vfx.set_base(canvas, vfx.frame_transform(at.x, at.y, at.facing))
		var stroke := path(spec)
		var spin: bool = spec.kind == "spin"
		var main: bool = float(spec.thick) >= 15.0
		# A turning ring draws its far half behind both fighters; the 碧罗之天 rings lie
		# wholly behind them, so his flip reads in front of the circles it draws.
		var behind: bool = spec.kind == "ring"
		if layer == Kit.BACK and not (spin or behind):
			continue
		if layer == Kit.SOLID and behind:
			continue
		match layer:
			Kit.BACK, Kit.SOLID:
				# Burning band, then a thinner crimson band as it cools.
				var side := 0
				if spin:
					side = -1 if layer == Kit.BACK else 1
				if heat < 1.0:
					vfx.strand(canvas, stroke, lead, erosion, 0.0, 1.0, 0.0, 1.0, Color(1, 1, 1, (1.0 - heat) * (0.8 if side < 0 else 1.0)), [0.06, 0.94],
						stroke.length / 2.2, -vfx.time * 2.6, flame, side, 48)
				if heat > 0.0:
					vfx.strand(canvas, stroke, lead, erosion, 0.05, lerpf(0.9, 0.42, heat), 0.0, 1.0, Color(CRIMSON, heat), [0.15, 0.85],
						stroke.length / 2.6, -vfx.time * 1.6, ember, side, 48)
				if spec.tongues and (layer == Kit.SOLID or behind) and heat < 0.8:
					_tongues(canvas, stroke, lead, erosion, 1.0 - heat / 0.8, f.attack_instance + k * 7)
				if spec.kind == "spear" and layer == Kit.SOLID:
					_bloom(canvas, spec.bloom, lead, heat, erosion, f.attack_instance)
				if spec.kind == "sweep" and layer == Kit.SOLID:
					_floor_fire(canvas, t - float(spec.at), flame)
			Kit.FLAME:
				if spec.edge:
					_cut_line(canvas, stroke, lead, erosion, heat, 1.6 if main else 1.1)
			Kit.LIGHT:
				# Soft and low: overlapping strokes add up, and the drawings must stay readable.
				vfx.glow_along(canvas, stroke, lead, erosion, Color(Kit.SUN_GLOW, (0.2 if main else 0.12) * (1.0 - heat * 0.8)), 2.4, 0.0, 48)
				if lead < 1.0:
					var tip: Vector2 = stroke.point(lead, 0.0)
					canvas.draw_texture_rect(vfx.glow, Rect2(tip - Vector2.ONE * 12.0, Vector2.ONE * 24.0), false, Color(1, 0.86, 0.5, 0.55))
				if spec.kind == "spear":
					_bloom_light(canvas, spec.bloom, lead, erosion)
				if int(spec.segment) == 7:
					_finisher_light(canvas, stroke, t - float(spec.at))

## The bright edge of a cut, just outside the flame (additive).
func _cut_line(canvas: Node2D, stroke: Paths.Path, lead: float, erosion: float, heat: float, width: float) -> void:
	var line := PackedVector2Array()
	var widths := PackedFloat32Array()
	var tint := PackedColorArray()
	for n in range(32):
		var u := lead * n / 31.0
		line.append(stroke.point(u, stroke.width(u) * 0.5 + 1.0))
		widths.append(width * sin(clampf(u, 0.02, 0.98) * PI))
		tint.append(Color(1.0, 0.93, 0.62, 0.75 * (1.0 - heat) * smoothstep(erosion - 0.3, erosion, u)))
	Ribbon.draw(canvas, line, widths, tint, vfx.band)

## Flame tongues licking off the outer edge of a stroke: a few, unevenly spaced and
## sized, so the edge reads ragged rather than as a row of spikes.
func _tongues(canvas: Node2D, stroke: Paths.Path, lead: float, erosion: float, amount: float, instance: int) -> void:
	var sheet: Texture2D = vfx.textures.get("fire-petals")
	if sheet == null:
		return
	var cell := sheet.get_size() / 4.0
	var side := -1.0 if stroke.mirrored else 1.0
	for n in range(9):
		var u := clampf(0.1 + 0.85 * (n + (vfx.rand(instance, n + 50) - 0.5) * 0.7) / 8.0, 0.05, 0.98)
		if u > lead:
			break
		var presence := smoothstep(erosion - 0.1, erosion + 0.1, u) * amount
		if presence <= 0.02 or vfx.rand(instance, n + 60) < 0.25:
			continue
		var size := stroke.width(u) * lerpf(0.55, 1.0, vfx.rand(instance, n)) + 3.0
		var at: Vector2 = stroke.point(u, side * (stroke.width(u) * 0.45 + size * 0.2))
		var index: int = Kit.SUN_TONGUE_CELLS[(n + instance) % Kit.SUN_TONGUE_CELLS.size()]
		var origin := Vector2(index % 4, index / 4) * cell
		# Tongues lean back along the stroke, away from its travel.
		canvas.draw_set_transform_matrix(vfx.base * Transform2D(stroke.angle(u) + PI * 0.75 * side, at))
		canvas.draw_texture_rect_region(sheet, Rect2(-size * 0.5, -size * 0.5, size, size), Rect2(origin, cell), Color(1, 1, 1, presence))
	canvas.draw_set_transform_matrix(vfx.base)

## The Sunflower Thrust's bloom: petals of flame opening round the spear where it runs through.
func _bloom(canvas: Node2D, centre: Vector2, lead: float, heat: float, erosion: float, instance: int) -> void:
	var sheet: Texture2D = vfx.textures.get("fire-petals")
	var open := smoothstep(0.6, 1.0, lead)
	var amount := open * (1.0 - smoothstep(0.2, 0.9, erosion))
	if sheet == null or amount <= 0.02:
		return
	var cell := sheet.get_size() / 4.0
	var reach := lerpf(4.0, 12.0, open) + 4.0 * heat
	for n in range(12):
		var angle := TAU * n / 12.0 + 0.2
		var size := lerpf(11.0, 13.0, vfx.rand(instance, n + 30)) * lerpf(0.5, 1.0, open)
		var at := centre + Vector2.from_angle(angle) * Vector2(reach, reach)
		var index: int = Kit.SUN_TONGUE_CELLS[(n + instance) % Kit.SUN_TONGUE_CELLS.size()]
		# Each petal points outward, its root at the centre.
		canvas.draw_set_transform_matrix(vfx.base * Transform2D(angle + PI * 0.5, at))
		canvas.draw_texture_rect_region(sheet, Rect2(-size * 0.5, -size * 0.5, size, size), Rect2(Vector2(index % 4, index / 4) * cell, cell),
			Color(1, lerpf(1.0, 0.5, heat), lerpf(1.0, 0.45, heat), amount))
	canvas.draw_set_transform_matrix(vfx.base)

## Flame running along the boards under the landing sweep, eroding from behind.
func _floor_fire(canvas: Node2D, age: float, flame: Texture2D) -> void:
	if age < 0.0 or age > 26.0:
		return
	var span := 104.0 * clampf(age / 3.0 + 0.2, 0.0, 1.0)
	var behind := clampf((age - 6.0) / 18.0, 0.0, 1.2)
	var points := PackedVector2Array()
	var widths := PackedFloat32Array()
	var tint := PackedColorArray()
	for n in range(20):
		var u := n / 19.0
		points.append(Vector2(lerpf(-12.0, -12.0 + span, u), -3.0 - sin(u * PI) * 1.5))
		widths.append(9.0 * sin(clampf(u, 0.04, 0.96) * PI))
		tint.append(Color(1.0, 1.0, 1.0, smoothstep(behind - 0.2, behind + 0.05, u)))
	Ribbon.draw(canvas, points, widths, tint, flame, 40.0, -vfx.time * 2.0, 0.1, 0.9)

## The sunflower's hot heart, opening with the bloom.
func _bloom_light(canvas: Node2D, centre: Vector2, lead: float, erosion: float) -> void:
	var amount := smoothstep(0.6, 1.0, lead) * (1.0 - smoothstep(0.1, 0.7, erosion))
	if amount <= 0.02:
		return
	canvas.draw_texture_rect(vfx.glow, Rect2(centre - Vector2.ONE * 18.0, Vector2.ONE * 36.0), false, Color(1.0, 0.8, 0.4, 0.55 * amount))
	canvas.draw_texture_rect(vfx.glow, Rect2(centre - Vector2.ONE * 7.0, Vector2.ONE * 14.0), false, Color(1, 0.97, 0.85, 0.8 * amount))

## The finisher's flare: a hot core where the rising cut tops out and a short streak.
func _finisher_light(canvas: Node2D, stroke: Paths.Path, age: float) -> void:
	var flash := 1.0 - clampf(absf(age - 4.0) / 6.0, 0.0, 1.0)
	if flash <= 0.0:
		return
	var top: Vector2 = stroke.point(0.8, 0.0)
	canvas.draw_texture_rect(vfx.glow, Rect2(top - Vector2.ONE * 40.0, Vector2.ONE * 80.0), false, Color(Kit.SUN_GLOW, 0.35 * flash))
	vfx.lens_streak(canvas, top, 70.0, 3.5, Color(1.0, 0.9, 0.65, 0.75 * flash))

## A thin flame along the drawn blade through the dance.
func _blade_fire(canvas: Node2D, layer: int, actor: Node2D, amount: float) -> void:
	if amount <= 0.0 or layer not in [Kit.SOLID, Kit.LIGHT]:
		return
	var held: PackedVector2Array = vfx.blade(actor, actor.frame_index)
	if held.size() != 2:
		return
	var direction := (held[1] - held[0]).normalized()
	var points := Ribbon.smooth(PackedVector2Array([held[0].lerp(held[1], 0.2), held[0].lerp(held[1], 0.62), held[1] + direction * 4.0]), 4)
	var widths := PackedFloat32Array()
	var tint := PackedColorArray()
	for n in range(points.size()):
		var u := float(n) / (points.size() - 1)
		widths.append((12.0 if layer == Kit.LIGHT else 5.0) * amount * sin(clampf(u, 0.05, 0.95) * PI))
		tint.append(Color(Kit.SUN_GLOW, 0.35 * amount) if layer == Kit.LIGHT else Color(1, 1, 1, amount))
	if layer == Kit.SOLID:
		Ribbon.draw(canvas, points, widths, tint, vfx.textures.get("fire-strands"), 16.0, -vfx.time * 3.0, 0.15, 0.85)
	else:
		Ribbon.draw(canvas, points, widths, tint, vfx.band)

## Sun heat gathering round the body through the super freeze and startup,
## and the gold flare that marks the release. `since_release` is negative
## until the first cut.
func _draw_charge(canvas: Node2D, layer: int, f: RefCounted, actor: Node2D, since_release: float) -> void:
	var age := charge_age(f)
	var total := float(f.move.freeze_frames + f.move.startup)
	var k := clampf(age / total, 0.0, 1.0)
	var amount := clampf(age / 3.0, 0.0, 1.0) * (1.0 - clampf(since_release / 1.5, 0.0, 1.0))
	if amount <= 0.0:
		return
	vfx.set_base(canvas, vfx.frame_transform(f.x, f.y, f.facing))
	match layer:
		Kit.SOLID:
			for n in range(2):
				var spin := age * (0.35 + 0.25 * n) + n * 2.4
				var radius := lerpf(44.0 - n * 8.0, 26.0 - n * 4.0, k)
				var halo := Paths.Arc.new(Vector2(4, -42), spin, spin - TAU * lerpf(0.55, 0.9, k), radius, radius, lerpf(4.0, 7.0, k) - n)
				halo.squash = 0.34
				halo.tilt = -0.15 + 0.3 * n
				vfx.strand(canvas, halo, 1.0, 0.0, 0.0, 1.0, 0.0, 1.0, Color(1, 1, 1, amount), [0.1, 0.9], 30.0, -age * 0.15, vfx.textures.get("fire-strands"), 0, 40)
		Kit.LIGHT:
			var release := 1.0 - clampf(absf(since_release + 0.5) / 1.5, 0.0, 1.0)
			vfx.body_flash(canvas, f, actor, Color(1.0, 0.6, 0.2) * ((0.2 + 0.3 * k) * amount + 0.6 * release))
			var size := lerpf(76.0, 120.0, k)
			canvas.draw_texture_rect(vfx.glow, Rect2(Vector2(4, -42) - Vector2.ONE * size * 0.5, Vector2.ONE * size), false, Color(Kit.SUN_GLOW, (0.3 + 0.35 * k) * amount))
			if release > 0.0:
				vfx.lens_streak(canvas, Vector2(10, -46), 130.0, 5.0, Color(1.0, 0.92, 0.7, release))

extends "res://scripts/presentation/vfx/claude/technique.gd"
## 鸿篇巨著 (MAX): the stage turns into an open book. As the freeze lifts dusk falls and a book as
## tall as the stage opens behind the fighters; every blow is a slim stroke of ink from her
## quill through the opponent, and meanwhile 沁园春·雪 writes itself on the pages in brush script
## (book-text.png), bright first and then dry ink: the old way, in columns from right to left,
## its first stanza on the right page and its second on the left, whichever way she faces.
## Through her turn two rings of writing wheel round her. The whole poem stands for a moment,
## then it pales as she writes the ending over both pages (「终」), and on the last blow the book
## claps shut on it: a burst of light, loose pages, and the dusk lifts.

## The picture's size on the stage, and the share of its height down to the cover's lower edge,
## which stands on the floor.
const HEIGHT := 182.0
const RATIO := 1400.0 / 933.0
const COVER := 0.865
## How strongly a page swinging toward the viewer grows, and the height it swings round.
const NEAR := 0.3
const EYE := -0.45
const COLUMNS := 14
## Each page's writing: seven columns between two edges (share of the half, from the spine),
## the height they start at, and a column's cell in book-text.png (px) with the pixels between
## two columns there.
const LINES := 7
const MARGIN := Vector2(0.045, 0.74)
const TOP := 0.118
const CELL := Vector2(144.0, 800.0)
const CELL_PITCH := 126.0
const WRITE := 6.0
## Frames from one column to the next: a little faster than the blows, so that the whole poem
## stands dry on the pages for a moment before the ending; and the frames its light takes to dry.
const PACE := 2.75
const DRY := Vector2(3.0, 12.0)
## Frames: the opening; how long before the last blow the ending is written and the book begins
## to close; how long it all takes to go after it.
const OPEN := Vector2(1.0, 12.0)
const ENDING := 9.0
## What is left of the poem under the ending.
const UNDER := 0.24
const CLOSE := 5.0
const SHUT := 2.0
const GONE := 26.0
## How far ahead of her the book is centred when nobody is there, and how far she reaches.
const AWAY := 85.0
const REACH := 205.0
## Strokes through the opponent: where each bends and ends round them, by turns.
const CUTS := [
	[Vector2(-12, -52), Vector2(34, 10)], [Vector2(-8, 40), Vector2(36, -34)], [Vector2(8, -44), Vector2(42, 2)], [Vector2(-16, 26), Vector2(40, -14)],
	[Vector2(0, -70), Vector2(24, 24)], [Vector2(4, 44), Vector2(30, -48)], [Vector2(-6, -22), Vector2(48, -22)],
]
const THICK := 6.0
## Her turn on the toes (frames), for the rings of writing.
const TURN := Vector2(34.0, 60.0)

## The book of each slot's MAX: {"instance", "x", "from": {blow: nib}, "to": {blow: target}}.
var _books: Dictionary = {}

func reset() -> void:
	super()
	_books.clear()

func book_of(f: RefCounted) -> Dictionary:
	var held: Dictionary = _books.get(f.slot, {})
	if int(held.get("instance", -1)) == f.attack_instance:
		return held
	var other = vfx.combat.fighters[1 - f.slot]
	var ahead: float = (other.x - f.x) * f.facing
	var x: float = other.x if ahead > 20.0 and ahead <= REACH else f.x + f.facing * AWAY
	return {"instance": f.attack_instance, "x": clampf(x, Arena.LEFT + 70.0, Arena.RIGHT - 70.0), "from": {}, "to": {}}

func _path(f: RefCounted, n: int) -> RefCounted:
	var held := book_of(f)
	var target: Vector2 = held.to.get(n, Vector2(80, -42))
	var keys: Array = CUTS[n % CUTS.size()]
	return cut([held.from.get(n, Vector2(24, -56)), target + Vector2(keys[0]), target + Vector2(keys[1])], THICK)

func emit(f: RefCounted, actor: Node2D, tick: int) -> void:
	var held := book_of(f)
	_books[f.slot] = held
	var hits := starts(f.move)
	var seed: int = f.attack_instance * 263 + tick * 31 + f.slot * 7919
	for n in range(hits.size()):
		if tick == int(hits[n]) - int(LEAD):
			held.from[n] = fingers(f, actor, tick)
			held.to[n] = target_local(f, Vector2(80, -42), REACH)
	if tick in hits and hits.find(tick) < hits.size() - 1:
		vfx.drop_burst(vfx.world(f, _path(f, hits.find(tick)).point(0.98, 0.0)), 3, vfx.world_dir(f, Vector2(0.8, -0.3)), 40.0, 130.0, seed, actor.form_active())
	if tick >= int(TURN.x) and tick < int(TURN.y):
		vfx.mote_burst(vfx.world(f, fingers(f, actor, tick)), 2, Vector2(0.0, 0.3), 15.0, 60.0, seed + 1)
	if tick == 4:
		vfx.dust_burst(Vector2(float(held.x), vfx.combat.FLOOR_Y), 16, Vector2.ZERO, seed + 2, 0.9, HEIGHT * 0.7)
	var last := int(hits[hits.size() - 1])
	if tick == last:
		var centre := Vector2(float(held.x), vfx.combat.FLOOR_Y - 74.0)
		vfx.glint_burst(centre, 120.0, 0, 0.3, seed + 3, 0.6, true)
		vfx.scrap_burst(centre, 26, Vector2(0.0, -0.35), 210.0, seed + 4, 1.9, 44.0)
		vfx.mote_burst(centre, 26, Vector2(0.0, -0.2), 60.0, 240.0, seed + 5, 1.3)
		vfx.dust_burst(Vector2(float(held.x), vfx.combat.FLOOR_Y), 16, Vector2.ZERO, seed + 6, 0.9, 34.0)

func contact(event: Dictionary, move: Resource, attacker: RefCounted, awakened: bool) -> void:
	if int(event.get("segment", 0)) < move.hit_count() - 1:
		vfx.strike(event, attacker, 0.5, awakened)
		return
	vfx.strike(event, attacker, 1.6, awakened)

# --- The book --------------------------------------------------------------------------

## How far the pages are folded toward the viewer at move time `t` (0 open, PI / 2 shut).
func fold(f: RefCounted, t: float) -> float:
	var hits := starts(f.move)
	var last := float(hits[hits.size() - 1])
	var opened := 1.0 - pow(1.0 - clampf((t - OPEN.x) / (OPEN.y - OPEN.x), 0.0, 1.0), 3.0)
	var shut := clampf((t - last + CLOSE) / (CLOSE + SHUT), 0.0, 1.0)
	return PI * 0.5 * maxf(1.0 - opened, pow(shut, 1.35)) * 0.985

## A point of the open picture (`along` from the spine to the outer edge, `down` from its top,
## both 0..1) on the page of `side`, in world units from the floor under the spine.
static func on_page(side: float, along: float, down: float, folded: float) -> Vector2:
	var near := 1.0 / (1.0 - along * sin(folded) * NEAR)
	var y := (down - COVER - EYE) * near + EYE
	return Vector2(side * HEIGHT * RATIO * 0.5 * along * cos(folded) * near, y * HEIGHT)

func _halves(canvas: Node2D, folded: float, tint: Color) -> void:
	for side: float in [-1.0, 1.0]:
		var vertices := PackedVector2Array()
		var uvs := PackedVector2Array()
		var colors := PackedColorArray()
		var indices := PackedInt32Array()
		for n in range(COLUMNS + 1):
			var s := n / float(COLUMNS)
			var shade := lerpf(1.0, 0.62 + 0.38 * s, sin(folded))
			for down: float in [0.0, 1.0]:
				vertices.append(on_page(side, s, down, folded))
				uvs.append(Vector2(0.5 + side * s * 0.5, down))
				colors.append(Color(tint.r * shade, tint.g * shade, tint.b * shade, tint.a))
			if n > 0:
				var a := n * 2 - 2
				indices.append_array([a, a + 1, a + 2, a + 1, a + 3, a + 2])
		RenderingServer.canvas_item_add_triangle_array(canvas.get_canvas_item(), indices, vertices, colors, uvs, PackedInt32Array(), PackedFloat32Array(), vfx.book_art.get_rid())

## The light that breaks out along the spine as it shuts.
func _spine(canvas: Node2D, k: float) -> void:
	if k <= 0.01:
		return
	var points := PackedVector2Array()
	var widths := PackedFloat32Array()
	var tint := PackedColorArray()
	for n in range(17):
		var s := n / 16.0
		points.append(Vector2(0.0, -HEIGHT * COVER * (1.12 - 1.16 * s)))
		widths.append(34.0 * k * vfx.taper(s))
		tint.append(Color(Kit.GOLD, 0.75 * k * smoothstep(0.0, 0.3, s) * (1.0 - smoothstep(0.8, 1.0, s))))
	Ribbon.draw(canvas, points, widths, tint, vfx.band)
	Ribbon.draw(canvas, points, vfx.scaled(widths, 0.25), vfx.tinted(tint, Kit.WHITE), vfx.band)

## Column `n` of the poem as it lies on its page, written down to `head`: the points along its
## left and its right edge (by turns, from the top) and their place in the picture.
func _line(n: int, head: float, folded: float) -> Array:
	var side := 1.0 if n < LINES else -1.0
	var pitch := (MARGIN.y - MARGIN.x) / LINES
	var across := pitch / CELL_PITCH
	var tall := CELL.y * across * RATIO * 0.5
	var column := n % LINES
	# From the page's left edge; the first column stands at its right.
	var middle := (LINES - column - 0.5) * pitch
	var points := PackedVector2Array()
	var uvs := PackedVector2Array()
	for i in range(17):
		var s := i / 16.0 * head
		for edge: float in [0.0, 1.0]:
			var x := middle + (edge - 0.5) * CELL.x * across
			var along := MARGIN.x + x if side > 0.0 else MARGIN.y - x
			points.append(on_page(side, along, TOP + s * tall - 0.022 * sin(PI * clampf(along / 0.78, 0.0, 1.0)), folded))
			uvs.append(Vector2((column + edge) / LINES, (s + (0.0 if n < LINES else 1.0)) * 0.5))
	return [points, uvs]

## The move time column `n` is begun.
func written_at(hits: Array, n: int) -> float:
	return float(hits[0]) - LEAD + n * PACE

func _write(canvas: Node2D, line: Array, tone: Color) -> void:
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	for i in range(line[0].size()):
		colors.append(tone)
		if i >= 2 and i % 2 == 0:
			indices.append_array([i - 2, i - 1, i, i - 1, i + 1, i])
	RenderingServer.canvas_item_add_triangle_array(canvas.get_canvas_item(), indices, line[0], colors, line[1], PackedInt32Array(), PackedFloat32Array(), vfx.book_text.get_rid())

func draw(canvas: Node2D, layer: int, f: RefCounted, actor: Node2D) -> void:
	var move: Resource = f.move
	var t := clock(f)
	var awake: bool = actor.form_active()
	var hits := starts(move)
	var last := float(hits[hits.size() - 1])
	if f.move_frame == 0 or t < 4.0:
		charge(canvas, layer, f, actor, clampf(charge_age(f) / float(move.freeze_frames), 0.0, 1.0) * (1.0 - smoothstep(0.0, 4.0, t)), awake, f.attack_instance, 52.0)
	if layer in [Kit.FLOOR, Kit.SIGIL] and t > 0.0:
		_book(canvas, layer, f, t, hits, last)
		vfx.set_base(canvas, vfx.frame_transform(f.x, f.y, f.facing))
	for n in range(hits.size() - 1):
		var head := cut_head(t, float(hits[n]))
		var tail := cut_tail(t, float(hits[n]), 0.0, 9.0)
		if head > 0.0 and tail < 1.0:
			vfx.arc_stroke(canvas, layer, _path(f, n), head, tail, 1.0, awake, f.attack_instance + n, 1.0, "ink")
			if layer == Kit.LIGHT:
				vfx.arc_light(canvas, _path(f, n), head, tail, 4.6, 0.8, n)
	var turning := smoothstep(TURN.x, TURN.x + 5.0, t) * (1.0 - smoothstep(TURN.y - 5.0, TURN.y, t))
	if turning > 0.01:
		vfx.writing_ring(canvas, layer, Vector2(1.0, -34.0), Vector2(31.0, 8.0), 11.0, -0.12, turning, vfx.time * 1.5, 0)
		vfx.writing_ring(canvas, layer, Vector2(1.0, -62.0), Vector2(22.0, 6.0), 8.5, 0.14, turning * 0.85, -vfx.time * 1.8, 1)

func _book(canvas: Node2D, layer: int, f: RefCounted, t: float, hits: Array, last: float) -> void:
	var held := book_of(f)
	var gone := clampf((t - last - SHUT) / GONE, 0.0, 1.0)
	var folded := fold(f, t)
	var here := smoothstep(OPEN.x, OPEN.x + 3.0, t) * (1.0 - smoothstep(last + SHUT - 1.0, last + SHUT + 1.0, t))
	vfx.set_base(canvas, vfx.world_transform(Vector2(float(held.x), vfx.combat.FLOOR_Y)))
	if layer == Kit.FLOOR:
		vfx.wash(canvas, layer, smoothstep(0.0, 9.0, t) * (1.0 - smoothstep(0.1, 1.0, gone)))
	elif t > last - CLOSE:
		_spine(canvas, smoothstep(last - CLOSE, last, t) * (1.0 - smoothstep(last + 1.0, last + 11.0, t)))
	if here <= 0.01:
		return
	if layer == Kit.FLOOR:
		_halves(canvas, folded, Color(0.93, 0.88, 0.82, here))
	else:
		vfx.light(canvas, Vector2(0.0, -86.0), 130.0, Color(Kit.AMBER, 0.12 * here))
	var poem := here * lerpf(1.0, UNDER, smoothstep(0.0, 4.0, t - last + ENDING))
	for n in range(mini(hits.size() - 1, LINES * 2)):
		var age := t - written_at(hits, n)
		if age <= 0.0:
			break
		var head := clampf(age / WRITE, 0.0, 1.0)
		var line := _line(n, head, folded)
		if layer == Kit.FLOOR:
			_write(canvas, line, Color(Kit.SEPIA, 0.92 * poem))
		else:
			var fresh := 1.0 - smoothstep(DRY.x, DRY.y, age)
			if fresh > 0.01:
				_write(canvas, line, Color(Kit.AMBER, fresh * poem))
				if head < 1.0:
					vfx.light(canvas, (line[0][32] + line[0][33]) * 0.5, 9.0, Color(Kit.GOLD, 0.8))
	var ending := t - last + ENDING
	if ending > 0.0:
		var land := clampf(ending / 4.0, 0.0, 1.0)
		var size := lerpf(170.0, 118.0, 1.0 - pow(1.0 - land, 3.0))
		var squeeze := maxf(cos(folded), 0.02)
		if layer == Kit.FLOOR:
			vfx.character(canvas, "终", Vector2(0.0, -92.0), size, Color(Kit.INK.darkened(0.12), here * land), Color(0, 0, 0, 0), squeeze)
		else:
			vfx.character(canvas, "终", Vector2(0.0, -92.0), size, Color(Kit.AMBER, here * land * (1.0 - smoothstep(1.0, 6.0, ending)) * 0.7), Color(0, 0, 0, 0), squeeze)

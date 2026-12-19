extends RefCounted
const Kit = preload("res://scripts/ui/kit.gd")
const SelectStyle = preload("res://scripts/ui/select_style.gd")
const Plate = preload("res://scripts/ui/haku_plate.gd")
const BACKDROP = preload("res://art/ui/hakuboku/backdrop.png")
const SCROLL_ROD = preload("res://art/ui/hakuboku/scroll-rod.png")
## The dusk the home screen's poster darkens to where the chat stands on it.
const DUSK := Color("0b1424")
const BLANK_PAPER := Rect2(40, 0, 768, 432)
## Ink, from the deepest to the faintest, and vermilion.
const SUMI := Color("1b1a1e")
const SUMI_SOFT := Color("3b3631")
const SUMI_DIM := Color("7a7064")
const SHU := Color("b3302a")
const SHU_HI := Color("e0513f")
const SHU_DEEP := Color("8a201c")
## Paper, the light marks on a dark ground, and light text there.
const PAPER := Color("ede4d1")
const PAPER_HI := Color("f6efe0")
const BAR_ON_INK := Color("ece2cc")
const TEXT_ON_INK := Color("dcd2bf")
const GROUND := Color("121114")
## Hairlines and faint marks in ink.
const LINE := Color(0.18, 0.141, 0.102)
## The players' and the pad's colours on paper, and the game's buttons A to D as pigments.
const P1 := Color("2f5d8c")
const P2 := Color("b3302a")
const PAD := Color("8a6a2c")
const PIGMENTS := {"A": Color("2f5d8c"), "B": Color("3f7f62"), "C": Color("b9832e"), "D": Color("b03a2e")}
const PAD_PIGMENTS := {"X": Color("2f5d8c"), "A": Color("3f7f62"), "Y": Color("b9832e"), "B": Color("b03a2e")}
## The gold-brown of a lit hairline on paper.
const GILT := Color("9a6f2a")
## The paper's lower right corner with its lilies, which the scroll shows over its whole width at its
## foot (the height follows).
const LILIES := Rect2(1032, 446, 640, 495)
## The scroll's rod: its width, and the strip of silk mounting before it.
const ROD := 15.0
const MOUNTING := 11.0
## An album leaf's corners are cut in this deep, and its inlaid line runs this far inside the edge.
const LEAF_CORNER := 12.0
const LEAF_INLAY := 8.0
## A list group's vermilion square (its side) and the ink wash of a focused list row (its alpha).
const MARK := 7.0
const ROW_WASH := 0.055

static func active() -> bool:
	return SelectStyle.current == "hakuboku"

# --- Lists -------------------------------------------------------------------------------------

## A list row's divider: a faint ink hairline under `rect`, fading in at the left and out at the
## right (Kit.row_rule's place).
static func row_rule(canvas: CanvasItem, rect: Rect2, alpha: float = 1.0) -> void:
	var y := rect.end.y + 2.0
	var x := rect.position.x
	var w := rect.size.x
	var color := Color(LINE, 0.16 * alpha)
	canvas.draw_polyline_colors(PackedVector2Array([Vector2(x, y), Vector2(x + w * 0.08, y), Vector2(x + w * 0.8, y), Vector2(x + w, y)]),
		PackedColorArray([Color(color, 0), color, color, Color(color, 0)]), 1.0, true)

static func tick(canvas: CanvasItem, at: Vector2, alpha: float = 1.0) -> void:
	canvas.draw_rect(Rect2((at - Vector2.ONE * MARK * 0.5).round(), Vector2.ONE * MARK), Color(SHU, alpha))

static func row_focus(canvas: CanvasItem, rect: Rect2, light: float, alpha: float = 1.0) -> void:
	if light <= 0.0 or rect.size.x < 2.0 or rect.size.y < 2.0:
		return
	var x := rect.position.x
	var y := rect.position.y
	var w := rect.size.x
	var h := rect.size.y
	var wash := Color(SUMI, ROW_WASH * light * alpha)
	var clear := Color(SUMI, 0.0)
	var knee := minf(w * 0.55, 620.0)
	canvas.draw_polygon(PackedVector2Array([Vector2(x, y), Vector2(x + knee, y), Vector2(x + knee, y + h), Vector2(x, y + h)]),
		PackedColorArray([wash, wash, wash, wash]))
	canvas.draw_polygon(PackedVector2Array([Vector2(x + knee, y), Vector2(x + w, y), Vector2(x + w, y + h), Vector2(x + knee, y + h)]),
		PackedColorArray([wash, clear, clear, wash]))
	var line := Color(LINE, 0.42 * light * alpha)
	canvas.draw_polyline_colors(PackedVector2Array([Vector2(x, y + h + 2), Vector2(x + knee, y + h + 2), Vector2(x + w, y + h + 2)]),
		PackedColorArray([line, line, Color(line, 0.0)]), 1.0, true)

## A list group's heading in `rect` (Kit.caption's place): the vermilion square, the letter-spaced
## name in sumi and an ink hairline fading out toward `rule_end` (from rect's left edge; -1: its
## full width). Returns where the name ends.
static func caption(canvas: CanvasItem, font: Font, value: String, rect: Rect2, size: int = 16, alpha: float = 1.0,
		rule_end: float = -1.0) -> float:
	var mid := rect.position.y + rect.size.y * 0.5 + 2
	tick(canvas, Vector2(rect.position.x + 8, mid), alpha)
	var baseline := mid + (font.get_ascent(size) - font.get_descent(size)) * 0.5
	var drawn := Kit.tracked(canvas, font, value, Vector2(rect.position.x + 24, baseline), size, Color(SUMI, alpha), 4.0)
	var end := rect.position.x + (rule_end if rule_end > 0.0 else rect.size.x)
	Kit.rule_out(canvas, Vector2(rect.position.x + 38 + drawn, mid), Vector2(end, mid), Color(LINE, 0.4 * alpha))
	return rect.position.x + 24 + drawn

## A meter cost as slanted pips (Kit.stocks' place): `total` from `at` (the first one's centre)
## rightward, the first `filled` vermilion. Returns the width drawn.
static func stocks(canvas: CanvasItem, at: Vector2, filled: int, total: int = 3, alpha: float = 1.0) -> float:
	var gap := 9.0
	for i in range(total):
		var c := at + Vector2(i * gap, 0)
		var pip := PackedVector2Array([c + Vector2(-0.4, -6), c + Vector2(5.0, -6), c + Vector2(0.4, 6), c + Vector2(-5.0, 6)])
		canvas.draw_colored_polygon(pip, Color(SHU, alpha) if i < filled else Color(LINE, 0.22 * alpha))
	return (total - 1) * gap + 10.0

# --- Keys and glyphs ---------------------------------------------------------------------------

## A keyboard key on paper (Kit.keycap's place): a pale face, an ink rim with a heavier foot, the
## label in sumi. `active` turns it vermilion. Returns the width.
static func keycap(canvas: CanvasItem, font: Font, value: String, at: Vector2, height: float = 22.0,
		active: bool = false, alpha: float = 1.0) -> float:
	var size := int(height * 0.56)
	var label := value.substr(0, 12)
	var w := Kit.keycap_width(font, value, height)
	var rect := Rect2(at.x, at.y - height * 0.5, w, height)
	var face := Kit.chamfer(rect, 3.0)
	canvas.draw_colored_polygon(face, Color(SHU if active else PAPER_HI, alpha))
	canvas.draw_polyline(Kit.closed(face), Color(SHU_DEEP if active else SUMI, 0.55 * alpha), 1.0, true)
	canvas.draw_line(Vector2(rect.position.x + 2, rect.end.y - 0.5), Vector2(rect.end.x - 2, rect.end.y - 0.5), Color(SHU_DEEP if active else SUMI, 0.7 * alpha), 1.5, true)
	Kit.text_aligned(canvas, font, label, Vector2(rect.get_center().x, rect.get_center().y + size * 0.36), size,
		Color(PAPER_HI if active else SUMI, alpha), 1)
	return w

## A pad face button on paper: a ring and the letter in the button's pigment.
static func pad_glyph(canvas: CanvasItem, font: Font, value: String, center: Vector2, radius: float = 10.0, alpha: float = 1.0) -> void:
	var tint: Color = PAD_PIGMENTS.get(value, SUMI_SOFT)
	canvas.draw_circle(center, radius - 0.5, Color(PAPER_HI, 0.5 * alpha), true, -1, true)
	canvas.draw_arc(center, radius - 1.0, 0, TAU, 28, Color(tint, alpha), 2.0, true)
	var size := int(radius * 1.1)
	Kit.text_aligned(canvas, font, value, center + Vector2(0, size * 0.36), size, Color(tint, alpha), 1)

## A direction of the notation on paper: a pale disc ringed in ink, the arrow in sumi.
static func arrow(canvas: CanvasItem, center: Vector2, radius: float, direction: int, alpha: float = 1.0) -> void:
	canvas.draw_circle(center, radius - 0.5, Color(PAPER_HI, 0.55 * alpha), true, -1, true)
	canvas.draw_arc(center, radius - 0.5, 0, TAU, 28, Color(SUMI, 0.55 * alpha), 1.0, true)
	Kit.arrow(canvas, center, radius * 0.92, direction, Color(SUMI, alpha), false)

## A button of the game's notation (A to D) on paper: a pigment disc, the letter in paper white.
static func button(canvas: CanvasItem, font: Font, value: String, center: Vector2, radius: float, alpha: float = 1.0) -> void:
	var tint: Color = PIGMENTS.get(value, SUMI_SOFT)
	canvas.draw_circle(center, radius - 0.3, Color(tint, alpha), true, -1, true)
	canvas.draw_arc(center, radius - 0.3, 0, TAU, 28, Color(SUMI, 0.35 * alpha), 1.0, true)
	Kit.text_aligned(canvas, font, value, center + Vector2(0, radius * 0.44), int(radius * 1.2), Color(PAPER_HI, alpha), 1)

# --- Surfaces ----------------------------------------------------------------------------------

## An album leaf of the pages' paper over `rect` and LEAF_INLAY round it: cut-in corners, an ink
## hairline, a fine gold line inside it, on a soft shadow.
static func leaf(canvas: CanvasItem, rect: Rect2, alpha: float = 1.0) -> void:
	var page := rect.grow(LEAF_INLAY)
	Plate.shadow(canvas, page, LEAF_CORNER, 34, 8.0, 0.26 * alpha)
	Plate.shadow(canvas, page, LEAF_CORNER, 12, 3.0, 0.2 * alpha)
	var shape := Plate.outline(page, LEAF_CORNER)
	_paper(canvas, shape, page, alpha)
	canvas.draw_polyline(Kit.closed(shape), Color(0.32, 0.22, 0.12, 0.75 * alpha), 1.0, true)
	canvas.draw_polyline(Kit.closed(Plate.outline(page.grow(-LEAF_INLAY), LEAF_CORNER)), Color(0.68, 0.51, 0.24, 0.62 * alpha), 1.0, true)

## The bare paper over `shape`, whose box is `page`, at one scale both ways.
static func _paper(canvas: CanvasItem, shape: PackedVector2Array, page: Rect2, alpha: float) -> void:
	var scale := minf(BLANK_PAPER.size.x / page.size.x, BLANK_PAPER.size.y / page.size.y)
	var uvs := PackedVector2Array()
	for point in shape:
		uvs.append((BLANK_PAPER.position + (point - page.position) * minf(scale, 1.2)) / BACKDROP.get_size())
	canvas.draw_colored_polygon(shape, Color(1, 1, 1, alpha), uvs, BACKDROP)

## A hand scroll unrolled from the screen's left edge over `rect`: the pages' paper with its
## lilies at the foot, a strip of silk mounting and the zitan rod along its right edge, and the
## shadow it casts to the right.
static func scroll(canvas: CanvasItem, rect: Rect2) -> void:
	var top := rect.position.y
	var foot := rect.end.y
	var rod := rect.end.x - ROD
	for cast: Array in [[34.0, 0.3], [12.0, 0.26]]:
		var dark := Color(0.1, 0.06, 0.02, cast[1])
		var clear := Color(dark, 0.0)
		canvas.draw_polygon(PackedVector2Array([Vector2(rect.end.x - 1, top), Vector2(rect.end.x + cast[0], top), Vector2(rect.end.x + cast[0], foot), Vector2(rect.end.x - 1, foot)]),
			PackedColorArray([dark, clear, clear, dark]))
	var sheet := Rect2(rect.position, Vector2(rod - rect.position.x, rect.size.y))
	_paper(canvas, PackedVector2Array([sheet.position, Vector2(sheet.end.x, top), sheet.end, Vector2(sheet.position.x, foot)]), sheet, 1.0)
	# The lilies' upper edge melts into the bare paper.
	var high := sheet.size.x * LILIES.size.y / LILIES.size.x
	var source := BACKDROP.get_size()
	var rows := [[0.0, 0.0], [0.16, 1.0], [1.0, 1.0]]
	for i in range(2):
		var a: Array = rows[i]
		var b: Array = rows[i + 1]
		var y0: float = foot - high * (1.0 - a[0])
		var y1: float = foot - high * (1.0 - b[0])
		var v0: float = (LILIES.position.y + LILIES.size.y * a[0]) / source.y
		var v1: float = (LILIES.position.y + LILIES.size.y * b[0]) / source.y
		var u0 := LILIES.position.x / source.x
		var u1 := LILIES.end.x / source.x
		canvas.draw_polygon(PackedVector2Array([Vector2(sheet.position.x, y0), Vector2(sheet.end.x, y0), Vector2(sheet.end.x, y1), Vector2(sheet.position.x, y1)]),
			PackedColorArray([Color(1, 1, 1, a[1]), Color(1, 1, 1, a[1]), Color(1, 1, 1, b[1]), Color(1, 1, 1, b[1])]),
			PackedVector2Array([Vector2(u0, v0), Vector2(u1, v0), Vector2(u1, v1), Vector2(u0, v1)]), BACKDROP)
	# The mounting: a darker silk between two fine gold lines, shaded towards the rod.
	var silk := rod - MOUNTING
	canvas.draw_polygon(PackedVector2Array([Vector2(silk, top), Vector2(rod, top), Vector2(rod, foot), Vector2(silk, foot)]),
		PackedColorArray([Color(0.69, 0.55, 0.31, 0.34), Color(0.45, 0.31, 0.14, 0.62), Color(0.45, 0.31, 0.14, 0.62), Color(0.69, 0.55, 0.31, 0.34)]))
	canvas.draw_line(Vector2(silk, top), Vector2(silk, foot), Color(0.68, 0.51, 0.24, 0.8), 1.0, true)
	# The rod: bare dark sandalwood with its grain running down, lit along the middle.
	var wood := SCROLL_ROD
	var length := minf(rect.size.y / ROD / wood.get_size().aspect(), 0.7)
	for side in range(2):
		var x0 := rod + ROD * 0.42 * side
		var x1 := rod + ROD * (0.42 if side == 0 else 1.0)
		var dim := Color(0.42, 0.42, 0.44)
		var lit := Color(1.16, 1.3, 1.34)
		canvas.draw_polygon(PackedVector2Array([Vector2(x0, top), Vector2(x1, top), Vector2(x1, foot), Vector2(x0, foot)]),
			PackedColorArray([dim, lit, lit, dim] if side == 0 else [lit, dim, dim, lit]),
			PackedVector2Array([Vector2(0, 0.42 * side), Vector2(0, 0.42 if side == 0 else 1.0), Vector2(length, 0.42 if side == 0 else 1.0), Vector2(length, 0.42 * side)]), wood)
	canvas.draw_line(Vector2(rod + 0.5, top), Vector2(rod + 0.5, foot), Color(Plate.GOLD, 0.85), 1.0, true)
	canvas.draw_line(Vector2(rect.end.x - 0.5, top), Vector2(rect.end.x - 0.5, foot), Color(0.1, 0.05, 0.03, 0.8), 1.0, true)

## A Label drawn in ink on paper: no ink outline, no shadow.
static func paper_label(node: Label, color: Color) -> void:
	node.add_theme_color_override("font_color", color)
	node.add_theme_constant_override("outline_size", 0)
	node.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0))

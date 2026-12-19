extends RefCounted
const Kit = preload("res://scripts/ui/kit.gd")
const SHEET = preload("res://art/ui/hakuboku/plate.png")
const LEVELS: Array[int] = [34, 40, 48, 54, 62, 72, 82, 96, 110, 144, 180]
## The rows between two copies (half of them repeat each one's edge), and a copy's width in heights.
const LEVEL_GAP := 4
const STRIP := 3.0
## Where a plate longer than the painting draws it out: between the vine at its left end and the
## buds before the lilies (shares of its length).
const U_LEFT := 0.09
const U_RIGHT := 0.46
## How much of the painting, from its left end, has only bare enamel behind a label: what a plate too
## short for the lilies shows, twice, the second half mirrored (the practice options' set chip).
const U_BARE := 0.3
## Palette: luminous champagne ivory text, antique brass & champagne gold, warm ivory vellum.
const TEXT := Color("fff8eb")
const TEXT_PRIMARY := Color("fffaf0")
const GOLD := Color("c99d49")
const GOLD_HI := Color("f5db9b")
const GOLD_PRIMARY := Color("fbe8b2")
const VELLUM_TOP := Color("fbf6ec")
const VELLUM_BOT := Color("efe4cf")
const VELVET_REST := Color("11162b")
## A plate under this height has finer corners.
const FINE := 40.0

static func text_color(kind: String) -> Color:
	return TEXT_PRIMARY if kind == "primary" else TEXT

## How deep the corners of an album leaf / inward-cut outline are cut in.
static func corner(height: float) -> float:
	return 5.0 if height < FINE else 7.0

## The corner radius of a cartouche `height` high.
static func _cartouche_radius(height: float) -> float:
	return 3.5 if height < FINE else 4.5

## `rect` with a quarter circle of radius `r` cut into each corner, clockwise from top left
## (kept for Haku.leaf() album leaves).
static func outline(rect: Rect2, r: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	var corners := [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]
	var inward := [Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1), Vector2(1, -1)]
	for c in range(4):
		for i in range(6):
			var t := PI * 0.5 * i / 5.0
			var arc := Vector2(sin(t), cos(t)) if c % 2 == 0 else Vector2(cos(t), sin(t))
			points.append(corners[c] + inward[c] * arc * r)
	return points

## `rect` with rounded corners: the cartouches and the top bar's pills.
static func rounded(rect: Rect2, r: float, segments: int = 5) -> PackedVector2Array:
	var radius := minf(r, minf(rect.size.x, rect.size.y) * 0.5)
	var points := PackedVector2Array()
	var centers := [
		Vector2(rect.position.x + radius, rect.position.y + radius),
		Vector2(rect.end.x - radius, rect.position.y + radius),
		Vector2(rect.end.x - radius, rect.end.y - radius),
		Vector2(rect.position.x + radius, rect.end.y - radius),
	]
	var starts := [PI, PI * 1.5, 0.0, PI * 0.5]
	for c in range(4):
		for i in range(segments + 1):
			var angle: float = starts[c] + PI * 0.5 * i / float(segments)
			points.append(centers[c] + Vector2(cos(angle), sin(angle)) * radius)
	return points

## Pointed right heraldic banner polygon for focused home-screen entries.
static func banner_outline(rect: Rect2, tip: float = 14.0) -> PackedVector2Array:
	var t := minf(tip, rect.size.x * 0.25)
	return PackedVector2Array([
		rect.position,
		Vector2(rect.end.x - t, rect.position.y),
		Vector2(rect.end.x, rect.get_center().y),
		Vector2(rect.end.x - t, rect.end.y),
		Vector2(rect.position.x, rect.end.y),
	])

## Four-point celestial star centred on `center`.
static func star4(canvas: CanvasItem, center: Vector2, outer: float, inner: float, color: Color) -> void:
	var points := PackedVector2Array()
	for i in range(8):
		var angle := -PI * 0.5 + i * PI * 0.25
		var rad := outer if i % 2 == 0 else inner
		points.append(center + Vector2(cos(angle), sin(angle)) * rad)
	canvas.draw_colored_polygon(points, color)

## The copy of the painting for a plate `pixels` high on the screen, as its rect on SHEET: the
## smallest that need not be enlarged.
static func copy_for(pixels: float) -> Rect2:
	var y := LEVEL_GAP * 0.5
	for height in LEVELS:
		if pixels <= height * 1.04 or height == LEVELS[-1]:
			return Rect2(0, y, height * STRIP, height)
		y += height + LEVEL_GAP
	return Rect2()

## Fills `shape` with the painting over `rect`. On a plate longer than the painting its two ends keep
## their proportions and the bare enamel between them is drawn out; on one too short for it there are
## no lilies, which would lie squeezed under the label.
static func _draw_enamel(canvas: CanvasItem, shape: PackedVector2Array, rect: Rect2, a: float) -> void:
	var on_screen := canvas.get_viewport_transform() * canvas.get_global_transform()
	var copy := copy_for(rect.size.y * on_screen.get_scale().y)
	var long := rect.size.y * STRIP
	# Where each stretch of the plate begins, and in the painting.
	var ends := [[rect.position.x, 0.0], [rect.end.x, 1.0]]
	if rect.size.x < long * 0.95:
		ends = [[rect.position.x, 0.0], [rect.get_center().x, U_BARE], [rect.end.x, 0.0]]
	elif rect.size.x > long * 1.04:
		ends = [[rect.position.x, 0.0], [rect.position.x + long * U_LEFT, U_LEFT], [rect.end.x - long * (1.0 - U_RIGHT), U_RIGHT], [rect.end.x, 1.0]]
	for i in range(ends.size() - 1):
		var part := Rect2(ends[i][0], rect.position.y, ends[i + 1][0] - ends[i][0], rect.size.y)
		var source := Rect2(copy.size.x * ends[i][1], copy.position.y, copy.size.x * (ends[i + 1][1] - ends[i][1]), copy.size.y)
		var band := part.grow_individual(0.0, 1.0, 0.0, 1.0)
		var corners := PackedVector2Array([band.position, Vector2(band.end.x, band.position.y), band.end, Vector2(band.position.x, band.end.y)])
		for piece in Geometry2D.intersect_polygons(shape, corners):
			_draw_part(canvas, piece, part, source, a)

## `shape` filled with the sheet's `source`, stretched over `rect`, a little darker towards the foot.
static func _draw_part(canvas: CanvasItem, shape: PackedVector2Array, rect: Rect2, source: Rect2, a: float) -> void:
	var uvs := PackedVector2Array()
	var tints := PackedColorArray()
	for point in shape:
		var at := ((point - rect.position) / rect.size).clamp(Vector2.ZERO, Vector2.ONE)
		uvs.append((source.position + source.size * at) / SHEET.get_size())
		var shade := lerpf(1.03, 0.94, at.y)
		tints.append(Color(shade, shade, shade, a))
	canvas.draw_polygon(shape, tints, uvs, SHEET)

## A lit button's plate over `rect`, brought up by `lit` (0..1); a "primary" one has a brighter rim
## and a soft golden bloom round it.
static func plate(canvas: CanvasItem, rect: Rect2, kind: String, lit: float, alpha: float = 1.0) -> void:
	var a := clampf(lit, 0.0, 1.0) * alpha
	if a <= 0.01 or rect.size.x < 8.0 or rect.size.y < 8.0:
		return
	var fine := rect.size.y < FINE
	var r := _cartouche_radius(rect.size.y)
	var is_primary := kind == "primary"
	if is_primary:
		var aura := StyleBoxFlat.new()
		aura.bg_color = Color(GOLD_PRIMARY, 0.14 * a)
		aura.shadow_color = Color(GOLD, 0.36 * a)
		aura.shadow_size = 10 if fine else 14
		aura.set_corner_radius_all(int(r) + 3)
		canvas.draw_style_box(aura, rect.grow(-2.0))
	shadow(canvas, rect, r, 7 if fine else 11, 3.5 if fine else 5.0, 0.34 * a)
	var shape := rounded(rect, r)
	_draw_enamel(canvas, shape, rect, a)
	if is_primary:
		canvas.draw_polyline(Kit.closed(shape), Color(GOLD_PRIMARY, 0.96 * a), 1.6, true)
	else:
		canvas.draw_polyline(Kit.closed(shape), Color(GOLD_HI, 0.85 * a), 1.15, true)

## The home screen's lit entry: a pointed banner of the same painting, with a gilt spine at its left
## and a four-point star before the name.
static func banner_plate(canvas: CanvasItem, rect: Rect2, lit: float, alpha: float = 1.0) -> void:
	var a := clampf(lit, 0.0, 1.0) * alpha
	if a <= 0.01 or rect.size.x < 24.0 or rect.size.y < 16.0:
		return
	var tip := 14.0
	shadow(canvas, Rect2(rect.position, Vector2(rect.size.x - tip * 0.5, rect.size.y)), 4.0, 12, 5.0, 0.42 * a)
	var shape := banner_outline(rect, tip)
	_draw_enamel(canvas, shape, rect, a)
	canvas.draw_rect(Rect2(rect.position, Vector2(3.5, rect.size.y)), Color(GOLD_HI, 0.95 * a))
	canvas.draw_polyline(Kit.closed(shape), Color(GOLD_HI, 0.92 * a), 1.35, true)
	var star_at := Vector2(rect.position.x + 20.0, rect.get_center().y)
	Kit.glow(canvas, star_at, 11.0, Color(GOLD_HI, 0.34 * a))
	star4(canvas, star_at, 6.4, 2.2, Color(GOLD_HI, a))

## A primary's focus: a luminous outer champagne-gold halo ring outside the button edge.
static func halo(canvas: CanvasItem, rect: Rect2, lit: float, alpha: float = 1.0) -> void:
	var a := clampf(lit, 0.0, 1.0) * alpha
	if a <= 0.01:
		return
	var r := _cartouche_radius(rect.size.y)
	var outer := rect.grow(3.5)
	canvas.draw_polyline(Kit.closed(rounded(outer, r + 2.0)), Color(GOLD_PRIMARY, 0.32 * a), 3.6, true)
	canvas.draw_polyline(Kit.closed(rounded(outer, r + 2.0)), Color(GOLD_PRIMARY, 0.95 * a), 1.5, true)

## A general button at rest: warm ivory parchment cartouche framed by one clean antique brass border
## on paper pages; translucent midnight velvet with a single brass rim on dark grounds (`on_ink`).
static func rest(canvas: CanvasItem, rect: Rect2, alpha: float, on_ink: bool = false) -> void:
	if alpha <= 0.01 or rect.size.x < 8.0 or rect.size.y < 8.0:
		return
	var fine := rect.size.y < FINE
	var r := _cartouche_radius(rect.size.y)
	var shape := rounded(rect, r)
	if on_ink:
		canvas.draw_colored_polygon(shape, Color(VELVET_REST, 0.62 * alpha))
		canvas.draw_polyline(Kit.closed(shape), Color(GOLD, 0.68 * alpha), 1.15, true)
		return
	shadow(canvas, rect, r, 5 if fine else 7, 2.0 if fine else 3.0, 0.14 * alpha)
	Kit.gradient_fill(canvas, shape, Color(VELLUM_TOP, 0.96 * alpha), Color(VELLUM_BOT, 0.96 * alpha))
	canvas.draw_polyline(Kit.closed(shape), Color(GOLD, 0.88 * alpha), 1.2, true)

## A soft shadow of `rect`, `size` px wide, cast `drop` px down.
static func shadow(canvas: CanvasItem, rect: Rect2, r: float, size: int, drop: float, alpha: float) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.067, 0.086, 0.169, alpha)
	box.shadow_color = box.bg_color
	box.shadow_size = size
	box.set_corner_radius_all(int(r) + 2)
	var under := rect.grow(-size * 0.5)
	under.position.y += drop
	canvas.draw_style_box(box, under)

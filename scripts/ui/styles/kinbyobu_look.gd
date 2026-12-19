extends RefCounted
## kinbyobu (gold screen, moonlit night) proposal: a Rinpa gold-leaf folding screen at night. Busts sit on dark gold leaf
## (baked cards) in black lacquer frames with gold keylines and kanagu corner fittings; gold
## kirikane flakes drift down the screen.
const Kit = preload("res://scripts/ui/kit.gd")
const BACKDROP_SHADER = preload("res://scripts/ui/shaders/select_kinbyobu.gdshader")
## The random card's gold leaf. Held here: a texture load()ed inside a draw call and dropped at its
## end is freed before the frame renders, and the renderer then meets a dead texture.
const LEAF = preload("res://art/ui/select/kinpaku.png")
const LACQUER := Color("0d0907")
const LACQUER_HI := Color("221912")
const PANEL_HI := Color("3d2e21")
const PANEL := Color("231912")
const CELL_HI := Color("33261b")
const CELL := Color("1c140e")
## What a locked character's portrait keeps of its light.
const BARRED := Color(0.42, 0.4, 0.44)

# --- Backdrop ---------------------------------------------------------------------------

static func backdrop_params() -> Dictionary:
	return {"art": load("res://art/ui/select/kinbyobu.png"), "moon": Vector2(0.5, 0.086), "moon_radius": 0.049}

## Opacity of the ink washed under the header and footer text.
static func wash_strength() -> float:
	return 0.62

static func backdrop_target(accent: Color, on: bool) -> Color:
	return accent.darkened(0.25) if on else Color(0, 0, 0)

static func backdrop_apply(material: ShaderMaterial, left: Color, right: Color) -> void:
	material.set_shader_parameter("tint_left", left)
	material.set_shader_parameter("tint_right", right)

## Kirikane: small squares of gold leaf turning as they fall.
static func draw_particles(canvas: Node2D, time: float, additive: bool) -> void:
	if additive:
		return
	for i in range(26):
		var seed := i * 7.31
		var speed := 8.0 + fmod(i * 3.7, 12.0)
		var y := fposmod(time * speed + i * 97.0, 800.0) - 40.0
		var x := fposmod(i * 211.7 + sin(time * 0.35 + seed) * 26.0 + time * 5.0, 1320.0) - 20.0
		var side := 2.2 + fmod(i * 1.37, 3.2)
		var spin := time * (0.5 + fmod(i * 0.29, 1.1)) + seed
		var turn := maxf(absf(cos(spin)), 0.15)
		var catch := pow(absf(sin(spin * 1.3 + seed)), 8.0)
		var life := sin(clampf(y / 720.0, 0.0, 1.0) * PI)
		var color := Kit.GOLD_LO.lerp(Kit.GOLD_HI, 0.25 + 0.75 * catch)
		color.a = 0.8 * life
		var points := PackedVector2Array()
		for k in range(4):
			var corner := Vector2.from_angle(spin * 0.6 + k * PI * 0.5) * side
			points.append(Vector2(x, y) + Vector2(corner.x * turn, corner.y))
		canvas.draw_colored_polygon(points, color)

# --- Grid ------------------------------------------------------------------------------

static func roster_plate(canvas: Control) -> void:
	var rect := Rect2(Vector2.ZERO, canvas.size)
	Kit.gradient_fill(canvas, _box(rect), Color(PANEL_HI, 0.88), Color(PANEL, 0.92))
	# Moonlight from above: a soft warm glow over the plate's upper middle.
	Kit.shade(canvas, rect, Color(Kit.GOLD, 0.12), func(u: float, v: float) -> float:
		return exp(-pow((u - 0.5) / 0.38, 2.0)) * (1.0 - v), 10, 8)
	canvas.draw_rect(rect.grow(-1), Color(Kit.GOLD, 0.7), false, 1.0)
	canvas.draw_rect(rect.grow(-6), Color(Kit.GOLD, 0.28), false, 1.0)
	corners(canvas, rect, 22, 5.0, 1.0)

static func card_shape(size: Vector2, grow: float = 0.0) -> PackedVector2Array:
	return _box(Rect2(-grow, -grow, size.x + grow * 2, size.y + grow * 2))

static func chip_rect(slot: int, size: Vector2) -> Rect2:
	return Rect2(16, 1, 30, 17) if slot == 0 else Rect2(size.x - 46, size.y - 18, 30, 17)

static func draw_card(card) -> void:
	var r := Rect2(Vector2.ZERO, card.size)
	var hot: bool = card.is_hovered() or card.has_focus()
	var lit: bool = hot or not card.cursors.is_empty()
	var inner := r.grow(-4)
	if card.kind == "empty":
		Kit.gradient_fill(card, _box(r), CELL_HI, CELL)
	else:
		Kit.gradient_fill(card, _box(r), LACQUER_HI, LACQUER)
	var label: Font = card.label_font if card.label_font != null else card.get_theme_font("font")
	var glyph: Font = card.glyph_font if card.glyph_font != null else label
	match card.kind:
		"character":
			if card.portrait != null:
				var light := Color.WHITE if lit else Color(0.84, 0.81, 0.78)
				card.draw_texture_rect(card.portrait, inner, false, light * BARRED if card.barred else light)
		"random":
			card.draw_texture_rect(LEAF, inner, false, Color(0.62, 0.5, 0.36) if not lit else Color(0.9, 0.76, 0.55))
			var center := inner.get_center() - Vector2(0, 7)
			card.draw_circle(center, 29, Color(LACQUER, 0.92), true, -1, true)
			var spin: float = card.time * 0.9
			for i in range(3):
				var from := spin + i * TAU / 3.0
				card.draw_arc(center, 33, from, from + 1.3, 18, Color(LACQUER, 0.8), 2.4, true)
			card.draw_arc(center, 29, 0, TAU, 40, Color(Kit.GOLD, 0.8), 1.2, true)
			Kit.text_aligned(card, glyph, "？", center + Vector2(0, 15), 42, Kit.GOLD_HI, 1)
			Kit.text_aligned(card, label, "随机", Vector2(inner.get_center().x, inner.end.y - 5), 13, LACQUER, 1)
		_:
			var under: bool = not card.cursors.is_empty()
			Kit.diamond(card, inner.get_center() - Vector2(0, 6 if under else 0), 6, Color(Kit.GOLD, 0.24 if under else 0.13), false)
			if under:
				Kit.text_aligned(card, label, "敬请期待", Vector2(inner.get_center().x, inner.get_center().y + 22), 12, Color(Kit.PAPER_DIM, 0.85), 1)
	var empty: bool = card.kind == "empty"
	card.draw_rect(inner, Color(Kit.GOLD, 0.95 if lit else (0.22 if empty else 0.55)), false, 1.2 if lit else 1.0)
	if lit and card.kind != "empty":
		_sheen(card, inner, card.time)
	corners(card, r, 13, 3.5, 1.0 if lit else (0.35 if empty else 0.75))

## The padlock of a character still to unlock, on its card and on the showcase's strip: gold on a
## lacquer disc; `flash` (0..1) lights it as a pick is refused, `alpha` dims it (the card's).
static func padlock(canvas: CanvasItem, at: Vector2, radius: float, flash: float = 0.0, alpha: float = 1.0) -> void:
	if flash > 0.0:
		Kit.glow(canvas, at, radius * 2.2, Color(Kit.GOLD_HI, 0.8 * flash))
	canvas.draw_circle(at + Vector2(0, 1.5), radius + 1.5, Color(0, 0, 0, 0.5 * alpha), true, -1, true)
	canvas.draw_circle(at, radius, Color(LACQUER, alpha), true, -1, true)
	canvas.draw_arc(at, radius - 0.5, 0, TAU, 40, Color(Kit.GOLD.lerp(Kit.GOLD_HI, flash), alpha), 1.4, true)
	canvas.draw_arc(at, radius - 3.0, 0, TAU, 36, Color(Kit.GOLD, 0.35 * alpha), 0.8, true)
	Kit.padlock(canvas, at - Vector2(0, radius * 0.06), Color(Kit.GOLD.lerp(Kit.GOLD_HI, 0.35 + 0.65 * flash), alpha), radius / 15.0, LACQUER)

## A band of light crossing the gold once a second and a half while the card is lit.
static func _sheen(canvas: CanvasItem, rect: Rect2, time: float) -> void:
	var t := fposmod(time / 1.6, 1.0) * 2.2 - 0.6
	var x := rect.position.x + rect.size.x * t
	var band := PackedVector2Array([Vector2(x, rect.position.y), Vector2(x + 18, rect.position.y),
		Vector2(x - 12, rect.end.y), Vector2(x - 30, rect.end.y)])
	for piece in Geometry2D.intersect_polygons(band, _box(rect)):
		# The band entering or leaving a corner leaves a sliver that cannot be triangulated.
		if _area(piece) >= 1.0:
			canvas.draw_colored_polygon(piece, Color(1.0, 0.92, 0.7, 0.13))

static func _area(points: PackedVector2Array) -> float:
	var twice := 0.0
	for i in range(points.size()):
		twice += points[i].cross(points[(i + 1) % points.size()])
	return absf(twice) * 0.5

## Gold kanagu at the four corners of `rect`: L-shaped fittings with a rivet.
static func corners(canvas: CanvasItem, rect: Rect2, arm: float, thick: float, alpha: float) -> void:
	for corner: Array in [[rect.position, Vector2(1, 1)], [Vector2(rect.end.x, rect.position.y), Vector2(-1, 1)],
			[rect.end, Vector2(-1, -1)], [Vector2(rect.position.x, rect.end.y), Vector2(1, -1)]]:
		var at: Vector2 = corner[0]
		var s: Vector2 = corner[1]
		var points := PackedVector2Array([at, at + Vector2(arm * s.x, 0), at + Vector2(arm * s.x, thick * s.y),
			at + Vector2(thick * s.x, thick * s.y), at + Vector2(thick * s.x, arm * s.y), at + Vector2(0, arm * s.y)])
		var colors := PackedColorArray()
		for p in points:
			var shine := clampf(((p - at) * s).length() / arm, 0, 1)
			colors.append(Color(Kit.GOLD_HI.lerp(Kit.GOLD_LO, shine), alpha))
		canvas.draw_polygon(points, colors)
		canvas.draw_polyline(Kit.closed(points), Color(0.1, 0.06, 0.02, 0.8 * alpha), 1.0, true)
		canvas.draw_circle(at + Vector2(thick * 0.5, thick * 0.5) * s + Vector2(thick, thick) * s * 0.6, thick * 0.32,
			Color(Kit.GOLD_HI, alpha), true, -1, true)

# --- HUD -------------------------------------------------------------------------------

static func hud_portrait(canvas: CanvasItem, rect: Rect2, texture: Texture2D, slot: int, accent: Color, tag: String, font: Font) -> void:
	canvas.draw_rect(Rect2(rect.position + Vector2(3, 4), rect.size), Color(0, 0, 0, 0.42))
	Kit.gradient_fill(canvas, _box(rect), LACQUER_HI, LACQUER)
	var inner := rect.grow(-5)
	Kit.clipped_texture(canvas, texture, _box(inner), inner, Rect2(0, 0, 1, 1), slot == 1)
	canvas.draw_rect(inner, Color(Kit.GOLD, 0.95), false, 1.3)
	canvas.draw_rect(inner.grow(-3), Color(accent, 0.3), false, 1.0)
	corners(canvas, rect, 19, 4.5, 1.0)
	_tag(canvas, rect, slot, tag, font)

static func _tag(canvas: CanvasItem, rect: Rect2, slot: int, tag: String, font: Font) -> void:
	var width := Kit.width(font, tag, 13) + 14
	var chip := Rect2(rect.position.x + (8 if slot == 0 else rect.size.x - width - 8), rect.end.y - 9, width, 18)
	Kit.side_tag(canvas, font, chip, tag, slot, 13)

## Team strip and HUD line-up token: `state` is "picked", "next" or "waiting".
static func token(canvas: CanvasItem, rect: Rect2, texture: Texture2D, flip: bool, state: String, tint: Color) -> void:
	Kit.gradient_fill(canvas, _box(rect), LACQUER_HI, LACQUER)
	var inner := rect.grow(-2.5)
	if state == "picked" and texture != null:
		Kit.clipped_texture(canvas, texture, _box(inner), inner, Rect2(0, 0, 1, 1), flip)
		canvas.draw_rect(inner, Color(Kit.GOLD, 0.95), false, 1.0)
		corners(canvas, rect, 9, 2.5, 1.0)
	elif state == "next":
		canvas.draw_rect(inner, tint, false, 2.0)
	else:
		canvas.draw_rect(inner, Color(Kit.GOLD, 0.25), false, 1.0)

static func _box(rect: Rect2) -> PackedVector2Array:
	return PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)])

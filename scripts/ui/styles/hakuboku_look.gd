extends RefCounted
const Kit = preload("res://scripts/ui/kit.gd")
const BACKDROP_SHADER = preload("res://scripts/ui/shaders/select_hakuboku.gdshader")
const SUMI := Color("08080b")
const SHADOW := 5.0
const NEUTRAL := Color("1d2029")
const ENAMEL := Color("141a4a")
## What a locked character's portrait keeps of its light.
const BARRED := Color(0.42, 0.42, 0.48)

# --- Backdrop ---------------------------------------------------------------------------

static func backdrop_params() -> Dictionary:
	return {"ink": load("res://art/ui/select/hakuboku-ink.png")}

## Opacity of the ink washed under the header and footer text.
static func wash_strength() -> float:
	return 0.45

static func backdrop_target(accent: Color, on: bool) -> Color:
	if not on:
		return NEUTRAL
	return Color.from_hsv(accent.h, maxf(accent.s, 0.8), 0.56)

static func backdrop_apply(material: ShaderMaterial, left: Color, right: Color) -> void:
	material.set_shader_parameter("left_color", left)
	material.set_shader_parameter("right_color", right)

static func draw_particles(_canvas: Node2D, _time: float, _additive: bool) -> void:
	pass

# --- Grid ------------------------------------------------------------------------------

static func roster_plate(canvas: Control) -> void:
	var rect := Rect2(Vector2.ZERO, canvas.size)
	canvas.draw_colored_polygon(rough(rect.grow(4), 7.0, 2.2), Color(SUMI, 0.94))
	canvas.draw_rect(rect.grow(-5), Color(Kit.PAPER, 0.35), false, 1.0)

## A brush-cut rectangle: edges broken into short steps that wander a little (the grid plate, and
## the stage screen's preview in the 破墨宿命 menus).
static func rough(rect: Rect2, step: float, wander: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	var corners := [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]
	for side in range(4):
		var from: Vector2 = corners[side]
		var to: Vector2 = corners[(side + 1) % 4]
		var count := int(from.distance_to(to) / step)
		var normal := (to - from).normalized().orthogonal()
		for k in range(count):
			var jitter := sin(k * 12.9898 + side * 78.233) * 43758.5453
			jitter = (jitter - floorf(jitter) - 0.5) * 2.0 * wander
			points.append(from.lerp(to, float(k) / count) + normal * jitter)
	return points

static func _body(size: Vector2) -> Rect2:
	return Rect2(0, 0, size.x - SHADOW, size.y - SHADOW)

static func card_shape(size: Vector2, grow: float = 0.0) -> PackedVector2Array:
	var body := _body(size).grow(grow)
	return PackedVector2Array([body.position, Vector2(body.end.x, body.position.y), body.end, Vector2(body.position.x, body.end.y)])

static func chip_rect(slot: int, size: Vector2) -> Rect2:
	var body := _body(size)
	return Rect2(6, 4, 30, 17) if slot == 0 else Rect2(body.end.x - 36, body.end.y - 21, 30, 17)

static func draw_card(card) -> void:
	var body := _body(card.size)
	var hot: bool = card.is_hovered() or card.has_focus()
	var lit: bool = hot or not card.cursors.is_empty()
	var empty: bool = card.kind == "empty"
	var label: Font = card.label_font if card.label_font != null else card.get_theme_font("font")
	var glyph: Font = card.glyph_font if card.glyph_font != null else label
	card.draw_rect(Rect2(body.position + Vector2(SHADOW, SHADOW), body.size), Color(0, 0, 0, 0.9 if not empty else 0.5))
	match card.kind:
		"character":
			if card.portrait != null:
				var light := Color.WHITE if lit else Color(0.7, 0.7, 0.74)
				card.draw_texture_rect(card.portrait, body, false, light * BARRED if card.barred else light)
		"random":
			Kit.gradient_fill(card, card_shape(card.size), Color("d0202f"), Color("6e0c18"))
			var center := body.get_center() - Vector2(0, 6)
			var spin: float = card.time * 0.9
			for i in range(3):
				var from := spin + i * TAU / 3.0
				card.draw_arc(center, 30, from, from + 1.3, 18, Color(SUMI, 0.75), 3.0, true)
			Kit.text_aligned(card, glyph, "？", center + Vector2(0, 16), 46, Kit.PAPER, 1, 5, SUMI)
			Kit.text_aligned(card, label, "随机", Vector2(center.x, body.end.y - 6), 13, Kit.PAPER, 1, 3, SUMI)
		_:
			Kit.gradient_fill(card, card_shape(card.size), Color(NEUTRAL, 0.85), Color(NEUTRAL.darkened(0.45), 0.9))
			if not card.cursors.is_empty():
				Kit.text_aligned(card, label, "敬请期待", Vector2(body.get_center().x, body.get_center().y + 5), 12, Color(Kit.PAPER_DIM, 0.85), 1)
	card.draw_rect(body.grow(-1.5), SUMI, false, 3.0)
	card.draw_rect(body.grow(-4.0), Color(Kit.PAPER, 0.9 if lit else (0.12 if empty else 0.45)), false, 1.0)

## The padlock of a character still to unlock, on its card and on the showcase's strip: ivory on an
## indigo enamel disc rimmed with gold, as the menus' plates; `flash` (0..1) lights it as a pick is
## refused, `alpha` dims it (the card's).
static func padlock(canvas: CanvasItem, at: Vector2, radius: float, flash: float = 0.0, alpha: float = 1.0) -> void:
	if flash > 0.0:
		Kit.glow(canvas, at, radius * 2.2, Color(Kit.GOLD_HI, 0.8 * flash))
	canvas.draw_circle(at, radius + 1.5, Color(SUMI, alpha), true, -1, true)
	canvas.draw_circle(at, radius, Color(ENAMEL, alpha), true, -1, true)
	canvas.draw_arc(at, radius - 1.0, 0, TAU, 40, Color(Kit.GOLD.lerp(Kit.GOLD_HI, flash), alpha), 1.8, true)
	Kit.padlock(canvas, at - Vector2(0, radius * 0.06), Color(Kit.PAPER, alpha), radius / 15.0, ENAMEL)

# --- HUD -------------------------------------------------------------------------------

static func hud_portrait(canvas: CanvasItem, rect: Rect2, texture: Texture2D, slot: int, _accent: Color, tag: String, font: Font) -> void:
	var drop := Vector2(SHADOW if slot == 0 else -SHADOW, SHADOW)
	canvas.draw_rect(Rect2(rect.position + drop, rect.size), Color(0, 0, 0, 0.92))
	var points := PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)])
	Kit.clipped_texture(canvas, texture, points, rect, Rect2(0, 0, 1, 1), slot == 1)
	canvas.draw_rect(rect.grow(-1.5), SUMI, false, 3.5)
	canvas.draw_rect(rect.grow(-4.5), Color(Kit.PAPER, 0.75), false, 1.0)
	var width := Kit.width(font, tag, 13) + 14
	var chip := Rect2(rect.position.x + (8 if slot == 0 else rect.size.x - width - 8), rect.end.y - 9, width, 18)
	Kit.side_tag(canvas, font, chip, tag, slot, 13)

static func token(canvas: CanvasItem, rect: Rect2, texture: Texture2D, flip: bool, state: String, tint: Color) -> void:
	if state == "picked" and texture != null:
		canvas.draw_rect(Rect2(rect.position + Vector2(3, 3), rect.size), Color(0, 0, 0, 0.9))
		var points := PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)])
		Kit.clipped_texture(canvas, texture, points, rect, Rect2(0, 0, 1, 1), flip)
		canvas.draw_rect(rect.grow(-1), SUMI, false, 2.5)
	elif state == "next":
		canvas.draw_rect(rect, Color(SUMI, 0.6))
		canvas.draw_rect(rect.grow(-1), tint, false, 2.5)
	else:
		canvas.draw_rect(rect, Color(SUMI, 0.55))
		canvas.draw_rect(rect.grow(-1), Color(Kit.PAPER, 0.2), false, 1.0)

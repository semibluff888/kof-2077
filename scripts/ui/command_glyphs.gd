extends RefCounted
## Renders numpad notation such as "236236 + A+C" as arrow and button glyphs. Standing is the
## default, so a 5 before a button is left out ("5A > A > C" reads A › A › C); "j." stays as text
## and ">" (a follow-up press) is a small gold chevron. With `paper` (破墨宿命's paper pages) the
## directions are ink on pale discs, the buttons pigment discs and the joins vermilion and ink.
const Kit = preload("res://scripts/ui/kit.gd")
const Haku = preload("res://scripts/ui/hakuboku_menu.gd")
const BUTTON_TINTS := {"A": Color("5fc0ff"), "B": Color("6fd69a"), "C": Color("ffb44c"), "D": Color("ff6f6f")}
const BUTTONS := ["A", "B", "C", "D"]

static func tokens(notation: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var i := 0
	while i < notation.length():
		var character := notation[i]
		var next := notation[i + 1] if i + 1 < notation.length() else ""
		if character == "j" and next == ".":
			result.append({"kind": "text", "value": "j."})
			i += 2
			continue
		if character == "5" and next in BUTTONS:
			i += 1
			continue
		if character in ["1", "2", "3", "4", "5", "6", "7", "8", "9"]:
			result.append({"kind": "dir", "value": int(character)})
		elif character in BUTTONS:
			result.append({"kind": "button", "value": character})
		elif character == "+":
			result.append({"kind": "plus", "value": "+"})
		elif character == "/":
			result.append({"kind": "or", "value": "/"})
		elif character == ">":
			result.append({"kind": "then", "value": ">"})
		elif character != " ":
			result.append({"kind": "text", "value": character})
		i += 1
	return result

static func _advance(token: Dictionary, height: float, font: Font) -> float:
	match token.kind:
		"dir", "button": return height + 2
		"plus", "or": return height * 0.6
		"then": return height * 0.75
	return Kit.width(font, token.value, int(height * 0.7)) + 3

static func measure(notation: String, height: float, font: Font) -> float:
	var total := 0.0
	for token in tokens(notation):
		total += _advance(token, height, font)
	return total

## Draws glyphs starting at `at` (left edge, vertical center). Returns the width.
static func paint(canvas: CanvasItem, font: Font, notation: String, at: Vector2, height: float = 24.0, alpha: float = 1.0, paper: bool = false) -> float:
	var x := at.x
	for token in tokens(notation):
		draw_token(canvas, font, token, Vector2(x, at.y), height, alpha, paper)
		x += _advance(token, height, font)
	return x - at.x

## One token with its left edge at `at.x`, centred on `at.y`.
static func draw_token(canvas: CanvasItem, font: Font, token: Dictionary, at: Vector2, height: float, alpha: float = 1.0, paper: bool = false) -> void:
	var radius := height * 0.5
	match token.kind:
		"dir":
			if paper:
				Haku.arrow(canvas, Vector2(at.x + radius, at.y), radius, int(token.value), alpha)
			else:
				Kit.arrow(canvas, Vector2(at.x + radius, at.y), radius, int(token.value), Color(Kit.PAPER, alpha))
		"button":
			if paper:
				Haku.button(canvas, font, str(token.value), Vector2(at.x + radius, at.y), radius, alpha)
			else:
				button(canvas, font, str(token.value), Vector2(at.x + radius, at.y), radius, alpha)
		"plus", "or":
			var join := (Haku.SHU if token.kind == "plus" else Haku.SUMI_DIM) if paper else Kit.GOLD
			Kit.text_aligned(canvas, font, token.value, Vector2(at.x + height * 0.3, at.y + height * 0.22), int(height * 0.62), Color(join, alpha), 1)
		"then":
			var tip := Vector2(at.x + height * 0.5, at.y)
			canvas.draw_polyline(PackedVector2Array([tip + Vector2(-height * 0.16, -height * 0.2), tip, tip + Vector2(-height * 0.16, height * 0.2)]),
				Color(Haku.SUMI_DIM if paper else Kit.GOLD, alpha), maxf(1.4, height * 0.08), true)
		_:
			Kit.text(canvas, font, token.value, Vector2(at.x, at.y + height * 0.24), int(height * 0.7), Color(Haku.SUMI_SOFT if paper else Kit.PAPER_DIM, alpha))

## A face button of the game's notation (A to D in their colours) centred at `center`.
static func button(canvas: CanvasItem, font: Font, value: String, center: Vector2, radius: float, alpha: float = 1.0) -> void:
	var tint: Color = BUTTON_TINTS.get(value, Kit.MUTED)
	canvas.draw_circle(center, radius, Color(Kit.INK_900, alpha), true, -1, true)
	canvas.draw_circle(center, radius - 1.5, Color(tint.darkened(0.2), alpha), true, -1, true)
	canvas.draw_arc(center, radius - 1.0, 0, TAU, 24, Color(tint.lightened(0.35), 0.8 * alpha), 1.0, true)
	Kit.text_aligned(canvas, font, value, center + Vector2(0, radius * 0.44), int(radius * 1.2), Color(Kit.PAPER, alpha), 1)

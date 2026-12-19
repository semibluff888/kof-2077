extends RefCounted
const Kit = preload("res://scripts/ui/kit.gd")
const Haku = preload("res://scripts/ui/hakuboku_menu.gd")

## Where the grades part (ms): under the first four bars, under the second three, under the last
## two, else one.
const LIMITS := [70.0, 130.0, 200.0]
## A held grade stays while the round trip is within this of its range: near a limit the colour
## does not flicker with each ping.
const HOLD := 5.0
const BARS := 4
## The number's highest value.
const MOST := 999
## Green, yellow, red: on ink (the buttons' B, C and D tints of the HUD) and on 破墨宿命's paper
## (the same buttons' pigments).
const ON_INK := [Color("6fd69a"), Color("e8bf3c"), Color("ff6f6f")]
const ON_PAPER := [Color("3f7f62"), Color("b9832e"), Color("b03a2e")]

## The grade of a round trip: 4 to 1 bars, 0 while it is not known (negative). With `held` (the
## grade shown so far), that grade stays while the round trip is within HOLD of its range.
static func grade(rtt_ms: float, held: int = 0) -> int:
	if rtt_ms < 0.0:
		return 0
	# Held while a round trip HOLD better or worse would still be in its range: a grade changes
	# HOLD past the limit either way (from three bars to two at 135 ms, back at 125).
	if held > 0 and _plain(rtt_ms + HOLD - 0.01) <= held and held <= _plain(rtt_ms - HOLD):
		return held
	return _plain(rtt_ms)

static func _plain(rtt_ms: float) -> int:
	for i in range(LIMITS.size()):
		if rtt_ms < float(LIMITS[i]):
			return BARS - i
	return 1

## A grade's colour (green for 3 and 4, yellow for 2, red for 1 and for a warning's 0).
static func tint(lit: int, paper: bool) -> Color:
	var colors: Array = ON_PAPER if paper else ON_INK
	return colors[0] if lit >= 3 else (colors[1] if lit == 2 else colors[2])

## The number as the signal writes it.
static func text(rtt_ms: float) -> String:
	return "%dms" % mini(maxi(0, roundi(rtt_ms)), MOST)

## The bars' size at a text size: their width, the gap between them and the tallest's height.
static func _bar(size: int) -> Vector3:
	var unit := size / 15.0
	return Vector3(roundf(3.0 * unit), maxf(1.0, roundf(2.0 * unit)), roundf(13.0 * unit))

## How wide the signal is with `label` after it (`font` the label's).
static func width(label: String, font: Font, size: int) -> float:
	var bar := _bar(size)
	var bars := bar.x * BARS + bar.y * (BARS - 1)
	return bars + (roundf(6.0 * size / 15.0) + Kit.width(font, label, size) if not label.is_empty() else 0.0)

## Draws the signal from `at` (its left end, on the label's baseline): `lit` of the bars, then
## `label` in their colour, red with every bar dark when `lit` is 0. On ink the bars and the label
## get a dark rim (`outline`, as the menus' text has). Returns the width.
static func draw(canvas: CanvasItem, at: Vector2, lit: int, label: String, font: Font, size: int, paper: bool,
		alpha: float = 1.0, outline: int = 0, pending := false) -> float:
	var color := tint(lit, paper)
	if pending:
		color = Haku.SUMI_DIM if paper else Kit.PAPER_DIM
	var dark: Color = Color(Haku.SUMI_DIM, 0.3) if paper else Color(Kit.PAPER_DIM, 0.28)
	var bar := _bar(size)
	var x := roundf(at.x)
	var bottom := roundf(at.y)
	for i in range(BARS):
		var height := roundf(bar.z * (0.35 + 0.65 * i / float(BARS - 1)))
		var rect := Rect2(x, bottom - height, bar.x, height)
		if outline > 0:
			canvas.draw_rect(rect.grow(1.0), Color(Kit.INK_900, 0.55 * alpha))
		canvas.draw_rect(rect, Color(color if i < lit else dark, (color.a if i < lit else dark.a) * alpha))
		x += bar.x + bar.y
	var total := x - bar.y - roundf(at.x)
	if label.is_empty():
		return total
	x = roundf(at.x) + total + roundf(6.0 * size / 15.0)
	Kit.text(canvas, font, label, Vector2(x, at.y), size, Color(color, alpha), outline)
	return x + Kit.width(font, label, size) - roundf(at.x)

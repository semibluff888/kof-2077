extends Control
const Kit = preload("res://scripts/ui/kit.gd")
const Haku = preload("res://scripts/ui/hakuboku_menu.gd")
const VISIBLE := 5
## With the menu's 478 px column this makes five 82 px cards that fill it exactly, so the
## first and last card line up with the preview frame beside them.
const GAP := 15.0
## Room for a focused card's brackets, which reach 3 px past the card.
const INSET := 4.0
const WHEEL_STEP := 64.0
## Exponential approach rate of the scroll offset (per second).
const EASE := 14.0
var content := Control.new()
var cards: Array[Control] = []
var card_height: float = 0.0
## Scroll offset shown now, and the one it eases towards (px from the top of the column).
var offset: float = 0.0
var target: float = 0.0
var _marks := Control.new()
## 破墨宿命's marks: the diamond's radius and its paper halo, how far it stands in from the
## column's top or bottom, and how far and how often the mark nods toward the hidden maps.
const MARK_RADIUS := 11.0
const MARK_HALO := 2.0
const MARK_AT := 15.0
const MARK_NOD := 2.0
const MARK_RATE := 3.2
var _time: float = 0.0

func _init(bounds: Rect2) -> void:
	name = "StageList"
	position = bounds.position
	size = bounds.size
	clip_contents = true
	# Takes the mouse wheel (tests treat it like a ScrollContainer, not decoration).
	mouse_filter = Control.MOUSE_FILTER_PASS
	set_meta("interactive", true)
	card_height = floorf((size.y - INSET * 2.0 - GAP * (VISIBLE - 1)) / VISIBLE)
	content.name = "Cards"
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(content)
	_marks.name = "Marks"
	_marks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_marks.size = size
	_marks.draw.connect(_draw_marks)
	add_child(_marks)

func add_card(card: Control) -> void:
	card.position = Vector2(INSET, INSET + cards.size() * (card_height + GAP))
	card.size = Vector2(size.x - INSET * 2.0, card_height)
	content.add_child(card)
	cards.append(card)
	content.size = Vector2(size.x, content_height())
	card.focus_entered.connect(func() -> void: reveal(card))
	_apply()

func content_height() -> float:
	return INSET * 2.0 + cards.size() * card_height + maxf(cards.size() - 1, 0) * GAP

func max_offset() -> float:
	return maxf(0.0, content_height() - size.y)

func scroll_by(amount: float) -> void:
	target = clampf(target + amount, 0.0, max_offset())

## Scrolls just enough for the whole card (and its focus brackets) to show.
func reveal(card: Control, instant: bool = false) -> void:
	var top := card.position.y - INSET
	var bottom := card.position.y + card.size.y + INSET
	if top < target:
		target = top
	elif bottom > target + size.y:
		target = bottom - size.y
	target = clampf(target, 0.0, max_offset())
	if instant:
		settle()

## Jumps to the target offset (the screen's first frame, and tests).
func settle() -> void:
	offset = target
	_apply()

## The part of the card inside the frame, 0..1.
func visible_fraction(card: Control) -> float:
	var top := card.position.y - offset
	var shown := minf(top + card.size.y, size.y) - maxf(top, 0.0)
	return clampf(shown / card.size.y, 0.0, 1.0)

func _gui_input(event: InputEvent) -> void:
	var wheel := event as InputEventMouseButton
	if wheel == null or not wheel.pressed:
		return
	var step := WHEEL_STEP * (wheel.factor if wheel.factor > 0.0 else 1.0)
	if wheel.button_index == MOUSE_BUTTON_WHEEL_UP:
		scroll_by(-step)
		accept_event()
	elif wheel.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		scroll_by(step)
		accept_event()

func _process(delta: float) -> void:
	if Haku.active() and max_offset() > 0.0:
		_time += delta
		_marks.queue_redraw()
	if is_equal_approx(offset, target):
		return
	offset = target if absf(target - offset) < 0.25 else lerpf(offset, target, 1.0 - exp(-delta * EASE))
	_apply()

func _apply() -> void:
	content.position.y = -offset
	for card in cards:
		card.modulate.a = lerpf(0.35, 1.0, smoothstep(0.35, 1.0, visible_fraction(card)))
	_marks.queue_redraw()

func _draw_marks() -> void:
	var edge := MARK_AT if Haku.active() else 9.0
	if offset > 1.0:
		_chevron(Vector2(size.x * 0.5, edge), -1.0)
	if offset < max_offset() - 1.0:
		_chevron(Vector2(size.x * 0.5, size.y - edge), 1.0)

func _chevron(center: Vector2, direction: float) -> void:
	if Haku.active():
		_ink_chevron(center, direction)
		return
	Kit.diamond(_marks, center, 9.0, Color(Kit.INK_900, 0.85))
	var points := PackedVector2Array([center + Vector2(-5, -2.5 * direction), center + Vector2(0, 2.5 * direction), center + Vector2(5, -2.5 * direction)])
	_marks.draw_polyline(points, Color(Kit.GOLD_HI, 0.9), 1.5, true)

## 破墨宿命: a solid sumi diamond in a paper halo (it stands over the cut-off entry), a bold
## paper-white chevron on it, the whole mark nodding toward the hidden maps.
func _ink_chevron(center: Vector2, direction: float) -> void:
	var at := center + Vector2(0, direction * MARK_NOD * (0.5 + 0.5 * sin(_time * MARK_RATE)))
	Kit.diamond(_marks, at, MARK_RADIUS + MARK_HALO, Color(Haku.PAPER_HI, 0.95))
	Kit.diamond(_marks, at, MARK_RADIUS, Haku.SUMI)
	var tip := at + Vector2(0, 2.5 * direction)
	var points := PackedVector2Array([tip + Vector2(-5, -5 * direction), tip, tip + Vector2(5, -5 * direction)])
	_marks.draw_polyline(points, Haku.PAPER_HI, 2.2, true)

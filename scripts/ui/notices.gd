extends Control
const Kit = preload("res://scripts/ui/kit.gd")
const Haku = preload("res://scripts/ui/hakuboku_menu.gd")
const BRIEF := 1.6
const NORMAL := 3.5
const LONG := 5.0
const STAY := -1.0
## The strips' middle across the screen, and the first one's middle down it: the system icons' line
## (system_corner.MIDDLE), in a fight clear of the clock, the round's label and practice's chip.
const CENTER := 640.0
const MIDDLE := 36.0
const FIGHT_MIDDLE := 170.0
## Under the home screen's bar (home_bar.HEIGHT), over the tabs of a page there.
const HOME_MIDDLE := 86.0
const HEIGHT := 40.0
const FIGHT_HEIGHT := 32.0
const GAP := 6.0
const FONT := 18
const FIGHT_FONT := 16
## The words' room at most (longer ones are set smaller) and the ends the strip fades out over.
const WIDEST := 560.0
const EDGE := 92.0
## The mark before the words.
const MARK := 28.0
const MOST := 3
const OPEN := 0.28
const LEAVE := 0.28
## The light running out along the hairlines as a line comes (or is said again).
const GLINT := 0.6

## One line of news.
class Line:
	var topic: String
	var text: String
	var error: bool
	## Seconds left (negative: it stays).
	var left: float
	var leaving: bool = false
	## How far it is in (0..1), the strip's width now, its place down the stack, and the time since
	## its words came and since it was last said.
	var alpha: float = 0.0
	var span: float = 0.0
	var place: float = 0.0
	var words: float = 0.0
	var glint: float = 0.0

var app: Node2D
var system: CanvasLayer
var lines: Array[Line] = []
## The last words on each topic, kept once they are gone, and the topic last spoken on.
var _last: Dictionary = {}
var _topic: String = ""

func _init() -> void:
	name = "Notices"
	size = Vector2(1280, 720)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE

func say(text: String, error: bool = false, seconds: float = NORMAL, topic: String = "page") -> void:
	if text.is_empty():
		return
	_last[topic] = text
	_topic = topic
	var line := _line(topic)
	if line == null:
		line = Line.new()
		line.topic = topic
		line.place = float(lines.size())
		lines.append(line)
		line.span = _span(text) * 0.35
		var standing := lines.filter(func(each: Line) -> bool: return not each.leaving)
		if standing.size() > MOST:
			standing[0].leaving = true
	if line.text != text:
		line.text = text
		line.words = 0.0
	line.error = error
	line.left = maxf(seconds, NORMAL) if error and seconds >= 0.0 else seconds
	line.leaving = false
	line.glint = 0.0
	queue_redraw()

## Takes a topic's line away ("" every line), its words forgotten.
func hush(topic: String = "") -> void:
	for line in lines:
		if topic.is_empty() or line.topic == topic:
			line.leaving = true
	if topic.is_empty():
		_last.clear()
	else:
		_last.erase(topic)

## The last words on a topic ("" the last of all), also once they have gone.
func said(topic: String = "") -> String:
	return _last.get(_topic if topic.is_empty() else topic, "")

## Whether a line is up on a topic ("" any).
func up(topic: String = "") -> bool:
	return lines.any(func(line: Line) -> bool: return not line.leaving and (topic.is_empty() or line.topic == topic))

## Whether the line up on a topic is an error.
func failed(topic: String) -> bool:
	var line := _line(topic)
	return line != null and line.error

## Where the strip on a topic stands once it is in (empty without one; the tests read it).
func rect(topic: String) -> Rect2:
	var line := _line(topic)
	if line == null:
		return Rect2()
	var wide := _span(line.text)
	return Rect2(CENTER - wide * 0.5, _middle(line.place) - _height() * 0.5, wide, _height())

## How far right the first strip reaches with its words and the dense part of its end, and how far
## it is in (0..1): what a screen has on that line there makes room meanwhile (ScreenHeader's steps).
func reach() -> Vector2:
	var most := Vector2.ZERO
	if not _compact():
		for line in lines:
			if line.place < 0.5 and line.alpha > most.y:
				most = Vector2(CENTER + _span(line.text) * 0.5 - EDGE * 0.3, line.alpha)
	return most

func _line(topic: String) -> Line:
	for line in lines:
		if line.topic == topic:
			return line
	return null

func _compact() -> bool:
	return system.match_status.in_fight()

func _height() -> float:
	return FIGHT_HEIGHT if _compact() else HEIGHT

func _middle(place: float) -> float:
	var first := FIGHT_MIDDLE if _compact() else (HOME_MIDDLE if system.under_bar() else MIDDLE)
	return first + place * (_height() + GAP)

func _font_size(text: String) -> int:
	return Kit.fitted(app.catalog.title_font, text, FIGHT_FONT if _compact() else FONT, WIDEST)

## The strip's whole width for `text`: the mark, the words and the ends it fades out over.
func _span(text: String) -> float:
	return MARK + Kit.width(app.catalog.title_font, text, _font_size(text)) + EDGE * 2.0

func _process(delta: float) -> void:
	if lines.is_empty():
		return
	var place := 0
	for line in lines:
		if line.left > 0.0 and not line.leaving:
			line.left = maxf(0.0, line.left - delta)
			line.leaving = line.left == 0.0
		line.alpha = move_toward(line.alpha, 0.0 if line.leaving else 1.0, delta / (LEAVE if line.leaving else OPEN))
		line.span = lerpf(line.span, _span(line.text), 1.0 - exp(-14.0 * delta))
		line.place = lerpf(line.place, float(place), 1.0 - exp(-14.0 * delta))
		line.words += delta
		line.glint += delta
		# The lines under one that goes move up once it is nearly gone.
		if not line.leaving or line.alpha > 0.3:
			place += 1
	lines = lines.filter(func(line: Line) -> bool: return not line.leaving or line.alpha > 0.0)
	queue_redraw()

func _draw() -> void:
	for line in lines:
		_strip(line, _compact(), system.paper())

func _strip(line: Line, compact: bool, paper: bool) -> void:
	var a := Kit.ease_out(line.alpha)
	var height := _height()
	var top := roundf(_middle(line.place) - height * 0.5)
	if line.leaving:
		top -= 6.0 * (1.0 - a)
	var bounds := Rect2(CENTER - line.span * 0.5, top, line.span, height)
	var ground: Color = Haku.SUMI if paper else (Kit.INK_900.lerp(Kit.CRIMSON_DEEP, 0.34) if line.error else Kit.INK_900)
	var rim: Color = Haku.BAR_ON_INK if paper else (Kit.CRIMSON.lightened(0.18) if line.error else Kit.GOLD)
	var light: Color = Haku.PAPER_HI if paper else Kit.GOLD_HI
	_ground(bounds, Color(ground, 0.93 * a))
	_hairline(bounds, bounds.position.y + 0.5, Color(rim, (0.42 if paper else 0.85) * a))
	_hairline(bounds, bounds.end.y - 0.5, Color(rim, (0.22 if paper else 0.4) * a))
	_glint(bounds, line.glint / GLINT, Color(light, a))
	var font: Font = app.catalog.title_font
	var font_size := _font_size(line.text)
	var wide := MARK + Kit.width(font, line.text, font_size)
	var left := roundf(CENTER - wide * 0.5)
	var middle := top + height * 0.5
	var words := a * Kit.ease_out((line.words - 0.05) / 0.22)
	_mark(Vector2(left + 9.0, middle), line.error, compact, paper, words)
	var baseline := roundf(middle + (font.get_ascent(font_size) - font.get_descent(font_size)) * 0.5)
	Kit.text(self, font, line.text, Vector2(left + MARK, baseline), font_size,
		Color(Haku.PAPER_HI if paper else Kit.PAPER, words), 0 if paper else 2)

## The strip's ink: whole in the middle, gone at both ends.
func _ground(bounds: Rect2, color: Color) -> void:
	var edge := minf(EDGE, bounds.size.x * 0.5)
	const STEPS := 6
	for side: float in [0.0, 1.0]:
		for i in range(STEPS):
			var from := float(i) / STEPS
			var to := float(i + 1) / STEPS
			var x0 := absf(side * bounds.size.x - from * edge) + bounds.position.x
			var x1 := absf(side * bounds.size.x - to * edge) + bounds.position.x
			var c0 := Color(color, color.a * smoothstep(0.0, 1.0, from))
			var c1 := Color(color, color.a * smoothstep(0.0, 1.0, to))
			draw_polygon(PackedVector2Array([Vector2(x0, bounds.position.y), Vector2(x1, bounds.position.y),
				Vector2(x1, bounds.end.y), Vector2(x0, bounds.end.y)]), PackedColorArray([c0, c1, c1, c0]))
	if bounds.size.x > edge * 2.0:
		draw_rect(Rect2(bounds.position.x + edge, bounds.position.y, bounds.size.x - edge * 2.0, bounds.size.y), color)

func _hairline(bounds: Rect2, y: float, color: Color) -> void:
	var x := bounds.position.x
	var w := bounds.size.x
	draw_polyline_colors(PackedVector2Array([Vector2(x, y), Vector2(x + w * 0.3, y), Vector2(x + w * 0.7, y), Vector2(x + w, y)]),
		PackedColorArray([Color(color, 0.0), color, color, Color(color, 0.0)]), 1.0, true)

## Two lights running out from the middle of the upper hairline to its ends.
func _glint(bounds: Rect2, t: float, color: Color) -> void:
	if t <= 0.0 or t >= 1.0:
		return
	var strength := sin(PI * t) * color.a
	var y := bounds.position.y + 0.5
	for side: float in [-1.0, 1.0]:
		var at := CENTER + side * bounds.size.x * 0.5 * Kit.ease_out(t)
		draw_polyline_colors(PackedVector2Array([Vector2(at - 34.0, y), Vector2(at, y), Vector2(at + 34.0, y)]),
			PackedColorArray([Color(color, 0.0), Color(color, strength), Color(color, 0.0)]), 2.0, true)

## News has a small gold diamond (paper's tone on paper), an error a crimson one with an
## exclamation mark.
func _mark(at: Vector2, error: bool, compact: bool, paper: bool, alpha: float) -> void:
	if not error:
		var tone: Color = Haku.BAR_ON_INK if paper else Kit.GOLD
		Kit.diamond(self, at, 4.0, Color(tone, alpha))
		Kit.diamond(self, at, 7.5, Color(tone, 0.55 * alpha), false, 1.0)
		return
	var radius := 10.0 if compact else 11.5
	Kit.diamond(self, at, radius, Color(Haku.SHU if paper else Kit.CRIMSON, alpha))
	var ink := Color(Haku.PAPER_HI if paper else Kit.PAPER, alpha)
	draw_line(at + Vector2(0, -radius * 0.48), at + Vector2(0, radius * 0.12), ink, 2.0, true)
	draw_circle(at + Vector2(0, radius * 0.42), 1.3, ink, true, -1, true)

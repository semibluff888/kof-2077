extends Control
const Kit = preload("res://scripts/ui/kit.gd")
const Haku = preload("res://scripts/ui/hakuboku_menu.gd")
const TITLE := "正在搜索对手"
const CANCEL_CAPTION := "取消匹配"
## The bar's right edge (the screen's) and foot on a screen, and in a fight, in the corner under
## the P2 gauge.
const RIGHT := 1280.0
const BOTTOM := 708.0
const FIGHT_RIGHT := 1280.0
const FIGHT_BOTTOM := 718.0
## The bar's size on a screen and in a fight, and the cross's width at its right end.
const SIZE := Vector2(372, 52)
const FIGHT_SIZE := Vector2(286, 26)
const CANCEL := 46.0
const FIGHT_CANCEL := 28.0
## How fast the bar comes and goes.
const FADE := 0.25

var app: Node2D
var system: CanvasLayer
var bar: Bar
var cancel: Cancel
var time: float = 0.0
var _alpha: float = 0.0

func _init() -> void:
	name = "MatchStatus"
	size = Vector2(1280, 720)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE

func _ready() -> void:
	bar = Bar.new()
	bar.name = "match_status"
	bar.status = self
	bar.visible = false
	add_child(bar)
	cancel = Cancel.new()
	cancel.name = "match_cancel"
	cancel.status = self
	cancel.pressed.connect(_pressed)
	bar.add_child(cancel)

## Whether the bar is up: this game is matching.
func held() -> bool:
	return app != null and app.matchmaker != null and app.matchmaker.queued()

## The time in the queue as the bar shows it (mm:ss, the minutes going on past 99).
func clock_text() -> String:
	var seconds := int(app.matchmaker.elapsed_ms() / 1000.0)
	return "%02d:%02d" % [seconds / 60, seconds % 60]

## In a fight (not under its pause menu): the slim bar in the corner under the gauges.
func in_fight() -> bool:
	return app.screen == "battle" and not app.paused and system.page.is_empty()

## Where the bar stands now: the bottom-right corner (slim in a fight).
func bar_rect() -> Rect2:
	if in_fight():
		return Rect2(Vector2(FIGHT_RIGHT, FIGHT_BOTTOM) - FIGHT_SIZE, FIGHT_SIZE)
	return Rect2(Vector2(RIGHT, BOTTOM) - SIZE, SIZE)

## The cross's width at the bar's right end.
func cancel_width() -> float:
	return FIGHT_CANCEL if in_fight() else CANCEL

func _process(delta: float) -> void:
	if app == null or bar == null:
		return
	time += delta
	_alpha = move_toward(_alpha, 1.0 if held() else 0.0, delta / FADE)
	# In a fight the bar comes and goes with the HUD (in on the "Fight" call, out for a knockout).
	var chrome := 1.0
	if in_fight() and app.view != null:
		chrome = app.view.hud.chrome
	var rect := bar_rect()
	bar.position = rect.position
	bar.size = rect.size
	var cut := cancel_width()
	cancel.position = Vector2(rect.size.x - cut, 0)
	cancel.size = Vector2(cut, rect.size.y)
	bar.modulate.a = _alpha * chrome
	bar.visible = bar.modulate.a > 0.0
	var live := held() and bar.modulate.a > 0.5
	bar.mouse_filter = Control.MOUSE_FILTER_STOP if live else Control.MOUSE_FILTER_IGNORE
	cancel.mouse_filter = Control.MOUSE_FILTER_STOP if live else Control.MOUSE_FILTER_IGNORE
	bar.queue_redraw()

func _pressed() -> void:
	if not held():
		return
	app.sound.ui("ui.back")
	app.stop_matching()

## A value 0..1 that is the same for `seed` every run (the motes' placing).
func hashed(seed: float) -> float:
	return fposmod(sin(seed * 12.9898 + 78.233) * 43758.5453, 1.0)

## The bar: its ground, the turning mark, 正在搜索对手 and the time; the cross (Cancel) on its right.
class Bar extends Control:
	var status: Control

	func _init() -> void:
		focus_mode = Control.FOCUS_NONE
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var compact: bool = status.in_fight()
		var paper: bool = status.system.paper()
		_draw_strip(compact, paper)
		var hover: float = status.cancel.hover
		if hover > 0.01:
			_caption(hover, paper)

	func _fonts() -> Array[Font]:
		var catalog: RefCounted = status.app.catalog
		return [catalog.title_font, catalog.numeric_font, catalog.display_font, catalog.body_font]

	## Text centred on the bar's height at `size` px.
	func _baseline(font: Font, font_size: int, middle: float) -> float:
		return roundf(middle + (font.get_ascent(font_size) - font.get_descent(font_size)) * 0.5)

	func _draw_strip(compact: bool, paper: bool) -> void:
		var w := size.x
		var h := size.y
		var t: float = status.time
		var cut: float = status.cancel_width()
		var ground: Color = Haku.SUMI if paper else Kit.INK_900
		var deep: Color = Haku.SUMI if paper else Color("2a0d16")
		var line: Color = Haku.SHU if paper else Kit.GOLD
		var light: Color = Haku.BAR_ON_INK if paper else Kit.GOLD_HI
		# The ground shades in from nothing at the left to ink, warmer towards the right end.
		var stops := [[0.0, Color(ground, 0.0)], [0.34, Color(ground, 0.78)], [0.7, Color(ground, 0.9)], [1.0, Color(deep, 0.94)]]
		for i in range(stops.size() - 1):
			var x0: float = float(stops[i][0]) * w
			var x1: float = float(stops[i + 1][0]) * w
			var c0: Color = stops[i][1]
			var c1: Color = stops[i + 1][1]
			draw_polygon(PackedVector2Array([Vector2(x0, 0), Vector2(x1, 0), Vector2(x1, h), Vector2(x0, h)]),
				PackedColorArray([c0, c1, c1, c0]))
		# Hairlines along the top and the foot, coming in with the ground.
		for edge: Array in [[0.5, 0.8], [h - 0.5, 0.32]]:
			var y: float = edge[0]
			var strength: float = edge[1]
			draw_polyline_colors(PackedVector2Array([Vector2(0, y), Vector2(w * 0.4, y), Vector2(w, y)]),
				PackedColorArray([Color(line, 0.0), Color(line, strength * 0.7), Color(line, strength)]), 1.0, true)
		# A soft light passes along the strip, left to right, every few seconds.
		var sweep := fposmod(t / 3.2, 1.0) * 1.5 - 0.25
		var cx := sweep * w
		var half := 70.0 if not compact else 46.0
		var glow := Color(light, 0.14)
		draw_polygon(PackedVector2Array([Vector2(cx - half, 0), Vector2(cx, 0), Vector2(cx, h), Vector2(cx - half, h)]),
			PackedColorArray([Color(light, 0.0), glow, glow, Color(light, 0.0)]))
		draw_polygon(PackedVector2Array([Vector2(cx, 0), Vector2(cx + half, 0), Vector2(cx + half, h), Vector2(cx, h)]),
			PackedColorArray([glow, Color(light, 0.0), Color(light, 0.0), glow]))
		# Fine motes flowing towards the time.
		var count := 22 if not compact else 12
		for i in range(count):
			var speed: float = 14.0 + 22.0 * status.hashed(i + 0.5)
			var x: float = fposmod(status.hashed(i + 3.1) * w + t * speed, w * 0.92)
			var y: float = h * (0.5 + 0.34 * sin(t * (0.6 + 0.5 * status.hashed(i + 7.7)) + i * 1.7))
			var life := smoothstep(0.0, w * 0.3, x) * (1.0 - smoothstep(w * 0.7, w * 0.92, x))
			var twinkle := 0.55 + 0.45 * sin(t * 2.3 + i * 2.1)
			var r: float = (0.9 + 1.2 * status.hashed(i + 11.3)) * (1.0 if not compact else 0.8)
			var mote := Color(light, 0.9 * life * twinkle)
			draw_circle(Vector2(x, y), r * 2.8, Color(mote, mote.a * 0.22), true, -1, true)
			draw_circle(Vector2(x, y), r, mote, true, -1, true)
		_content(compact, paper, cut, Haku.PAPER_HI if paper else Kit.PAPER, light, line)
		_divider(w - cut, h, line)
		_cross(Vector2(w - cut * 0.5, h * 0.5), compact, paper, Haku.BAR_ON_INK if paper else Kit.GOLD)

	## The turning mark, 正在搜索对手 and the time, right-aligned before the cross.
	func _content(compact: bool, paper: bool, cut: float, ink: Color, accent: Color, ring: Color) -> void:
		var faces := _fonts()
		var title_size := 14 if compact else 18
		var clock_size := 15 if compact else 22
		var h := size.y
		var x := size.x - cut - (10.0 if compact else 16.0)
		x -= _clock(faces[1], status.clock_text(), x, _baseline(faces[1], clock_size, h * 0.5), clock_size, accent, 0 if paper else 2)
		x -= 12.0 if compact else 18.0
		var relay = status.app.matchmaker.relay
		var title := "正在恢复匹配" if relay != null and relay.recovering else TITLE
		x -= Kit.text_aligned(self, faces[0], title, Vector2(x, _baseline(faces[0], title_size, h * 0.5)), title_size, ink, 2, 0 if paper else 3)
		_spinner(Vector2(x - (12.0 if compact else 18.0), h * 0.5), 5.0 if compact else 7.5, ring, accent)

	## The time right-aligned at `right` in fixed cells (every digit as wide as the widest, the colon
	## its own width), so the words before it stay put as the digits change: the width it took.
	func _clock(font: Font, text: String, right: float, baseline: float, font_size: int, color: Color, outline: int) -> float:
		var cell := 0.0
		for digit in "0123456789":
			cell = maxf(cell, Kit.width(font, digit, font_size))
		var cells: Array[float] = []
		var total := 0.0
		for character in text:
			var each := cell if character.is_valid_int() else Kit.width(font, character, font_size)
			cells.append(each)
			total += each
		var x := right - total
		for i in range(text.length()):
			Kit.text_aligned(self, font, text[i], Vector2(x + cells[i] * 0.5, baseline), font_size, color, 1, outline)
			x += cells[i]
		return total

	## A faint ring with an arc turning round it and a beating point at its centre.
	func _spinner(center: Vector2, radius: float, ring: Color, accent: Color) -> void:
		var t: float = status.time
		draw_arc(center, radius, 0, TAU, 32, Color(ring, 0.3), 1.4, true)
		var start := t * 4.2
		draw_arc(center, radius, start, start + 1.7, 16, accent, 1.8, true)
		var beat := 0.5 + 0.5 * cos(t / 1.2 * TAU)
		draw_circle(center, radius * 0.28 + beat * 0.8, Color(accent, 0.55 + 0.45 * beat), true, -1, true)

	func _divider(x: float, h: float, line: Color) -> void:
		draw_line(Vector2(x, h * 0.22), Vector2(x, h * 0.78), Color(line, 0.35), 1.0, true)

	## The cross: two strokes, lit by the mouse over a crimson (vermilion) disc.
	func _cross(center: Vector2, compact: bool, paper: bool, tone: Color) -> void:
		var hover: float = status.cancel.hover
		var arm := 4.5 if compact else 6.0
		if hover > 0.0:
			draw_circle(center, arm * 2.3, Color(Haku.SHU if paper else Kit.CRIMSON, 0.85 * hover), true, -1, true)
		var color := tone.lerp(Haku.PAPER_HI if paper else Kit.PAPER, hover)
		draw_line(center + Vector2(-arm, -arm), center + Vector2(arm, arm), color, 1.8, true)
		draw_line(center + Vector2(-arm, arm), center + Vector2(arm, -arm), color, 1.8, true)

	## 取消匹配 on a small plate over the cross while the mouse is on it.
	func _caption(hover: float, paper: bool) -> void:
		var font: Font = _fonts()[0]
		var width := Kit.width(font, CANCEL_CAPTION, 14) + 22.0
		var cut: float = status.cancel_width()
		var center := size.x - cut * 0.5
		var plate := Rect2(minf(center - width * 0.5, size.x - width), -32.0, width, 24.0)
		var baseline := _baseline(font, 14, plate.get_center().y)
		var shape := Kit.chamfer(plate, 5)
		if paper:
			draw_colored_polygon(shape, Color(Haku.PAPER_HI, 0.96 * hover))
			draw_polyline(Kit.closed(shape), Color(Haku.SUMI, 0.55 * hover), 1.0, true)
			Kit.text_aligned(self, font, CANCEL_CAPTION, Vector2(plate.get_center().x, baseline), 14, Color(Haku.SUMI, hover), 1)
		else:
			draw_colored_polygon(shape, Color(Kit.INK_900, 0.92 * hover))
			draw_polyline(Kit.closed(shape), Color(Kit.GOLD, 0.55 * hover), 1.0, true)
			Kit.text_aligned(self, font, CANCEL_CAPTION, Vector2(plate.get_center().x, baseline), 14, Color(Kit.GOLD_HI, hover), 1, 2)

## The cross at the bar's right end: a click stops matching. The bar draws it (and its caption).
class Cancel extends Button:
	var status: Control
	var hover: float = 0.0

	func _init() -> void:
		focus_mode = Control.FOCUS_NONE
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		flat = true

	func _ready() -> void:
		for state in ["normal", "hover", "pressed", "focus", "disabled"]:
			add_theme_stylebox_override(state, StyleBoxEmpty.new())

	func _process(delta: float) -> void:
		hover = move_toward(hover, 1.0 if is_hovered() and status.held() else 0.0, delta * 8.0)

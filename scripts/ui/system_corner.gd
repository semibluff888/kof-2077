extends Control
const Kit = preload("res://scripts/ui/kit.gd")
const Haku = preload("res://scripts/ui/hakuboku_menu.gd")
const NetBadge = preload("res://scripts/ui/net_badge.gd")
const ICONS := [["settings", "游戏设置"], ["help", "帮助"], ["quit", "退出游戏"]]
const SIZE := 34.0
const PITCH := 44.0
## The row's right edge (the footers' right edge) and the icons' centre line. Screen headers keep
## their step trail and mode chip left of LEFT (screen_header.gd).
const RIGHT := 1240.0
const MIDDLE := 36.0
const LEFT := RIGHT - SIZE - PITCH * 2.0
## The connection's signal: from the screens' left margin (the back icon's, menu_view.BACK_ICON),
## its line's middle on the foot button's (menu_view.FOOT_LINE, which 天梯匹配's bar shares).
const BADGE := Rect2(40, 670, 240, 28)
## How long the row takes to come up, and how long it waits after a screen change (the page turn
## or the ink) or after a page or dialog closes.
const FADE := 0.25
const SETTLE := 0.3
## The result screen opens out of the scene change's black bars: the row waits for them.
const AFTER_BATTLE := 1.0

var app: Node2D
var system: CanvasLayer
var icons: Array[Button] = []
var badge: NetBadge
## The screen the row last saw, and the time since it changed or the layer stopped blocking
## (negative while the row waits).
var _screen: String = ""
var _clock: float = 0.0
var _alpha: float = 0.0
var _blocked: bool = false

func _init() -> void:
	name = "Corner"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	# The whole screen (the icons top right, the signal bottom left), letting the mouse through.
	size = Vector2(1280, 720)
	modulate.a = 0.0

func _ready() -> void:
	badge = NetBadge.new()
	badge.name = "corner_signal"
	badge.app = app
	badge.server = true
	badge.paper = _paper
	badge.position = BADGE.position
	badge.size = BADGE.size
	add_child(badge)
	for i in range(ICONS.size()):
		var icon := Icon.new()
		icon.kind = ICONS[i][0]
		icon.caption = ICONS[i][1]
		icon.name = "corner_" + icon.kind
		icon.corner = self
		icon.position = Vector2(LEFT + PITCH * i, MIDDLE - SIZE * 0.5)
		icon.size = Vector2(SIZE, SIZE)
		icon.pressed.connect(_pressed.bind(icon.kind))
		add_child(icon)
		icons.append(icon)

## Whether the row is up (and its icons clickable).
func shown() -> bool:
	return _alpha > 0.5

func _wanted() -> bool:
	if app == null or app.gui == null or not app.gui.visible:
		return false
	if app.screen in ["home", "battle"]:
		return false
	if app.screen == "order" and app.selection.order.revealing():
		return false
	return true

func _process(delta: float) -> void:
	if app == null:
		return
	var blocked: bool = system.blocking()
	if app.screen != _screen:
		_clock = -(AFTER_BATTLE if app.screen == "result" and _screen == "battle" else SETTLE)
		_screen = app.screen
	elif _blocked and not blocked:
		_clock = -SETTLE
	_blocked = blocked
	_clock += delta
	var target := 1.0 if _wanted() and not blocked and _clock >= 0.0 else 0.0
	# A page or dialog takes the row away at once: a page turn reads the screen under it.
	_alpha = 0.0 if blocked else move_toward(_alpha, target, delta / FADE)
	modulate.a = _alpha
	visible = _alpha > 0.0
	for icon in icons:
		icon.mouse_filter = Control.MOUSE_FILTER_STOP if shown() else Control.MOUSE_FILTER_IGNORE
	queue_redraw()

## A page or dialog opened: the row goes at once (not a frame later), and waits SETTLE once it
## has closed.
func drop() -> void:
	_alpha = 0.0
	_blocked = true
	modulate.a = 0.0
	visible = false
	for icon in icons:
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE

func _pressed(kind: String) -> void:
	if not shown():
		return
	if app.sound != null:
		app.sound.ui("ui.confirm")
	match kind:
		"help":
			app.show_help()
		"settings":
			app.show_settings()
		"quit":
			system.confirm_quit()

## Whether the screen under the row is 破墨宿命's paper (ink icons) rather than ink.
func _paper() -> bool:
	return Haku.active() and app.gui.on_paper

## The hovered icon's name.
func _draw() -> void:
	for icon in icons:
		if icon.hover <= 0.01:
			continue
		var at := Vector2(icon.position.x + SIZE * 0.5, MIDDLE + SIZE * 0.5 + 22.0)
		var font: Font = app.catalog.title_font
		if Haku.active():
			var tone: Color = Haku.SUMI if _paper() else Haku.TEXT_ON_INK
			Kit.text_aligned(self, font, icon.caption, at, 15, Color(tone, icon.hover), 1)
		else:
			Kit.text_aligned(self, font, icon.caption, at, 15, Color(Kit.GOLD_HI, icon.hover), 1, 3)

## One icon on `canvas` (its own rect), lit by `hover`.
func draw_icon(canvas: Control, kind: String, hover: float) -> void:
	var center := Vector2(SIZE, SIZE) * 0.5
	var tone := disc(canvas, center, SIZE * 0.5 - 1.5, hover, _paper())
	match kind:
		"help":
			_question(canvas, center, tone)
		"settings":
			_gear(canvas, center, tone)
		"quit":
			_power(canvas, center, tone)

## An icon's round plate, lit by `hover` (0..1), in the screen's look (`paper`: 破墨宿命's paper,
## else its ink): a ring over a faint disc, crimson (vermilion on paper) under the mouse. Returns
## the tone for the mark inside. Shared with the screens' back icon (DuelButton.icon_back).
static func disc(canvas: CanvasItem, center: Vector2, radius: float, hover: float, paper: bool, alpha: float = 1.0) -> Color:
	var tone: Color
	if Haku.active():
		tone = (Haku.SUMI if paper else Haku.TEXT_ON_INK).lerp(Haku.SHU if paper else Haku.SHU_HI, hover)
		canvas.draw_circle(center, radius, Color(Haku.PAPER_HI if paper else Haku.GROUND, (0.35 + 0.25 * hover) * alpha))
		canvas.draw_arc(center, radius, 0, TAU, 40, Color(tone, (0.6 + 0.4 * hover) * alpha), 1.5, true)
	else:
		canvas.draw_circle(center, radius, Color(Kit.INK_900, (0.6 + 0.2 * hover) * alpha))
		if hover > 0.0:
			canvas.draw_circle(center, radius, Color(Kit.CRIMSON_DEEP, 0.55 * hover * alpha))
		canvas.draw_arc(center, radius, 0, TAU, 40, Color(Kit.GOLD, (0.6 + 0.4 * hover) * alpha), 1.5, true)
		tone = Kit.GOLD.lerp(Kit.GOLD_HI, hover)
	return Color(tone, tone.a * alpha)

## A question mark: the hook over the top, the stem and the dot.
static func _question(canvas: Control, center: Vector2, tone: Color) -> void:
	var hook := center + Vector2(0, -4.0)
	canvas.draw_arc(hook, 5.2, PI * 1.0, PI * 2.3, 18, tone, 2.2, true)
	var tail := hook + Vector2(cos(PI * 2.3), sin(PI * 2.3)) * 5.2
	canvas.draw_polyline(PackedVector2Array([tail, center + Vector2(0, 3.0), center + Vector2(0, 5.0)]), tone, 2.2, true)
	canvas.draw_circle(center + Vector2(0, 9.0), 1.6, tone, true, -1, true)

## A gear: eight flat-topped teeth round a hub.
static func _gear(canvas: Control, center: Vector2, tone: Color) -> void:
	var points := PackedVector2Array()
	for tooth in range(8):
		var base := TAU * tooth / 8.0
		for step: Array in [[-0.42, 7.0], [-0.2, 10.0], [0.2, 10.0], [0.42, 7.0]]:
			var angle: float = base + float(step[0]) * TAU / 16.0
			points.append(center + Vector2(cos(angle), sin(angle)) * float(step[1]))
	points.append(points[0])
	canvas.draw_polyline(points, tone, 1.6, true)
	canvas.draw_arc(center, 3.2, 0, TAU, 20, tone, 1.6, true)

## A power mark: a ring open at the top with the bar through the gap.
static func _power(canvas: Control, center: Vector2, tone: Color) -> void:
	canvas.draw_arc(center + Vector2(0, 1.0), 8.0, -PI * 0.5 + 0.62, PI * 1.5 - 0.62, 28, tone, 2.0, true)
	canvas.draw_line(center + Vector2(0, -10.0), center + Vector2(0, -1.0), tone, 2.2, true)

static func _planet(canvas: Control, center: Vector2, tone: Color) -> void:
	var body := center + Vector2(-0.8, 1.2)
	canvas.draw_circle(body, 6.6, tone, true, -1, true)
	# The ring, tilted; the far half goes behind the planet, the near one is parted from it by a gap.
	var tilt := Transform2D(-0.42, body)
	var near := PackedVector2Array()
	var far: Array[PackedVector2Array] = [PackedVector2Array(), PackedVector2Array()]
	for i in range(33):
		var t := PI * i / 32.0
		near.append(tilt * Vector2(cos(t) * 12.0, sin(t) * 2.9))
		var back := tilt * Vector2(cos(t) * 12.0, -sin(t) * 2.9)
		if back.distance_to(body) > 7.6:
			far[0 if t < PI * 0.5 else 1].append(back)
	for part in far:
		canvas.draw_polyline(part, tone, 1.5, true)
	canvas.draw_polyline(near, Color(Kit.INK_900, 0.95 * tone.a), 3.2, true)
	canvas.draw_polyline(near, tone, 1.5, true)
	var star := center + Vector2(-8.0, -7.4)
	var rays := PackedVector2Array()
	for i in range(8):
		rays.append(star + Vector2.from_angle(TAU * i / 8.0) * (3.8 if i % 2 == 0 else 1.35))
	canvas.draw_colored_polygon(rays, tone)

class Icon extends Button:
	var kind: String = ""
	var caption: String = ""
	var corner: Control
	var hover: float = 0.0

	func _init() -> void:
		focus_mode = Control.FOCUS_NONE
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		flat = true

	func _ready() -> void:
		for state in ["normal", "hover", "pressed", "focus", "disabled"]:
			add_theme_stylebox_override(state, StyleBoxEmpty.new())

	func _process(delta: float) -> void:
		var goal := 1.0 if is_hovered() and corner.shown() else 0.0
		if not is_equal_approx(hover, goal):
			hover = move_toward(hover, goal, delta * 8.0)
			queue_redraw()

	func _draw() -> void:
		corner.draw_icon(self, kind, hover)

extends Button
const Kit = preload("res://scripts/ui/kit.gd")
const Haku = preload("res://scripts/ui/hakuboku_menu.gd")
const DuelButton = preload("res://scripts/ui/duel_button.gd")
const Plate = preload("res://scripts/ui/haku_plate.gd")
const SIZE := Vector2(252, 54)
const NAME := 30
const LIT := 32
const LEFT := 38.0
const ENTRY := 0.24
## The lit plate's corners on a pale poster, where the bright gold would wash out.
const DEEP_GOLD := Color("a0651c")
## The live dot: from the name to its middle, its radius, how long one breath takes, how fast it comes
## and goes, and how long it outlasts `live`, so the moment between two polls does not make it blink.
const DOT_GAP := 15.0
const DOT := 4.0
const BREATH := 2.4
const DOT_FADE := 3.0
const DOT_HOLD := 1.2
const LIVE := Color("7df0a6")
const LIVE_ON_PALE := Color("1c8a55")

var screen: Control
var key := ""
var index := 0
## The mode cannot be entered now (天梯匹配 without a server): drawn faint, a press says why.
var closed := false
## Someone is there now (天梯匹配: another player searching).
var live := false
var font: Font
var light := 0.0
var _enter := 0.0
var _live := 0.0
var _live_left := 0.0
var _breath := 0.0

func _init() -> void:
	focus_mode = Control.FOCUS_ALL
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	clip_text = true
	set_meta("sfx_hooked", true)

func _ready() -> void:
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		add_theme_color_override(state, Color.TRANSPARENT)

func _gui_input(event: InputEvent) -> void:
	Kit.follow_mouse(self, event)
	if not has_focus():
		return
	for step: int in [-1, 1]:
		if event.is_action_pressed("ui_left" if step < 0 else "ui_right", true):
			accept_event()
			if not event.is_echo():
				screen.app.turn_home(step)
			return

func _process(delta: float) -> void:
	var before := Vector2(light, _enter)
	light = move_toward(light, 1.0 if Kit.lit(self) else 0.0, delta * 7.0)
	_enter = entered(screen.time, index)
	_live_left = DOT_HOLD if live else _live_left - delta
	var dot := _live
	_live = move_toward(_live, 1.0 if _live_left > 0.0 and not closed else 0.0, delta * DOT_FADE)
	# A breath starts bright as the dot comes.
	_breath = _breath + delta if _live > 0.0 else 0.0
	if before != Vector2(light, _enter) or _live > 0.0 or dot > 0.0:
		queue_redraw()

## Whether the live dot is up.
func alive() -> bool:
	return _live > 0.0

## How far in (0..1) what stands `at` places down the column is, `time` after the entries came.
static func entered(time: float, at: int) -> float:
	return clampf((time - at * 0.04) / ENTRY, 0.0, 1.0)

func _draw() -> void:
	var paper := Haku.active()
	var enter := Kit.ease_out(_enter)
	var lit := Kit.ease_out(light)
	draw_set_transform(Vector2(-16.0 * (1.0 - enter) + (4.0 * lit if paper else 0.0) + (1.0 if is_pressed() else 0.0), 0))
	self_modulate.a = enter * (0.55 + 0.2 * lit if closed else 1.0)
	var font_size := roundi(lerpf(NAME, LIT, lit))
	if light > 0.0:
		if paper:
			Plate.banner_plate(self, Rect2(Vector2.ZERO, size), lit)
		else:
			_plate(lit)
	var base := roundf(size.y * 0.5 + (font.get_ascent(font_size) - font.get_descent(font_size)) * 0.5)
	var plated := lit > 0.5
	var rest: Color = Haku.SUMI if screen.pale else Color(Kit.PAPER, 0.9)
	# On a pale poster a halo of paper at rest; on a dark one, and on the lacquer plate, an ink edge.
	var halo: bool = screen.pale and not plated
	Kit.text(self, font, text, Vector2(LEFT, base), font_size, rest.lerp(Plate.TEXT if paper else Kit.PAPER, lit),
		6 if halo else (2 if paper and plated else 5), Color(Haku.PAPER, 0.55) if halo else (Color("0b0d1c", 0.7) if paper and plated else Color(Kit.INK_900, 0.9)))
	if _live > 0.0:
		_dot(Vector2(LEFT + Kit.width(font, text, font_size) + DOT_GAP, size.y * 0.5 + 1.0), lit)

## The live dot: a small light in a soft halo, the halo breathing more than the light.
func _dot(at: Vector2, lit: float) -> void:
	var color := (LIVE_ON_PALE if screen.pale else LIVE).lerp(LIVE, lit)
	var breath := 0.5 + 0.5 * cos(TAU * _breath / BREATH)
	var a := Kit.ease_out(_live)
	Kit.glow(self, at, DOT * (2.6 + 0.9 * breath), Color(color, (0.3 + 0.6 * breath) * a))
	if not screen.pale or lit > 0.5:
		draw_circle(at, DOT + 1.5, Color(Kit.INK_900, 0.45 * a), true, -1, true)
	draw_circle(at, DOT, Color(color, (0.74 + 0.26 * breath) * a), true, -1, true)
	draw_circle(at + Vector2(-1.0, -1.2), DOT * 0.36, Color(1, 1, 1, (0.25 + 0.45 * breath) * a), true, -1, true)

## 金屏雪月: an ink plate, the lacquer band wiping in over it, gold corners and the chevron. Over a
## pale poster the ink lets less through.
func _plate(lit: float) -> void:
	var w := size.x
	var h := size.y
	var shape := Kit.chamfer(Rect2(Vector2.ZERO, size), 10, 6)
	Kit.gradient_fill(self, shape, Color(Kit.INK_700, (0.94 if screen.pale else 0.72) * lit), Color(Kit.INK_900, (0.96 if screen.pale else 0.82) * lit))
	var knee := w * DuelButton.BAND_KNEE * lit
	var end := w * lit
	var near := Color(Kit.CRIMSON, 0.95)
	var far := Color(Kit.CRIMSON, 0.1)
	var deep: Color = DuelButton.BAND_DEEP
	draw_polygon(PackedVector2Array([Vector2(3, 4), Vector2(maxf(4.0, knee), 4), Vector2(maxf(4.0, knee), h - 4), Vector2(3, h - 4)]),
		PackedColorArray([near, deep, deep, near]))
	if end - 20.0 > knee + 1.0:
		draw_polygon(PackedVector2Array([Vector2(knee, 4), Vector2(end - 12, 4), Vector2(end - 20, h - 4), Vector2(knee, h - 4)]),
			PackedColorArray([deep, far, far, deep]))
	draw_polyline(Kit.closed(shape), Color(Kit.GOLD, 0.78 * lit), 1.0, true)
	Kit.brackets(self, Rect2(-4, -4, w + 8, h + 8), 11.0, Color(DEEP_GOLD if screen.pale else Kit.GOLD_HI, lit), 1.8)
	var at := Vector2(w - 26 + 4.0 * lit, h * 0.5)
	draw_polyline(PackedVector2Array([at + Vector2(-8, -8), at, at + Vector2(-8, 8)]), Color(Kit.GOLD_HI, lit), 2.2, true)
	draw_polyline(PackedVector2Array([at + Vector2(-17, -8), at + Vector2(-9, 0), at + Vector2(-17, 8)]), Color(Kit.GOLD_HI, 0.45 * lit), 2.2, true)

extends Control
const Kit = preload("res://scripts/ui/kit.gd")
const Haku = preload("res://scripts/ui/hakuboku_menu.gd")
var text: String = ""
var font: Font
var font_size: int = 19
var caption: bool = false
## A caption's rule stops here (the key table puts its P1 / P2 chips on the rest of the line).
var rule_end: float = -1.0
## Controls laid on this row: any of them lit (Kit.lit()) lights it.
var members: Array[Control] = []
## Focus glow, eased toward 0 or 1.
var light: float = 0.0
## Entry slide: seconds since the row was built (negative while a screen change holds it),
## and this row's stagger after the others.
var intro_time: float = 0.0
var intro_delay: float = 0.0
const INTRO := 0.24
## 金屏雪月: the focused row's warm light (gold, this opaque at its left).
const ROW_GLOW := 0.07

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE

func watch(control: Control) -> void:
	members.append(control)
	if "row" in control:
		control.row = self

## Holds the entry slide back `delay` seconds (while a screen transition covers it).
func hold_entry(delay: float) -> void:
	intro_time = -delay

func enter() -> float:
	return Kit.ease_out((intro_time - intro_delay) / INTRO)

## Horizontal drawing offset of the entry slide; members draw with the same.
func slide() -> float:
	return -18.0 * (1.0 - enter())

func focused() -> bool:
	for member in members:
		if is_instance_valid(member) and Kit.lit(member):
			return true
	return false

func _process(delta: float) -> void:
	var before := Vector2(light, enter())
	light = move_toward(light, 1.0 if focused() else 0.0, delta * 7.0)
	intro_time += delta
	if before != Vector2(light, enter()):
		queue_redraw()
		for member in members:
			if is_instance_valid(member):
				member.queue_redraw()

func _draw() -> void:
	var e := enter()
	if e <= 0.0:
		return
	draw_set_transform(Vector2(slide(), 0))
	if caption:
		_draw_caption(e)
		return
	if Haku.active():
		_draw_brush(e)
		return
	var w := size.x
	var h := size.y
	var a := Kit.ease_out(light)
	# The hairline that parts the rows, lit under the focused one.
	Kit.row_rule(self, Rect2(Vector2.ZERO, size), (1.0 + 1.6 * a) * e)
	if a > 0.0 and w > 2.0:
		# A faint warm light from the left with no edges, fading out past the label.
		var knee := minf(w * 0.45, 420.0)
		var glow := Color(Kit.GOLD, ROW_GLOW * a * e)
		var clear := Color(Kit.GOLD, 0.0)
		draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(knee, 0), Vector2(knee, h), Vector2(0, h)]),
			PackedColorArray([glow, glow, glow, glow]))
		draw_polygon(PackedVector2Array([Vector2(knee, 0), Vector2(w, 0), Vector2(w, h), Vector2(knee, h)]),
			PackedColorArray([glow, clear, clear, glow]))
		Kit.diamond(self, Vector2(20, h * 0.5), 3.5 * a, Color(Kit.GOLD_HI, e))
	var baseline := (h + font.get_ascent(font_size) - font.get_descent(font_size)) * 0.5
	var ink := Kit.PAPER_DIM.lerp(Kit.PAPER, a)
	Kit.text(self, font, text, Vector2(36 + 4.0 * a, baseline), font_size, Color(ink, e), 3)

func _draw_brush(e: float) -> void:
	var h := size.y
	var a := Kit.ease_out(light)
	if a < 1.0:
		Haku.row_rule(self, Rect2(Vector2.ZERO, size), (1.0 - a) * e)
	Haku.row_focus(self, Rect2(Vector2(0, -2), Vector2(size.x, h + 2)), a, e)
	var baseline := (h + font.get_ascent(font_size) - font.get_descent(font_size)) * 0.5
	Kit.text(self, font, text, Vector2(36 + 4.0 * a, baseline), font_size, Color(Haku.SUMI_SOFT.lerp(Haku.SUMI, a), e))

func _draw_caption(e: float) -> void:
	if Haku.active():
		Haku.caption(self, font, text, Rect2(Vector2.ZERO, size), font_size, e, rule_end)
	else:
		Kit.caption(self, font, text, Rect2(Vector2.ZERO, size), font_size, e, rule_end)

extends Control
const Kit = preload("res://scripts/ui/kit.gd")
const Haku = preload("res://scripts/ui/hakuboku_menu.gd")
const Plate = preload("res://scripts/ui/haku_plate.gd")
const HEIGHT := 40.0
const PAD := 26.0
const MIN_WIDTH := 124.0
const GAP := 4.0
const PROMPT := 46.0
## The rail's gold on paper, and its light under the open tab.
const PAPER_RAIL := Color("a87a2a")
const PAPER_LIGHT := Color("8a5f1a")
var tabs: Array[Button] = []
var font: Font
## The menu (for its last-used device), and what turns the tabs by one (cycle_tab(), or the home
## screen's bar's).
var menu: Control
var turn := Callable()
var plain := false
## The rail's line, and whether the strip stands on the home screen's bar, whose own hairline is
## the rail (light, in 破墨宿命 too).
var rail := HEIGHT + 3.0
var on_ink := false
var _current: int = -1
var _time: float = 0.0
var _hover: int = 0

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE
	set_meta("interactive", true)

## Holds the entry fade back `delay` seconds (while a screen transition covers it).
func hold_entry(delay: float) -> void:
	_time = -delay

## There at once, without the entry fade (the home screen's bar, the same on every page).
func settle() -> void:
	_time = 1.0

func selected_index() -> int:
	for i in range(tabs.size()):
		if is_instance_valid(tabs[i]) and tabs[i].selected:
			return i
	return -1

## Where the light stands behind tab `index`'s label, down to the rail, in this strip's space.
func light_rect(index: int) -> Rect2:
	var tab := tabs[index]
	return Rect2(tab.position.x - position.x - 6.0, rail - 42.0, tab.size.x + 12.0, 42.0)

func _process(delta: float) -> void:
	_time += delta
	var index := selected_index()
	var hovered := 0
	if not plain and get_global_rect().has_point(get_global_mouse_position()):
		var x := get_local_mouse_position().x
		hovered = -1 if x < PROMPT - 6 else (1 if x > size.x - PROMPT + 6 else 0)
	if index != _current or _time < 0.4 or hovered != _hover:
		_current = index
		_hover = hovered
		queue_redraw()

func _gui_input(event: InputEvent) -> void:
	if not plain and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if event.position.x < PROMPT - 6:
			turn.call(-1)
			accept_event()
		elif event.position.x > size.x - PROMPT + 6:
			turn.call(1)
			accept_event()

func _draw() -> void:
	if tabs.is_empty() or _current < 0:
		return
	var enter := Kit.ease_out(_time / 0.3)
	if enter <= 0.0:
		return
	_draw_light(enter)
	if plain:
		return
	var pad: bool = menu != null and str(menu.app.menu_device).begins_with("pad:")
	_prompt(Vector2(0, HEIGHT * 0.5), "LB" if pad else "Q", -1, enter * (1.0 if _hover == -1 else 0.75))
	_prompt(Vector2(size.x, HEIGHT * 0.5), "RB" if pad else "E", 1, enter * (1.0 if _hover == 1 else 0.75))

## The open tab: the rail lit under it, and a soft light standing on the rail behind its label.
func _draw_light(enter: float) -> void:
	if Haku.active() and on_ink:
		_draw_grimoire_bar_tab(enter)
		return
	var paper := Haku.active() and not on_ink
	var gold: Color = PAPER_RAIL if paper else Kit.GOLD
	if not on_ink:
		Kit.rule(self, Vector2(0, rail), Vector2(size.x, rail), Color(gold, (0.6 if paper else 0.4) * enter))
	var area := light_rect(_current)
	Kit.shade(self, area, gold, func(u: float, v: float) -> float:
		var side := absf(u * 2.0 - 1.0)
		return (0.26 if paper else 0.36) * enter * v * v * pow(maxf(0.0, 1.0 - side * side), 1.6), 24, 10)
	var bright: Color = PAPER_LIGHT if paper else Kit.GOLD_HI
	var clear := Color(bright, 0.0)
	var lit := Color(bright, enter)
	var middle := area.get_center().x
	var reach := area.size.x * 0.5 - 6.0
	draw_polyline_colors(PackedVector2Array([Vector2(middle - reach, rail), Vector2(middle - reach * 0.45, rail),
		Vector2(middle + reach * 0.45, rail), Vector2(middle + reach, rail)]), PackedColorArray([clear, lit, lit, clear]), 2.4, true)
	Kit.diamond(self, Vector2(middle, rail), 3.6, lit)

## 圣典彩绘 top bar active tab: royal rose-to-sapphire gilded oval cartouche + four-point star
## on the champagne-gold rail underneath.
func _draw_grimoire_bar_tab(enter: float) -> void:
	var tab := tabs[_current]
	var pill_rect := Rect2(tab.position.x - position.x + 2.0, 2.0, tab.size.x - 4.0, HEIGHT - 4.0)
	var radius := pill_rect.size.y * 0.5
	var glow := StyleBoxFlat.new()
	glow.bg_color = Color(Plate.GOLD, 0.14 * enter)
	glow.shadow_color = Color(Plate.GOLD, 0.3 * enter)
	glow.shadow_size = 12
	glow.set_corner_radius_all(int(radius))
	draw_style_box(glow, pill_rect.grow(-2.0))
	var shape := Plate.rounded(pill_rect, radius, 8)
	Kit.gradient_fill(self, shape, Color(0.71, 0.141, 0.243, 0.46 * enter), Color(0.165, 0.298, 0.541, 0.54 * enter))
	draw_polyline(Kit.closed(shape), Color(Plate.GOLD_HI, 0.94 * enter), 1.35, true)
	draw_line(Vector2(pill_rect.position.x + radius, pill_rect.position.y + 1.5),
		Vector2(pill_rect.end.x - radius, pill_rect.position.y + 1.5), Color(1.0, 0.96, 0.84, 0.38 * enter), 1.0, true)
	var middle := pill_rect.get_center().x
	var reach := pill_rect.size.x * 0.5 + 4.0
	var lit := Color(Plate.GOLD_HI, enter)
	var clear := Color(Plate.GOLD_HI, 0.0)
	draw_polyline_colors(PackedVector2Array([Vector2(middle - reach, rail), Vector2(middle - reach * 0.4, rail),
		Vector2(middle + reach * 0.4, rail), Vector2(middle + reach, rail)]), PackedColorArray([clear, lit, lit, clear]), 2.2, true)
	Kit.glow(self, Vector2(middle, rail), 12.0, Color(Plate.GOLD_HI, 0.45 * enter))
	Plate.star4(self, Vector2(middle, rail), 8.0, 3.2, Color(Plate.VELVET_REST, 0.65 * enter))
	Plate.star4(self, Vector2(middle, rail), 6.8, 2.5, lit)

func _prompt(at: Vector2, label: String, direction: int, alpha: float) -> void:
	var height := 22.0
	var w := Kit.keycap_width(font, label, height)
	var x := at.x + 10.0 if direction < 0 else at.x - 10.0 - w
	var tint := Color(Kit.GOLD_HI, alpha)
	if Haku.active() and not on_ink:
		Haku.keycap(self, font, label, Vector2(x, at.y), height, false, alpha)
		tint = Color(Haku.SUMI_SOFT, alpha)
	else:
		Kit.keycap(self, font, label, Vector2(x, at.y), height, false, alpha)
	var tip := Vector2(x - 6.0 if direction < 0 else x + w + 6.0, at.y)
	draw_polyline(PackedVector2Array([tip + Vector2(-direction * 4.0, -5), tip, tip + Vector2(-direction * 4.0, 5)]), tint, 1.6, true)
